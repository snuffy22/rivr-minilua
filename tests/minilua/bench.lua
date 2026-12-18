-- Copyright (C) 2026 René Rebe <rene@exactco.de>
-- SPDX-License-Identifier: GPL-2.0-only

local function accumulator(bias)
    local total = 0
    return function(x)
        total = total + x + bias
        return total
    end
end

local checksum = 0
for round = 1, 420000 do
    local rows = {}
    local step = accumulator(round % 7)
    for i = 1, 128 do
        rows[i] = {value = i, triple = 3 * i}
    end
    for i, row in ipairs(rows) do
        checksum = checksum + step(row.value + row.triple)
    end
end

-- The i-th call gives 2*i*(i+1) + i*bias.
-- Sum over i, then over rounds (the 420000 remainders sum to 1260000).
assert(checksum == 611439360000, checksum)
