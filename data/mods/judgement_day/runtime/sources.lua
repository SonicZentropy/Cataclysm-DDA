-- Judgment Day: mod-sourced quest items.
--
-- When a governing Mod is loaded, its quest item is no longer granted by the
-- faction claim.  It is instead found in that Mod's own content:
--
--   * Xedra Evolved  -> Hub 01 weather core, in the XEDRA field office evidence
--     locker.  The vampire-hunter leader gives you a reliquary; anoint a slab
--     in a mortuary after dark to draw out the Vampiric Anathema, then bring
--     proof of the kill back to him.
--   * MindOverMatter -> LIXA resonance map, in the PHAVIAN biokinesis microlab,
--     guarded by the alpha psion "mathematician A57".
--   * Magiclysm      -> Exodii resonator, in the sealed Forge of Wonders vault.
--     The Forge Lord trades one for proof of a black dragon kill.
--   * Arcana         -> Balthazar power governor, in the hermit's locked safe.
--     The Hermit trades one for an archon kill and a vial of essence.
--
-- With no governing Mod loaded, claims keep granting the item as before.

local boyd = require("boyd")
local state = require("runtime.state")
local integration = require("runtime.integration")

local sources = {}

-- Per-anchor acquisition descriptor -----------------------------------------
-- mod       : integration key that governs this item
-- item      : quest item id
-- group     : single-item group used to place into furniture containers
-- oter/x/y  : placement target (concrete OMT id and local 0..23 coordinate)
-- container : true places inside furniture, false spawns on the floor
-- hint      : where to look, used by the faction claims
-- task      : optional NPC alternative { kills = { ids }, item = id, count = n }
local SOURCES = {
    [state.ANCHOR_HUB] = {
        mod = "xedra",
        item = "jd_hub_weather_core",
        group = "jd_src_hub_core",
        oter = "field_office_5",
        x = 5, y = 20, container = true,
        hint = "the XEDRA field office evidence locker",
        -- The Anathema does not spawn for ordinary survivors.  The NPC lends a
        -- reliquary; using it in a mortuary at night wakes the Anathema.
        task = { kills = { "mon_vampire_anathema" }, relic = "jd_anointed_reliquary" },
    },
    [state.ANCHOR_LIXA] = {
        mod = "mom",
        item = "jd_lixa_resonance_map",
        group = "jd_src_lixa_map",
        oter = "microlab_psi_phavian_biokinesis_mutation_lab_se",
        x = 16, y = 6, container = false,
        boss = "mon_transcendant_alpha_psion",
        boss_x = 15, boss_y = 7,
        hint = "the PHAVIAN biokinesis microlab",
    },
    [state.ANCHOR_EXODII] = {
        mod = "magiclysm",
        item = "jd_exodii_resonator",
        group = "jd_src_exodii_resonator",
        oter = "forge_x1y1z0",
        x = 19, y = 4, container = false,
        hint = "the sealed vault beneath the Forge of Wonders",
        task = { kills = { "mon_dragon_black_wyrmling", "mon_dragon_black_young",
                           "mon_dragon_black_adult" } },
    },
    [state.ANCHOR_BALTHAZAR] = {
        mod = "arcana",
        item = "jd_power_governor",
        group = "jd_src_power_governor",
        oter = "arcana_hermitage_2",
        x = 11, y = 9, container = true,
        hint = "the locked safe in the hermit's cabin",
        task = { kills = { "mon_archon" }, item = "essence_blood", count = 1 },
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

local function kill_key(bit)
    return "jd_kills_" .. bit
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
    return source ~= nil and source.hint or nil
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

-- NPC task support ------------------------------------------------------------

function sources.task_ready(bit)
    local source = sources.for_anchor(bit)
    if source == nil or source.task == nil then
        return false
    end
    if source.task.kills ~= nil and
        boyd.state.character.get(kill_key(bit), 0) < 1 then
        return false
    end
    if source.task.item ~= nil then
        local handle = avatar()
        if handle == nil or not have_item(handle, source.task.item,
                                          source.task.count or 1) then
            return false
        end
    end
    return true
end

-- Consume the task requirements and hand over the quest item.  Repeatable.
function sources.task_complete(bit)
    local source = sources.for_anchor(bit)
    if source == nil or not sources.task_ready(bit) then
        return false
    end
    local handle = avatar()
    if handle == nil then
        return false
    end
    if source.task.item ~= nil then
        boyd.services.inventory.consume(handle, item_id(source.task.item),
                                        source.task.count or 1)
    end
    if source.task.kills ~= nil then
        boyd.state.character.set(kill_key(bit), 0)
    end
    boyd.services.inventory.give(handle, item_id(source.item), 1)
    return true
end

-- Human-readable task summary for dialogue.
function sources.task_text(bit)
    local source = sources.for_anchor(bit)
    if source == nil or source.task == nil then
        return nil
    end
    local parts = {}
    if source.task.kills ~= nil then
        table.insert(parts, "kill " .. table.concat(source.task.kills, " or "))
    end
    if source.task.item ~= nil then
        table.insert(parts, "bring " .. tostring(source.task.count or 1) .. "x "
            .. source.task.item)
    end
    return table.concat(parts, " and ")
end

-- Relic support ---------------------------------------------------------------

-- True when the task's relic has not been handed over yet.
function sources.task_needs_relic(bit)
    local source = sources.for_anchor(bit)
    if source == nil or source.task == nil or source.task.relic == nil then
        return false
    end
    local handle = avatar()
    return handle == nil or not have_item(handle, source.task.relic, 1)
end

-- Hand over the task relic.  Called from the NPC's dialogue.
function sources.give_task_relic(bit)
    local source = sources.for_anchor(bit)
    if source == nil or source.task == nil or source.task.relic == nil then
        return false
    end
    local handle = avatar()
    if handle == nil then
        return false
    end
    if not have_item(handle, source.task.relic, 1) then
        boyd.services.inventory.give(handle, item_id(source.task.relic), 1)
    end
    return true
end

-- Terrain the rite requires.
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
-- special attacks run the scripted battle (resilience, healing, escalation,
-- final form).  Holy ground, water and daylight still repel it, by design.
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

    -- Re-read the tile after revealing so the note edit sees the current revision.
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

-- World placement -------------------------------------------------------------

local function make_placement(source)
    return function(payload)
        local context = payload ~= nil and payload.context or nil
        if context == nil then
            return
        end
        if source.boss ~= nil then
            context:place_monster(source.boss_x or source.x,
                                  source.boss_y or source.y,
                                  source.boss, 1, false, "", false)
        end
        if source.container then
            context:place_item_group(source.x, source.y, source.x, source.y,
                                     source.group, 100, "")
        else
            context:place_item(source.x, source.y, source.item, 1, 0, "")
        end
    end
end

local function kill_matches(source, victim)
    if source.task == nil or source.task.kills == nil then
        return false
    end
    for _, id in ipairs(source.task.kills) do
        if id == victim then
            return true
        end
    end
    return false
end

function sources.on_kill(event)
    local victim = event ~= nil and event.data ~= nil and event.data.victim_type or nil
    if victim == nil then
        return
    end
    for bit, source in pairs(SOURCES) do
        if kill_matches(source, victim) then
            local key = kill_key(bit)
            boyd.state.character.set(key, boyd.state.character.get(key, 0) + 1)
        end
    end
end

function sources.on_world_ready(_event)
    for bit, source in pairs(SOURCES) do
        if integration.has(source.mod) then
            boyd.services.mapgen.on_postprocess(
                "jd_source_place_" .. bit, { terrain_ids = { source.oter } })
        end
    end
end

function sources.configure(mod)
    for bit, source in pairs(SOURCES) do
        mod:handler("jd_source_place_" .. bit, make_placement(source), 1)
        local group = mod:item_group { id = source.group, kind = "collection" }
        group:item(source.item, 100)
    end
    mod:event("game:character_kills_monster", sources.on_kill)
end

return sources
