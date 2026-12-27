--!strict
-- What the player can choose, on a page in the pause menu when Mod Settings is installed. Without it, the defaults.
local ModSettings = require("mod_settings")
local Rules = require("shopping_rules")
local Settings = {}

local MODES: { Rules.Mode } = { "fraction", "percentage", "remaining", "none" } -- in the order of the options below

local settings = ModSettings.register({
    id = "better_shopping",
    name = "Better Shopping",
    rows = {
        {
            kind = "list", key = "racks", label = "Progress on racks", default = 1,
            options = { "3/13", "23%", "10 left", "Checkmark only" },
            help = "How much of a rack you own. A rack you have completed always shows a checkmark.",
        },
        {
            kind = "list", key = "cards", label = "Progress on store cards", default = 1,
            options = { "24/36", "66%", "12 left", "Off" },
            help = "Jason's and Lucia's progress when you hover over a store on the map.",
        },
        {
            kind = "switch", key = "map_checks", label = "Checkmarks on the map", default = true,
            help = "One when Jason or Lucia owns everything a store sells, two when both do.",
        },
    },
})

function Settings.racks(): Rules.Mode
    return MODES[settings.get("racks")]
end

function Settings.cards(): Rules.Mode
    return MODES[settings.get("cards")]
end

function Settings.map_checks(): boolean
    return settings.get("map_checks")
end

return Settings
