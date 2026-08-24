-- Standalone: luajit mods/bcr/tests/bcr_test.lua
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local Data = require("src.core.Data")
Data:load()

local run = T.sdk.loadMod("mods/bcr", { data = Data })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")

local exports = run.loader.exports.bcr
T.check(type(exports.plan) == "table", "the planner is exported")
local Plan, Rng, Apply = exports.plan, exports.rng, exports.apply

local function serialize(value, out)
  out = out or {}
  local kind = type(value)
  if kind ~= "table" then
    out[#out + 1] = tostring(value)
    return out
  end
  local keys = {}
  for k in pairs(value) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  out[#out + 1] = "{"
  for _, k in ipairs(keys) do
    out[#out + 1] = tostring(k) .. "="
    serialize(value[k], out)
    out[#out + 1] = ";"
  end
  out[#out + 1] = "}"
  return out
end
local function digest(value) return table.concat(serialize(value)) end

-- ------- vanilla baseline, captured before anything is written

local baseline = Apply.snapshot(Data)
local vanillaLevels = {}
local vanillaSlots = 0
for mapId, def in pairs(Data.encounters) do
  for _, kind in ipairs({ "grass", "water" }) do
    local tbl = def[kind]
    if type(tbl) == "table" and type(tbl.slots) == "table" then
      for i, slot in ipairs(tbl.slots) do
        vanillaLevels[mapId .. "/" .. kind .. "/" .. i] = slot.level
        vanillaSlots = vanillaSlots + 1
      end
    end
  end
end
T.check(vanillaSlots > 0, "the encounter tables carry slots to randomize")

-- ------- determinism

local SEED_A, SEED_B = 123456789, 987654321
local planA1 = Plan.build(Data, Rng, SEED_A)
local planA2 = Plan.build(Data, Rng, SEED_A)
local planB = Plan.build(Data, Rng, SEED_B)

T.eq(digest(planA1), digest(planA2), "the same seed builds an identical plan")
T.neq(digest(planA1), digest(planB), "a different seed builds a different plan")
for _, field in ipairs({ "encounters", "items", "marts", "songs", "warps",
                         "starters" }) do
  T.eq(digest(planA1[field]), digest(planA2[field]),
       field .. " is stable across two runs of the same seed")
  T.neq(digest(planA1[field]), digest(planB[field]),
        field .. " differs between seeds")
end

-- ------- warp pairing symmetry

local report = planA1.warpReport
T.check(report.doors > 0, "doors were collected")
T.eq(report.pairs * 2 + (report.leftover and 1 or 0), report.doors,
     "every door is either paired or the single odd one out")

local placed, asymmetric = 0, 0
for mapId, row in pairs(planA1.warps) do
  for index, link in pairs(row) do
    placed = placed + 1
    local back = planA1.warps[link.destMap] and planA1.warps[link.destMap][link.destWarp]
    if not (back and back.destMap == mapId and back.destWarp == index) then
      asymmetric = asymmetric + 1
    end
  end
end
T.eq(asymmetric, 0, "every randomized door links back to its own partner")
T.eq(placed, report.pairs * 2, "both ends of every pair were written")

for mapId, row in pairs(planA1.warps) do
  for index, link in pairs(row) do
    T.check(Data.maps[link.destMap] ~= nil,
            mapId .. "#" .. index .. " points at a real map")
    T.check(Data.maps[link.destMap].warps[link.destWarp] ~= nil,
            mapId .. "#" .. index .. " points at a real warp index")
  end
end

local excluded = {}
for _, entry in ipairs(report.excluded) do
  excluded[entry.map .. "#" .. entry.index] = true
end
local pallet = 0
for mapId in pairs(Plan.PALLET_MAPS) do
  for i in ipairs(Data.maps[mapId] and Data.maps[mapId].warps or {}) do
    pallet = pallet + 1
    T.check(excluded[mapId .. "#" .. i], mapId .. " warp " .. i .. " is excluded")
    T.check(planA1.warps[mapId] == nil or planA1.warps[mapId][i] == nil,
            mapId .. " warp " .. i .. " was not rewritten")
  end
end
T.check(pallet > 0, "the Pallet Town start area really has warps to exclude")

-- the opening quest: Oak's Parcel is only handed over inside VIRIDIAN_MART,
-- and the center beside it is the first heal, so both doors and every door
-- leading into them stay vanilla
for _, mapId in ipairs({ "VIRIDIAN_MART", "VIRIDIAN_POKECENTER" }) do
  T.check(Plan.EXCLUDED_WARP_MAPS[mapId] ~= nil, mapId .. " is excluded")
  local warps = Data.maps[mapId] and Data.maps[mapId].warps or {}
  T.check(#warps > 0, mapId .. " really has warps")
  for i in ipairs(warps) do
    T.check(excluded[mapId .. "#" .. i], mapId .. " warp " .. i .. " is excluded")
    T.check(planA1.warps[mapId] == nil or planA1.warps[mapId][i] == nil,
            mapId .. " warp " .. i .. " was not rewritten")
  end
  local doorsIn = 0
  for i, warp in ipairs(Data.maps.VIRIDIAN_CITY.warps) do
    if warp.destMap == mapId then
      doorsIn = doorsIn + 1
      T.check(excluded["VIRIDIAN_CITY#" .. i],
              "the VIRIDIAN_CITY door into " .. mapId .. " is excluded")
      T.check(planA1.warps.VIRIDIAN_CITY == nil
              or planA1.warps.VIRIDIAN_CITY[i] == nil,
              "the VIRIDIAN_CITY door into " .. mapId .. " was not rewritten")
    end
  end
  T.eq(doorsIn, 1, "VIRIDIAN_CITY has exactly one door into " .. mapId)
end

-- ------- the paired world stays as reachable as the vanilla one

local function reachableMaps(plan)
  local adjacent = {}
  local function link(a, b)
    adjacent[a] = adjacent[a] or {}
    adjacent[b] = adjacent[b] or {}
    adjacent[a][b], adjacent[b][a] = true, true
  end
  local rewritten = {}
  for mapId, row in pairs(plan.warps or {}) do
    for index, l in pairs(row) do
      rewritten[mapId .. "#" .. index] = true
      link(mapId, l.destMap)
    end
  end
  for mapId, def in pairs(Data.maps) do
    adjacent[mapId] = adjacent[mapId] or {}
    for _, side in pairs(def.connections or {}) do
      local other = type(side) == "table" and side.map or side
      if type(other) == "string" and Data.maps[other] then link(mapId, other) end
    end
    for i, warp in ipairs(def.warps or {}) do
      if not rewritten[mapId .. "#" .. i] and warp.destMap ~= "LAST_MAP"
          and Data.maps[warp.destMap] then
        link(mapId, warp.destMap)
      end
    end
  end
  local seen, stack, count = { PALLET_TOWN = true }, { "PALLET_TOWN" }, 0
  while #stack > 0 do
    local mapId = table.remove(stack)
    count = count + 1
    for other in pairs(adjacent[mapId]) do
      if not seen[other] then
        seen[other] = true
        stack[#stack + 1] = other
      end
    end
  end
  return count
end

local vanillaReach = reachableMaps({ warps = {} })
T.check(vanillaReach > 200, "the vanilla world reaches " .. vanillaReach .. " maps")
for _, seed in ipairs({ SEED_A, SEED_B, 1, 42, 31337, 8675309, 2147483000 }) do
  local plan = Plan.build(Data, Rng, seed)
  T.eq(reachableMaps(plan), vanillaReach,
       "seed " .. plan.label .. " leaves every vanilla-reachable map reachable")
end

-- ------- levels are preserved, species move

local written = Apply.install(Data, planA1)
T.check(written.encounters > 0, "encounter slots were written")

local moved, kept = 0, 0
for mapId, def in pairs(Data.encounters) do
  for _, kind in ipairs({ "grass", "water" }) do
    local tbl = def[kind]
    if type(tbl) == "table" and type(tbl.slots) == "table" then
      for i, slot in ipairs(tbl.slots) do
        local key = mapId .. "/" .. kind .. "/" .. i
        T.eq(slot.level, vanillaLevels[key], "level held at " .. key)
        T.check(Data.pokemon[slot.species] ~= nil,
                "legal species at " .. key)
        if slot.species == baseline.encounters[mapId][kind][i] then
          kept = kept + 1
        else
          moved = moved + 1
        end
      end
    end
  end
end
T.check(moved > 0, "species actually moved (" .. moved .. " of "
        .. (moved + kept) .. ")")

-- ------- item balls: key items stay put, the rest permute the same multiset

local before, after = {}, {}
for _, slot in ipairs(Plan.itemBallSlots(Data)) do
  after[#after + 1] = slot.item
  local vanilla = baseline.items[slot.map][slot.index]
  before[#before + 1] = vanilla
  if Data.items[vanilla].keyItem then
    T.eq(slot.item, vanilla, "key item stays at " .. slot.map .. "#" .. slot.index)
  end
end
table.sort(before)
table.sort(after)
T.eq(table.concat(before, ","), table.concat(after, ","),
     "the ground-item pool is a permutation of the vanilla pool")

-- ------- shops keep their size and stay purchasable

for _, slot in ipairs(Plan.martSlots(Data)) do
  local vanilla = baseline.marts[slot.label][slot.const]
  T.eq(#slot.mart, #vanilla, slot.label .. " kept its shelf count")
  local seen = {}
  for _, id in ipairs(slot.mart) do
    T.check(Data.items[id] ~= nil, slot.label .. " stocks a real item")
    T.check(not Data.items[id].keyItem, slot.label .. " stocks no key item")
    T.check(not seen[id], slot.label .. " stocks no duplicate")
    seen[id] = true
  end
end

-- ------- map music

T.eq(Data.audio.mapSongs.PALLET_TOWN, baseline.songs.PALLET_TOWN,
     "Pallet Town keeps its theme")
local songPool = {}
for _, id in ipairs(Plan.songPool(Data)) do songPool[id] = true end
for mapId, song in pairs(Data.audio.mapSongs) do
  T.check(Data.audio.songs[song] ~= nil, mapId .. " plays a real song")
  if mapId ~= "PALLET_TOWN" then
    T.check(songPool[song], mapId .. " plays a song from the map pool")
  end
end

-- ------- wild movesets are legal, non-empty and reproducible

local first = Plan.wildMoves(Data, Rng, SEED_A, "PIDGEY", 3, 2)
local again = Plan.wildMoves(Data, Rng, SEED_A, "PIDGEY", 3, 2)
T.eq(table.concat(first, ","), table.concat(again, ","),
     "a wild moveset is a pure function of seed, species and level")
T.neq(table.concat(first, ","),
      table.concat(Plan.wildMoves(Data, Rng, SEED_B, "PIDGEY", 3, 2), ","),
      "another seed teaches other moves")
for count = 1, 4 do
  local moves = Plan.wildMoves(Data, Rng, SEED_A, "RATTATA", 10, count)
  T.eq(#moves, count, "asked for " .. count .. " moves, got " .. #moves)
  for _, id in ipairs(moves) do
    T.check(Data.moves[id] ~= nil, id .. " is a real move")
    T.neq(id, "STRUGGLE", "STRUGGLE stays out of the pool")
  end
end

-- ------- the ball you pick announces the mon you actually get

local Starter = exports.starter
T.check(type(Starter) == "table", "the starter presentation is exported")
require("data.scripts.init")
require("src.battle.TypeChart").load(Data)
local MapScripts = require("src.script.MapScripts")

for const, vanilla in pairs(Starter.BALLS) do
  local base = MapScripts.baseTalk("OAKS_LAB", const)
  T.check(type(base) == "table" and #base > 0,
          const .. " has base rows to rewrite")
  T.check(type(MapScripts.talkScript("OAKS_LAB", const)) == "function",
          const .. " dispatches through the mod's handler")

  local rolled = planA1.starters[vanilla]
  T.check(Data.pokemon[rolled] ~= nil, vanilla .. " rolled a real species")
  local rows = Starter.rewrite(base, Data, rolled)
  T.eq(#rows, #base, const .. " keeps its row count, so jump targets hold")

  local sawDex, sawAsk, sawReceived, sawGift, sawRival = false, false, false, false, false
  for i, row in ipairs(rows) do
    T.eq(row[1], base[i][1], const .. " row " .. i .. " keeps its verb")
    if row[1] == "push_screen" and row[2] == "DexEntryMenu" then
      sawDex = true
      T.eq(row[3].species, rolled, "the Pokedex entry shows the rolled mon")
      T.eq(row[3].forceOwned, true, "StarterDex's owned-bit bypass is kept")
    elseif row[1] == "ask" then
      sawAsk = true
      T.check(row[2]:find(Starter.name(Data, rolled), 1, true) ~= nil,
              "the ask names the rolled mon")
      T.check(row[2]:find(vanilla, 1, true) == nil,
              "the ask no longer names " .. vanilla)
    elseif row[1] == "show_text" and row[2] == "_OaksLabReceivedMonText" then
      sawReceived = true
      T.eq(row[3].RAM, Starter.name(Data, rolled),
           "the received line names the rolled mon")
    elseif row[1] == "show_text" and row[2] == "_OaksLabRivalReceivedMonText" then
      sawRival = true
      T.eq(row[3].RAM, base[i][3].RAM,
           "the rival's line is untouched: his party is still vanilla")
    elseif row[1] == "give_pokemon" then
      sawGift = true
      T.eq(row[2], vanilla,
           "the gift keeps the vanilla id, so before_give swaps exactly once")
    end
  end
  T.check(sawDex, const .. " shows a Pokedex entry")
  T.check(sawAsk, const .. " asks")
  T.check(sawReceived, const .. " prints the received line")
  T.check(sawGift, const .. " gives a mon")
  T.check(sawRival, const .. " has the rival's counter-pick line")

  for i, row in ipairs(base) do
    if row[1] == "ask" then
      T.eq(row[2], MapScripts.baseTalk("OAKS_LAB", const)[i][2],
           "the base ask text was copied, never mutated")
    end
  end
end

-- a mon whose type id is not its printed name, and the one word the ask
-- spells differently from the type itself
T.check(Starter.askText(Data, "ABRA"):find("psychic POK", 1, true) ~= nil,
        "PSYCHIC_TYPE prints as PSYCHIC in the ask")
T.check(Starter.askText(Data, "BULBASAUR"):find("plant POK", 1, true) ~= nil,
        "GRASS keeps the ask's own word, plant")

-- ------- branding

local boot = Data.field.boot
T.check(type(boot.title) == "table", "the mod patched field.boot.title")
T.eq(boot.title.versionRibbon, "mods/bcr/assets/title_ribbon.png",
     "the ribbon points at the mod's own strip")
T.eq(boot.startMap, "REDS_HOUSE_2F",
     "patching boot.title left the rest of boot alone")
local function ships(path)
  local fh = io.open(path, "rb")
  if not fh then return false end
  fh:close()
  return true
end
T.check(ships("mods/bcr/assets/title_ribbon.png"),
        "the ribbon strip ships with the mod")
-- the extracted logo sheet resolves through a mod's overrides/ first
-- (src/render/Assets.lua), so this one needs no code at all
T.check(ships("mods/bcr/overrides/title/pokemon_logo.png"),
        "the logo ships as an override")

-- ------- restoring the snapshot puts the world back

Apply.install(Data, baseline)
T.eq(digest(Apply.snapshot(Data)), digest(baseline),
     "the vanilla snapshot restores every field the mod writes")

run.release()
T.finish("bcr")
