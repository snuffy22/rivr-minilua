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

-- Keep mutating a live table and a closed upvalue across incremental steps.
local function box()
    local current
    return function(t) current = t end, function() return current end
end
local put, read = box()
local live = {}
for i = 1, 4000 do
    local k = "item" .. (i % 100)
    live[k] = {i, k}
    put({live[k]})
    if i % 127 == 0 then collectgarbage() end
    assert(read()[1] == live[k] and read()[1][2] == k)
end
collectgarbage()
for i = 0, 99 do
    assert(live["item" .. i][1] == (i == 0 and 4000 or 3900 + i))
end
