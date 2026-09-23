#pragma once
#ifndef CATA_SRC_LUA_PLATFORM_REGISTRY_H
#define CATA_SRC_LUA_PLATFORM_REGISTRY_H

#include <functional>

#include "lua_platform_sol.h"

namespace cata::lua_platform
{

// Install bounded, detached snapshots of immutable game definition registries
// below boyd.services.registry. The Lua side never receives a pointer, userdata,
// or mutable game object, and no global registry table is created.
void install_registry_api(
    sol::state &lua, sol::table &services,
    std::function<void()> require_read,
    std::function<void()> require_typed_read );

// Drop the process-wide definition index so the next registry query rebuilds it
// against the newly committed content.  Call on content commit, hot reload, and
// shutdown.  Enabled builds only; the disabled build has no registry API.
void reset_script_registry_catalog();

} // namespace cata::lua_platform

#endif // CATA_SRC_LUA_PLATFORM_REGISTRY_H
