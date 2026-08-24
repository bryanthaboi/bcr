local Starter = {}

-- data/scripts/oaks_lab.lua's ball handler names its species three times
-- before the gift lands: the Pokedex entry the predef StarterDex shows, the
-- YES/NO ask, and the received-mon line.  pokemon.before_give swaps the mon
-- underneath all three, so the vanilla rows advertise a CHARMANDER and hand
-- over something else.  These overrides rewrite only the arguments that name
-- a species, in a copy of the base rows, so every jump target, flag and the
-- rival's counter-pick beat stay exactly where the port put them.
Starter.BALLS = {
  TEXT_OAKSLAB_CHARMANDER_POKE_BALL = "CHARMANDER",
  TEXT_OAKSLAB_SQUIRTLE_POKE_BALL = "SQUIRTLE",
  TEXT_OAKSLAB_BULBASAUR_POKE_BALL = "BULBASAUR",
}

-- _OaksLabYouWant*Text reads "the plant/fire/water POKéMON".  GRASS is the
-- only id the ask does not spell as its own name; the rest go through
-- TypeChart.displayName, so PSYCHIC_TYPE prints PSYCHIC and a mod-registered
-- type prints whatever it named itself.
local TYPE_WORDS = { GRASS = "plant" }

local function typeWord(def)
  local types = type(def) == "table" and def.types
  local first = type(types) == "table" and types[1]
  if type(first) ~= "string" then return nil end
  if TYPE_WORDS[first] then return TYPE_WORDS[first] end
  local ok, TypeChart = pcall(require, "src.battle.TypeChart")
  local name = ok and TypeChart.displayName(first) or first
  return tostring(name):lower()
end

function Starter.name(data, species)
  local def = type(data.pokemon) == "table" and data.pokemon[species]
  return (type(def) == "table" and def.name) or species
end

-- the ask, rebuilt around the rolled species.  The vanilla line is one page
-- of two rows plus a \v page break before the name, and the longest type
-- word still fits the 18-column box ("fighting POKéMON," is 17).
function Starter.askText(data, species)
  local word = typeWord(type(data.pokemon) == "table" and data.pokemon[species])
  local name = Starter.name(data, species)
  if not word then return "So! You want\n\v" .. name .. "?" end
  return "So! You want the\n" .. word .. " POKéMON,\v" .. name .. "?"
end

-- one row's species-bearing argument, rewritten in place on the copy
local function rewriteRow(row, data, species)
  local verb = row[1]
  if verb == "push_screen" and row[2] == "DexEntryMenu"
      and type(row[3]) == "table" then
    row[3] = { species = species, forceOwned = row[3].forceOwned }
  elseif verb == "ask" then
    row[2] = Starter.askText(data, species)
    row[3] = nil
  elseif verb == "show_text" and row[2] == "_OaksLabReceivedMonText" then
    row[3] = { RAM = Starter.name(data, species) }
  end
  -- give_pokemon keeps the vanilla id on purpose: pokemon.before_give is
  -- keyed on it and is the one place the swap happens, and a rolled starter
  -- may itself be another vanilla starter, which would swap twice here
end

-- the rival really does take the vanilla counter-pick (his OPP_RIVAL1 party
-- is untouched), so _OaksLabRivalReceivedMonText is left alone.
function Starter.rewrite(rows, data, species)
  local out = {}
  for i, row in ipairs(rows) do
    local copy = {}
    for k, v in pairs(row) do copy[k] = v end
    rewriteRow(copy, data, species)
    out[i] = copy
  end
  return out
end

-- talk entries are single-winner, so these replace the port's rows outright;
-- with no plan (a save made before the mod, or a failed roll) the base rows
-- run untouched through the same runner call the engine would have made.
function Starter.register(mod, MapScripts, planOf)
  local talk = {}
  for const, vanilla in pairs(Starter.BALLS) do
    talk[const] = function(game, ow, npc, onDone)
      local rows = MapScripts.baseTalk("OAKS_LAB", const)
      if type(rows) ~= "table" then
        if onDone then onDone() end
        return
      end
      local plan = planOf()
      local swap = plan and plan.starters and plan.starters[vanilla]
      if swap and game.data.pokemon[swap] then
        rows = Starter.rewrite(rows, game.data, swap)
      end
      ow.runner:run(rows, { npc = npc, onDone = onDone,
                            checkpointOnDone = onDone and "release_npc" or nil })
    end
  end
  mod.content.map_scripts:register("OAKS_LAB", { talk = talk })
end

return Starter
