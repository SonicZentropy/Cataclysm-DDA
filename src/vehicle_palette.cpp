#include "vehicle_palette.h"
#include "lua_platform_content.h"

// Minimal dropped-feature stub: see vehicle_palette.h.  Only the native
// registry used by the Lua-first Platform runtime is provided; JSON loading and
// per-part color application are intentionally absent.

template<>
const string_id<VehiclePalette> &string_id<VehiclePalette>::NULL_ID()
{
    static string_id<VehiclePalette> id = string_id<VehiclePalette>( "" );
    return id;
}

namespace
{

std::map<vpalette_id, VehiclePalette> &vehicle_color_palette_registry()
{
    static std::map<vpalette_id, VehiclePalette> registry;
    return registry;
}

} // namespace

namespace cata::lua_platform::detail
{

const VehiclePalette *vehicle_color_palette_registry_find( const vpalette_id &id )
{
    const auto iter = vehicle_color_palette_registry().find( id );
    return iter == vehicle_color_palette_registry().end() ? nullptr : &iter->second;
}

void vehicle_color_palette_registry_set( const VehiclePalette &value )
{
    vehicle_color_palette_registry()[value.id] = value;
}

void vehicle_color_palette_registry_erase( const vpalette_id &id )
{
    vehicle_color_palette_registry().erase( id );
}

} // namespace cata::lua_platform::detail
