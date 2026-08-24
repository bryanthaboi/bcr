local Plan = {}

Plan.PALLET_MAPS = {
  PALLET_TOWN = true, REDS_HOUSE_1F = true, REDS_HOUSE_2F = true,
  BLUES_HOUSE = true, OAKS_LAB = true,
}

Plan.EXCLUDED_WARP_MAPS = {
  -- Oak's Parcel is the Pokedex gate, and the clerk only hands it over on
  -- entry to this one mart (scripts/ViridianMart.asm); the center beside it
  -- is the only heal between Pallet Town and Pewter.  Re-paired doors put
  -- both behind an arbitrary seed, which strands the opening quest.
  VIRIDIAN_MART = "Oak's Parcel starts the Pokedex chain",
  VIRIDIAN_POKECENTER = "the first heal, beside the parcel mart",
  CELADON_MART_ELEVATOR = "lift script rewrites the destination",
  ROCKET_HIDEOUT_ELEVATOR = "lift script rewrites the destination",
  SILPH_CO_ELEVATOR = "lift script rewrites the destination",
  LORELEIS_ROOM = "Elite Four gauntlet order",
  BRUNOS_ROOM = "Elite Four gauntlet order",
  AGATHAS_ROOM = "Elite Four gauntlet order",
  LANCES_ROOM = "Elite Four gauntlet order",
  CHAMPIONS_ROOM = "Elite Four gauntlet order",
  HALL_OF_FAME = "entering it runs the ending",
  COLOSSEUM = "link-only room",
  TRADE_CENTER = "link-only room",
  VERMILION_DOCK = "S.S. Anne boarding cutscene",
  SAFARI_ZONE_GATE = "Safari Zone step counter",
  SAFARI_ZONE_CENTER = "Safari Zone step counter",
  SAFARI_ZONE_EAST = "Safari Zone step counter",
  SAFARI_ZONE_NORTH = "Safari Zone step counter",
  SAFARI_ZONE_WEST = "Safari Zone step counter",
  SAFARI_ZONE_CENTER_REST_HOUSE = "Safari Zone step counter",
  SAFARI_ZONE_EAST_REST_HOUSE = "Safari Zone step counter",
  SAFARI_ZONE_NORTH_REST_HOUSE = "Safari Zone step counter",
  SAFARI_ZONE_WEST_REST_HOUSE = "Safari Zone step counter",
  SAFARI_ZONE_SECRET_HOUSE = "Safari Zone step counter",
}

Plan.VANILLA_STARTERS = { "BULBASAUR", "CHARMANDER", "SQUIRTLE" }

local EXTRA_SONGS = { "Music_BikeRiding", "Music_Surfing" }
local HEAL_ITEMS = {
  "POTION", "SUPER_POTION", "HYPER_POTION", "MAX_POTION",
  "FULL_RESTORE", "FULL_HEAL", "REVIVE",
}

local function sortedKeys(t)
  local out = {}
  if type(t) ~= "table" then return out end
  for k in pairs(t) do
    if type(k) == "string" then out[#out + 1] = k end
  end
  table.sort(out)
  return out
end

local function contains(list, value)
  for i = 1, #list do
    if list[i] == value then return true end
  end
  return false
end

function Plan.speciesPool(data)
  local out = {}
  for _, id in ipairs(sortedKeys(data.pokemon)) do
    local def = data.pokemon[id]
    if type(def) == "table" and def.baseStats and def.level1Moves then
      out[#out + 1] = id
    end
  end
  return out
end

function Plan.movePool(data)
  local out = {}
  for _, id in ipairs(sortedKeys(data.moves)) do
    local def = data.moves[id]
    if type(def) == "table" and id ~= "STRUGGLE"
        and (def.pp or 0) > 0 and (def.index or 0) > 0 then
      out[#out + 1] = id
    end
  end
  return out
end

function Plan.encounters(data, rng, seed)
  local pool = Plan.speciesPool(data)
  local out, slots = {}, 0
  if #pool == 0 then return out, 0 end
  local stream = rng.stream(seed, "encounters")
  for _, mapId in ipairs(sortedKeys(data.encounters)) do
    local def = data.encounters[mapId]
    local row = nil
    for _, kind in ipairs({ "grass", "water" }) do
      local table_ = type(def) == "table" and def[kind]
      if type(table_) == "table" and type(table_.slots) == "table" then
        local picks = {}
        for i = 1, #table_.slots do
          picks[i] = stream:pick(pool)
          slots = slots + 1
        end
        if #picks > 0 then
          row = row or {}
          row[kind] = picks
        end
      end
    end
    if row then out[mapId] = row end
  end
  return out, slots
end

function Plan.itemBallSlots(data)
  local slots = {}
  for _, mapId in ipairs(sortedKeys(data.maps)) do
    local def = data.maps[mapId]
    for i, obj in ipairs(type(def) == "table" and def.objects or {}) do
      local id = obj.item
      if type(id) == "string" and id ~= "0" and obj.pokemon == nil
          and type(data.items) == "table" and data.items[id] then
        slots[#slots + 1] = {
          map = mapId, index = i, item = id,
          keyItem = data.items[id].keyItem == true,
        }
      end
    end
  end
  return slots
end

function Plan.items(data, rng, seed)
  local slots = Plan.itemBallSlots(data)
  local movable, values = {}, {}
  for _, slot in ipairs(slots) do
    if not slot.keyItem then
      movable[#movable + 1] = slot
      values[#values + 1] = slot.item
    end
  end
  rng.stream(seed, "items"):shuffle(values)
  local out = {}
  for i, slot in ipairs(movable) do
    local row = out[slot.map]
    if not row then
      row = {}
      out[slot.map] = row
    end
    row[slot.index] = values[i]
  end
  return out, #movable, #slots - #movable
end

function Plan.martSlots(data)
  local slots = {}
  for _, label in ipairs(sortedKeys(data.text_pointers)) do
    local entries = data.text_pointers[label]
    for _, const in ipairs(sortedKeys(entries)) do
      local entry = entries[const]
      if type(entry) == "table" and type(entry.mart) == "table"
          and #entry.mart > 0 then
        slots[#slots + 1] = { label = label, const = const, mart = entry.mart }
      end
    end
  end
  return slots
end

function Plan.marts(data, rng, seed)
  local slots = Plan.martSlots(data)
  local pool, seen = {}, {}
  for _, slot in ipairs(slots) do
    for _, id in ipairs(slot.mart) do
      local def = type(data.items) == "table" and data.items[id]
      if def and def.keyItem ~= true and not seen[id] then
        seen[id] = true
        pool[#pool + 1] = id
      end
    end
  end
  table.sort(pool)
  local balls, heals = {}, {}
  for _, id in ipairs(pool) do
    if id:sub(-5) == "_BALL" then balls[#balls + 1] = id end
    if contains(HEAL_ITEMS, id) then heals[#heals + 1] = id end
  end
  local out, count = {}, 0
  if #pool == 0 then return out, 0 end
  local stream = rng.stream(seed, "marts")
  for _, slot in ipairs(slots) do
    local list, taken = {}, {}
    local function add(id)
      if id and not taken[id] then
        taken[id] = true
        list[#list + 1] = id
      end
    end
    if #balls > 0 then add(stream:pick(balls)) end
    if #heals > 0 then add(stream:pick(heals)) end
    local guard = 0
    while #list < #slot.mart and guard < 500 do
      add(stream:pick(pool))
      guard = guard + 1
    end
    local row = out[slot.label]
    if not row then
      row = {}
      out[slot.label] = row
    end
    row[slot.const] = list
    count = count + 1
  end
  return out, count
end

function Plan.songPool(data)
  local audio = type(data.audio) == "table" and data.audio or {}
  local songs = type(audio.songs) == "table" and audio.songs or {}
  local seen, pool = {}, {}
  for _, id in ipairs(sortedKeys(audio.mapSongs)) do
    local song = audio.mapSongs[id]
    if type(song) == "string" and not seen[song] then
      seen[song] = true
      pool[#pool + 1] = song
    end
  end
  for _, song in ipairs(EXTRA_SONGS) do
    if songs[song] and not seen[song] then
      seen[song] = true
      pool[#pool + 1] = song
    end
  end
  table.sort(pool)
  return pool
end

function Plan.songs(data, rng, seed)
  local pool = Plan.songPool(data)
  local audio = type(data.audio) == "table" and data.audio or {}
  local out, count = {}, 0
  if #pool == 0 then return out, 0 end
  local stream = rng.stream(seed, "songs")
  for _, mapId in ipairs(sortedKeys(audio.mapSongs)) do
    if mapId ~= "PALLET_TOWN" then
      out[mapId] = stream:pick(pool)
      count = count + 1
    end
  end
  return out, count
end

function Plan.doors(data)
  local doors, excluded = {}, {}
  local maps = type(data.maps) == "table" and data.maps or {}
  for _, mapId in ipairs(sortedKeys(maps)) do
    local def = maps[mapId]
    for i, warp in ipairs(type(def) == "table" and def.warps or {}) do
      local dest = warp.destMap
      local why
      if Plan.PALLET_MAPS[mapId] then
        why = "Pallet Town start area"
      elseif dest ~= "LAST_MAP" and Plan.PALLET_MAPS[dest] then
        why = "leads into the Pallet Town start area (" .. dest .. ")"
      elseif Plan.EXCLUDED_WARP_MAPS[mapId] then
        why = Plan.EXCLUDED_WARP_MAPS[mapId]
      elseif dest ~= "LAST_MAP" and Plan.EXCLUDED_WARP_MAPS[dest] then
        why = "leads into " .. dest .. " (" .. Plan.EXCLUDED_WARP_MAPS[dest] .. ")"
      elseif dest ~= "LAST_MAP" and not maps[dest] then
        why = "destination map does not exist (" .. tostring(dest) .. ")"
      end
      if why then
        excluded[#excluded + 1] = { map = mapId, index = i, reason = why }
      else
        doors[#doors + 1] = { map = mapId, index = i }
      end
    end
  end
  return doors, excluded
end

local function newUnionFind(data, excluded)
  local parent = {}
  local function find(a)
    if parent[a] == nil then parent[a] = a end
    while parent[a] ~= a do
      parent[a] = parent[parent[a]]
      a = parent[a]
    end
    return a
  end
  local function union(a, b)
    a, b = find(a), find(b)
    if a == b then return false end
    parent[a] = b
    return true
  end
  local maps = type(data.maps) == "table" and data.maps or {}
  for _, mapId in ipairs(sortedKeys(maps)) do
    local def = maps[mapId]
    for _, side in pairs(type(def) == "table" and def.connections or {}) do
      local other = type(side) == "table" and side.map or side
      if type(other) == "string" and maps[other] then union(mapId, other) end
    end
  end
  for _, entry in ipairs(excluded) do
    local warp = maps[entry.map].warps[entry.index]
    if warp.destMap ~= "LAST_MAP" and maps[warp.destMap] then
      union(entry.map, warp.destMap)
    end
  end
  return find, union
end

function Plan.warps(data, rng, seed)
  local doors, excluded = Plan.doors(data)
  local out = {}
  local pairs_ = {}
  if #doors < 2 then
    return out, { doors = #doors, pairs = 0, excluded = excluded, leftover = nil }
  end
  local find, union = newUnionFind(data, excluded)
  local stream = rng.stream(seed, "warps")
  local order = {}
  for i = 1, #doors do order[i] = i end
  stream:shuffle(order)

  local used = {}
  local leftover = nil
  local function firstDoor(wantHub, hub)
    for _, index in ipairs(order) do
      if not used[index] then
        local inHub = find(doors[index].map) == hub
        if inHub == wantHub then return index end
      end
    end
    return nil
  end

  local hub = find(data.maps.PALLET_TOWN and "PALLET_TOWN" or doors[order[1]].map)
  while true do
    local outside = firstDoor(false, hub)
    if not outside then break end
    local inside = firstDoor(true, hub)
    if not inside then
      hub = find(doors[outside].map)
    else
      used[inside], used[outside] = true, true
      union(doors[inside].map, doors[outside].map)
      hub = find(doors[inside].map)
      pairs_[#pairs_ + 1] = { a = doors[inside], b = doors[outside] }
    end
  end

  local rest = {}
  for _, index in ipairs(order) do
    if not used[index] then rest[#rest + 1] = index end
  end
  for i = 1, #rest - 1, 2 do
    pairs_[#pairs_ + 1] = { a = doors[rest[i]], b = doors[rest[i + 1]] }
  end
  if #rest % 2 == 1 then leftover = doors[rest[#rest]] end

  local function set(from, to)
    local row = out[from.map]
    if not row then
      row = {}
      out[from.map] = row
    end
    row[from.index] = { destMap = to.map, destWarp = to.index }
  end
  for _, entry in ipairs(pairs_) do
    set(entry.a, entry.b)
    set(entry.b, entry.a)
  end
  return out, { doors = #doors, pairs = #pairs_, excluded = excluded,
                leftover = leftover }
end

function Plan.starters(data, rng, seed)
  local pool = Plan.speciesPool(data)
  local out = {}
  if #pool < 3 then return out end
  local stream = rng.stream(seed, "starters")
  local taken = {}
  for _, vanilla in ipairs(Plan.VANILLA_STARTERS) do
    if data.pokemon[vanilla] then
      local pick, guard = nil, 0
      repeat
        pick = stream:pick(pool)
        guard = guard + 1
      until not taken[pick] or guard > 500
      taken[pick] = true
      out[vanilla] = pick
    end
  end
  return out
end

function Plan.wildMoves(data, rng, seed, species, level, count)
  local pool = Plan.movePool(data)
  if #pool == 0 then return nil end
  count = math.max(1, math.min(4, tonumber(count) or 1))
  local stream = rng.stream(seed, "wildmoves:" .. tostring(species)
                              .. ":" .. tostring(level))
  local out, taken = {}, {}
  local guard = 0
  while #out < count and guard < 500 do
    local id = stream:pick(pool)
    if not taken[id] then
      taken[id] = true
      out[#out + 1] = id
    end
    guard = guard + 1
  end
  if #out == 0 then out[1] = pool[1] end
  return out
end

function Plan.build(data, rng, seed)
  local plan = { seed = seed, label = rng.label(seed), stats = {} }
  plan.encounters, plan.stats.encounterSlots = Plan.encounters(data, rng, seed)
  local items, moved, kept = Plan.items(data, rng, seed)
  plan.items = items
  plan.stats.itemsMoved, plan.stats.itemsKept = moved, kept
  plan.marts, plan.stats.marts = Plan.marts(data, rng, seed)
  plan.songs, plan.stats.songs = Plan.songs(data, rng, seed)
  plan.warps, plan.warpReport = Plan.warps(data, rng, seed)
  plan.stats.doors = plan.warpReport.doors
  plan.stats.warpPairs = plan.warpReport.pairs
  plan.starters = Plan.starters(data, rng, seed)
  return plan
end

return Plan
