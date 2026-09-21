#include "explosion_light.h"

#include "generic_factory.h"

// Minimal dropped-feature stub: see explosion_light.h.  The Lua-first Platform
// runtime inserts already-validated definitions directly through the generic
// factory, so JSON loading and renderer-facing helpers are intentionally absent.

void explosion_light::load( const JsonObject &, std::string_view )
{
}

void explosion_light::check() const
{
}

generic_factory<explosion_light> &get_all_explosion_lights()
{
    static generic_factory<explosion_light> all_explosion_lights( "explosion lights" );
    return all_explosion_lights;
}

/** @relates string_id */
template<>
bool explosion_light_str_id::is_valid() const
{
    return get_all_explosion_lights().is_valid( *this );
}

/** @relates string_id */
template<>
const explosion_light &explosion_light_str_id::obj() const
{
    return get_all_explosion_lights().obj( *this );
}
