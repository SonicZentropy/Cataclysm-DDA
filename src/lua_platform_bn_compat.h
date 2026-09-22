#pragma once
#ifndef CATA_SRC_LUA_PLATFORM_BN_COMPAT_H
#define CATA_SRC_LUA_PLATFORM_BN_COMPAT_H

#include <string_view>

namespace cata::lua_platform
{

/**
 * Cataclysm-BN `catalua` compatibility shim.
 *
 * Installed into every Platform Mod state after the SDK, with the state-owned
 * `boyd` table and the Mod id as its two arguments.  It maps BN's global
 * authoring surface (`game`, `gapi`, `gdebug`, `coords`, and the common enum
 * tables) onto the public `boyd` API so a BN mod ports with minimal edits.
 *
 * The shim only uses the public API.  Where BN has no 1:1 equivalent the shim
 * either provides a best-effort adapter or an explicitly warning stub; it never
 * silently reinterprets behavior.  See LUA_MODDING_GUIDE.md ("Porting from
 * Cataclysm-BN") for the mapping and fidelity notes.
 */
inline constexpr std::string_view boyd_bn_compat_source = R"lua(
-- The state-owned boyd table and the owning Mod id are supplied as arguments.
local boyd, mod_id = ...
local services = boyd.services

-- ---------------------------------------------------------------------------
-- coords: BN's `coords.*` plus `Point<Kind>.new` / `Tripoint<Kind>.new`.
-- ---------------------------------------------------------------------------
local coords = {}
do
    local c = services.coords
    for _, name in ipairs( {
                "point", "tripoint", "project_to", "project_remain",
                "project_combine", "line", "rectangle", "box", "kinds",
                "max_range_points" } ) do
        coords[ name ] = c[ name ]
    end
    local kinds = {
        "rel_ms", "rel_sm", "rel_omt", "rel_seg", "rel_om", "abs_ms", "abs_sm",
        "abs_omt", "abs_seg", "abs_om", "sm_ms", "omt_ms", "omt_sm", "om_ms",
        "om_sm", "om_omt", "bub_ms", "bub_sm" }
    local function camel( value )
        value = value:gsub( "_(%w)", function( letter )
            return letter:upper()
        end )
        return ( value:gsub( "^%w", string.upper ) )
    end
    for _, kind in ipairs( kinds ) do
        local point_fn = c[ "point_" .. kind ]
        local tripoint_fn = c[ "tripoint_" .. kind ]
        if point_fn and tripoint_fn then
            coords[ "Point" .. camel( kind ) ] = {
                new = function( x, y )
                    return point_fn( x, y )
                end,
            }
            coords[ "Tripoint" .. camel( kind ) ] = {
                new = function( x, y, z )
                    return tripoint_fn( x, y, z )
                end,
            }
        end
    end
end

-- ---------------------------------------------------------------------------
-- gdebug: Mod-authored diagnostics, backed by boyd.services.log.
-- ---------------------------------------------------------------------------
local gdebug = {
    log_info = services.log.info,
    log_warn = services.log.warn,
    log_error = services.log.error,
    debugmsg = services.log.error,
}
local function unsupported_gdebug( name )
    return function()
        gdebug.log_warn( "gdebug." .. name ..
            " has no boyd Platform equivalent; the call was ignored" )
    end
end
gdebug.clear_lua_log = unsupported_gdebug( "clear_lua_log" )
gdebug.set_log_capacity = unsupported_gdebug( "set_log_capacity" )
gdebug.reload_lua_code = unsupported_gdebug( "reload_lua_code" )
gdebug.save_game = unsupported_gdebug( "save_game" )

-- ---------------------------------------------------------------------------
-- gapi: common game queries.
-- ---------------------------------------------------------------------------
local gapi = {}
do
    local characters = services.characters
    local creatures = services.creatures
    local world = services.world
    local messages = services.messages
    local random = services.random
    local relocation = services.relocation

    gapi.get_avatar = function()
        return characters.avatar()
    end
    gapi.get_creature_at = function( position )
        return creatures.at( position )
    end
    gapi.get_monster_at = function( position )
        local handle = creatures.at( position )
        if handle ~= nil and handle.kind == "monster" then
            return handle
        end
        return nil
    end
    gapi.bub_to_abs = function( position )
        return world.to_absolute( position )
    end
    gapi.abs_to_bub = function( position )
        return world.to_bubble( position )
    end
    gapi.add_msg = function( text, message_type )
        return messages.add( text, message_type )
    end
    gapi.get_messages = function( limit )
        return messages.recent( limit )
    end
    gapi.current_turn = function()
        return services.turn()
    end
    gapi.rng = setmetatable( {
        int = random.int,
        real = random.real,
        chance = random.chance,
        one_in = random.one_in,
    }, {
        __call = function( _, minimum, maximum )
            return random.int( minimum, maximum )
        end,
    } )
    gapi.create_item = function( position, item_id, quantity )
        return world.spawn_item( position, item_id, quantity )
    end
    gapi.place_player_overmap_at = function( target, options )
        return relocation.travel_to_omt( characters.avatar(), target, options )
    end
    gapi.place_player_local_at = function( target, options )
        return relocation.move( characters.avatar(), target, options )
    end
    -- No boyd equivalent: use boyd.services.map / boyd.services.world directly.
    gapi.get_map = nil
    gapi.get_lua_log = nil
    gapi.register_action_menu_entry = nil
    gapi.add_on_every_x_hook = function( interval, callback )
        local name = "bn_compat_every_" .. tostring( interval ) .. "_" ..
            tostring( services.random.int( 1, 1000000000 ) )
        boyd.runtime.handler( name, callback, 1 )
        return boyd.tasks.every( interval, name )
    end
end

-- ---------------------------------------------------------------------------
-- game: mod identity, storage, hooks, and the callback registries.
-- ---------------------------------------------------------------------------
local game = {}
game.current_mod = mod_id
game.cata_internal = {}

local function state_proxy( scope )
    return setmetatable( {}, {
        __index = function( _, key )
            return scope.get( key )
        end,
        __newindex = function( _, key, value )
            scope.set( key, value )
        end,
    } )
end
-- Each state is owned by one Mod, so only the owning Mod's storage is reachable.
game.mod_storage = setmetatable( {}, {
    __index = function( table_value, key )
        if key ~= mod_id then
            return nil
        end
        local proxy = state_proxy( boyd.state.world )
        rawset( table_value, key, proxy )
        return proxy
    end,
} )
game.mod_runtime = setmetatable( {}, {
    __index = function( table_value, key )
        local value = {}
        rawset( table_value, key, value )
        return value
    end,
} )
-- Domain services are only available after world_ready, so resolve the active
-- Mod list lazily and cache it.  Before world_ready the list is empty.
local active_mods_items = nil
local function resolve_active_mods()
    if active_mods_items ~= nil then
        return active_mods_items
    end
    if services.mods == nil then
        return nil
    end
    local ok, result = pcall( services.mods.active )
    if not ok or result == nil then
        return nil
    end
    active_mods_items = result.items or result
    return active_mods_items
end
game.active_mods = setmetatable( {}, {
    __index = function( _, key )
        local items = resolve_active_mods()
        if items == nil then
            return nil
        end
        return items[ key ]
    end,
    __len = function()
        local items = resolve_active_mods()
        return items ~= nil and #items or 0
    end,
} )
game.add_hook = function( hook_name, handler )
    return boyd.runtime.hook( hook_name, handler )
end
game.add_lua_condition = nil

-- BN callback registries have no direct equivalent; expose warning tables so a
-- ported mod fails loudly instead of silently doing nothing.
local function unsupported_registry( name, replacement )
    return setmetatable( {}, {
        __newindex = function( table_value, key, value )
            rawset( table_value, key, value )
            gdebug.log_warn( "game." .. name .. " is not wired in the boyd Platform; " ..
                "use " .. replacement .. " instead" )
        end,
    } )
end
game.iuse_functions = unsupported_registry( "iuse_functions",
    "boyd.content.Item:on_use / boyd.content.edit_item" )
game.bionic_functions = unsupported_registry( "bionic_functions",
    "boyd.content.Bionic / boyd.services.bionics" )
game.mutation_functions = unsupported_registry( "mutation_functions",
    "boyd.content.Mutation / boyd.services.mutations" )
game.monster_ai_functions = unsupported_registry( "monster_ai_functions",
    "boyd.content.Behavior + boyd.services.npcs.set_ai_policy" )
game.npc_ai_functions = unsupported_registry( "npc_ai_functions",
    "boyd.services.npcs.set_ai_policy" )
game.monster_functions = unsupported_registry( "monster_functions",
    "boyd.content.Monster:on_death / boyd.services.monsters" )
game.mapgen_functions = unsupported_registry( "mapgen_functions",
    "boyd.services.mapgen.on_generate / on_postprocess" )

-- ---------------------------------------------------------------------------
-- Common enum tables.
-- ---------------------------------------------------------------------------
local function enum_table( kind )
    return setmetatable( {}, {
        __index = function( _, name )
            return services.enums.value( kind, name )
        end,
        __newindex = function()
            error( kind .. " is a read-only enum table" )
        end,
    } )
end
DamageType = enum_table( "DamageType" )
BodyPart = enum_table( "BodyPart" )
MsgType = enum_table( "MsgType" )
MonsterAttitude = enum_table( "MonsterAttitude" )

-- Publish the BN globals last so a failure above leaves the state unmodified.
_G.game = game
_G.gapi = gapi
_G.gdebug = gdebug
_G.coords = coords
)lua";

} // namespace cata::lua_platform

#endif // CATA_SRC_LUA_PLATFORM_BN_COMPAT_H
