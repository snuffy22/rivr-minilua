-- Copyright (C) 2026 René Rebe <rene@exactco.de>
-- SPDX-License-Identifier: GPL-2.0-only

local function accumulator(bias)
    local total = 0
    return function(x)
        total = total + x + bias
        return total
    end
end

-- Seven rounds cover every bias. The i-th call gives 2*i*(i+1) + i*bias.
local budget = tonumber(arg[1])
local rounds = 0
local remaining = 0
repeat
    local checksum = 0
    for round = 1, 7 do
        local rows = {}
        local step = accumulator(round % 7)
        for i = 1, 128 do
            rows[i] = {value = i, triple = 3 * i}
        end
        for i, row in ipairs(rows) do
            checksum = checksum + step(row.value + row.triple)
        end
    end
    assert(checksum == 10190656, checksum)
    rounds = rounds + 7
    if budget then
        remaining = budget - bench_elapsed(rounds)
    end
    local done = remaining <= 0
until done
