return function(mod)
  local function submodule(name)
    local source, readErr = mod:read(name)
    if not source then
      mod.log:error("cannot read %s: %s -- reinstall mods/bcr from the "
        .. "release archive", name, tostring(readErr))
      return nil
    end
    local chunk, compileErr = load(source, "@" .. mod.path .. "/" .. name)
    if not chunk then
      mod.log:error("cannot compile %s: %s", name, tostring(compileErr))
      return nil
    end
    local ok, result = pcall(chunk)
    if not ok or type(result) ~= "table" then
      mod.log:error("%s did not return a module: %s", name, tostring(result))
      return nil
    end
    return result
  end

  local Rng = submodule("rng.lua")
  local Plan = submodule("plan.lua")
  local Apply = submodule("apply.lua")
  local Starter = submodule("starter.lua")
  if not (Rng and Plan and Apply and Starter) then
    mod.log:error("bcr could not load its own modules; this playthrough "
      .. "stays vanilla. Reinstall the mod or disable it in the MODS menu")
    return
  end

  local state = { seed = nil, plan = nil, baseline = nil, applied = false }
  local pendingRoll = nil

  mod.exports.rng = Rng
  mod.exports.plan = Plan
  mod.exports.apply = Apply
  mod.exports.starter = Starter
  mod.exports.state = function()
    return { seed = state.seed, label = state.plan and state.plan.label,
             applied = state.applied }
  end

  local function liveData()
    local game = mod.game
    return game and game.data or nil
  end

  local function playerName()
    local game = mod.game
    local save = game and game.save
    local player = save and save.player
    local name = player and player.name
    if type(name) == "string" and name ~= "" then return name end
    return nil
  end

  local function storedSeed()
    local value = mod.save:get("seed")
    if type(value) == "number" and value > 0 then return math.floor(value) end
    return nil
  end

  local function mintSeed(name)
    local seed = Rng.seedFrom(name, os.time(), os.date("%Y%m%d%H%M%S"))
    mod.save:set("seed", seed)
    mod.save:set("label", Rng.label(seed))
    mod.save:set("name", name)
    mod.save:set("startedAt", os.date("%Y-%m-%d %H:%M:%S"))
    return seed
  end

  local function report(plan, reason, minted)
    mod.log:info("seed %s -- %s%s", plan.label, reason,
                 minted and " (new run)" or "")
    mod.log:info("%d wild slots reassigned, levels untouched; "
      .. "%d ground items shuffled, %d key items left in place",
      plan.stats.encounterSlots, plan.stats.itemsMoved, plan.stats.itemsKept)
    mod.log:info("%d shops restocked, %d map songs swapped",
                 plan.stats.marts, plan.stats.songs)
    mod.log:info("%d doors paired into %d two-way links, %d warps left "
      .. "vanilla", plan.stats.doors, plan.stats.warpPairs,
      #plan.warpReport.excluded)
    if plan.warpReport.leftover then
      mod.log:info("odd door out, left vanilla: %s warp %d",
        plan.warpReport.leftover.map, plan.warpReport.leftover.index)
    end
    local parts = {}
    for _, vanilla in ipairs(Plan.VANILLA_STARTERS) do
      if plan.starters[vanilla] then
        parts[#parts + 1] = vanilla .. " -> " .. plan.starters[vanilla]
      end
    end
    if parts[1] then
      mod.log:info("starters: %s", table.concat(parts, ", "))
    end
  end

  local function restore()
    local data = liveData()
    if data and state.baseline then Apply.install(data, state.baseline) end
    state.applied, state.seed, state.plan = false, nil, nil
    pendingRoll = nil
  end

  local function randomize(reason)
    local data = liveData()
    if not data then return false end
    local name = playerName()
    if not name then return false end
    local seed, minted = storedSeed(), false
    if not seed then
      seed = mintSeed(name)
      minted = true
    end
    if state.applied and state.seed == seed then return true end
    if not state.baseline then state.baseline = Apply.snapshot(data) end
    Apply.install(data, state.baseline)
    local ok, plan = pcall(Plan.build, data, Rng, seed)
    if not ok or type(plan) ~= "table" then
      mod.log:error("could not build a plan for seed %s: %s -- this "
        .. "playthrough stays vanilla", tostring(seed), tostring(plan))
      return false
    end
    Apply.install(data, plan)
    state.seed, state.plan, state.applied = seed, plan, true
    report(plan, reason, minted)
    return true
  end

  -- Branding.  The logo needs no code at all: overrides/title/pokemon_logo.png
  -- shadows the extracted sheet wherever the engine resolves it.  The ribbon
  -- cannot go the same way -- the version sheet is drawn as the two fragments
  -- Red's art is cut into -- so it names versionRibbon, the key that draws a
  -- continuous strip whole and rolls it in.  The strip is this mod's own art,
  -- named by its own path; tools/make_ribbon.py renders it from the engine's
  -- Plain Pixel face.
  mod.content.field:patch("boot", {
    title = { versionRibbon = mod.path .. "/assets/title_ribbon.png" },
  })

  Starter.register(mod, require("src.script.MapScripts"),
                   function() return state.plan end)

  mod.events:on("save.created", function() restore() end)
  mod.events:on("save.loaded", function() randomize("continue") end)
  mod.events:on("intro.oak_speech.finished", function()
    randomize("new game")
  end)
  mod.events:on("map.entered", function()
    if not state.applied then randomize("first map") end
  end)

  mod.events:on("pokemon.before_give", function(gift)
    if not (state.plan and gift and type(gift.species) == "string") then return end
    local swap = state.plan.starters[gift.species]
    if not swap then return end
    local ctx = gift.ctx
    local map = ctx and ctx.overworld and ctx.overworld.map
    if not (map and map.id == "OAKS_LAB") then return end
    local save = ctx and ctx.save
    if save and save.flags and save.flags.EVENT_GOT_STARTER then return end
    mod.log:info("starter gift %s -> %s", gift.species, swap)
    gift.species = swap
  end)

  mod.hooks:wrap("encounter.species", function(nextLink, enc, ctx)
    local rolled = nextLink(enc, ctx)
    if type(rolled) == "table" and rolled.species then
      pendingRoll = { species = rolled.species, level = rolled.level }
    end
    return rolled
  end)

  mod.events:on("battle.started", function(ev)
    local battle = ev and ev.battle
    local want = pendingRoll
    pendingRoll = nil
    if not (state.plan and battle and battle.kind == "wild" and want) then return end
    local mon = battle.enemy and battle.enemy.mon
    if type(mon) ~= "table" or type(mon.moves) ~= "table" then return end
    if want.species ~= mon.species or want.level ~= mon.level then return end
    local count = #mon.moves
    if count == 0 then return end
    local data = liveData()
    if not (data and type(data.moves) == "table") then return end
    local moves = Plan.wildMoves(data, Rng, state.seed, mon.species,
                                 mon.level, count)
    if type(moves) ~= "table" or #moves == 0 then
      mod.log:warn("no legal move pool for a wild %s; keeping its vanilla "
        .. "moves", tostring(mon.species))
      return
    end
    for i = 1, #moves do
      local def = data.moves[moves[i]]
      mon.moves[i] = { id = moves[i], pp = def and def.pp or 5 }
    end
    for i = count, #moves + 1, -1 do mon.moves[i] = nil end
  end)

  mod.hooks:wrap("ui.options.rows", function(nextLink, game, rows)
    local out = nextLink(game, rows)
    if type(out) ~= "table" or not state.plan then return out end
    out[#out + 1] = {
      id = "bcrSeed", label = "BCR SEED",
      value = function() return state.plan and state.plan.label or "----" end,
      activate = function() end,
    }
    return out
  end)
end
