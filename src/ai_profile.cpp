#include "ai_profile.h"

#include <functional>
#include <map>
#include <string>

#include "debug.h"

bool ai_profile::enabled_flag = false;

namespace
{
std::map<std::string, std::int64_t, std::less<>> &counters()
{
    static std::map<std::string, std::int64_t, std::less<>> map;
    return map;
}
} // namespace

void ai_profile::set_enabled( bool state )
{
    enabled_flag = state;
}

void ai_profile::count_impl( std::string_view name, std::int64_t amount )
{
    counters()[std::string( name )] += amount;
}

void ai_profile::dump_and_reset()
{
    if( !enabled_flag ) {
        return;
    }
    DebugLog( D_WARNING, D_MAIN ) << "=== AI profile (in-game hour) ===";
    cata_timer::print_stats();
    for( const auto &[name, value] : counters() ) {
        DebugLog( D_WARNING, D_MAIN ) << "counter " << name << ": " << value;
    }
    DebugLog( D_WARNING, D_MAIN ) << "=== end AI profile ===";
    // Safe here: do_turn calls this between phases, with no scope still alive.
    cata_timer::reset();
    counters().clear();
}
