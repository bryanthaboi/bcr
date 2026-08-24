local Apply = {}

local KINDS = { "grass", "water" }

function Apply.snapshot(data)
  local snap = { encounters = {}, items = {}, marts = {}, songs = {}, warps = {} }
  for mapId, def in pairs(type(data.encounters) == "table" and data.encounters or {}) do
    if type(def) == "table" then
      for _, kind in ipairs(KINDS) do
        local tbl = def[kind]
        if type(tbl) == "table" and type(tbl.slots) == "table" then
          local row = snap.encounters[mapId]
          if not row then
            row = {}
            snap.encounters[mapId] = row
          end
          local list = {}
          for i, slot in ipairs(tbl.slots) do list[i] = slot.species end
          row[kind] = list
        end
      end
    end
  end
  for mapId, def in pairs(type(data.maps) == "table" and data.maps or {}) do
    if type(def) == "table" then
      for i, obj in ipairs(def.objects or {}) do
        if type(obj.item) == "string" then
          local row = snap.items[mapId]
          if not row then
            row = {}
            snap.items[mapId] = row
          end
          row[i] = obj.item
        end
      end
      for i, warp in ipairs(def.warps or {}) do
        local row = snap.warps[mapId]
        if not row then
          row = {}
          snap.warps[mapId] = row
        end
        row[i] = { destMap = warp.destMap, destWarp = warp.destWarp }
      end
    end
  end
  for label, entries in pairs(type(data.text_pointers) == "table" and data.text_pointers or {}) do
    if type(entries) == "table" then
      for const, entry in pairs(entries) do
        if type(entry) == "table" and type(entry.mart) == "table" then
          local row = snap.marts[label]
          if not row then
            row = {}
            snap.marts[label] = row
          end
          local list = {}
          for i, id in ipairs(entry.mart) do list[i] = id end
          row[const] = list
        end
      end
    end
  end
  local audio = type(data.audio) == "table" and data.audio or {}
  for mapId, song in pairs(type(audio.mapSongs) == "table" and audio.mapSongs or {}) do
    snap.songs[mapId] = song
  end
  return snap
end

function Apply.install(data, plan)
  local written = { encounters = 0, items = 0, marts = 0, songs = 0, warps = 0 }
  for mapId, row in pairs(plan.encounters or {}) do
    local def = type(data.encounters) == "table" and data.encounters[mapId]
    if type(def) == "table" then
      for _, kind in ipairs(KINDS) do
        local list = row[kind]
        local tbl = def[kind]
        if list and type(tbl) == "table" and type(tbl.slots) == "table" then
          for i, species in ipairs(list) do
            if tbl.slots[i] then
              tbl.slots[i].species = species
              written.encounters = written.encounters + 1
            end
          end
        end
      end
    end
  end
  local maps = type(data.maps) == "table" and data.maps or {}
  for mapId, row in pairs(plan.items or {}) do
    local def = maps[mapId]
    for index, id in pairs(row) do
      local obj = type(def) == "table" and def.objects and def.objects[index]
      if obj then
        obj.item = id
        written.items = written.items + 1
      end
    end
  end
  for mapId, row in pairs(plan.warps or {}) do
    local def = maps[mapId]
    for index, link in pairs(row) do
      local warp = type(def) == "table" and def.warps and def.warps[index]
      if warp then
        warp.destMap = link.destMap
        warp.destWarp = link.destWarp
        written.warps = written.warps + 1
      end
    end
  end
  for label, row in pairs(plan.marts or {}) do
    local entries = type(data.text_pointers) == "table" and data.text_pointers[label]
    for const, list in pairs(row) do
      local entry = type(entries) == "table" and entries[const]
      if type(entry) == "table" then
        local copy = {}
        for i, id in ipairs(list) do copy[i] = id end
        entry.mart = copy
        written.marts = written.marts + 1
      end
    end
  end
  local audio = type(data.audio) == "table" and data.audio or {}
  if type(audio.mapSongs) == "table" then
    for mapId, song in pairs(plan.songs or {}) do
      if audio.mapSongs[mapId] ~= nil then
        audio.mapSongs[mapId] = song
        written.songs = written.songs + 1
      end
    end
  end
  return written
end

return Apply
