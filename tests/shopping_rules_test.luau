local Rules = require("shopping_rules")
local Stores = require("shopping_stores")

local checks, failed = 0, 0
local function same(what: string, got: any, want: any)
    checks += 1
    if got ~= want then
        failed += 1
        print(string.format("%s: got %s, want %s", what, tostring(got), tostring(want)))
    end
end

same("fraction", Rules.progress(3, 5, "fraction"), "3/5")
same("percentage", Rules.progress(1, 3, "percentage"), "33%")
same("percentage rounds down", Rules.progress(199, 200, "percentage"), "99%")
same("remaining", Rules.progress(3, 5, "remaining"), "2 left")
same("none", Rules.progress(3, 5, "none"), "")
for _, mode in { "fraction", "percentage", "remaining", "none" } do
    same("complete, " .. mode, Rules.progress(5, 5, mode :: any), Rules.CHECK)
end
for _, mode in { "fraction", "percentage", "remaining", "none" } do
    same("none owned, " .. mode, Rules.prompt("Boots", { owned = 0, total = 13 }, nil, mode :: any), "Boots")
    same("single item, not owned, " .. mode, Rules.prompt("Boots", { owned = 0, total = 1 }, nil, mode :: any), "Boots")
end
same("single item, owned", Rules.prompt("Boots", { owned = 1, total = 1 }, nil, "fraction"), Rules.CHECK .. " Boots")
same("nothing for sale", Rules.progress(0, 0, "fraction"), "")
same("prompt", Rules.prompt("Boots", { owned = 2, total = 6 }, nil, "fraction"), "Boots  2/6")
same("prompt, complete", Rules.prompt("Boots", { owned = 6, total = 6 }, nil, "none"), Rules.CHECK .. " Boots")
same("prompt without numbers", Rules.prompt("Boots", { owned = 2, total = 6 }, nil, "none"), "Boots")
local JP, LP = "~BLIP_PICKER_JASON~ ", "~BLIP_PICKER_LUCIA~ "
local some, all, no_stock = { owned = 24, total = 36 }, { owned = 24, total = 24 }, { owned = 0, total = 0 }
same("card", Rules.card("Shop.", some, all, "fraction"), JP .. "24/36   " .. Rules.LUCIA_CHECK .. " 24/24~n~Shop.")
same("card, both complete", Rules.card("Shop.", all, all, "fraction"), Rules.JASON_CHECK .. " 24/24   " .. Rules.LUCIA_CHECK .. " 24/24~n~Shop.")
same("card, percentage", Rules.card("Shop.", some, all, "percentage"), JP .. "66%   " .. Rules.LUCIA_CHECK .. " 100%~n~Shop.")
same("card, remaining", Rules.card("Shop.", some, all, "remaining"), JP .. "12 left   " .. Rules.LUCIA_CHECK .. "~n~Shop.")
same("card, none", Rules.card("Shop.", some, all, "none"), "Shop.")
same("card, one character", Rules.card("Shop.", no_stock, all, "fraction"), Rules.LUCIA_CHECK .. " 24/24~n~Shop.")
same("card, no stock", Rules.card("Shop.", no_stock, no_stock, "fraction"), "Shop.")
same("card, nothing owned", Rules.card("Shop.", { owned = 0, total = 36 }, all, "fraction"), JP .. "0/36   " .. Rules.LUCIA_CHECK .. " 24/24~n~Shop.")
same("card, too long", Rules.card(string.rep("x", 500), some, all, "fraction"), string.rep("x", 500))
same("no checks", Rules.checks(some, no_stock), 0)
same("one check, Jason", Rules.checks(all, some), 1)
same("one check, Lucia", Rules.checks(some, all), 1)
same("two checks", Rules.checks(all, all), 2)
same("one check without the other", Rules.checks(all, nil), 1)
same("shared rack, both", Rules.prompt("Boots", all, all, "fraction"), Rules.TWO_CHECKS .. " Boots")
same("shared rack, only mine", Rules.prompt("Boots", all, some, "fraction"), Rules.CHECK .. " Boots")
same("shared rack, only the other's", Rules.prompt("Boots", some, all, "fraction"), "Boots  24/36")
same("shared rack, I own none, the other all", Rules.prompt("Boots", { owned = 0, total = 3 }, all, "fraction"), "Boots")
same("shared rack, neither", Rules.prompt("Boots", some, some, "fraction"), "Boots  24/36")
local wardrobe = { [1] = true, [2] = true, [4] = true }
local function has(item: number): boolean
    return wardrobe[item] == true
end
same("owns an item", Rules.owns(1, { 1 }, has), true)
same("lacks an item", Rules.owns(3, { 3 }, has), false)
same("lacks an item without pieces", Rules.owns(3, {}, has), false)
same("owns an outfit's pieces", Rules.owns(9, { 1, 2 }, has), true)
same("lacks one piece of an outfit", Rules.owns(9, { 1, 3 }, has), false)
same("complete", Rules.complete(all), true)
same("not complete", Rules.complete(some), false)
same("no stock is not complete", Rules.complete(no_stock), false)
same("too long", Rules.prompt(string.rep("x", 253), { owned = 2, total = 6 }, nil, "fraction"), string.rep("x", 253))
same("Jason's rack, as Lucia", Rules.whose("~BLIP_PICKER_JASON~ Jason's Boots", "L"), "J")
same("Lucia's rack, as Jason", Rules.whose("~BLIP_PICKER_LUCIA~ Lucia's Boots", "J"), "L")
same("own rack, Lucia", Rules.whose("Boots", "L"), "L")
same("own rack, Jason", Rules.whose("Boots", "J"), "J")
same("the other's complete rack", Rules.prompt("~BLIP_PICKER_JASON~ Jason's Boots", { owned = 3, total = 3 }, nil, "fraction"), Rules.JASON_CHECK .. " Jason's Boots")
local beside = "~BLIP_PICKER_LUCIA~ Lucia's Boots"
same("my row, Jason", Rules.named("Boots", beside, "J"), "~BLIP_PICKER_JASON~ Jason's Boots")
same("my row, Lucia", Rules.named("Boots", "~BLIP_PICKER_JASON~ Jason's Boots", "L"), beside)
same("my row, another language", Rules.named("Bottes", "~BLIP_PICKER_LUCIA~ Bottes de Lucia", "J"), "~BLIP_PICKER_JASON~ Bottes de Jason")
same("my row, name not spelled", Rules.named("Boots", "~BLIP_PICKER_LUCIA~ ???", "J"), "~BLIP_PICKER_JASON~ Boots")
same("the other's row stays", Rules.named(beside, "Boots", "L"), beside)
same("my row, none owned", Rules.prompt(Rules.named("Boots", beside, "J"), { owned = 0, total = 3 }, nil, "fraction"), "~BLIP_PICKER_JASON~ Jason's Boots")
same("my row, complete", Rules.prompt(Rules.named("Boots", beside, "J"), all, nil, "fraction"), Rules.JASON_CHECK .. " Jason's Boots")
same("Lucia's complete rack", Rules.prompt("~BLIP_PICKER_LUCIA~ Lucia's Boots", { owned = 3, total = 3 }, nil, "none"), Rules.LUCIA_CHECK .. " Lucia's Boots")
same("the other's rack, partly", Rules.prompt("~BLIP_PICKER_LUCIA~ Lucia's Boots", { owned = 2, total = 3 }, nil, "fraction"), "~BLIP_PICKER_LUCIA~ Lucia's Boots  2/3")

-- racks as the game registered them on 2026-12-23
local seen = {
    { -235.58, 2321.52, 3.41, 0x9D8933D9, "Wide Leg Pants" },
    { -236.25, 2321.46, 3.41, 0x06DC8DE8, "Halter Neck Tops" },
    { -235.78, 2317.47, 3.26, 0x3E0FFD73, "Camisoles" },
    { -236.98, 2317.88, 3.41, 0x6C5234D6, "Linen Shirts" },
    { -235.88, 2318.54, 3.26, 0x69A38C92, "Linen Blazers" },
    { -238.53, 2317.75, 3.56, 0xA7A85EA3, "Linen Shorts" },
    { -240.14, 2321.12, 3.41, 0x0AF21552, "Cardigans" },
    { -230.89, 2318.93, 3.26, 0x82CA147D, "Jason's Shirt Jackets" },
    { -231.56, 2321.87, 3.41, 0x0E12D5FF, "Jason's Sweatshirts" },
    { -230.80, 2317.92, 3.26, 0x28ABCF3B, "Jason's T-Shirts" },
    { -207.05, 2237.28, 3.30, 0x726C34F8, "Pointed Toe Court Shoes" },
    { -206.98, 2236.42, 3.30, 0x5FA20F64, "Ankle Strap Stilettos" },
    { -211.32, 2235.75, 3.20, 0xF9E28A3D, "Sessanta Nove Tennis Shoes" },
    { -204.38, 2237.62, 3.60, 0x015852A5, "Sandals" },
    { -204.21, 2235.68, 3.60, 0xB13F2703, "Heels" },
    { -204.11, 2234.61, 3.60, 0x958979C0, "Boots" },
}
for _, r in seen do
    local name = r[5] :: string
    local who = if string.find(name, "Jason's", 1, true) then "J" else "L"
    local _, key = Stores.rack_at(r[1] :: number, r[2] :: number, r[3] :: number, who)
    same(name, key, r[4])
end
same("nothing far away", Stores.rack_at(9000, 9000, 0, "L"), nil)
-- Jason's and Lucia's racks 0.41 apart
local _, hers = Stores.rack_at(1865.73, 857.28, 8.38, "L")
local _, his = Stores.rack_at(1865.73, 857.28, 8.38, "J")
same("close racks, Lucia's", hers, 0x7CCAEE25)
same("close racks, Jason's", his, 0x47A883E1)

local racks = 0
for _, store in Stores.all do
    for _, who in { "L", "J" } do
        local keys = Stores.keys(store, who)
        for at, key in keys do
            same(store.name .. ": a key twice", table.find(keys, key), at)
        end
    end
    for _, text in string.split(store.racks, ";") do
        racks += 1
        local f = string.split(text, ",")
        local x, y, z = tonumber(f[1]) :: number, tonumber(f[2]) :: number, tonumber(f[3]) :: number
        local d = math.sqrt((x - store.x) ^ 2 + (y - store.y) ^ 2 + (z - store.z) ^ 2)
        same(store.name .. ": odd rack", d <= 60 and (f[4] == "L" or f[4] == "J" or f[4] == "B"), true)
        for _, who in if f[4] == "B" then { "L", "J" } else { f[4] } do
            local found = Stores.rack_at(x, y, z, who) -- no other store may claim it
            same(store.name .. ": rack found", found and found.name, store.name)
            same(store.name .. ": its key", table.find(Stores.keys(store, who), tonumber(f[5], 16) :: number) ~= nil, true)
        end
    end
end
same("racks", racks, 1935)

print(string.format("%d checks, %d failed", checks, failed))
