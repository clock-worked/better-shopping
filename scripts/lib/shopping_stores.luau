--!strict
-- The Stores: where they and their Racks stand, and which stock lists they have for each character.
-- A character is "L" (Lucia) or "J" (Jason) everywhere in this mod.
local Rules = require("shopping_rules")
local DATA = require("shopping_store_data")
local Stores = {}

export type Store = DATA.Store
type Rack = { x: number, y: number, z: number, who: string, key: number }
type Part = { racks: { Rack }, keys: { number } } -- what a Store has for one character

local STORE_REACH = 80 -- a rack this far from the store's middle is not one of its racks
local RACK_REACH = 0.6 -- a rack stands this close to where the store's file has it

Stores.all = DATA :: { Store }

local parts: { [string]: Part } = {}

-- Some racks are for both characters. Jason's and Lucia's can stand close enough to be mixed up.
local function part_of(store: Store, who: string): Part
    local id = who .. store.name
    local part = parts[id]
    if not part then
        part = { racks = {}, keys = {} }
        for _, text in string.split(store.racks, ";") do
            local f = string.split(text, ",")
            if f[4] == who or f[4] == "B" then
                local key = tonumber(f[5], 16) :: number
                table.insert(part.racks, {
                    x = tonumber(f[1]) :: number,
                    y = tonumber(f[2]) :: number,
                    z = tonumber(f[3]) :: number,
                    who = f[4],
                    key = key,
                })
                if not table.find(part.keys, key) then
                    table.insert(part.keys, key)
                end
            end
        end
        parts[id] = part
    end
    return part
end

-- The Store and list key of one character's rack at this spot, and whether it sells to both. Or nil.
function Stores.rack_at(x: number, y: number, z: number, who: string): (Store?, number?, boolean)
    local store = Rules.nearest(Stores.all, x, y, z, STORE_REACH)
    local rack = if store then Rules.nearest(part_of(store, who).racks, x, y, z, RACK_REACH) else nil
    if store and rack then
        return store, rack.key, rack.who == "B"
    end
    return nil, nil, false
end

-- The list keys of all racks a Store has for one character, each once.
function Stores.keys(store: Store, who: string): { number }
    return part_of(store, who).keys
end

-- The game's record of what a Store sells to one character; 0 when it sells them nothing.
function Stores.record(store: Store, who: string): number
    return if who == "L" then store.lucia else store.jason
end

return Stores
