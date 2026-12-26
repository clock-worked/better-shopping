--!strict
-- Progress of Racks and Stores: how many of their Buyable Items a character owns. Always kept for both characters,
-- whoever is being played. Everything is counted once; after that a change in a wardrobe adjusts only the Stores
-- that sell what changed. Reads the game's item sets (game 1.0.2.1). Call only inside vise.on_tick.
--
--   Progress.step(dt)               counts, and keeps the counts right
--   Progress.store(store, who)      a Store's Progress as kept
--   Progress.rack(store, who, key)  a Rack's Progress, from the same saved answers
local call = require("shopping_game")
local Rules = require("shopping_rules")
local Stores = require("shopping_stores")
local Progress = {}

local ITEM_SETS = 0x0ABB8E50 -- pointer to the item sets, from the start of the game's image
local SETS = { L = 0x9D28EA9C, J = 0x39C5D33F } -- the store lists of Lucia and Jason
local WARDROBES = { L = 0xC0000002, J = 0xC0000003 } -- their inventories
local MOST_PIECES = 16
local WORK = 100 -- about this many items a tick
local LOOK_EVERY = 0.5 -- seconds between looks at the size of the wardrobes
local STOCK_EVERY = 600 -- seconds until what is locked is checked again
local RACK_EVERY = 60 -- the same for a rack the player is at

type Entry = { item: number, list: number }

local nodes: { [string]: { [number]: { number } } } = {} -- who -> list key -> where its lists are in memory
local stock: { [string]: { Entry } } = {} -- what a rack can list, by who and list key
local buyable: { [string]: { number } } = {} -- the Buyable Items, by who, store record and list key
local pieces: { [number]: { number } } = {}

local read_at: { [string]: number } = {} -- when that was

local has: { [string]: { [number]: boolean } } = { L = {}, J = {} } -- the saved answers: who owns which Item
local sellers: { [string]: { [number]: { Stores.Store } } } = { L = {}, J = {} } -- who can buy an Item where
local items: { [string]: { number } } = { L = {}, J = {} } -- every Item in sellers
local counts: { [string]: Rules.Count } = {} -- by who and store name; always what the saved answers say
local sizes: { [string]: number } = {} -- of the wardrobes, when their Items were last asked for

local now, looked, stocked = 0, 0, 0 -- seconds
local again = true -- go through every Store once more
local index: number? = nil -- which Store is being counted, nil when none is
local who, at_key = "J", 1
local current: Rules.Count = { owned = 0, total = 0 }
local asking: string? = nil -- whose Items are being asked for again
local at_item = 1
local told = false

local function read(at: number, size: number): buffer?
    if at < 0x10000 or at > 0x7FFFFFFFFFFF then
        return nil
    end
    return (vise :: any).memory.read(at, size)
end

local function pointer(b: buffer, at: number): number
    return buffer.readu32(b, at) + buffer.readu32(b, at + 4) * 4294967296
end

-- Every list of one character: its key and where it is.
local function find_lists(who: string): { [number]: { number } }?
    local base = tonumber(call("VISE::_GAME_IMAGE_BASE", "->u64"))
    local at = if base then read(base + ITEM_SETS, 8) else nil
    local head = if at then read(pointer(at, 0) + 0x10, 0x0A) else nil
    if not head then
        return nil
    end
    local found: { [number]: { number } } = {}
    local open: { number } = {}
    local function open_children(b: buffer, list: number, count: number)
        local n = math.min(buffer.readu16(b, count), 500) -- 4096 bytes is the most one read gives
        local children = if n > 0 then read(pointer(b, list), n * 8) else nil
        if children then
            for i = 0, n - 1 do
                table.insert(open, pointer(children, i * 8))
            end
        end
    end
    for i = 0, buffer.readu16(head, 8) - 1 do
        local set = read(pointer(head, 0) + i * 0x28, 0x28)
        if set and buffer.readu32(set, 0) == SETS[who] then
            open_children(set, 0x08, 0x10)
        end
    end
    local left = 3000 -- a damaged table must not keep us here
    while #open > 0 and left > 0 do
        left -= 1
        local node = table.remove(open) :: number
        local b = read(node, 0x38)
        if b then
            local key = buffer.readu32(b, 0)
            found[key] = found[key] or {}
            table.insert(found[key], node)
            open_children(b, 0x18, 0x20)
        end
    end
    return if next(found) then found else nil
end

-- A rack opens its list with every list under it as a tab.
local function read_list(who: string, key: number): { Entry }
    local entries: { Entry } = {}
    local seen: { [number]: boolean } = {}
    local open = table.clone(nodes[who][key] or {})
    while #open > 0 do
        local b = read(table.remove(open) :: number, 0x38)
        if b then
            local list, at, count = buffer.readu32(b, 0), pointer(b, 0x28), buffer.readu16(b, 0x30)
            for from = 0, count - 1, 160 do
                local n = math.min(count - from, 160)
                local page = read(at + from * 0x18, n * 0x18)
                for i = 0, (if page then n else 0) - 1 do
                    local item = buffer.readu32(page :: buffer, i * 0x18)
                    if not seen[item] then
                        seen[item] = true
                        table.insert(entries, { item = item, list = list })
                    end
                end
            end
            local children = math.min(buffer.readu16(b, 0x20), 64)
            local c = if children > 0 then read(pointer(b, 0x18), children * 8) else nil
            for i = 0, (if c then children else 0) - 1 do
                table.insert(open, pointer(c :: buffer, i * 8))
            end
        end
    end
    return entries
end

-- Reading one character's lists is a tick's work: false when this call did it, nil when it could not.
local function ready(person: string): boolean?
    if nodes[person] then
        return true
    end
    local found = find_lists(person)
    if found then
        nodes[person] = found
        return false
    end
    if not told then
        told = true
        vise.log("better_shopping: cannot read the stock lists of " .. person)
    end
    return nil
end

local function id_of(person: string, record: number, key: number): string
    return person .. record .. "," .. key
end

-- Ask the game which Items of a rack are Buyable. nil when its lists cannot be read.
local function read_buyable(person: string, record: number, key: number): { number }?
    if ready(person) == nil then
        return nil
    end
    local id = person .. key
    if not stock[id] then
        stock[id] = read_list(person, key)
    end
    local items: { number } = {}
    for _, entry in stock[id] do
        local item = entry.item
        -- the checks the game's own store menu makes, and that the item is not locked
        if call("0xD790C2F4B1F419C5", "u32,u32,u32,u32,i32->b", item, SETS[person], record, entry.list, 0) == true
            and call("UNLOCK::UNLOCK_IS_VISIBLE", "u32->b", item) == true
            and call("UNLOCK::UNLOCK_IS_UNLOCKED", "u32->b", item) == true then
            table.insert(items, item)
        end
    end
    return items
end

-- What an Item sold as a bundle consists of. A plain Item is a bundle of itself.
local function pieces_of(item: number): { number }
    local found = pieces[item]
    if not found then
        found = {}
        for i = 0, MOST_PIECES - 1 do
            local out = buffer.create(128)
            -- _ITEMDATABASE_GET_BUNDLE_ITEM_DATA: the piece's hash comes first
            if call("0xA3D6688E35566E81", "u32,i32,buf,i32->b", item, i, out, 0) ~= true then
                break
            end
            table.insert(found, buffer.readu32(out, 0))
        end
        pieces[item] = found
    end
    return found
end

local function ask(person: string, item: number): boolean
    local function in_wardrobe(one: number): boolean
        return call("VISE::_WARDROBE_HAS_ITEM", "u32,u32->b", WARDROBES[person], one) == true
    end
    return in_wardrobe(item) or Rules.owns(item, pieces_of(item), in_wardrobe)
end

-- The saved answer, asked for the first time an Item comes up.
local function owns(person: string, item: number): boolean
    local answer = has[person][item]
    if answer == nil then
        answer = ask(person, item)
        has[person][item] = answer
    end
    return answer
end

-- The game may have loaded its lists anew: read them again when they are next needed.
function Progress.refresh()
    nodes, stock = {}, {}
end

-- Progress of one Rack, or nil when it cannot be counted.
function Progress.rack(store: Stores.Store, person: string, key: number): Rules.Count?
    local record = Stores.record(store, person)
    if record == 0 then
        return { owned = 0, total = 0 }
    end
    local id = id_of(person, record, key)
    if not buyable[id] or now - read_at[id] > RACK_EVERY then
        local found = read_buyable(person, record, key)
        if not found then
            return nil
        end
        if buyable[id] and table.concat(buyable[id], ",") ~= table.concat(found, ",") then
            again = true
        end
        buyable[id], read_at[id] = found, now
    end
    local count = { owned = 0, total = #buyable[id] }
    for _, item in buyable[id] do
        if owns(person, item) then
            count.owned += 1
        end
    end
    return count
end

-- Progress of a whole Store, or nil before it was counted.
function Progress.store(store: Stores.Store, person: string): Rules.Count?
    return counts[person .. store.name]
end

local function wardrobe_size(person: string): number
    return call("VISE::_WARDROBE_ITEM_COUNT", "u32->u32", WARDROBES[person]) or 0
end

local function start(store: number?, person: string)
    index, who, at_key = store, person, 1
    current = { owned = 0, total = 0 }
end

-- Count on until this tick's work is done. An Item two racks list counts once.
local function count_on(): { Stores.Store }
    local done: { Stores.Store } = {}
    local work = 0
    while work < WORK and index do
        local store = Stores.all[index]
        local record = Stores.record(store, who)
        local key = Stores.keys(store, who)[at_key]
        if key and record ~= 0 then
            local id = id_of(who, record, key)
            if not buyable[id] then
                if ready(who) ~= true then
                    return done
                end
                local found = read_buyable(who, record, key)
                if not found then
                    return done
                end
                buyable[id], read_at[id] = found, now
                work += 10 + 3 * #found
            end
            for _, item in buyable[id] do
                local at = sellers[who][item]
                if not at then
                    at = {}
                    sellers[who][item] = at
                    table.insert(items[who], item)
                end
                if at[#at] ~= store then
                    table.insert(at, store)
                    current.total += 1
                    work += if has[who][item] == nil then 1 else 0.25
                    if owns(who, item) then
                        current.owned += 1
                    end
                end
            end
            at_key += 1
            work += 1
        else
            counts[who .. store.name] = current
            if who == "J" then
                start(index, "L")
            else
                table.insert(done, store)
                start(if index < #Stores.all then index + 1 else nil, "J")
            end
            work += 5
        end
    end
    return done
end

-- Ask again for the Items of the character whose wardrobe changed, and adjust the Stores that sell what changed.
local function ask_on(person: string): { Stores.Store }
    local changed: { Stores.Store } = {}
    for _ = 1, WORK do
        local item = items[person][at_item]
        if not item then
            asking = nil
            break
        end
        at_item += 1
        local answer = ask(person, item)
        if answer ~= has[person][item] then
            has[person][item] = answer
            for _, store in sellers[person][item] do
                counts[person .. store.name].owned += if answer then 1 else -1
                if not table.find(changed, store) then
                    table.insert(changed, store)
                end
            end
        end
    end
    return changed
end

-- The Stores whose Progress may have changed this tick. nil when there was nothing to do, so the tick is free.
function Progress.step(dt: number): { Stores.Store }?
    now += dt
    if index then
        return count_on()
    elseif asking then
        return ask_on(asking)
    end
    if now - stocked > STOCK_EVERY then
        stocked, again = now, true
        table.clear(buyable)
        has = { L = {}, J = {} }
    end
    if again then
        again = false
        for _, person in { "L", "J" } do -- what is bought from here on shows as a change
            sizes[person] = wardrobe_size(person)
        end
        sellers, items = { L = {}, J = {} }, { L = {}, J = {} }
        start(1, "J")
        return count_on()
    end
    if now - looked < LOOK_EVERY then
        return nil
    end
    looked = now
    for _, person in { "L", "J" } do
        local size = wardrobe_size(person)
        if size ~= sizes[person] then
            sizes[person], asking, at_item = size, person, 1
            return ask_on(person)
        end
    end
    return nil
end

return Progress
