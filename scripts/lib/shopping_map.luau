--!strict
-- Every Store on the map: a checkmark on its icon for each character to whom it is Complete, and both characters' Progress on its card.
-- The map screen pauses scripts, so all of it is put in place beforehand. Call only inside vise.on_tick.
local call = require("shopping_game")
local Icons = require("shopping_icons")
local Progress = require("shopping_progress")
local Rules = require("shopping_rules")
local Stores = require("shopping_stores")
local StoreMap = {}

local REDO_A_TICK = 5 -- Stores written again in one tick after a setting changed

type Card = { words: string, shown: string? } -- the game's own description, and ours while it stands

local cards: { [number]: Card } = {} -- by text label
local reported = false
local last_played: string? = nil
local last_mode: Rules.Mode? = nil
local last_checks: boolean? = nil
local redo: number? = nil -- the next of all Stores to write again

local function mark(store: Stores.Store, checks: boolean)
    if not checks then
        Icons.set(store, nil)
        return
    end
    local jason, lucia = Progress.store(store, "J"), Progress.store(store, "L")
    if jason and lucia then
        Icons.set(store, Rules.checks(jason, lucia))
    end
end

-- Some Stores have no description to write on, and so no card.
local function card_of(label: number): Card?
    if not cards[label] then
        local out = buffer.create(512)
        local n = call("VISE::_GET_TEXT_LABEL", "u32,buf,i32->i32", label, out, 512) or 0
        if n <= 0 then
            return nil
        end
        cards[label] = { words = buffer.readstring(out, 0, n), shown = nil }
    end
    return cards[label]
end

local function write_card(store: Stores.Store, mode: Rules.Mode)
    local jason, lucia = Progress.store(store, "J"), Progress.store(store, "L")
    local card = card_of(store.about)
    if not card or not jason or not lucia then
        return
    end
    local text = Rules.card(card.words, jason, lucia, mode)
    if text == (card.shown or card.words) then
        return
    end
    if text == card.words then
        call("VISE::_CLEAR_TEXT_LABEL", "u32->b", store.about)
        card.shown = nil
    elseif call("VISE::_SET_TEXT_LABEL", "u32,buf->b", store.about, buffer.fromstring(text .. "\0")) == true then
        card.shown = text
    end
end

local function report(found: number, highest: number)
    local done = { L = 0, J = 0, both = 0 }
    local parts = {} -- a script may log 16 lines a tick, so several stores share one
    for _, store in Stores.all do
        local j, l = Progress.store(store, "J"), Progress.store(store, "L")
        if j and l then
            done.J += if Rules.complete(j) then 1 else 0
            done.L += if Rules.complete(l) then 1 else 0
            done.both += if Rules.checks(j, l) == 2 then 1 else 0
            local card = cards[store.about]
            local shown = card ~= nil and card.shown ~= nil
            if Rules.complete(j) or Rules.complete(l) or not shown then
                table.insert(parts, string.format("%s J %d/%d L %d/%d%s", store.name, j.owned, j.total, l.owned, l.total,
                    if shown then "" else " no card"))
            end
        end
    end
    vise.log(string.format("better_shopping: map: %d stores, %d icons up to %d, complete: Jason %d, Lucia %d, both %d",
        #Stores.all, found, highest, done.J, done.L, done.both))
    for first = 1, #parts, 6 do
        vise.log("better_shopping: map: " .. table.concat(parts, "; ", first, math.min(first + 5, #parts)))
    end
end

-- One tick's part of writing every Store again. False when there is nothing to write.
local function redo_some(mode: Rules.Mode, checks: boolean): boolean
    if mode ~= last_mode or checks ~= last_checks then
        redo = if last_mode then 1 else nil -- at the start each Store is written when it is counted
        last_mode, last_checks = mode, checks
    end
    local from = redo
    if not from then
        return false
    end
    for at = from, math.min(from + REDO_A_TICK - 1, #Stores.all) do
        mark(Stores.all[at], checks)
        write_card(Stores.all[at], mode)
    end
    redo = if from + REDO_A_TICK <= #Stores.all then from + REDO_A_TICK else nil
    return true
end

-- played is the current character, nil when it is neither of the two. mode is how the cards show Progress, checks
-- whether the icons get checkmarks.
function StoreMap.step(dt: number, played: string?, mode: Rules.Mode, checks: boolean)
    if played and played ~= last_played then -- the game may make icons anew
        last_played = played
        Icons.search()
    end
    if redo_some(mode, checks) then
        return
    end
    local counted = Progress.step(dt)
    if counted then
        for _, store in counted do
            mark(store, checks)
            write_card(store, mode)
        end
        return
    end
    Icons.step(dt)
    if not reported then
        local found, highest = Icons.found()
        if found and highest then
            reported = true
            report(found, highest)
        end
    end
end

-- The game's own icons and words again.
function StoreMap.restore()
    Icons.restore()
    for label, card in cards do
        if card.shown then
            call("VISE::_CLEAR_TEXT_LABEL", "u32->b", label)
        end
    end
end

return StoreMap
