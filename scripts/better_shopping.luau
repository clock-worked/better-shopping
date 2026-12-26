--!strict
-- Better Shopping: racks and map icons of the Stores show how much of their stock you own.
-- shopping_prompts writes on the racks and shopping_map on the map; shopping_progress counts for both.
local GameUI = require("game_ui")
local call = require("shopping_game")
local Icons = require("shopping_icons")
local Prompts = require("shopping_prompts")
local Rules = require("shopping_rules")
local StoreMap = require("shopping_map")

local PLAYED = { [0xD058819F] = "L", [0x072B3FF4] = "J" } -- Lucia and Jason
local rack_mode: Rules.Mode = (vise.storage.get("rack_mode") :: any) or "fraction"
local store_mode: Rules.Mode = (vise.storage.get("store_mode") :: any) or "fraction"

-- Our pictures: one and two checkmarks for text, behind names the game does not know, and two for a map icon.
local function picture(name: string, image: string, stands_for: string | number)
    local made, why = GameUI.map.sprite(name, { image = image, frame = "none" })
    local ok = false
    if made then
        ok, why = GameUI.map.swap_sprite(stands_for, name)
    end
    if not ok then
        vise.log(string.format("better_shopping: no picture %s: %s", name, tostring(why)))
    end
end
picture("check", "better_shopping_check.png", (string.gsub(Rules.CHECK, "~", "")))
picture("text_two_checks", "better_shopping_text_two_checks.png", (string.gsub(Rules.TWO_CHECKS, "~", "")))
picture("jason_check", "better_shopping_jason_check.png", (string.gsub(Rules.JASON_CHECK, "~", "")))
picture("lucia_check", "better_shopping_lucia_check.png", (string.gsub(Rules.LUCIA_CHECK, "~", "")))
picture("two_checks", "better_shopping_two_checks.png", Icons.TWO_CHECKS)
vise.events.emit("better-shopping:badge", {}) -- the plugin moves it to where the game's own checkmark is

vise.on_tick(function(dt: number)
    if not vise.native.available() then
        return
    end
    local played = PLAYED[call("PLAYER::_GET_PLAYER_CHARACTER_HASH", "i32->u32", 0) or 0]
    -- one of the two a tick: a script may only do so much in one
    if not Prompts.step(dt, played, rack_mode) then
        StoreMap.step(dt, played, store_mode)
    end
end)

vise.on_unload(function(reason: string)
    if reason ~= "shutdown" then
        Prompts.restore()
        StoreMap.restore()
        GameUI.close_all()
    end
end)

vise.log("better_shopping: loaded")
