#pragma once

#include <algorithm>
#include <vector>

#include "calendar.h"
#include "field.h"
#include "field_type.h"

/// Some liquid puddles need to spawn a self-sustaining secondary field rather
/// than a one-turn spark, otherwise connected spills do not reliably propagate
/// the effect onward.
inline int fuel_field_fire_intensity( const int fuel_intensity )
{
    static const field_type_str_id fd_fire_field( "fd_fire" );
    if( fuel_intensity <= 0 ) {
        return 1;
    }
    return std::min( fd_fire_field.obj().get_max_intensity(), std::max( 2, fuel_intensity ) );
}

inline time_duration fuel_field_fire_age( const int fuel_intensity )
{
    if( fuel_intensity <= 0 ) {
        return 10_minutes;
    }
    return -10_minutes * fuel_intensity;
}

struct flammable_field_data {
    std::vector<field_type_id> types;
    int intensity = 0;
};

/// Snapshot combustible fields before callers remove them.
inline flammable_field_data flammable_fields( const field &fields )
{
    flammable_field_data result;
    for( const auto &entry : fields ) {
        if( entry.first.obj().flammable && entry.second.get_field_intensity() > 0 ) {
            result.types.push_back( entry.first );
            result.intensity = std::max( result.intensity, entry.second.get_field_intensity() );
        }
    }
    return result;
}
