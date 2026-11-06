#pragma once
#ifndef CATA_SRC_LUA_PLATFORM_SDK_H
#define CATA_SRC_LUA_PLATFORM_SDK_H

#include <string_view>

namespace cata::lua_platform
{

/**
 * Embedded Lua authoring sugar installed into every Platform Mod state.
 *
 * The chunk is executed with the state-owned `boyd` table as its single
 * argument and adds `boyd.mod`, a thin wrapper over the native API that
 * removes boilerplate: content builders stage and add in one call, hooks and
 * events take Lua functions directly, and persisted callbacks are registered
 * under an explicit stable name.  It uses only the public API, so it can be
 * replaced or extended without touching the runtime.
 */
inline constexpr std::string_view boyd_sdk_source = R"lua(
-- The state-owned boyd table and the Platform's private debug helper table are
-- supplied as the chunk arguments.  platform_debug carries debug.getinfo only;
-- it is never exposed to Mod code.
local boyd, platform_debug = ...

local registered_names = {}
local pending = {}

local function register_named( name, fn, version )
    if type( name ) ~= "string" or name == "" then
        error( "mod: persisted callbacks require a non-empty explicit name" )
    end
    if registered_names[ name ] then
        return name
    end
    boyd.runtime.handler( name, fn, version or 1 )
    registered_names[ name ] = true
    return name
end

-- Derive a stable handler name from a function's source location so a persisted
-- callback survives save/load and hot reload without a hand-written id.  The
-- name is deterministic as long as the function does not move in its file.
local function auto_name( fn )
    if platform_debug == nil or platform_debug.getinfo == nil then
        return nil
    end
    local info = platform_debug.getinfo( fn, "Sl" )
    if info == nil then
        return nil
    end
    local source = info.short_src or info.source or "?"
    source = source:gsub( "^@", "" ):gsub( "[^%w_%-%.]", "_" )
    if #source > 96 then
        source = source:sub( #source - 95 )
    end
    return "auto:" .. source .. ":" .. tostring( info.linedefined or 0 )
end

local builders = {
    item = "Item", recipe = "Recipe", requirement = "Requirement",
    tool_quality = "ToolQuality", proficiency = "Proficiency",
    proficiency_category = "ProficiencyCategory", monster = "Monster",
    species = "Species", monster_attack = "MonsterAttack",
    monster_faction = "MonsterFaction", item_group = "ItemGroup",
    harvest = "Harvest", behavior = "Behavior",
    mutation_category = "MutationCategory", mutation_type = "MutationType",
    character_modifier = "CharacterModifier", magic_type = "MagicType",
    emission = "Emission", faction = "Faction", terrain = "Terrain",
    furniture = "Furniture", trap = "Trap", damage_type = "DamageType",
    ammo_effect = "AmmoEffect", end_screen = "EndScreen",
    activity_type = "ActivityType", weather_type = "WeatherType",
    widget = "Widget", spell = "Spell", technique = "Technique",
    martial_art = "MartialArt", mission = "Mission", scenario = "Scenario",
    profession = "Profession", addiction_type = "AddictionType",
    field_type = "FieldType", effect_type = "EffectType",
    overmap_terrain = "OvermapTerrain", overmap_special = "OvermapSpecial",
    vehicle = "Vehicle", vehicle_part = "VehiclePart", zone_type = "ZoneType",
    vitamin = "Vitamin", material = "Material", skill = "Skill",
    start_location = "StartLocation", region_settings = "RegionSettings",
    map_extra = "MapExtra", construction = "Construction", json_flag = "JsonFlag",
    body_part = "BodyPart", anatomy = "Anatomy", weakpoint_set = "WeakpointSet",
    morale_type = "MoraleType", disease_type = "DiseaseType", wound = "Wound",
    connect_group = "ConnectGroup", npc_class = "NpcClass",
    option_slider = "OptionSlider", snippet_category = "SnippetCategory",
    sound_effect = "SoundEffect", playlist = "Playlist", score = "Score",
    achievement = "Achievement", help_topic = "HelpTopic",
    item_category = "ItemCategory", recipe_category = "RecipeCategory",
    recipe_group = "RecipeGroup", ammunition_type = "AmmunitionType",
    fault = "Fault", fault_fix = "FaultFix", fault_group = "FaultGroup",
    harvest_drop_type = "HarvestDropType", item_action = "ItemAction",
    monster_flag = "MonsterFlag", monster_group = "MonsterGroup",
    movement_mode = "MovementMode", mutation = "Mutation",
    plant_lifecycle = "PlantLifecycle", relic_procgen = "RelicProcgen",
    scent_type = "ScentType", speed_description = "SpeedDescription",
    sub_body_part = "SubBodyPart", terrain_transform = "TerrainTransform",
    weapon_category = "WeaponCategory", city = "City", climbing_aid = "ClimbingAid",
    dream = "Dream", event_statistic = "EventStatistic",
    event_transformation = "EventTransformation", gate = "Gate",
    math_function = "MathFunction", overlay_order = "OverlayOrder",
    post_process_generator = "PostProcessGenerator",
    profession_group = "ProfessionGroup", speech_pool = "SpeechPool",
    trait_group = "TraitGroup", vehicle_group = "VehicleGroup",
}

function boyd.mod( definition )
    local meta = definition or {}
    local mod = {
        id = meta.id,
        name = meta.name,
        version = meta.version,
        dependencies = meta.dependencies or {},
        state = boyd.state,
        content = boyd.content,
    }

    -- boyd.content.add seals a definition, so a builder handle must be fully
    -- configured before it is added.  mod:<builder>() stages the handle in a
    -- per-entry pending list and returns it for chaining; the platform flushes
    -- the list after the entry finishes (see boyd.__sdk_flush).
    function mod:add( value )
        boyd.content.add( value )
        return value
    end

    for snake, camel in pairs( builders ) do
        mod[ snake ] = function( self, options )
            local builder = boyd.content[ camel ]
            if builder == nil then
                error( "content builder '" .. camel .. "' is unavailable" )
            end
            local handle = builder( options )
            pending[#pending + 1] = handle
            return handle
        end
    end

    -- Register a named callback without scheduling anything.  Persisted
    -- callbacks (task/recurring/migration handlers) must be registered this way
    -- while the entry runs, so saved tasks still resolve after a load.
    function mod:handler( name, fn, version )
        return register_named( name, fn, version )
    end

    -- options may be a number or { priority = N }; higher priority runs first.
    function mod:hook( hook_name, fn, options )
        boyd.runtime.hook( hook_name, fn, options )
    end

    function mod:event( event_name, fn )
        boyd.runtime.on( event_name, fn )
    end

    -- Both forms are accepted:
    --   mod:after( delay, name, fn, payload, options )
    --   mod:after( delay, fn, payload, options )        -- name derived
    function mod:after( delay, name, fn, payload, options )
        if type( name ) == "function" then
            local scheduled_fn = name
            local scheduled_payload = fn
            local scheduled_options = payload
            name = auto_name( scheduled_fn )
            if name == nil then
                error( "mod:after requires an explicit name when the callback " ..
                       "source location cannot be determined" )
            end
            fn = scheduled_fn
            payload = scheduled_payload
            options = scheduled_options
        end
        options = options or {}
        register_named( name, fn, options.version )
        return boyd.tasks.after( delay, name, payload, options.version,
                                 options.scope, options.actor )
    end

    function mod:every( interval, name, fn, payload, options )
        if type( name ) == "function" then
            local scheduled_fn = name
            local scheduled_payload = fn
            local scheduled_options = payload
            name = auto_name( scheduled_fn )
            if name == nil then
                error( "mod:every requires an explicit name when the callback " ..
                       "source location cannot be determined" )
            end
            fn = scheduled_fn
            payload = scheduled_payload
            options = scheduled_options
        end
        options = options or {}
        register_named( name, fn, options.version )
        return boyd.tasks.every( interval, name, payload, options.version,
                                 options.scope, options.actor )
    end

    function mod:recurring( name, effect_fn, interval_fn )
        register_named( name .. ":effect", effect_fn, 1 )
        register_named( name .. ":interval", interval_fn, 1 )
        boyd.runtime.character_recurring( name .. ":effect", name .. ":interval" )
    end

    function mod:migrate_task_payload( name, from_version, to_version, fn )
        boyd.runtime.migrate_task_payload( name, from_version, to_version, fn )
    end

    function mod:message( text )
        boyd.services.message( text )
    end

    return mod
end

-- Called by the loader once the Mod entry finishes: every handle staged by a
-- mod:<builder>() call is added exactly once, after it was fully configured.
function boyd.__sdk_flush()
    local handles = pending
    pending = {}
    for _, handle in ipairs( handles ) do
        boyd.content.add( handle )
    end
end
)lua";

} // namespace cata::lua_platform

#endif // CATA_SRC_LUA_PLATFORM_SDK_H
