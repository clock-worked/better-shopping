-- The checkmarks on the Stores' icons, against a small map of our own.
local Stores = require("shopping_stores")
local ONE, TWO = 0xA76CEA81, 0xEECE76D3

local checks, failed = 0, 0
local function same(what: string, got: any, want: any)
    checks += 1
    if got ~= want then
        failed += 1
        print(string.format("%s: got %s, want %s", what, tostring(got), tostring(want)))
    end
end

local map = {} -- icon -> { place, badges }
local logged = {}
local natives = {
    ["MAP::GET_BLIP_COORDS"] = function(icon) return if map[icon] then 5 else 0 end,
    ["MISC::_FIND_BLIP_LOCATION"] = function(icon)
        assert(map[icon], "asked for the place of an icon that is not there")
        return map[icon].place
    end,
    ["MAP::BLIP_ADD_MODIFIER"] = function(icon, badge)
        assert(not map[icon].badges[badge], "the same badge twice")
        map[icon].badges[badge] = true
        return true
    end,
    ["MAP::BLIP_REMOVE_MODIFIER"] = function(icon, badge)
        map[icon].badges[badge] = nil
        return true -- as the game does, there or not
    end,
}
vise.native.call = function(name, _, ...) return natives[name](...) end
vise.log = function(text) table.insert(logged, text) end

local function icon(number, store) map[number] = { place = store.place, badges = {} } end
local function shown(number)
    local b = map[number].badges
    return (if b[ONE] then "1" else "") .. (if b[TWO] then "2" else "")
end

local Icons = require("shopping_icons")
local function pass(seconds) for _ = 1, seconds * 30 do Icons.step(1 / 30) end end

local both, single, none, late = Stores.all[1], Stores.all[2], Stores.all[3], Stores.all[4]
icon(1000, both); icon(5000, single); icon(9000, none); icon(12000, late)
icon(20000, both) -- a second icon of the same Store
Icons.set(both, 2); Icons.set(single, 1); Icons.set(none, 0)
same("not found yet", Icons.found(), nil)
pass(20)
same("icons", Icons.found(), 5)
same("two checks", shown(1000), "2")
same("two checks, second icon", shown(20000), "2")
same("one check", shown(5000), "1")
same("no checks", shown(9000), "")
same("not counted yet", shown(12000), "")
Icons.set(late, 1)
same("counted later", shown(12000), "1")
Icons.set(single, 2)
same("one becomes two", shown(5000), "2")
same("nothing to tell", #logged, 0)

map[1000].badges, map[5000].badges = {}, {} -- the game clears them
pass(2)
same("put back", shown(1000) .. shown(5000), "22")
same("still nothing to tell", #logged, 0)

map[1000] = nil; icon(1001, both) -- made anew
pass(60)
same("made anew", shown(1001), "2")
icon(30000, single) -- a new one while the old one stays
Icons.search()
pass(40)
same("another icon after a change of character", shown(30000), "2")
same("icons at the end", Icons.found(), 6)

Icons.set(both, nil) -- the player wants no checkmarks
same("off", shown(1001) .. shown(20000), "")
map[1001].badges[ONE] = true -- the game's own checkmark, now left alone
pass(5)
same("the game's own stays", shown(1001), "1")
map[1001].badges = {}
Icons.set(both, 2)
same("on again", shown(1001) .. shown(20000), "22")

Icons.restore()
for number in map do
    same("restored " .. number, shown(number), "")
end

print(string.format("%d checks, %d failed", checks, failed))
