--!strict
-- The Racks' prompts, with their Progress written in. The plugin tells which prompts exist (better_shopping.cpp).
--
--   Prompts.step(dt, played, mode)  counts one Rack when it is time; true when it did
--   Prompts.restore()               the game's own words again
local call = require("shopping_game")
local Progress = require("shopping_progress")
local Rules = require("shopping_rules")
local Stores = require("shopping_stores")
local Prompts = {}

local NEAR_EVERY, REST_EVERY = 0.5, 0.25 -- seconds between counts: the nearest rack, and one of the others
local NEAR = 5 -- the nearest rack goes first when it is within this

type Prompt = {
    id: number,
    x: number,
    y: number,
    z: number,
    words: string, -- the game's own
    shown: string?, -- what we put there, nil while the game's words stand
    who: string?, -- whose rack it is, once looked up
    store: Stores.Store?, -- nil when no store has such a rack there
    key: number,
    shared: boolean, -- sells to both characters
}

local prompts: { [number]: Prompt } = {}
local order: { number } = {} -- prompt ids, for taking turns
local counted: { [number]: string } = {} -- what the log last said of a prompt; nil until it was counted
local turn = 0
local since_near, since_rest = 0, 0

local function set_words(prompt: Prompt, text: string)
    if (prompt.shown or prompt.words) == text then
        return
    end
    call("VISE::_SET_INTERACTION_PROMPT_TEXT", "i32,buf->", prompt.id, buffer.fromstring(text .. "\0"))
    prompt.shown = if text == prompt.words then nil else text
end

vise.events.on("better-shopping:rack", function(rack: any)
    local id = tonumber(rack.id)
    if not id or type(rack.words) ~= "string" then
        return
    end
    if not prompts[id] then
        table.insert(order, id)
    end
    counted[id] = nil
    prompts[id] = {
        id = id,
        x = rack.x,
        y = rack.y,
        z = rack.z,
        words = rack.words,
        shown = nil,
        who = nil,
        store = nil,
        key = 0,
        shared = false,
    }
end)

vise.events.on("better-shopping:gone", function(rack: any)
    local id = tonumber(rack.id)
    local at = if id then table.find(order, id) else nil
    if not id or not at then
        return
    end
    prompts[id], counted[id] = nil, nil
    table.remove(order, at)
    if #order == 0 then -- the player left the Store
        Progress.refresh()
    end
end)

local function find_rack(prompt: Prompt, who: string)
    local store, key, shared = Stores.rack_at(prompt.x, prompt.y, prompt.z, who)
    prompt.who, prompt.store, prompt.key, prompt.shared = who, store, key or 0, shared
    if not store then
        vise.log(string.format("better_shopping: no rack of %s known at %.2f %.2f %.2f (%s)", who, prompt.x, prompt.y, prompt.z, prompt.words))
    end
end

-- With both characters together a shared rack has a row for each, at the same spot.
local function other_row(prompt: Prompt): Prompt?
    for _, one in prompts do
        if one.id ~= prompt.id and one.x == prompt.x and one.y == prompt.y and one.z == prompt.z then
            return one
        end
    end
    return nil
end

local function update(prompt: Prompt, played: string?, mode: Rules.Mode)
    local who = if played then Rules.whose(prompt.words, played) else nil
    if who and prompt.who ~= who then
        find_rack(prompt, who)
    end
    if not prompt.store or not who then
        set_words(prompt, prompt.words)
        counted[prompt.id] = counted[prompt.id] or ""
        return
    end
    local count = Progress.rack(prompt.store, who, prompt.key)
    local beside = if prompt.shared then other_row(prompt) else nil
    local both = prompt.shared and not beside -- one row speaks for both characters
    local other = if both then Progress.rack(prompt.store, if who == "J" then "L" else "J", prompt.key) else nil
    if not count or (both and not other) then
        return
    end
    local words = if beside then Rules.named(prompt.words, beside.words, who) else prompt.words
    set_words(prompt, Rules.prompt(words, count, other, mode))
    local line = string.format("%s %s %08X: %d of %d", who, prompt.words, prompt.key, count.owned, count.total)
    if other then
        line ..= string.format(", the other %d of %d", other.owned, other.total)
    end
    if counted[prompt.id] ~= line then
        counted[prompt.id] = line
        vise.log("better_shopping: " .. line)
    end
end

local function nearest(): Prompt?
    local ped = call("PLAYER::PLAYER_PED_ID", "->h")
    if not vise.native.handle_valid(ped) then
        return nil
    end
    local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    local near: { Prompt } = {}
    for _, prompt in prompts do
        table.insert(near, prompt)
    end
    return if z then Rules.nearest(near, x, y, z, NEAR) else nil
end

-- played is the current character, nil when it is neither of the two.
function Prompts.step(dt: number, played: string?, mode: Rules.Mode): boolean
    since_near += dt
    since_rest += dt
    if #order == 0 or (since_near < NEAR_EVERY and since_rest < REST_EVERY) then
        return false
    end
    if since_near >= NEAR_EVERY then
        since_near = 0
        local prompt = nearest()
        if prompt then
            update(prompt, played, mode)
            return true
        end
    end
    -- the first time round every rack waits its turn, so go faster then
    since_rest = 0
    turn = turn % #order + 1
    local prompt = prompts[order[turn]]
    if not counted[prompt.id] then
        since_rest = REST_EVERY
    end
    update(prompt, played, mode)
    return true
end

function Prompts.restore()
    for _, prompt in prompts do
        set_words(prompt, prompt.words)
    end
end

vise.events.emit("better-shopping:sync", {}) -- the plugin sends every rack again

return Prompts
