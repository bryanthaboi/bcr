local Rng = {}

local M31 = 2147483647
local MUL = 48271
local W32 = 4294967296
local B36 = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"

local function normalize(n)
  n = n % M31
  if n <= 0 then n = n + M31 - 1 end
  if n == 0 then n = 1 end
  return n
end

function Rng.hash(...)
  local h = 5381
  for i = 1, select("#", ...) do
    local s = tostring((select(i, ...)))
    for j = 1, #s do
      h = (h * 33 + s:byte(j)) % W32
    end
    h = (h * 33 + 124) % W32
  end
  return h
end

function Rng.seedFrom(name, stamp, clock)
  return normalize(Rng.hash(tostring(name or ""), tostring(stamp or 0),
                            tostring(clock or 0)))
end

function Rng.label(seed)
  local n = math.floor(normalize(seed))
  local out = {}
  for i = 6, 1, -1 do
    local d = n % 36
    out[i] = B36:sub(d + 1, d + 1)
    n = math.floor(n / 36)
  end
  return table.concat(out, "", 1, 3) .. "-" .. table.concat(out, "", 4, 6)
end

local Stream = {}
Stream.__index = Stream

function Stream:next()
  self.state = (MUL * self.state) % M31
  return self.state
end

function Stream:int(n)
  if n <= 1 then return 1 end
  return (self:next() % n) + 1
end

function Stream:pick(list)
  return list[self:int(#list)]
end

function Stream:shuffle(list)
  for i = #list, 2, -1 do
    local j = self:int(i)
    list[i], list[j] = list[j], list[i]
  end
  return list
end

function Rng.stream(seed, name)
  return setmetatable({ state = normalize(Rng.hash(seed, name)) }, Stream)
end

return Rng
