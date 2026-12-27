--!strict
-- The Stores' icons on the map and minimap, and the one or two checkmarks on them. Part of the store map.
-- An icon has no fixed number: it is searched for, and the game makes it anew at times. The game can also take every
-- badge off an icon that stays, so what was put on is looked at again and again. Call only inside vise.on_tick.
--
--   Icons.set(store, checks)  how many checkmarks this Store should have (0 to 2), whether or not its icon is known yet;
--                             nil leaves its icon to the game
--   Icons.step(dt)            finds icons and gives them their checkmarks
--   Icons.search()            looks for all icons again soon, as after a change of character
--   Icons.restore()           the game's own icons again
local call = require("shopping_game")
local Stores = require("shopping_stores")
local Icons = {}

-- What puts one and two checkmarks on an icon. One is BLIP_MODIFIER_COMPLETE, the checkmark of a robbed location.
-- Two is another of the game's badges, whose picture better_shopping.luau swaps for ours.
local MODIFIERS = { 0xA76CEA81, 0xEECE76D3 }
Icons.TWO_CHECKS = 0xF0619F73 -- the picture that modifier asks for
local LAST_ICON = 1048576 -- an icon's number is its slot * 256 and a count of how often the slot was used
local ICONS_A_TICK = 1000
local AGAIN_EVERY = 0.05 -- seconds between icons marked again: all of them in about 4 seconds
local SCAN_EVERY, SCAN_REST = 120, 15 -- seconds between searches, and at least this when an icon is lost

local wanted: { [number]: number } = {} -- place -> how many checkmarks it should have
local icons: { [number]: number } = {} -- icon -> place; a Store can have more than one icon
local marks: { [number]: number } = {} -- icon -> how many checkmarks we put on it
local order: { number } = {} -- the icons, for taking turns
local turn = 0
local is_store: { [number]: boolean } = {}
local scan: number? = 1
local last, highest = 262144, 0 -- store icons were all below 215000 (2026-12-23)
local since_scan = 0
local lost = false -- an icon went, so its Store has a new one
local since_again = 0
local searched = false

for _, store in Stores.all do
    is_store[store.place] = true
end

-- 0 when there is no such icon. Asking for the place of one that is gone is slow, so ask first whether it is there.
local function place_of(icon: number): number
    local x = call("MAP::GET_BLIP_COORDS", "i32->v3", icon) -- DOES_BLIP_EXIST says no to stores' icons
    return if x and x ~= 0 then call("MISC::_FIND_BLIP_LOCATION", "i32->u32", icon) or 0 else 0
end

-- The game does not tell whether a badge is there: taking one off says yes either way (seen 2026-12-24). So the badge
-- comes off first, never to be there twice, and goes back on within the tick.
local function apply(icon: number, place: number)
    local checks = wanted[place]
    if not checks then
        return
    end
    for _, modifier in MODIFIERS do
        call("MAP::BLIP_REMOVE_MODIFIER", "i32,u32->b", icon, modifier)
    end
    if checks > 0 then
        call("MAP::BLIP_ADD_MODIFIER", "i32,u32->b", icon, MODIFIERS[checks])
    end
    marks[icon] = checks
end

local function forget(icon: number)
    icons[icon], marks[icon] = nil, nil
    local at = table.find(order, icon)
    if at then
        table.remove(order, at)
    end
end

-- Asking what place an icon stands for is slow when there is no such icon, so ask first whether there is.
local function search(from: number)
    local icon = from
    for _ = 1, ICONS_A_TICK do
        local x = call("MAP::GET_BLIP_COORDS", "i32->v3", icon) -- DOES_BLIP_EXIST says no to stores' icons
        if x and x ~= 0 then
            highest = math.max(highest, icon)
            local place = place_of(icon)
            if is_store[place] and icons[icon] ~= place then
                forget(icon)
                icons[icon] = place
                table.insert(order, icon)
                apply(icon, place)
            end
            icon += 256 - icon % 256 -- a slot holds one icon
        else
            icon += 1
        end
    end
    scan = icon
    if icon > last then
        scan, since_scan, searched = nil, 0, true
        last = math.clamp(highest + 256 * 100, last, LAST_ICON)
    end
end

-- Takes off what we put on an icon.
local function clear(icon: number)
    local checks = marks[icon]
    if checks and checks > 0 and place_of(icon) == icons[icon] then
        call("MAP::BLIP_REMOVE_MODIFIER", "i32,u32->b", icon, MODIFIERS[checks])
    end
    marks[icon] = nil
end

function Icons.set(store: Stores.Store, checks: number?)
    wanted[store.place] = checks
    for icon, place in icons do
        if place ~= store.place then
            continue
        elseif checks then
            apply(icon, place)
        else
            clear(icon)
        end
    end
end

function Icons.search()
    lost = true
end

function Icons.step(dt: number)
    since_scan += dt
    since_again += dt
    if since_again >= AGAIN_EVERY and #order > 0 then
        since_again = 0
        turn = turn % #order + 1
        local icon = order[turn]
        if place_of(icon) == icons[icon] then
            apply(icon, icons[icon])
        else -- the game made this icon anew
            forget(icon)
            lost = true
        end
    end
    if scan then
        search(scan)
    elseif since_scan > (if lost then SCAN_REST else SCAN_EVERY) then
        scan, lost = 1, false
    end
end

-- How many icons are known and the highest number seen, or nil until the first search is over.
function Icons.found(): (number?, number?)
    if not searched then
        return nil, nil
    end
    return #order, highest
end

function Icons.restore()
    for icon in table.clone(marks) do
        clear(icon)
    end
end

return Icons
