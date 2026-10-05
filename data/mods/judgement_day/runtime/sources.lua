-- Judgment Day: how each quest item is obtained from the optional Mods.
--
-- Every faction item has two independent routes:
--   * boss route (preferred): killing the named boss grants the item outright;
--   * crafting route (slow): buy the faction component from that Mod's quest
--     NPC for its currency, then craft the item from rare parts in an
--     extremely long, high-skill recipe.
--
-- With no governing Mod loaded, the faction claim grants the item as before.

local boyd = require("boyd")
local state = require("runtime.state")
local integration = require("runtime.integration")

local sources = {}

-- Descriptor fields:
-- mod       : integration key that governs the item
-- item      : final quest item id
-- drops     : monster ids whose death grants `item` (boss route)
-- component : component bought from the NPC (craft route)
-- currency  : { id, count } price paid for the component
-- relic     : optional summoning relic handed out by the NPC
-- guard     : optional mapgen boss spawn { monster, oter, x, y }
-- npc       : optional mapgen NPC spawn { template, oter, x, y }
local SOURCES = {
    [state.ANCHOR_HUB] = {
        mod = "xedra",
        item = "jd_hub_weather_core",
        drops = { "mon_vampire_anathema" },
        relic = "jd_anointed_reliquary",
        component = "jd_hew_interface_module",
        currency = { id = "vampire_blood", count = 3 },
        hint = "the Vampiric Anathema, or the vampire-hunter leader's interface module",
    },
    [state.ANCHOR_LIXA] = {
        mod = "mom",
        item = "jd_lixa_resonance_map",
        drops = { "mon_transcendant_alpha_psion" },
        component = "jd_resonance_coupler",
        currency = { id = "FMCNote", count = 40 },
        guard = {
            monster = "mon_transcendant_alpha_psion",
            oter = "microlab_psi_phavian_biokinesis_mutation_lab_se",
            x = 15, y = 7,
        },
        npc = {
            template = "jd_phavian_tech",
            oter = "microlab_psi_phavian_biokinesis_mutation_lab_se",
            x = 20, y = 8,
        },
        hint = "mathematician A57, or the PHAVIAN technician's resonance coupler",
    },
    [state.ANCHOR_EXODII] = {
        mod = "magiclysm",
        item = "jd_exodii_resonator",
        drops = { "mon_dragon_black_wyrmling", "mon_dragon_black_young",
                  "mon_dragon_black_adult" },
        component = "jd_exodii_adapter",
        currency = { id = "denarius", count = 200 },
        hint = "a black dragon, or the Forge Lord's Exodii adapter",
    },
    [state.ANCHOR_BALTHAZAR] = {
        mod = "arcana",
        item = "jd_power_governor",
        drops = { "mon_archon" },
        component = "jd_arcane_regulator",
        currency = { id = "CF_golden_scale", count = 20 },
        hint = "an archon, or the Hermit's arcane regulator",
    },
}

local function item_id(id)
    return boyd.services.types.id("item", id)
end

local function avatar()
    local handle = boyd.services.handles.avatar()
    if handle ~= nil and handle:is_valid() then
        return handle
    end
    return nil
end

local function have_item(handle, id, count)
    local result = boyd.services.inventory.resources(handle, item_id(id), count or 1)
    return result ~= nil and result.value ~= nil and result.value.has_amount == true
end

local function grant(handle, id, count)
    boyd.services.inventory.give(handle, item_id(id), count or 1)
end

-- Returns the descriptor for an anchor only when its governing Mod is loaded.
function sources.for_anchor(bit)
    local source = SOURCES[bit]
    if source ~= nil and integration.has(source.mod) then
        return source
    end
    return nil
end

function sources.hint(bit)
    local source = SOURCES[bit]
    return source ~= nil and source.hint or "its source"
end

-- Faction-claim support.
--   nil   -> no governing Mod; the caller grants the item as before
--   true  -> governing Mod: the item was held and has been consumed
--   false -> governing Mod: the item is missing
function sources.claim(bit)
    local source = sources.for_anchor(bit)
    if source == nil then
        return nil
    end
    local handle = avatar()
    if handle ~= nil and have_item(handle, source.item, 1) then
        boyd.services.inventory.consume(handle, item_id(source.item), 1)
        return true
    end
    return false
end

-- Crafting route: buy the component from the faction NPC for its currency.
function sources.buy_component(bit)
    local source = sources.for_anchor(bit)
    if source == nil then
        return false
    end
    local handle = avatar()
    if handle == nil then
        return false
    end
    local price = source.currency
    if not have_item(handle, price.id, price.count) then
        boyd.services.message(
            "You cannot cover the price: " .. tostring(price.count) .. "x "
            .. price.id .. ".")
        return false
    end
    boyd.services.inventory.consume(handle, item_id(price.id), price.count)
    grant(handle, source.component, 1)
    boyd.services.message("You obtain the " .. source.component .. ".")
    return true
end

-- The Xedra relic and the Anathema rite -----------------------------------------

function sources.needs_relic(bit)
    local source = sources.for_anchor(bit)
    if source == nil or source.relic == nil then
        return false
    end
    local handle = avatar()
    return handle == nil or not have_item(handle, source.relic, 1)
end

function sources.give_relic(bit)
    local source = sources.for_anchor(bit)
    if source == nil or source.relic == nil then
        return false
    end
    local handle = avatar()
    if handle == nil then
        return false
    end
    if not have_item(handle, source.relic, 1) then
        grant(handle, source.relic, 1)
    end
    return true
end

local RITUAL_TERRAIN = { mortuary = true }

local function current_overmap_terrain(handle)
    local snapshot = boyd.services.creatures.snapshot(handle)
    if snapshot == nil or snapshot.value == nil then
        return nil
    end
    local ok, token_result = pcall(function()
        return boyd.services.overmap.tile_token(
            snapshot.value.position:project_to("omt"))
    end)
    if not ok or token_result == nil or token_result.value == nil then
        return nil
    end
    local tile = boyd.services.overmap.snapshot(token_result.value)
    if tile == nil or tile.value == nil then
        return nil
    end
    return tile.value.terrain_type
end

-- Draw the Anathema out from a mortuary after dark.  Mirrors the native ambush:
-- 30..40 tiles out and the global readiness flag consumed.  The monster's own
-- special attacks run the scripted battle.
function sources.awaken_anathema(context)
    local handle = avatar()
    if handle == nil then
        return 0
    end
    local terrain = current_overmap_terrain(handle)
    if terrain == nil or not RITUAL_TERRAIN[terrain] then
        context:message("The reliquary stays cold. It needs a place of the dead.")
        return 0
    end
    if not boyd.services.gameplay.environment.is_night() then
        context:message("The reliquary is inert in daylight. Come back after dark.")
        return 0
    end

    local snapshot = boyd.services.creatures.snapshot(handle)
    if snapshot == nil or snapshot.value == nil then
        return 0
    end

    boyd.services.variables.set_global("Anathema_Ready", 0)
    local read = boyd.services.variables.get_global("Anathema_Warnings")
    if read == nil or read.value == nil or read.value.exists ~= true or
        type(read.value.value) ~= "number" or read.value.value < 1 then
        boyd.services.variables.set_global("Anathema_Warnings", 1)
    end

    local result = boyd.services.spawns.monster_configured(
        boyd.services.types.id("monster", "mon_vampire_anathema"),
        snapshot.value.position,
        { min_radius = 30, max_radius = 40, upgrade = false })
    if result == nil or result.error ~= nil then
        context:message("The reliquary finds no answer here.")
        return 0
    end

    boyd.presentation.notice_any_key(
        "You feel a threat closing in, more dangerous than anything you've ever "
        .. "faced.  Your instincts urge you to flee, as fighting them is certain "
        .. "to cause your death.\nRUN.")
    return 0
end

-- Mark the nearest mortuary on the overmap at the player's request.
local RITUAL_OMT = "mortuary"
local RITUAL_SEARCH_RADIUS = 120
local RITUAL_REVEAL_RADIUS = 5

local function compass_direction(dx, dy)
    local ns = ""
    if dy > 0 then
        ns = "south"
    elseif dy < 0 then
        ns = "north"
    end
    local ew = ""
    if dx > 0 then
        ew = "east"
    elseif dx < 0 then
        ew = "west"
    end
    if ns == "" then
        return ew == "" and "here" or ew
    end
    if ew == "" then
        return ns
    end
    return ns .. "-" .. ew
end

function sources.mark_ritual_site()
    local handle = avatar()
    if handle == nil then
        return false
    end
    local snapshot = boyd.services.creatures.snapshot(handle)
    if snapshot == nil or snapshot.value == nil then
        return false
    end
    local origin = snapshot.value.position:project_to("omt")
    local found = boyd.services.overmap.closest(origin, {
        types = { RITUAL_OMT },
        radius = RITUAL_SEARCH_RADIUS,
    })
    if found == nil or found.value == nil then
        boyd.services.message(
            "The hunter frowns. \"No mortuary within reach. Scout further, then "
            .. "ask me again.\"")
        return false
    end

    local target = found.value.position
    boyd.services.overmap.reveal(target, RITUAL_REVEAL_RADIUS)

    local token_result = boyd.services.overmap.tile_token(target)
    if token_result ~= nil and token_result.value ~= nil then
        local tile = boyd.services.overmap.snapshot(token_result.value)
        if tile ~= nil and tile.value ~= nil then
            boyd.services.overmap.edit(token_result.value, tile.value.revision, {
                set_note = { value = "Mortuary - Anathema rite" },
                set_note_danger = { dangerous = true, radius = 8 },
            })
        end
    end

    local dx = target.x - origin.x
    local dy = target.y - origin.y
    local span = math.max(math.abs(dx), math.abs(dy))
    boyd.services.message(
        "The hunter marks a mortuary on your map, roughly " .. tostring(span)
        .. " overmap tiles to the " .. compass_direction(dx, dy) .. ".")
    return true
end

-- Boss drop route --------------------------------------------------------------

function sources.on_kill(event)
    local victim = event ~= nil and event.data ~= nil and event.data.victim_type or nil
    local handle = avatar()
    if victim == nil or handle == nil then
        return
    end
    for _, source in pairs(SOURCES) do
        for _, id in ipairs(source.drops) do
            if id == victim then
                grant(handle, source.item, 1)
                boyd.services.message(
                    "Judgment Day: you recover the " .. source.item .. " from the kill.")
                return
            end
        end
    end
end

-- World generation: spawn the guard boss and the Mod quest NPC ---------------

local function make_placement(source)
    return function(payload)
        local context = payload ~= nil and payload.context or nil
        if context == nil then
            return
        end
        if source.guard ~= nil then
            context:place_monster(source.guard.x, source.guard.y,
                                  source.guard.monster, 1, false, "", false)
        end
        if source.npc ~= nil then
            context:queue_npc(source.npc.x, source.npc.y,
                              source.npc.template, "")
        end
    end
end

function sources.on_world_ready(_event)
    for bit, source in pairs(SOURCES) do
        local placement = source.guard or source.npc
        if integration.has(source.mod) and placement ~= nil then
            boyd.services.mapgen.on_postprocess(
                "jd_source_place_" .. bit,
                { terrain_ids = { placement.oter } })
        end
    end
end

function sources.configure(mod)
    for bit, source in pairs(SOURCES) do
        if source.guard ~= nil or source.npc ~= nil then
            mod:handler("jd_source_place_" .. bit, make_placement(source), 1)
        end
    end
    mod:event("game:character_kills_monster", sources.on_kill)
end

return sources
