--!strict
-- Calls a native of the game. A failure gives nil and is logged once per native.
local told: { [string]: boolean } = {}

return function(name: string, sig: string, ...: any): ...any
    local result = { pcall(vise.native.call, name :: any, sig, ...) }
    if result[1] then
        return table.unpack(result, 2)
    end
    if not told[name] then
        told[name] = true
        vise.log("better_shopping: " .. name .. " failed: " .. tostring(result[2]))
    end
    return nil
end
