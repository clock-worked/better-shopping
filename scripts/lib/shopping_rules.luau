--!strict
-- Better Shopping's rules that need no game: how Progress is written, and what counts as Owned and Complete.
local Rules = {}

export type Mode = "fraction" | "percentage" | "remaining" | "none"
export type Count = { owned: number, total: number }

-- Our pictures: one checkmark, and two that overlap. better_shopping.luau puts them behind these names.
Rules.CHECK = "~BLIP_BETTER_SHOPPING_CHECK~"
Rules.TWO_CHECKS = "~BLIP_BETTER_SHOPPING_TWO_CHECKS~"
-- The characters' portraits with a checkmark in the corner, for a row the game marks with a portrait.
Rules.JASON_CHECK = "~BLIP_BETTER_SHOPPING_JASON_CHECK~"
Rules.LUCIA_CHECK = "~BLIP_BETTER_SHOPPING_LUCIA_CHECK~"

local MOST_WORDS = 255 -- what VISE takes for a prompt
local MOST_LABEL = 511 -- and for a text label

-- What to add to a rack's name, or "" for nothing. A complete rack always shows the checkmark.
function Rules.progress(owned: number, total: number, mode: Mode): string
    if total <= 0 or owned <= 0 then -- owning none of it leaves the game's own prompt
        return ""
    elseif owned >= total then
        return Rules.CHECK
    elseif mode == "percentage" then
        return string.format("%d%%", owned * 100 // total)
    elseif mode == "remaining" then
        return string.format("%d left", total - owned)
    elseif mode == "none" then
        return ""
    end
    return string.format("%d/%d", owned, total)
end

function Rules.complete(count: Count): boolean
    return count.total > 0 and count.owned >= count.total
end

-- One checkmark for each character to whom it is Complete: 0, 1 or 2.
function Rules.checks(one: Count, other: Count?): number
    return (if Rules.complete(one) then 1 else 0) + (if other and Rules.complete(other) then 1 else 0)
end

-- count is the Progress of the character whose row it is; it alone decides whether there is a checkmark.
-- other is the second character's, for a rack that sells to both and has one row: Complete too, it adds the second.
function Rules.prompt(words: string, count: Count, other: Count?, mode: Mode): string
    local progress = Rules.progress(count.owned, count.total, mode)
    local text = words
    if progress == Rules.CHECK then
        local marked, jason = string.gsub(words, "~BLIP_PICKER_JASON[^~]*~", Rules.JASON_CHECK, 1)
        local lucia
        marked, lucia = string.gsub(marked, "~BLIP_PICKER_LUCIA[^~]*~", Rules.LUCIA_CHECK, 1)
        if jason + lucia > 0 then
            return if #marked > MOST_WORDS then words else marked
        end
        text = (if Rules.checks(count, other) == 2 then Rules.TWO_CHECKS else Rules.CHECK) .. " " .. text -- between the button and the name
    elseif progress ~= "" then
        text ..= "  " .. progress
    end
    return if #text > MOST_WORDS then words else text
end

-- One character's part of a store's map card: their picture and Progress. "" when the store has nothing for them.
-- A Complete store has the checkmark on the picture.
local function share(picture: string, checked: string, owned: number, total: number, mode: Mode): string
    if total <= 0 then
        return ""
    end
    local progress = string.format("%d/%d", owned, total)
    if mode == "percentage" then
        progress = string.format("%d%%", owned * 100 // total)
    elseif mode == "remaining" then
        progress = if owned >= total then "" else string.format("%d left", total - owned)
    end
    if owned >= total then
        picture = checked
    end
    return if progress == "" then picture else picture .. " " .. progress
end

-- The description on a store's map card, with both characters' Progress above it.
function Rules.card(words: string, jason: Count, lucia: Count, mode: Mode): string
    if mode == "none" then
        return words
    end
    local parts = {}
    for _, part in {
        share("~BLIP_PICKER_JASON~", Rules.JASON_CHECK, jason.owned, jason.total, mode),
        share("~BLIP_PICKER_LUCIA~", Rules.LUCIA_CHECK, lucia.owned, lucia.total, mode),
    } do
        if part ~= "" then
            table.insert(parts, part)
        end
    end
    local text = table.concat(parts, "   ") .. "~n~" .. words
    return if #parts == 0 or #text > MOST_LABEL then words else text
end

-- An outfit is sold as one Item but never enters the wardrobe itself: it is owned when all its pieces are.
function Rules.owns(item: number, pieces: { number }, has: (number) -> boolean): boolean
    if has(item) then
        return true
    end
    for _, piece in pieces do
        if piece == item or not has(piece) then
            return false
        end
    end
    return #pieces > 0
end

-- Whose clothes a rack sells, "L" or "J". With both characters together the game also offers the other one's
-- racks, and marks those with that character's icon. played is the current character.
function Rules.whose(words: string, played: string): string
    if string.find(words, "~BLIP_PICKER_JASON", 1, true) then
        return "J"
    elseif string.find(words, "~BLIP_PICKER_LUCIA", 1, true) then
        return "L"
    end
    return played
end

-- The played character's row on a rack that has two, named like the other one: "Baseball Caps" beside
-- "(Lucia) Lucia's Baseball Caps" becomes "(Jason) Jason's Baseball Caps". Made from the other row's words, so it
-- follows the game's language; where those do not spell the name, only the portrait is added.
function Rules.named(words: string, beside: string, who: string): string
    if string.find(words, "~BLIP_PICKER_", 1, true) then
        return words
    end
    local mine, other = "Jason", "Lucia"
    if who == "L" then
        mine, other = other, mine
    end
    local portrait = "~BLIP_PICKER_" .. string.upper(mine) .. "~"
    local text, portraits = string.gsub(beside, "~BLIP_PICKER_" .. string.upper(other) .. "[^~]*~", portrait, 1)
    local names
    text, names = string.gsub(text, other, mine)
    if portraits == 0 or names == 0 then
        text = portrait .. " " .. words
    end
    return if #text > MOST_WORDS then words else text
end

-- The nearest of the things with x, y and z, if it is within reach.
function Rules.nearest<T>(things: { T }, x: number, y: number, z: number, reach: number): T?
    local best: T? = nil
    local least = reach * reach
    for _, thing in things do
        local at = thing :: any
        local d = (at.x - x) ^ 2 + (at.y - y) ^ 2 + (at.z - z) ^ 2
        if d <= least then
            best, least = thing, d
        end
    end
    return best
end

return Rules
