#pragma once
#ifndef CATA_SRC_AI_PROFILE_H
#define CATA_SRC_AI_PROFILE_H

#include <cstdint>
#include <optional>
#include <string_view>

#include "perf.h"

/**
 * Lightweight, opt-in instrumentation for AI (monster/NPC) and map processing.
 *
 * Enabled with the "AI_PROFILE_TIMERS" debug option.  While enabled, named
 * cata_timer scopes and integer counters are accumulated and
 * ai_profile::dump_and_reset() writes them to config/debug.log.  When disabled,
 * every helper is a cheap branch on a cached flag, so normal play is unaffected.
 */
namespace ai_profile
{

/// Cached state of the AI_PROFILE_TIMERS option, refreshed once per game turn.
extern bool enabled_flag;

inline bool enabled()
{
    return enabled_flag;
}

void set_enabled( bool state );

/// Adds @p amount to a named counter.  Only called when enabled.
void count_impl( std::string_view name, std::int64_t amount );

inline void count( std::string_view name, std::int64_t amount = 1 )
{
    if( enabled() ) {
        count_impl( name, amount );
    }
}

/// Writes all accumulated timers and counters to the debug log, then clears them.
void dump_and_reset();

/**
 * RAII timing scope.  Only records when profiling is enabled.
 * Prefer the AI_PROF_SCOPE macro over constructing this directly.
 */
class timer
{
    public:
        explicit timer( std::string_view name ) {
            if( enabled() ) {
                t.emplace( name );
            }
        }
    private:
        std::optional<cata_timer> t;
};

/**
 * RAII counter accumulator.  Increment with ++; the running total is added to the
 * named counter on destruction.  Keeps hot loops free of per-iteration branches.
 */
class counting_accumulator
{
    public:
        explicit counting_accumulator( std::string_view name ) : name_( name ) {}
        void operator++() {
            ++value_;
        }
        ~counting_accumulator() {
            if( value_ > 0 ) {
                count( name_, value_ );
            }
        }
    private:
        std::string_view name_;
        std::int64_t value_ = 0;
};

} // namespace ai_profile

#define AI_PROF_CONCAT2( a, b ) a##b
#define AI_PROF_CONCAT( a, b ) AI_PROF_CONCAT2( a, b )
#define AI_PROF_SCOPE( name ) ai_profile::timer AI_PROF_CONCAT( ai_prof_timer_, __LINE__ )( name )

#endif // CATA_SRC_AI_PROFILE_H
