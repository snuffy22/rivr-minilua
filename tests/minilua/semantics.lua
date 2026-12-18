-- Copyright (C) 2026 René Rebe <rene@exactco.de>
-- SPDX-License-Identifier: GPL-2.0-only

--[=[
    The reference and the rivr runner both execute these assertions.
]=]
assert(_G._VERSION == "Lua 5.1")
assert(type(false) == "boolean" and not nil and 0 and "")
assert(2 ^ 3 ^ 2 == 512 and -2 ^ 2 == -4 and 2 ^ -2 == 0.25)
assert(-7 % 3 == 2 and 7 % -3 == -2 and " 2.5 " * 2 == 5)
assert(tonumber("0xff") == 255 and tonumber("bad") == nil)
assert(0xe+1 == 15 and .5e+1 == 5 and 1e-4 < .001 and 3.3 == 33 / 10)
local n, text = 12, "3"
n = n + 6
n = 36 - n
n = n * text
n = n / 2
assert(n == 27 and text + n == 30 and text ^ 2 == 9 and n % "5" == 2)
local zero = 0
assert((0 / 0) ~= (0 / 0) and 1 / -zero < 0 and not ((0 / 0) <= 0))
assert(#"a\000b" == 3 and "a\000b" > "a\000a")
assert([==[
a
b]==] == "a\nb" and 'x\065' .. "!" == "xA!")
assert("a" < "ab" and "cat" .. 14 == "cat14")

local function pair(...)
    return ...
end
local a, b, c = 1, pair(2, 3)
assert(a == 1 and b == 2 and c == 3)
a, b = b, a
assert(a == 2 and b == 1)
a, b = (pair(2, 3))
assert(a == 2 and b == nil)
local embedded = {pair(7, nil, 9), 10}
assert(embedded[1] == 7 and embedded[2] == 10 and embedded[3] == nil)
local tail = {-1; pair(7, nil, 9),}
assert(tail[1] == -1 and tail[2] == 7 and tail[3] == nil and tail[4] == 9)
a, b, c = unpack({1, 2, 3})
assert(a == 1 and b == 2 and c == 3)

local function outer(initial)
    local cell = initial
    return function()
        return function(n)
            cell = cell + n
            return cell
        end
    end
end
local maker = outer(1)
local inc, other = maker(), maker()
assert(inc(3) == 4 and other(2) == 6 and outer(10)()(0) == 10)
local function fact(n)
    if n == 0 then return 1 end
    return n * fact(n - 1)
end
assert(fact(8) == 40320)
local x = 2
do
    local x = x + 1
    local keep = function() return x end
    local x = 77
    assert(x == 77 and keep() == 3)
end
assert(x == 2)

local methods = {inner = {v = 4}}
function methods.inner:add(n)
    return self.v + n
end
assert(methods.inner:add(3) == 7)
assert(type((function(s) return s end) "hi") == "string")
assert((function(t) return t[1] end) {42} == 42)

local keys = {}
local obj = {}
local call = function() end
keys[obj], keys[call], keys[false] = "obj", "call", "false"
keys[-0.0] = 1
keys["a" .. "b"] = 2
assert(keys[obj] == "obj" and keys[call] == "call" and keys[false] == "false")
assert(keys[0.0] == 1 and keys.ab == 2 and keys[nil] == nil)
local count = 0
for k, v in pairs(keys) do
    assert(keys[k] == v)
    count = count + 1
end
assert(count == 5)
keys[obj], keys[false] = nil, nil
assert(keys[obj] == nil and keys[false] == nil)
local idx, t = 1, {}
idx, t[idx] = 2, 20
assert(idx == 2 and t[1] == 20 and t[2] == nil)
local old = t
t[1], t = 30, {}
assert(old[1] == 30 and t[1] == nil)
local calls = 0
local function index()
    calls = calls + 1
    return calls
end
t[index()], t[index()] = 10, 20
assert(t[1] == 10 and t[2] == 20 and calls == 2 and #t == 2)

local fs = {}
for i = 4, 1, -1 do
    fs[i] = function() return i end
end
for i, f in ipairs(fs) do
    assert(f() == i)
end
local s = 0
while s < 10 do
    repeat
        local k = s + 1
        s = k
    until k == 3
    for i = 1, 100 do
        if i == 2 then break end
        s = s + i
    end
    break
end
assert(s == 4)
if false then
    error("wrong branch")
elseif nil then
    error("wrong branch")
elseif s == 4 then
    assert(true)
else
    error("wrong branch")
end
assert((false and error("short circuit")) == false)
assert((true or error("short circuit")) == true)
local function args(...)
    return ...
end
local first, second = args(...)
assert(first == "first" and second == "second")

-- Grow the register stack with live open upvalues, then close them on return.
local function grow(n)
    local function get() return n end
    if n == 0 then return get end
    local inner = grow(n - 1)
    assert(get() == n and inner() == n - 1)
    return get
end
assert(grow(80)() == 80)
local function tailcall(n, ...)
    if n == 0 then return ... end
    return tailcall(n - 1, ...)
end
local p, q = tailcall(5000, 17, 19)
assert(p == 17 and q == 19)

-- A Lua iterator returns through the generic loop's branch.
local function iter(t, i)
    i = i + 1
    if t[i] then return i, t[i] end
end
local dense = { [4096] = "sparse", tag = true }
for i = 1, 512 do dense[i] = i * 2 end
local sum = 0
for i, v in iter, dense, 0 do
    assert(v == 2 * i)
    sum = sum + v
end
assert(sum == 512 * 513 and dense[4096] == "sparse" and dense.tag)
for k in pairs(dense) do dense[k] = nil end
assert(next(dense) == nil)
