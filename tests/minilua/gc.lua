-- Copyright (C) 2026 René Rebe <rene@exactco.de>
-- SPDX-License-Identifier: GPL-2.0-only

local key = {}
local retained = {[key] = "alive"}
local function closure(value)
    local cell = {value = value}
    cell.cycle = cell
    return function()
        collectgarbage()
        return cell.value
    end
end
local get = closure(28)
local before = collectgarbage("count")
for i = 1, 3000 do
    local t = {}
    t.self = t
    t.get = closure(t)
end
collectgarbage("collect")
assert(retained[key] == "alive" and get() == 28)
assert(collectgarbage("count") < before + 16)
assert(arg[1] == "first" and arg[2] == "second")
print("ok", 42, true)
