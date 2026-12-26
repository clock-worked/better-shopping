-- Runs one test without the game. check.py fills in the two places below.
local sources = {
--[[MODULES]]
}

local function joaat(text: string): number
    local hash = 0
    for i = 1, #text do
        hash = bit32.band(hash + string.byte(string.lower(string.sub(text, i, i))), 0xFFFFFFFF)
        hash = bit32.band(hash + bit32.lshift(hash, 10), 0xFFFFFFFF)
        hash = bit32.bxor(hash, bit32.rshift(hash, 6))
    end
    hash = bit32.band(hash + bit32.lshift(hash, 3), 0xFFFFFFFF)
    hash = bit32.bxor(hash, bit32.rshift(hash, 11))
    return bit32.band(hash + bit32.lshift(hash, 15), 0xFFFFFFFF)
end
assert(joaat("atm") == 0x81B00DFB, "joaat is wrong")

-- Only what the tested modules use. There is no game to call: a native fails.
vise = {
    log = print,
    joaat = joaat,
    storage = { get = function() return nil end, set = function() end },
    native = { call = function(name: string) error("no game to call " .. name) end },
}

local loaded = {}
function require(name: string)
    if loaded[name] == nil then
        local source = assert(sources[name], "no module " .. name)
        loaded[name] = assert(loadstring(source, "=" .. name))()
    end
    return loaded[name]
end

assert(loadstring(--[[TEST]], "=test"))()
