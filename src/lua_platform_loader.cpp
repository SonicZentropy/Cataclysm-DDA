#include "lua_platform_loader.h"

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <exception>
#include <iomanip>
#include <iterator>
#include <limits>
#include <memory>
#include <optional>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string_view>
#include <system_error>
#include <utility>

#include "debug.h"

#if defined(CATA_ENABLE_LUA_PLATFORM) && CATA_ENABLE_LUA_PLATFORM

#ifdef __clang__
    #pragma clang diagnostic push
    #pragma clang diagnostic ignored "-Wold-style-cast"
#endif
#if defined(__GNUC__) && !defined(__clang__)
    #pragma GCC diagnostic push
    #pragma GCC diagnostic ignored "-Wold-style-cast"
#endif
extern "C" {
#include <lua.h>
}
#ifdef __clang__
    #pragma clang diagnostic pop
#endif
#if defined(__GNUC__) && !defined(__clang__)
    #pragma GCC diagnostic pop
#endif

#include "lua_platform_bn_compat.h"
#include "lua_platform_hooks.h"
#include "lua_platform_registry.h"
#include "lua_platform_runtime.h"
#include "lua_platform_runtime_internal.h"
#include "lua_platform_sdk.h"
#include "lua_platform_sol.h"
#include "cata_scope_helpers.h"
#include "catacharset.h"
#include "generic_factory.h"
#include "item_factory.h"
#include "itype.h"
#include "options.h"
#include "path_info.h"
#include <functional>

namespace cata::lua_platform
{

namespace
{

namespace fs = std::filesystem;

struct runtime_state {
    std::string id;
    fs::path root;
    fs::path entry;
    std::unique_ptr<sol::state> lua;
    std::shared_ptr<runtime> platform;
};

std::vector<runtime_state> active_states;
std::vector<runtime_state> prepared_states;
bool candidate_is_prepared = false;
bool candidate_content_is_applied = false;
bool candidate_content_is_finalized = false;
bool script_reload_in_progress = false;
std::size_t generation_counter = 0;

bool path_is_within( const fs::path &path, const fs::path &directory )
{
    auto path_it = path.begin();
    auto directory_it = directory.begin();
    while( directory_it != directory.end() ) {
        if( path_it == path.end() || *path_it != *directory_it ) {
            return false;
        }
        ++path_it;
        ++directory_it;
    }
    return true;
}

std::optional<fs::path> resolve_local_module( const fs::path &root,
        const std::string &module_name )
{
    // A module is a Mod-root-relative Lua file.  Keep ordinary Lua names,
    // including UTF-8 and repeated dot separators, but reject any candidate
    // that resolves outside the Mod root.
    if( module_name.empty() || module_name.find( '\0' ) != std::string::npos ) {
        return std::nullopt;
    }
    std::string relative = module_name;
    std::replace( relative.begin(), relative.end(), '.',
                  static_cast<char>( fs::path::preferred_separator ) );
    const fs::path relative_path = fs::u8path( relative );
    if( relative_path.is_absolute() || relative_path.has_root_name() ) {
        return std::nullopt;
    }
    const std::array<fs::path, 2> candidates = {
        root / fs::u8path( relative + ".lua" ),
        root / relative_path / fs::u8path( "init.lua" )
    };
    for( const fs::path &candidate : candidates ) {
        std::error_code filesystem_error;
        const fs::path canonical_candidate = fs::canonical( candidate, filesystem_error );
        if( !filesystem_error && path_is_within( canonical_candidate, root ) &&
            fs::is_regular_file( canonical_candidate, filesystem_error ) && !filesystem_error ) {
            return canonical_candidate;
        }
    }
    return std::nullopt;
}

// Shared authoring modules (Cataclysm-BN compatibility): `lib.*` and
// `bn.lib.*` resolve under <datadir>/lua/lib.  Mods may still shadow a name
// with a Mod-local module, because the shared lookup is only a fallback.
std::optional<fs::path> resolve_shared_module( const std::string & module_name )
{
    static constexpr std::string_view bn_lib_prefix = "bn.lib.";
    static constexpr std::string_view lib_prefix = "lib.";
    std::string rest;
    if( module_name.compare( 0, bn_lib_prefix.size(), bn_lib_prefix ) == 0 ) {
        rest = module_name.substr( bn_lib_prefix.size() );
    } else if( module_name.compare( 0, lib_prefix.size(), lib_prefix ) == 0 ) {
        rest = module_name.substr( lib_prefix.size() );
    } else {
        return std::nullopt;
    }
    if( rest.empty() || rest.find( '\0' ) != std::string::npos ) {
        return std::nullopt;
    }
    std::string relative = rest;
    std::replace( relative.begin(), relative.end(), '.',
                  static_cast<char>( fs::path::preferred_separator ) );
    const fs::path relative_path = fs::u8path( relative );
    if( relative_path.is_absolute() || relative_path.has_root_name() ) {
        return std::nullopt;
    }
    std::error_code filesystem_error;
    const fs::path base = fs::canonical(
                              fs::u8path( PATH_INFO::datadir() ) / fs::u8path( "lua" ) /
                              fs::u8path( "lib" ), filesystem_error );
    if( filesystem_error ) {
        return std::nullopt;
    }
    const std::array<fs::path, 2> candidates = {
        base / fs::u8path( relative + ".lua" ),
        base / relative_path / fs::u8path( "init.lua" )
    };
    for( const fs::path &candidate : candidates ) {
        filesystem_error.clear();
        const fs::path canonical_candidate = fs::canonical( candidate, filesystem_error );
        if( !filesystem_error && path_is_within( canonical_candidate, base ) &&
            fs::is_regular_file( canonical_candidate, filesystem_error ) && !filesystem_error ) {
            return canonical_candidate;
        }
    }
    return std::nullopt;
}

mod_source resolve_source( const mod_source &source )
{
    if( source.id.empty() || source.id.size() > 256 ||
        source.id.find( '#' ) != std::string::npos ||
        source.id.find( '\0' ) != std::string::npos ) {
        throw std::runtime_error( "Invalid Lua-first Mod id '" + source.id + "'" );
    }

    std::error_code filesystem_error;
    const fs::path root = fs::canonical( source.root, filesystem_error );
    if( filesystem_error || !fs::is_directory( root, filesystem_error ) || filesystem_error ) {
        throw std::runtime_error( "Cannot resolve Lua-first Mod root for '" + source.id + "'" );
    }
    fs::path entry = fs::canonical( source.entry, filesystem_error );
    if( !source.entry.is_absolute() &&
        ( filesystem_error || !path_is_within( entry, root ) ) ) {
        filesystem_error.clear();
        entry = fs::canonical( root / source.entry, filesystem_error );
    }
    if( filesystem_error || !path_is_within( entry, root ) ) {
        throw std::runtime_error( "Lua-first Mod entry for '" + source.id +
                                  "' escapes its root or cannot be resolved" );
    }
    if( !fs::is_regular_file( entry, filesystem_error ) || filesystem_error ) {
        throw std::runtime_error( "Lua-first Mod entry for '" + source.id +
                                  "' is not a regular file" );
    }
    return { source.id, root, entry };
}

template<typename T>
void set_optional_field( const sol::table &values, const char *key, T &field, bool &was_set )
{
    const sol::object value = values.raw_get<sol::object>( key );
    if( !value.valid() || value.get_type() == sol::type::nil ) {
        return;
    }
    field = value.as<T>();
    was_set = true;
}

std::vector<std::string> bounded_string_array( const sol::table &values,
        const std::string_view field )
{
    constexpr std::size_t maximum_entries = 256;
    const std::size_t count = values.size();
    if( count > maximum_entries ) {
        throw std::runtime_error( "ModDefinition " + std::string( field ) +
                                  " exceed 256 entries" );
    }
    std::size_t observed = 0;
    for( const auto &entry : values ) {
        const sol::object key = entry.first;
        if( !key.is<lua_Integer>() ) {
            throw std::runtime_error(
                "ModDefinition " + std::string( field ) + " must be a dense array" );
        }
        const lua_Integer index = key.as<lua_Integer>();
        if( index < 1 || static_cast<std::uint64_t>( index ) > count ) {
            throw std::runtime_error(
                "ModDefinition " + std::string( field ) + " must be a dense array" );
        }
        ++observed;
    }
    if( observed != count ) {
        throw std::runtime_error(
            "ModDefinition " + std::string( field ) + " must be a dense array" );
    }
    std::vector<std::string> result;
    result.reserve( count );
    for( std::size_t index = 1; index <= count; ++index ) {
        const sol::object entry = values.raw_get<sol::object>( index );
        if( entry.get_type() != sol::type::string ) {
            throw std::runtime_error(
                "ModDefinition " + std::string( field ) + " may only contain strings" );
        }
        result.push_back( entry.as<std::string>() );
    }
    return result;
}

mod_definition make_mod_definition( const sol::table &values )
{
    mod_definition result;
    set_optional_field( values, "id", result.id, result.id_set );
    set_optional_field( values, "name", result.name, result.name_set );
    set_optional_field( values, "version", result.version, result.version_set );
    set_optional_field( values, "entry", result.entry, result.entry_set );
    set_optional_field( values, "description", result.description,
                        result.description_set );
    set_optional_field( values, "category", result.category, result.category_set );
    set_optional_field( values, "core", result.core, result.core_set );
    const sol::object dependencies = values.raw_get<sol::object>( "dependencies" );
    if( dependencies.valid() && dependencies.get_type() != sol::type::nil ) {
        if( dependencies.get_type() != sol::type::table ) {
            throw std::runtime_error(
                "ModDefinition dependencies must be a dense array" );
        }
        result.dependencies = bounded_string_array(
                                  dependencies.as<sol::table>(), "dependencies" );
        result.dependencies_set = true;
    }
    const sol::object authors = values.raw_get<sol::object>( "authors" );
    if( authors.valid() && authors.get_type() != sol::type::nil ) {
        if( authors.get_type() != sol::type::table ) {
            throw std::runtime_error(
                "ModDefinition authors must be a dense array" );
        }
        result.authors = bounded_string_array(
                             authors.as<sol::table>(), "authors" );
        result.authors_set = true;
    }
    return result;
}

void install_mod_definition( sol::table &boyd )
{
    boyd.new_usertype<mod_definition>(
        "_ModDefinitionNative", sol::no_constructor,
        "id", sol::property(
    []( const mod_definition & definition ) {
        return definition.id;
    },
    []( mod_definition & definition, std::string value ) {
        definition.id = std::move( value );
        definition.id_set = true;
    } ),
    "name", sol::property(
    []( const mod_definition & definition ) {
        return definition.name;
    },
    []( mod_definition & definition, std::string value ) {
        definition.name = std::move( value );
        definition.name_set = true;
    } ),
    "version", sol::property(
    []( const mod_definition & definition ) {
        return definition.version;
    },
    []( mod_definition & definition, std::string value ) {
        definition.version = std::move( value );
        definition.version_set = true;
    } ),
    "entry", sol::property(
    []( const mod_definition & definition ) {
        return definition.entry;
    },
    []( mod_definition & definition, std::string value ) {
        definition.entry = std::move( value );
        definition.entry_set = true;
    } ),
    "dependencies", sol::property(
    []( const mod_definition & definition ) {
        return definition.dependencies;
    },
    []( mod_definition & definition, const sol::table & value ) {
        definition.dependencies = bounded_string_array( value, "dependencies" );
        definition.dependencies_set = true;
    } ),
    "authors", sol::property(
    []( const mod_definition & definition ) {
        return definition.authors;
    },
    []( mod_definition & definition, const sol::table & value ) {
        definition.authors = bounded_string_array( value, "authors" );
        definition.authors_set = true;
    } ),
    "description", sol::property(
    []( const mod_definition & definition ) {
        return definition.description;
    },
    []( mod_definition & definition, std::string value ) {
        definition.description = std::move( value );
        definition.description_set = true;
    } ),
    "category", sol::property(
    []( const mod_definition & definition ) {
        return definition.category;
    },
    []( mod_definition & definition, std::string value ) {
        definition.category = std::move( value );
        definition.category_set = true;
    } ),
    "core", sol::property(
    []( const mod_definition & definition ) {
        return definition.core;
    },
    []( mod_definition & definition, bool value ) {
        definition.core = value;
        definition.core_set = true;
    } ) );
    boyd["_ModDefinitionNative"] = sol::lua_nil;
    boyd.set_function( "ModDefinition", []( const sol::table & values ) {
        return make_mod_definition( values );
    } );
}

struct file_execution_result {
    int return_count = 0;
    std::optional<sol::object> first;
};

file_execution_result execute_file( sol::state &lua, const fs::path &path,
                                    const std::string &context )
{
    sol::load_result loaded = lua.load_file( path.generic_u8string(), sol::load_mode::text );
    if( !loaded.valid() ) {
        const sol::error error = loaded;
        throw std::runtime_error( context + " [" + path.generic_u8string() + "]: " + error.what() );
    }
    sol::protected_function script = loaded;
    sol::protected_function_result result = script();
    if( !result.valid() ) {
        const sol::error error = result;
        throw std::runtime_error( context + " [" + path.generic_u8string() + "]: " + error.what() );
    }
    file_execution_result snapshot;
    snapshot.return_count = result.return_count();
    if( snapshot.return_count > 0 ) {
        // protected_function_result owns stack slots that cannot safely cross
        // this helper boundary.  Preserve the first return in the registry.
        snapshot.first = result.get<sol::object>();
    }
    return snapshot;
}

// Engine-only library policy.  Executed once per Mod state before any Mod code
// (including mod.lua metadata) runs.  The chunk receives the debug-introspection
// developer flag and returns a table holding debug.getinfo, which the authoring
// SDK needs but Mod code never sees.
constexpr std::string_view platform_sandbox_source = R"lua(
local expose_debug = ...

-- Base library: no file loading.  load() is forced to text chunks because Lua
-- does not validate precompiled bytecode and a hostile binary chunk can crash
-- or corrupt the interpreter.
local real_load = load
dofile = nil
loadfile = nil
load = function( chunk, chunkname, mode, env )
    if type( mode ) ~= "string" or mode == "" then
        mode = "t"
    else
        mode = mode:gsub( "b", "" )
        if mode == "" then
            mode = "t"
        end
    end
    return real_load( chunk, chunkname, mode, env )
end

-- os: keep clocks only.  No process, filesystem, environment or locale access.
if type( os ) == "table" then
    os.execute = nil
    os.remove = nil
    os.rename = nil
    os.tmpname = nil
    os.exit = nil
    os.getenv = nil
    os.setlocale = nil
end

-- package: no filesystem search, no native library loading.  The loader
-- installs the Mod-local Lua searcher as the only remaining searcher.
if type( package ) == "table" then
    package.path = ""
    package.cpath = ""
    package.loadlib = nil
    package.searchpath = nil
    package.searchers = {}
    package.preload = {}
end

-- debug: the SDK's source-location helper survives privately.  The introspection
-- helpers are a sandbox escape, so they are exposed to Mod code only when the
-- developer option is enabled.
local sdk_debug = {}
if type( debug ) == "table" then
    sdk_debug.getinfo = debug.getinfo
    local restricted = nil
    if expose_debug then
        restricted = {
            getupvalue = debug.getupvalue,
            setupvalue = debug.setupvalue,
            setmetatable = debug.setmetatable,
        }
    end
    debug = nil
    _G.debug = restricted
    package.loaded.debug = restricted
end

return sdk_debug
)lua";

void initialize_state( sol::state &lua, const fs::path &requested_root,
                       const std::shared_ptr<runtime> &platform = nullptr )
{
    // Mods are Lua-only executable content.  This state exposes only the
    // libraries a Mod needs and none of the process-level escape hatches (io,
    // os process/file access, native module loading).  State ownership is still
    // not a process sandbox: the Platform does not promise crash containment or
    // protection from a native engine defect, only that the Lua API surface has
    // no route to the host filesystem, processes or network.
    lua.open_libraries( sol::lib::base, sol::lib::package, sol::lib::coroutine,
                        sol::lib::table, sol::lib::string, sol::lib::math,
                        sol::lib::utf8, sol::lib::os, sol::lib::debug );

    std::error_code filesystem_error;
    const fs::path root = fs::canonical( requested_root, filesystem_error );
    if( filesystem_error || !fs::is_directory( root, filesystem_error ) || filesystem_error ) {
        throw std::runtime_error( "Cannot resolve Lua-first Mod root '" +
                                  requested_root.generic_u8string() + "'" );
    }

    // Enforce the library policy before any Mod code runs.  debug.getupvalue,
    // debug.setupvalue and debug.setmetatable are a sandbox escape, so they are
    // exposed only when the developer option is enabled.
    const bool expose_debug_introspection =
        has_option( "LUA_PLATFORM_DEBUG_INTROSPECTION" ) &&
        get_option<bool>( "LUA_PLATFORM_DEBUG_INTROSPECTION" );
    sol::table sdk_debug = lua.create_table();
    {
        sol::load_result sandbox = lua.load( std::string( platform_sandbox_source ),
                                             "boyd.sandbox" );
        if( !sandbox.valid() ) {
            const sol::error error = sandbox;
            throw std::runtime_error(
                std::string( "Lua-first Platform sandbox failed to load: " ) +
                error.what() );
        }
        sol::protected_function sandbox_function = sandbox;
        const sol::protected_function_result sandbox_result =
            sandbox_function( expose_debug_introspection );
        if( !sandbox_result.valid() ) {
            const sol::error error = sandbox_result;
            throw std::runtime_error(
                std::string( "Lua-first Platform sandbox failed: " ) + error.what() );
        }
        sol::object value = sandbox_result.get<sol::object>();
        if( value.is<sol::table>() ) {
            sdk_debug = value.as<sol::table>();
        }
    }

    sol::table boyd = lua.create_table();
    boyd["platform_version"] = platform_version;
    install_mod_definition( boyd );
    if( platform ) {
        install_runtime_api( platform, lua, boyd );
    }

    sol::table package = lua["package"];
    sol::table loaded = package["loaded"];
    loaded["boyd"] = boyd;

    // Install the authoring sugar once per Mod state.  It only uses the public
    // API, so a failure here is a platform bug and must abort state creation.
    if( platform ) {
        sol::load_result sdk = lua.load( std::string( boyd_sdk_source ), "boyd.sdk" );
        if( !sdk.valid() ) {
            const sol::error error = sdk;
            throw std::runtime_error( std::string( "Lua-first Platform SDK failed to load: " ) +
                                      error.what() );
        }
        sol::protected_function sdk_function = sdk;
        const sol::protected_function_result sdk_result = sdk_function( boyd, sdk_debug );
        if( !sdk_result.valid() ) {
            const sol::error error = sdk_result;
            throw std::runtime_error( std::string( "Lua-first Platform SDK failed: " ) +
                                      error.what() );
        }
    }

    // Cataclysm-BN compatibility globals (game/gapi/gdebug/coords/enums),
    // default-on.  The shim only uses the public API, so a failure here is a
    // platform bug and must abort state creation.
    if( platform ) {
        sol::load_result compat = lua.load( std::string( boyd_bn_compat_source ),
                                            "boyd.bn_compat" );
        if( !compat.valid() ) {
            const sol::error error = compat;
            throw std::runtime_error(
                std::string( "Lua-first BN compatibility shim failed to load: " ) +
                error.what() );
        }
        sol::protected_function compat_function = compat;
        const sol::protected_function_result compat_result =
            compat_function( boyd, platform->mod_id );
        if( !compat_result.valid() ) {
            const sol::error error = compat_result;
            throw std::runtime_error(
                std::string( "Lua-first BN compatibility shim failed: " ) +
                error.what() );
        }
    }

    // The sandbox chunk emptied package.searchers.  Install the Mod-local
    // searcher as the only loader: it resolves Lua modules under the Mod root
    // and the shared lib directory.  There is no native or external searcher.
    sol::table searchers = package["searchers"];
    searchers.set_function( 1, [&lua, root]( const std::string & module_name ) {
        sol::variadic_results result;
        std::optional<fs::path> path = resolve_local_module( root, module_name );
        if( !path ) {
            path = resolve_shared_module( module_name );
        }
        if( !path ) {
            // Match the standard Lua searcher diagnostic prefix.
            // NOLINTNEXTLINE(cata-text-style)
            result.push_back( sol::make_object( lua, "\n\tno Mod-local module '" + module_name + "'" ) );
            return result;
        }
        sol::load_result loaded_file = lua.load_file( path->generic_u8string(),
                                          sol::load_mode::text );
        if( !loaded_file.valid() ) {
            const sol::error error = loaded_file;
            throw std::runtime_error( path->generic_u8string() + ": " + error.what() );
        }
        result.push_back( loaded_file.get<sol::function>() );
        result.push_back( sol::make_object( lua, path->generic_u8string() ) );
        return result;
    } );

    // Lua-owned upvalues keep the original require and Platform table alive
    // without retaining a C++ sol::reference inside a state-owned closure.
    sol::load_result wrapper = lua.load( R"lua(
return function(original_require, platform)
    return function(name)
        if name == "boyd" then
            return platform
        end
        return original_require(name)
    end
end
)lua" );
    if( !wrapper.valid() ) {
        const sol::error error = wrapper;
        throw std::runtime_error( error.what() );
    }
    sol::protected_function factory = wrapper;
    sol::protected_function_result factory_result = factory();
    if( !factory_result.valid() ) {
        const sol::error error = factory_result;
        throw std::runtime_error( error.what() );
    }
    sol::protected_function bind = factory_result.get<sol::protected_function>();
    sol::protected_function_result bound = bind( lua["require"], boyd );
    if( !bound.valid() ) {
        const sol::error error = bound;
        throw std::runtime_error( error.what() );
    }
    lua["require"] = bound.get<sol::function>();
}

runtime_state load_source( const mod_source &source )
{
    const mod_source resolved = resolve_source( source );
    DebugLog( D_WARNING, D_MAIN )
            << "Executing Lua-first Platform Mod entry in the Lua-only state policy "
            << "(no host filesystem, process or network access): "
            << resolved.entry.generic_u8string();
    runtime_state result;
    result.id = resolved.id;
    result.root = resolved.root;
    result.entry = resolved.entry;
    result.lua = std::make_unique<sol::state>();
    result.platform = make_runtime( resolved.id, generation_counter + 1,
                                    *result.lua, resolved.root );
    initialize_state( *result.lua, resolved.root, result.platform );
    {
        entry_runtime_scope entry_scope( *result.platform );
        // Cataclysm-BN compatibility: an optional preload.lua runs before the
        // entry and an optional finalize.lua after it, in the same state and
        // content transaction.  main.lua (or the mod.lua entry override) stays
        // the required entry point.
        const auto run_optional_stage = [&]( const char *file_name, const char *stage ) {
            std::error_code stage_error;
            const fs::path stage_path = resolved.root / fs::u8path( file_name );
            if( fs::is_regular_file( stage_path, stage_error ) && !stage_error ) {
                execute_file( *result.lua, stage_path,
                              "Lua-first Mod '" + resolved.id + "' " + stage );
            }
        };
        run_optional_stage( "preload.lua", "preload" );
        execute_file( *result.lua, resolved.entry, "Lua-first Mod '" + resolved.id + "' entry" );
        run_optional_stage( "finalize.lua", "finalize" );
        // The SDK stages mod:<builder>() handles during the entry and adds them
        // once the entry has finished configuring them.  The state-owned boyd
        // table is reachable through package.loaded, never as a global.
        sol::table package_table = ( *result.lua )["package"];
        sol::object loaded_object = package_table["loaded"];
        if( loaded_object.is<sol::table>() ) {
            sol::object boyd_object = loaded_object.as<sol::table>()["boyd"];
            if( boyd_object.is<sol::table>() ) {
                sol::object flush = boyd_object.as<sol::table>()["__sdk_flush"];
                if( flush.get_type() == sol::type::function ) {
                    // Must stay a protected call: sol::function is an unsafe
                    // lua_call in Release builds, which would lose the Lua
                    // traceback and unwind the stack through the panic handler.
                    const sol::protected_function_result flush_result =
                        flush.as<sol::protected_function>()();
                    if( !flush_result.valid() ) {
                        const sol::error error = flush_result;
                        throw std::runtime_error(
                            std::string( "Lua-first Platform SDK flush failed: " ) +
                            error.what() );
                    }
                }
            }
        }
    }
    return result;
}

} // namespace

bool read_mod_definition( const fs::path &root, mod_definition &result, std::string &error )
{
    try {
        std::error_code filesystem_error;
        const fs::path canonical_root = fs::canonical( root, filesystem_error );
        if( filesystem_error || !fs::is_directory( canonical_root, filesystem_error ) ||
            filesystem_error ) {
            throw std::runtime_error( "Cannot resolve Lua-first Mod root '" +
                                      root.generic_u8string() + "'" );
        }
        const fs::path path = fs::canonical( canonical_root / fs::u8path( "mod.lua" ), filesystem_error );
        if( filesystem_error || !path_is_within( path, canonical_root ) ||
            !fs::is_regular_file( path, filesystem_error ) || filesystem_error ) {
            throw std::runtime_error( "Lua-first mod.lua escapes its Mod root or is not a regular file" );
        }
        DebugLog( D_WARNING, D_MAIN )
                << "Executing Lua-first Platform Mod metadata in the Lua-only state policy "
                << "(no host filesystem, process or network access): "
                << path.generic_u8string();
        sol::state lua;
        initialize_state( lua, canonical_root );
        const file_execution_result execution = execute_file( lua, path, "Lua-first Mod metadata" );
        if( execution.return_count != 1 ) {
            error = "Lua-first Mod metadata [" + path.generic_u8string() +
                    "]: expected exactly one boyd.ModDefinition return value; "
                    // Lua source syntax uses three literal dots.
                    // NOLINTNEXTLINE(cata-text-style)
                    "use return (require(...)) when forwarding a metadata module";
            return false;
        }
        const sol::object &value = *execution.first;
        if( !value.is<mod_definition>() ) {
            error = "Lua-first Mod metadata [" + path.generic_u8string() +
                    "]: expected a native boyd.ModDefinition return value";
            return false;
        }
        result = value.as<mod_definition>();
        error.clear();
        return true;
    } catch( const std::exception &exception ) {
        error = exception.what();
        return false;
    }
}

bool prepare_mods( const std::vector<mod_source> &sources, std::string &error )
{
    discard_prepared_mods();
    // Entries re-register their native hooks; drop the previous generation so
    // the worker-thread dispatch gate reflects only the candidate.
    reset_native_hook_subscriptions();
    // Rebuild the shared definition index against the content the entries will
    // observe instead of reusing a possibly stale snapshot.
    reset_script_registry_catalog();
    std::vector<runtime_state> candidate;
    candidate.reserve( sources.size() );
    try {
        if( generation_counter == std::numeric_limits<std::size_t>::max() ) {
            throw std::runtime_error( "Lua-first Platform generation space is exhausted" );
        }
        std::set<std::string> seen_ids;
        for( const mod_source &source : sources ) {
            if( !seen_ids.insert( source.id ).second ) {
                throw std::runtime_error( "Duplicate Lua-first Mod id '" + source.id + "'" );
            }
            candidate.push_back( load_source( source ) );
            if( !validate_runtime( candidate.back().platform, false, error ) ) {
                throw std::runtime_error( error );
            }
        }
    } catch( const std::exception &exception ) {
        error = exception.what();
        // Retire handles, tilesets, and staged content for the partially loaded
        // candidates instead of relying on raw destruction.
        for( auto it = candidate.rbegin(); it != candidate.rend(); ++it ) {
            discard_runtime( it->platform );
        }
        candidate.clear();
        return false;
    }
    prepared_states = std::move( candidate );
    candidate_is_prepared = true;
    candidate_content_is_applied = false;
    candidate_content_is_finalized = false;
    error.clear();
    return true;
}

bool apply_prepared_content( std::string &error )
{
    if( !candidate_is_prepared ) {
        error = "No Lua-first Platform candidate is prepared";
        return false;
    }
    if( candidate_content_is_applied ) {
        error.clear();
        return true;
    }
    // JSON items may still be waiting for parents declared later in the files.
    // Resolve native inheritance before any Lua transaction takes its snapshots;
    // leave abstract parents and unresolved dependencies for finalization.
    item_controller->get_generic_factory().resolve_deferred();
    std::vector<std::shared_ptr<runtime>> applied;
    for( runtime_state &state : prepared_states ) {
        if( !validate_runtime( state.platform, true, error ) ) {
            if( error.empty() ) {
                error = "Lua-first Platform candidate failed engine-state validation "
                        "without a diagnostic";
            }
            for( auto it = applied.rbegin(); it != applied.rend(); ++it ) {
                rollback_runtime_content( *it );
            }
            return false;
        }
        if( !apply_runtime_content( state.platform, error ) ) {
            if( error.empty() ) {
                error = "Lua-first Platform candidate failed content application "
                        "without a diagnostic";
            }
            for( auto it = applied.rbegin(); it != applied.rend(); ++it ) {
                rollback_runtime_content( *it );
            }
            return false;
        }
        applied.push_back( state.platform );
    }
    candidate_content_is_applied = true;
    candidate_content_is_finalized = false;
    error.clear();
    return true;
}

bool validate_finalized_prepared_content( std::string &error )
{
    if( !candidate_is_prepared || !candidate_content_is_applied ) {
        error = "No applied Lua-first Platform candidate is prepared";
        return false;
    }
    for( const runtime_state &state : prepared_states ) {
        if( !validate_finalized_runtime_content( state.platform, error ) ) {
            return false;
        }
    }
    candidate_content_is_finalized = true;
    error.clear();
    return true;
}

void commit_prepared_mods()
{
    if( !candidate_is_prepared ) {
        return;
    }
    if( !candidate_content_is_applied ) {
        std::string error;
        if( !apply_prepared_content( error ) ) {
            DebugLog( D_ERROR, D_MAIN ) << "Cannot commit Lua-first Platform candidate: " << error;
            discard_prepared_mods();
            return;
        }
    }
    if( !candidate_content_is_finalized ) {
        DebugLog( D_ERROR, D_MAIN )
                << "Cannot commit Lua-first Platform candidate before global finalization validation";
        discard_prepared_mods();
        return;
    }
    clear_active_runtimes();
    for( const runtime_state &state : prepared_states ) {
        commit_runtime( state.platform );
    }
    active_states = std::move( prepared_states );
    std::vector<std::shared_ptr<runtime>> active;
    active.reserve( active_states.size() );
    for( const runtime_state &state : active_states ) {
        active.push_back( state.platform );
    }
    set_active_runtimes( active );
    ++generation_counter;
    // Content just changed; the shared registry index must reflect it.
    reset_script_registry_catalog();
    prepared_states.clear();
    candidate_is_prepared = false;
    candidate_content_is_applied = false;
    candidate_content_is_finalized = false;
}

void discard_prepared_mods()
{
    for( auto it = prepared_states.rbegin(); it != prepared_states.rend(); ++it ) {
        discard_runtime( it->platform );
    }
    prepared_states.clear();
    candidate_is_prepared = false;
    candidate_content_is_applied = false;
    candidate_content_is_finalized = false;
}

bool validate_mods( const std::vector<mod_source> &sources, std::string &error )
{
    const bool valid = prepare_mods( sources, error );
    discard_prepared_mods();
    return valid;
}

void shutdown()
{
    discard_prepared_mods();
    clear_active_runtimes();
    active_states.clear();
    reset_native_hook_subscriptions();
    reset_script_registry_catalog();
}

std::vector<std::string> loaded_mod_ids()
{
    std::vector<std::string> result;
    result.reserve( active_states.size() );
    std::transform( active_states.begin(), active_states.end(), std::back_inserter( result ),
    []( const runtime_state & state ) {
        return state.id;
    } );
    return result;
}

bool has_primary_mapgen_for( const std::string_view terrain_id )
{
    const std::vector<runtime_state> &states = candidate_is_prepared ?
            prepared_states : active_states;
    return std::any_of( states.begin(), states.end(),
    [terrain_id]( const runtime_state & state ) {
        return runtime_has_primary_mapgen_for( state.platform, terrain_id );
    } );
}

std::string prepared_content_fingerprint()
{
    std::ostringstream joined;
    for( const runtime_state &state : prepared_states ) {
        joined << state.id.size() << ':' << state.id << ':'
               << runtime_fingerprint( state.platform ) << ';';
    }
    return joined.str();
}

bool reload_active_mods( std::string &error )
{
    if( script_reload_in_progress ) {
        error = "Lua script reload is already in progress; retry after it returns";
        return false;
    }
    if( active_states.empty() ) {
        error.clear();
        return true;
    }

    std::ostringstream active_fingerprint;
    std::vector<mod_source> sources;
    sources.reserve( active_states.size() );
    for( const runtime_state &state : active_states ) {
        lua_Debug frame;
        if( lua_getstack( state.lua->lua_state(), 0, &frame ) != 0 ) {
            error = "Lua code is still executing for Mod '" + state.id +
                    "'; retry script reload after it returns";
            return false;
        }
        active_fingerprint << state.id.size() << ':' << state.id << ':'
                           << runtime_fingerprint( state.platform ) << ';';
        sources.push_back( { state.id, state.root, state.entry } );
    }

    // Candidate entry scripts and replacement lifecycle callbacks can enter
    // native code. In particular, new world_ready callbacks execute before
    // prepared_states becomes active_states, so the old stack check is not
    // sufficient to protect the transaction from a nested reload.
    const restore_on_out_of_scope<bool> restore_reload_flag( script_reload_in_progress );
    script_reload_in_progress = true;
    if( !prepare_mods( sources, error ) ) {
        return false;
    }
    if( prepared_content_fingerprint() != active_fingerprint.str() ) {
        discard_prepared_mods();
        error = "requires_full_data_reload: Lua-first static content changed";
        return false;
    }

    // Structural validation already ran in prepare_mods.  Engine-state
    // validation must NOT run here: the fingerprint above proves the static
    // content is byte-identical to the active generation, whose engine-state
    // gate already passed, and the previous generation's definitions are still
    // applied, so a fresh engine-state pass would falsely report every `add`
    // as "would overwrite existing".
    for( const runtime_state &state : prepared_states ) {
        if( !validate_runtime( state.platform, false, error ) ) {
            discard_prepared_mods();
            return false;
        }
    }

    std::vector<std::shared_ptr<runtime>> replacement;
    replacement.reserve( prepared_states.size() );
    for( const runtime_state &state : prepared_states ) {
        seal_runtime_content( state.platform );
        replacement.push_back( state.platform );
    }
    hot_swap_active_runtimes( replacement );
    active_states = std::move( prepared_states );
    ++generation_counter;
    prepared_states.clear();
    candidate_is_prepared = false;
    candidate_content_is_applied = false;
    candidate_content_is_finalized = false;
    error.clear();
    return true;
}

namespace
{
std::string console_string( const char *text, const std::size_t size )
{
    // Bound presentation only, without restricting script execution or values.
    int remaining = static_cast<int>( std::min<std::size_t>( size, 1024 ) );
    std::string result = "\"";
    while( remaining > 0 ) {
        const std::uint32_t ch = UTF8_getch( &text, &remaining );
        if( ch == '\\' || ch == '"' ) {
            result += '\\';
            result += static_cast<char>( ch );
        } else if( ch < 32 || ch == 127 ) {
            constexpr char hex[] = "0123456789abcdef";
            result += "\\x";
            result += hex[ch >> 4];
            result += hex[ch & 15];
        } else {
            result += utf32_to_utf8( ch );
        }
    }
    result += '"';
    if( size > 1024 ) {
        result += " [truncated]";
    }
    return result;
}

std::string console_value( lua_State *lua, const int index, const bool expand_table )
{
    const int type = lua_type( lua, index );
    if( type == LUA_TSTRING ) {
        std::size_t size = 0;
        const char *text = lua_tolstring( lua, index, &size );
        return console_string( text, size );
    }
    if( type == LUA_TNUMBER ) {
        // Do not convert a live lua_next numeric key into a string on the stack.
        if( lua_isinteger( lua, index ) ) {
            return std::to_string( lua_tointeger( lua, index ) );
        }
        std::ostringstream number;
        number << std::setprecision( std::numeric_limits<lua_Number>::max_digits10 ) <<
               lua_tonumber( lua, index );
        return number.str();
    }
    if( type == LUA_TBOOLEAN ) {
        return lua_toboolean( lua, index ) ? "true" : "false";
    }
    if( type == LUA_TNIL ) {
        return "nil";
    }
    if( type == LUA_TTABLE && expand_table ) {
        if( !lua_checkstack( lua, 2 ) ) {
            return "<table: insufficient stack space>";
        }
        const int top = lua_gettop( lua );
        const on_out_of_scope restore_stack( [lua, top]() {
            lua_settop( lua, top );
        } );
        const int table = lua_absindex( lua, index );
        int count = 0;
        std::string result = "{";
        lua_pushnil( lua );
        while( lua_next( lua, table ) != 0 ) {
            if( count == 20 ) {
                result += "\n  [remaining fields omitted]";
                break;
            }
            result += "\n  [" + console_value( lua, -2, false ) + "] = " +
                      console_value( lua, -1, false );
            ++count;
            lua_pop( lua, 1 );
        }
        return result + ( count == 0 ? "}" : "\n}" );
    }
    return std::string( "<" ) + lua_typename( lua, type ) + ">";
}
} // namespace

bool execute_console( const std::string &mod_id, const std::string &source,
                      std::string &output, std::string &error )
{
    output.clear();
    error.clear();
    if( script_reload_in_progress ) {
        error = "Lua script reload is in progress; retry after it returns";
        return false;
    }
    const auto found = std::find_if( active_states.begin(), active_states.end(),
    [&mod_id]( const runtime_state & state ) {
        return state.id == mod_id;
    } );
    if( found == active_states.end() ) {
        error = "No active Lua Mod named '" + mod_id + "'";
        return false;
    }
    lua_State *const lua = found->lua->lua_state();
    lua_Debug frame;
    if( lua_getstack( lua, 0, &frame ) != 0 ) {
        error = "Lua code is still executing for Mod '" + mod_id + "'";
        return false;
    }
    try {
        // The explicit console invocation is a runtime callback. Keep the
        // existing world-ready, owner, handle and domain mutation checks.
        const detail::callback_scope callback( *found->platform );
        const sol::protected_function_result result = found->lua->safe_script(
                source, sol::script_pass_on_error, "=boyd console: " + mod_id, sol::load_mode::text );
        if( !result.valid() ) {
            const sol::error script_error = result;
            error = "Lua console [" + mod_id + "]: " + script_error.what();
            return false;
        }
        const int shown = std::min( result.return_count(), 16 );
        for( int i = 0; i < shown; ++i ) {
            const int index = result.stack_index() + i;
            if( i != 0 ) {
                output += '\n';
            }
            output += console_value( lua, index, true );
        }
        if( result.return_count() == 0 ) {
            output = "Completed (no return values)";
        } else if( result.return_count() > shown ) {
            output += "\n[remaining return values omitted]";
        }
        return true;
    } catch( const std::exception &exception ) {
        error = "Lua console [" + mod_id + "]: " + exception.what();
        return false;
    }
}

void on_world_ready( bool new_game )
{
    runtime_world_ready( new_game );
}

void before_save()
{
    runtime_before_save();
}

bool save_persistent_state( std::string &error )
{
    return runtime_save( error );
}

void after_save( bool success, std::string_view error )
{
    runtime_after_save( success, error );
}

void on_turn()
{
    runtime_process_tasks();
    // Replay observe hooks queued by worker threads before the debug summary so
    // their dispatch counts are included in this turn's report.
    pump_deferred_native_hooks();
    // Emit one aggregated dispatch summary per turn instead of one log line per
    // firing, so LUA_PLATFORM_DEBUG stays useful without per-call I/O.
    debug_dispatch_flush();
}

} // namespace cata::lua_platform

#else // CATA_ENABLE_LUA_PLATFORM

namespace cata::lua_platform
{

namespace
{

constexpr const char *disabled_error = "Lua-first Platform is not enabled in this build";

} // namespace

bool read_mod_definition( const std::filesystem::path &, mod_definition &, std::string &error )
{
    error = disabled_error;
    return false;
}

bool prepare_mods( const std::vector<mod_source> &sources, std::string &error )
{
    if( sources.empty() ) {
        error.clear();
        return true;
    }
    error = disabled_error;
    return false;
}

bool apply_prepared_content( std::string &error )
{
    error.clear();
    return true;
}

bool validate_finalized_prepared_content( std::string &error )
{
    error.clear();
    return true;
}

void commit_prepared_mods()
{
}

void discard_prepared_mods()
{
}

bool validate_mods( const std::vector<mod_source> &sources, std::string &error )
{
    return prepare_mods( sources, error );
}

void shutdown()
{
}

std::vector<std::string> loaded_mod_ids()
{
    return {};
}

bool has_primary_mapgen_for( std::string_view )
{
    return false;
}

std::string prepared_content_fingerprint()
{
    return {};
}

bool reload_active_mods( std::string &error )
{
    error.clear();
    return true;
}

bool execute_console( const std::string &, const std::string &,
                      std::string &output, std::string &error )
{
    output.clear();
    error = disabled_error;
    return false;
}

void on_world_ready( bool )
{
}

void before_save()
{
}

bool save_persistent_state( std::string &error )
{
    error.clear();
    return true;
}

void after_save( bool, std::string_view )
{
}

void on_turn()
{
}

} // namespace cata::lua_platform

#endif // CATA_ENABLE_LUA_PLATFORM
