#pragma once
#ifndef CATA_SRC_VEHICLE_PALETTE_H
#define CATA_SRC_VEHICLE_PALETTE_H

// NOTE: The full JSON-loaded vehicle color palette subsystem is intentionally
// dropped from the BOYD port.  This is the minimal BOYD-side declaration surface
// required by the Lua-first Platform runtime, which registers palettes
// transactionally and stores them in a small native registry.  JSON loading and
// the per-part rendering hooks are not part of this build.

#include <map>
#include <string>
#include <vector>

#include "hsv_color.h"
#include "type_id.h"
#include "weighted_list.h"

namespace cata::lua_platform
{
class content_transaction;
namespace detail
{
const VehiclePalette *vehicle_color_palette_registry_find( const vpalette_id &id );
void vehicle_color_palette_registry_set( const VehiclePalette &value );
void vehicle_color_palette_registry_erase( const vpalette_id &id );
} // namespace detail
} // namespace cata::lua_platform

class VehiclePalette
{
    public:
        VehiclePalette() = default;

    private:
        friend class cata::lua_platform::content_transaction;
        friend const VehiclePalette *cata::lua_platform::detail::vehicle_color_palette_registry_find(
            const vpalette_id &id );
        friend void cata::lua_platform::detail::vehicle_color_palette_registry_set(
            const VehiclePalette &value );
        friend void cata::lua_platform::detail::vehicle_color_palette_registry_erase(
            const vpalette_id &id );
        vpalette_id id;
        std::vector<weighted_int_list<std::string>> colors;
        std::map<std::string, int> fuzzy_color_match;
};

#endif // CATA_SRC_VEHICLE_PALETTE_H
