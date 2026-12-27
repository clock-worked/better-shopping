-- The settings page's choices, and the Stores on the map after one of them changed.
local heard, sent = {}, {}
vise.events = {
    on = function(name, fn) heard[name] = fn end,
    emit = function(name, what) sent[name] = what end,
}
vise.timer = { after = function() end }
vise.on_unload = function() end
local labels, cleared, calls = {}, 0, 0
local natives = {
    ["VISE::_GET_TEXT_LABEL"] = function(_, out)
        buffer.writestring(out, 0, "Clothes.")
        return 8
    end,
    ["VISE::_SET_TEXT_LABEL"] = function(label, text)
        labels[label] = string.gsub(buffer.tostring(text), "%z", "")
        return true
    end,
    ["VISE::_CLEAR_TEXT_LABEL"] = function(label)
        labels[label] = nil
        cleared += 1
        return true
    end,
}
vise.native.call = function(name, _, ...)
    calls += 1
    local fn = natives[name]
    return if fn then fn(...) else 0
end

local checks, failed = 0, 0
local function same(what: string, got: any, want: any)
    checks += 1
    if got ~= want then
        failed += 1
        print(string.format("%s: got %s, want %s", what, tostring(got), tostring(want)))
    end
end

local Settings = require("shopping_settings")
local page = sent["mod-settings:declare"]
same("declared", page and page.id, "better_shopping")
same("rows", #page.rows, 3)
same("racks at first", Settings.racks(), "fraction")
same("cards at first", Settings.cards(), "fraction")
same("map at first", Settings.map_checks(), true)
local function choose(key, value) heard["mod-settings:changed"]({ mod = "better_shopping", key = key, value = value }) end
local racks, cards = {}, {}
for place = 1, 4 do
    choose("racks", place)
    choose("cards", place)
    racks[place], cards[place] = Settings.racks(), Settings.cards()
end
same("rack choices", table.concat(racks, " "), "fraction percentage remaining none")
same("card choices", table.concat(cards, " "), "fraction percentage remaining none")
choose("map_checks", false)
same("map off", Settings.map_checks(), false)

-- Each option looks like what it does.
local Rules = require("shopping_rules")
local function options(row) return page.rows[row].options end
for place = 1, 3 do
    same("rack option " .. place, Rules.progress(3, 13, racks[place]), options(1)[place])
    local card = Rules.card("", { owned = 24, total = 36 }, { owned = 0, total = 0 }, cards[place])
    same("card option " .. place, string.find(card, options(2)[place], 1, true) ~= nil, true)
end

local Stores = require("shopping_stores")
local Progress = require("shopping_progress")
local Icons = require("shopping_icons")
local StoreMap = require("shopping_map")
local first = true
Progress.store = function(_, who) return if who == "J" then { owned = 5, total = 5 } else { owned = 1, total = 4 } end
Progress.step = function()
    local all = if first then Stores.all else nil
    first = false
    return all
end
local set, unset, most = 0, 0, 0
Icons.set = function(_, n) if n == nil then unset += 1 else set += 1 end end
Icons.step = function() end
Icons.found = function() return nil, nil end
local function run(mode, on)
    set, unset, most = 0, 0, 0
    for _ = 1, #Stores.all do
        calls = 0
        StoreMap.step(1 / 30, "J", mode, on)
        most = math.max(most, calls)
    end
end
local about = Stores.all[#Stores.all].about
local function has(text) return labels[about] ~= nil and string.find(labels[about], text, 1, true) ~= nil end
run("fraction", true)
same("fraction", has("1/4"), true)
same("each Store once", set, #Stores.all)
run("fraction", true)
same("nothing to do again", set + unset + most, 0)
run("percentage", true)
same("percentage on the last Store", has("25%"), true)
same("not much in a tick", most <= 10, true)
run("percentage", false)
same("icons left to the game", unset, #Stores.all)
same("card stays", has("25%"), true)
run("none", false)
same("the game's own words", next(labels), nil)
run("remaining", true)
same("cards back", has("3 left"), true)
same("checkmarks back", set, #Stores.all)

print(string.format("%d checks, %d failed", checks, failed))
