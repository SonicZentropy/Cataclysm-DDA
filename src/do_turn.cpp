#include "do_turn.h"

#if defined(__EMSCRIPTEN__)
#include <emscripten.h>
#endif

#include <algorithm>
#include <array>
#include <chrono>
#include <map>
#include <memory>
#include <optional>
#include <ostream>
#include <ratio>
#include <set>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

#include "action.h"
#include "activity_type.h"
#include "ai_profile.h"
#include "avatar.h"
#include "bionics.h"
#include "cached_options.h"
#include "calendar.h"
#ifdef TILES
#include "cata_imgui.h"
#endif
#include "cata_variant.h"
#include "craft_reservation.h"
#include "clzones.h"
#include "coordinates.h"
#include "debug.h"
#include "debug_capture.h"
#include "enums.h"
#include "event.h"
#include "event_bus.h"
#include "explosion.h"
#include "field.h"
#include "game.h"
#include "game_constants.h"
#include "gamemode.h"
#include "help.h"
#include "input.h"
#include "input_context.h"
#include "item_wakeup.h"
#include "lua_platform_hooks.h"
#include "lua_platform_loader.h"
#include "magic_enchantment.h"
#include "map.h"
#include "map_iterator.h"
#include "map_scale_constants.h"
#include "mapbuffer.h"
#include "mapdata.h"
#include "memorial_logger.h"
#include "messages.h"
#include "mission.h"
#include "monster.h"
#include "mtype.h"
#include "music.h"
#include "npc.h"
#include "options.h"
#include "output.h"
#include "overmapbuffer.h"
#include "perf.h"
#include "pimpl.h"
#include "player_activity.h"
#include "point.h"
#include "popup.h"
#include "rng.h"
#include "scent_map.h"
#include "sdlsound.h"
#include "simple_pathfinding.h"
#include "sounds.h"
#include "stats_tracker.h"
#include "string_formatter.h"
#include "timed_event.h"
#include "translations.h"
#include "type_id.h"
#include "uilist.h"
#include "ui_manager.h"
#include "units.h"
#include "vehicle.h"
#include "vpart_position.h"
#include "weather.h"
#include "weather_type.h"
#include "worldfactory.h"

static const activity_id ACT_AUTODRIVE( "ACT_AUTODRIVE" );
static const activity_id ACT_FIRSTAID( "ACT_FIRSTAID" );
static const activity_id ACT_MIGRATION_CANCEL( "ACT_MIGRATION_CANCEL" );
static const activity_id ACT_OPERATION( "ACT_OPERATION" );

static const bionic_id bio_alarm( "bio_alarm" );

static const efftype_id effect_controlled( "controlled" );
static const efftype_id effect_npc_suspend( "npc_suspend" );
static const efftype_id effect_ridden( "ridden" );
static const efftype_id effect_sleep( "sleep" );

static const event_statistic_id event_statistic_last_words( "last_words" );

static const json_character_flag json_flag_NO_SCENT( "NO_SCENT" );

static const trait_id trait_HAS_NEMESIS( "HAS_NEMESIS" );

#if defined(__ANDROID__)
extern std::map<std::string, std::list<input_event>> quick_shortcuts_map;
extern bool add_best_key_for_action_to_quick_shortcuts( action_id action,
        const std::string &category, bool back );
#endif

namespace turn_handler
{
bool cleanup_at_end()
{
    avatar &u = get_avatar();
    if( g->uquit == QUIT_DIED || g->uquit == QUIT_SUICIDE ) {
        // Put (non-hallucinations) into the overmap so they are not lost.
        for( monster &critter : g->all_monsters() ) {
            g->despawn_monster( critter );
        }
        // if player has "hunted" trait, remove their nemesis monster on death
        if( u.has_trait( trait_HAS_NEMESIS ) ) {
            overmap_buffer.remove_nemesis();
        }
        // Reset NPC factions and disposition
        g->reset_npc_dispositions();
        // Save the factions', missions and set the NPC's overmap coordinates
        // Npcs are saved in the overmap.
        g->save_factions_missions_npcs(); //missions need to be saved as they are global for all saves.

        // and the overmap, and the local map.
        g->save_maps(); //Omap also contains the npcs who need to be saved.

        //save achievements entry
        g->save_achievements();

        g->death_screen();
        std::chrono::seconds time_since_load =
            std::chrono::duration_cast<std::chrono::seconds>(
                std::chrono::steady_clock::now() - g->time_of_last_load );
        std::chrono::seconds total_time_played = g->time_played_at_last_load + time_since_load;
        get_event_bus().send<event_type::game_over>( total_time_played );
        // Struck the save_player_data here to forestall Weirdness
        g->move_save_to_graveyard();
        g->write_memorial_file( g->stats().value_of( event_statistic_last_words )
                                .get<cata_variant_type::string>() );
        get_memorial().clear();
        std::vector<std::string> characters = g->list_active_saves();
        // remove current player from the active characters list, as they are dead
        std::vector<std::string>::iterator curchar = std::find( characters.begin(),
                characters.end(), u.get_save_id() );
        if( curchar != characters.end() ) {
            characters.erase( curchar );
        }

        if( characters.empty() ) {
            bool queryDelete = false;
            bool queryReset = false;

            if( get_option<std::string>( "WORLD_END" ) == "query" ) {
                bool decided = false;
                std::string buffer = _( "Warning: NPC interactions and some other global flags "
                                        "will not all reset when starting a new character in an "
                                        "already-played world.  This can lead to some strange "
                                        "behavior.\n\n"
                                        "Are you sure you wish to keep this world?"
                                      );

                while( !decided ) {
                    uilist smenu;
                    smenu.allow_cancel = false;
                    smenu.addentry( 0, true, 'r', "%s", _( "Reset world" ) );
                    smenu.addentry( 1, true, 'd', "%s", _( "Delete world" ) );
                    smenu.addentry( 2, true, 'k', "%s", _( "Keep world" ) );
                    smenu.query();

                    switch( smenu.ret ) {
                        case 0:
                            queryReset = true;
                            decided = true;
                            break;
                        case 1:
                            queryDelete = true;
                            decided = true;
                            break;
                        case 2:
                            decided = query_yn( buffer );
                            break;
                    }
                }
            }

            if( queryDelete || get_option<std::string>( "WORLD_END" ) == "delete" ) {
                world_generator->delete_world( world_generator->active_world->world_name, true );

            } else if( queryReset || get_option<std::string>( "WORLD_END" ) == "reset" ) {
                world_generator->delete_world( world_generator->active_world->world_name, false );
            }
        } else if( get_option<std::string>( "WORLD_END" ) != "keep" ) {
            std::string tmpmessage;
            for( auto &character : characters ) {
                tmpmessage += "\n  ";
                tmpmessage += character;
            }
            popup( _( "World retained.  Characters remaining:%s" ), tmpmessage );
        }
        if( g->gamemode ) {
            g->gamemode = std::make_unique<special_game>(); // null gamemode or something..
        }
    }

    //Reset any offset due to driving
    g->set_driving_view_offset( point_rel_ms::zero );

    //clear all sound channels
    sfx::fade_audio_channel( sfx::channel::any, 300 );
    sfx::fade_audio_group( sfx::group::weather, 300 );
    sfx::fade_audio_group( sfx::group::time_of_day, 300 );
    sfx::fade_audio_group( sfx::group::context_themes, 300 );
    sfx::fade_audio_group( sfx::group::low_stamina, 300 );

    zone_manager::get_manager().clear();

    MAPBUFFER.clear();
    overmap_buffer.clear();

#if defined(__ANDROID__)
    quick_shortcuts_map.clear();
#endif
    return true;
}

} // namespace turn_handler

void handle_key_blocking_activity()
{
    if( test_mode ) {
        return;
    }
    avatar &u = get_avatar();
    const bool has_unfinished_activity = u.activity && (
            u.activity.id()->based_on() == based_on_type::NEITHER
            || u.activity.moves_left > 0 );
    if( has_unfinished_activity || u.has_destination() ) {
        input_context ctxt = get_default_mode_input_context();
        const std::string action = ctxt.handle_input( 0 );
        bool refresh = true;
        if( action == "pause" ) {
            if( u.activity.is_interruptible_with_kb() ) {
                g->cancel_activity_query( _( "Confirm:" ) );
            }
        } else if( action == "zoom_in" ) {
            g->zoom_in();
            g->mark_main_ui_adaptor_resize();
        } else if( action == "zoom_out" ) {
            g->zoom_out();
            g->mark_main_ui_adaptor_resize();
        } else if( action == "player_data" ) {
            u.disp_info( true );
        } else if( action == "messages" ) {
            Messages::display_messages();
        } else if( action == "DISPLAY_HELP" ) {
            help_window hw;
            hw.show();
        } else if( action != "HELP_KEYBINDINGS" ) {
            refresh = false;
        }
        if( refresh ) {
            ui_manager::redraw();
            refresh_display();
        }
    } else {
        refresh_display();
        inp_mngr.pump_events();
    }
}

npc_turn_result process_npc_turn( map &m, npc &guy )
{
    AI_PROF_SCOPE( "monmove.npc" );
    cata_timer process_npc_turn_timer( "process_npc_turn" );
    npc_turn_result result;
    int turns = 0;
    int real_count = 0;
    const int count_limit = std::max( 10, guy.get_moves() / 64 );
    if( guy.is_mounted() ) {
        guy.check_mount_is_spooked();
    }
    m.creature_in_field( guy );
    if( cata::lua_platform::has_native_hook( "on_npc_do_turn" ) ) {
        AI_PROF_SCOPE( "monmove.lua_npc_do_turn" );
        cata::lua_platform::dispatch_native_hook( "on_npc_do_turn", {
            { "npc", static_cast<const Creature *>( &guy ) }
        } );
    }
    if( !guy.has_effect( effect_npc_suspend ) ) {
        AI_PROF_SCOPE( "npc::process_turn" );
        guy.process_turn();
    }
    while( !guy.is_dead() && ( !guy.in_sleep_state() ||
                               guy.activity.id() == ACT_OPERATION || guy.activity.id() == ACT_MIGRATION_CANCEL ) &&
           guy.get_moves() > 0 && turns < 10 ) {
        AI_PROF_SCOPE( "monmove.npc_action" );
        const int moves = guy.get_moves();
        const bool has_destination = guy.has_destination_activity();
        guy.move();
        if( moves == guy.get_moves() ) {
            // Count every time we exit npc::move() without spending any moves.
            real_count++;
            if( has_destination == guy.has_destination_activity() || real_count > count_limit ) {
                turns++;
            }
        }
        // Turn on debug mode when in infinite loop
        // It has to be done before the last turn, otherwise
        // there will be no meaningful debug output.
        if( turns == 9 ) {
            debugmsg( "NPC '%s' entered infinite loop, npc activity id: '%s'",
                      guy.get_name(), guy.activity.id().str() );
        }
    }

    // If we spun too long trying to decide what to do (without spending moves),
    // Invoke cognitive suspension to prevent an infinite loop.
    if( turns == 10 ) {
        add_msg( _( "%s faints!" ), guy.get_name() );
        guy.reboot();
        result.spun_out = true;
    }

    if( !guy.is_dead() ) {
        cata_timer npc_update_body_timer( "npc_update_body" );
        guy.npc_update_body();
        guy.review_rest();
    }
    return result;
}

namespace
{
void monmove()
{
    g->cleanup_dead();
    map &m = get_map();
    avatar &u = get_avatar();
    const bool moving_vehicles = m.has_moving_vehicles();

    const bool has_monster_do_turn =
        cata::lua_platform::has_native_hook( "on_monster_do_turn" );

    for( monster &critter : g->all_monsters() ) {
        AI_PROF_SCOPE( "monmove.monster" );
        if( !m.inbounds( critter.pos_abs() ) ) {
            continue;
        }
        const tripoint_bub_ms critter_pos = critter.pos_bub( m );

        // Critters in impassable tiles get pushed away, unless it's not impassable for them
        if( !critter.is_dead() && ( m.impassable( critter_pos ) &&
                                    !m.get_impassable_field_at( critter_pos ).has_value() ) &&
            !critter.can_move_to( critter_pos ) ) {
            // This condition is benign and self-correcting (the critter is pushed
            // aside below), but in a large crowd the same critters trip it every turn.
            // Log it only through the (filtered, backtrace-free) debug channel instead
            // of emitting an error-level entry and stack backtrace each turn.
            add_msg_debug( debugmode::DF_MONSTER, "%s can't move to its location!  (%d,%d,%d), %s",
                           critter.name(),
                           critter_pos.x(), critter_pos.y(), critter_pos.z(), m.tername( critter_pos ) );
            bool okay = false;
            for( const tripoint_bub_ms &dest : m.points_in_radius( critter_pos, 3 ) ) {
                if( critter.can_move_to( dest ) && g->is_empty( dest ) ) {
                    critter.setpos( m, dest );
                    okay = true;
                    break;
                }
            }
            if( !okay ) {
                // die of "natural" cause (overpopulation is natural)
                critter.die( &m, nullptr );
            }
        }

        if( !critter.is_dead() ) {
            if( has_monster_do_turn ) {
                AI_PROF_SCOPE( "monmove.lua_monster_do_turn" );
                cata::lua_platform::dispatch_native_hook( "on_monster_do_turn", {
                    { "monster", static_cast<const Creature *>( &critter ) }
                } );
            }
            AI_PROF_SCOPE( "monster::process_turn" );
            critter.process_turn();
        }

        m.creature_in_field( critter );
        if( calendar::once_every( 1_days ) ) {
            if( critter.has_flag( mon_flag_MILKABLE ) ) {
                critter.refill_udders();
            }
            critter.try_biosignature();
            critter.try_reproduce();
        }
        while( critter.get_moves() > 0 && !critter.is_dead() && !critter.has_effect( effect_ridden ) ) {
            AI_PROF_SCOPE( "monmove.monster_action" );
            critter.made_footstep = false;
            // Controlled critters don't make their own plans
            if( !critter.has_effect( effect_controlled ) ) {
                // Formulate a path to follow
                critter.plan( moving_vehicles );
            } else {
                critter.set_moves( 0 );
                break;
            }
            critter.move(); // Move one square, possibly hit u
            critter.process_triggers();
            m.creature_in_field( critter );
        }

        if( !critter.is_dead() && !critter.is_hallucination() &&
            rl_dist( u.pos_abs(), critter.pos_abs() ) < u.enchantment_cache->modify_value(
                enchant_vals::mod::MOTION_ALARM, 0 ) ) {
            if( u.has_active_bionic( bio_alarm ) ) {
                u.mod_power_level( -bio_alarm->power_trigger );
                add_msg( m_warning, _( "Your motion alarm goes off!" ) );
                g->cancel_activity_or_ignore_query( distraction_type::motion_alarm,
                                                    _( "Your motion alarm goes off!" ) );
            } else {
                add_msg( m_warning, _( "You suddenly feel alerted!" ) );
                g->cancel_activity_or_ignore_query( distraction_type::motion_alarm,
                                                    _( "Your instincts warn you for danger!" ) );
            }
            if( u.has_effect( effect_sleep ) ) {
                u.wake_up();
            }
        }
    }

    g->cleanup_dead();

    // The remaining monsters are all alive, but may be outside of the reality bubble.
    // If so, despawn them. This is not the same as dying, they will be stored for later and the
    // monster::die function is not called.
    g->despawn_nonlocal_monsters();

    // Now, do active NPCs.
    // Long player activities (sleeping, crafting, waiting) freeze NPC turns when
    // the world option asks for it; monsters above still act as normal.
    const bool npc_auto_off = get_option<bool>( "AUTO_DISABLE_NPC_ACTIVITY" ) &&
                              ( u.in_sleep_state() ||
                                ( u.activity && u.activity.moves_left > 500 ) );
    for( npc &guy : g->all_npcs() ) {
        if( npc_auto_off ) {
            continue;
        }
        process_npc_turn( m, guy );
    }
    g->cleanup_dead();
}

void overmap_npc_move()
{
    avatar &u = get_avatar();
    std::vector<npc *> travelling_npcs;
    static constexpr int move_search_radius = 600;
    for( auto &elem : overmap_buffer.get_npcs_near_player( move_search_radius ) ) {
        if( !elem ) {
            continue;
        }
        npc *npc_to_add = elem.get();
        if( ( !npc_to_add->is_active() || rl_dist( u.pos_bub(), npc_to_add->pos_bub() ) > SEEX * 2 ) &&
            npc_to_add->mission == NPC_MISSION_TRAVELLING ) {
            travelling_npcs.push_back( npc_to_add );
        }
    }
    bool npcs_need_reload = false;
    for( npc *&elem : travelling_npcs ) {
        if( elem->has_omt_destination() ) {
            if( !elem->omt_path.empty() ) {
                if( rl_dist( elem->omt_path.back(), elem->pos_abs_omt() ) > 2 ) {
                    // recalculate path, we got distracted doing something else probably
                    elem->omt_path.clear();
                } else if( elem->omt_path.back() == elem->pos_abs_omt() ) {
                    elem->omt_path.pop_back();
                }
            }
            if( elem->omt_path.empty() ) {
                elem->omt_path = overmap_buffer.get_travel_path( elem->pos_abs_omt(), elem->goal,
                                 overmap_path_params::for_npc() ).points;
                if( elem->omt_path.empty() ) { // goal is unreachable, or already reached goal, reset it
                    elem->goal = npc::no_goal_point;
                }
            } else {
                elem->travel_overmap( elem->omt_path.back() );
                npcs_need_reload = true;
            }
        }
        if( !elem->has_omt_destination() && calendar::once_every( 1_hours ) && one_in( 3 ) ) {
            // travelling destination is reached/not set, try different one
            elem->set_omt_destination();
        }
    }
    if( npcs_need_reload ) {
        g->reload_npcs();
    }
}

} // namespace

void game::handle_progress_ui()
{
    avatar &u = get_avatar();

    // handle activity/progress/waiting UI
    const bool player_is_sleeping = u.has_effect( effect_sleep );
    bool wait_redraw = false;
    std::string wait_message;
    time_duration wait_refresh_rate;
    if( player_is_sleeping ) {
        wait_redraw = true;
        wait_message = _( "Wait till you wake up…" );
        wait_refresh_rate = 30_minutes;
    } else if( const std::optional<std::string> progress = u.activity.get_progress_message( u ) ) {
        wait_redraw = true;
        wait_message = *progress;
        if( u.activity.is_interruptible() && u.activity.interruptable_with_kb ) {
            wait_message += string_format( _( "\n%s to interrupt" ), press_x( ACTION_PAUSE ) );
        }
        if( u.activity.id() == ACT_AUTODRIVE ) {
            wait_refresh_rate = 1_turns;
        } else if( u.activity.id() == ACT_FIRSTAID ) {
            wait_refresh_rate = 5_turns;
        } else {
            wait_refresh_rate = 5_minutes;
        }
    }
    if( wait_redraw ) {
        if( first_redraw_since_waiting_started ||
            calendar::once_every( std::min( 1_minutes, wait_refresh_rate ) ) ) {
            if( first_redraw_since_waiting_started || calendar::once_every( wait_refresh_rate ) ) {
                ui_manager::redraw();
            }

            // Avoid redrawing the main UI every time due to invalidation
#ifdef TILES
            // If an ImGui window just closed and cleared the buffer, do a full
            // redraw now before blocking UIs below.
            if( cataimgui::clear_pending() ) {
                ui_manager::redraw();
            }
#endif
            ui_adaptor dummy( ui_adaptor::disable_uis_below {} );
            if( !wait_popup ) {
                wait_popup = std::make_unique<static_popup>();
            }
            wait_popup->on_top( true ).wait_message( "%s", wait_message );
            ui_manager::redraw();
            refresh_display();
            first_redraw_since_waiting_started = false;
        }
    } else {
        // Nothing to wait for now
        wait_popup_reset();
        first_redraw_since_waiting_started = true;
    }
}

bool game::do_turn()
{
    cata_timer turn_timer( "Game Turn" );
    if( is_game_over() ) {
        return turn_handler::cleanup_at_end();
    }

    drain_renderer_recovery();

    ai_profile::set_enabled( get_option<bool>( "AI_PROFILE_TIMERS" ) );

    weather_manager &weather = get_weather();

    // Increment game turn
    if( new_game ) {
        new_game = false;
        weather.on_game_start();
    } else {
        gamemode->per_turn();
        calendar::turn += 1_turns;
    }
    if constexpr( cata::lua_platform::is_enabled() ) {
        cata::lua_platform::on_turn();
    }
    //used for dimension swapping
    if( swapping_dimensions ) {
        swapping_dimensions = false;
    }
    play_music( music::get_music_id_string() );

    // starting a new turn, clear out temperature cache
    weather.temperature_cache.clear();

    if( npcs_dirty ) {
        load_npcs();
    }

    timed_event_manager &timed_events = get_timed_events();
    {
        AI_PROF_SCOPE( "game::timed_events" );
        timed_events.process();
    }
    {
        AI_PROF_SCOPE( "game::item_wakeups" );
        get_item_wakeups().process( calendar::turn );
    }
    if( calendar::once_every( 1_hours ) ) {
        get_craft_reservations().sweep_expired_records();
    }
    mission::process_all();
    avatar &u = get_avatar();
    map &m = get_map();
    // If controlling a vehicle that is owned by someone else
    if( u.in_vehicle && u.controlling_vehicle ) {
        vehicle *veh = veh_pointer_or_null( m.veh_at( u.pos_bub() ) );
        if( veh && !veh->handle_potential_theft( u, true ) ) {
            veh->handle_potential_theft( u, false, false );
        }
    }

    // If you're inside a wall or something and haven't been telefragged, let's get you out.
    if( ( m.impassable( u.pos_bub() ) && !m.impassable_field_at( u.pos_bub() ) ) &&
        !m.has_flag( ter_furn_flag::TFLAG_CLIMBABLE, u.pos_bub() ) ) {
        u.stagger();
    }

    // If riding a horse - chance to spook
    if( u.is_mounted() ) {
        u.check_mount_is_spooked();
    }
    if( calendar::once_every( 1_days ) ) {
        overmap_buffer.process_mongroups();
    }

    // Move hordes every turn, move_hordes has its own rate limiting
    if( !get_option<bool>( "DISABLE_NPC_PROCESSING" ) )
    {
        AI_PROF_SCOPE( "game::move_hordes" );
        overmap_buffer.move_hordes();
    }
    if( calendar::once_every( time_duration::from_minutes( 2.5 ) ) ) {
        if( u.has_trait( trait_HAS_NEMESIS ) ) {
            overmap_buffer.move_nemesis();
        }
    }

    debug_hour_timer.print_time();
    if( ai_profile::enabled() && calendar::once_every( time_duration::from_hours( 1 ) ) ) {
        ai_profile::dump_and_reset();
    }

    {
        cata_timer update_body_timer( "avatar_update_body" );
        u.update_body();
    }

    // Auto-save if autosave is enabled
    if( get_option<bool>( "AUTOSAVE" ) &&
        calendar::once_every( 1_turns * get_option<int>( "AUTOSAVE_TURNS" ) ) &&
        !u.is_dead_state() ) {
        cata_timer autosave_timer( "autosave" );
        autosave();
    }

    {
        cata_timer update_weather_timer( "update_weather" );
        weather.update_weather();
    }

    reset_light_level();
    m.mark_turn_light_dirty();

    reset_light_level();
    // The lightmap bakes natural (sun/moon/weather/artifact) light, which drifts a
    // tiny amount every turn.  Rebuilding it every turn is wasteful, so only
    // invalidate it when the quantized light level actually changes.  Weather and
    // artifact light changes are folded into natural_light_level(), so they are
    // covered here too, and explicit light sources already dirty the cache on their
    // own when they change.
    {
        static std::array<unsigned char, OVERMAP_LAYERS> prev_lightlevels{};
        static bool have_prev_lightlevels = false;
        bool light_level_changed = !have_prev_lightlevels;
        for( int z = -OVERMAP_DEPTH; z <= OVERMAP_HEIGHT; z++ ) {
            const unsigned char lev = light_level( z );
            unsigned char &prev = prev_lightlevels[z + OVERMAP_DEPTH];
            if( lev != prev ) {
                prev = lev;
                light_level_changed = true;
            }
        }
        have_prev_lightlevels = true;
        if( light_level_changed ) {
            for( int z = -OVERMAP_DEPTH; z <= OVERMAP_HEIGHT; z++ ) {
                m.set_lightmap_cache_dirty( z );
            }
        }
    }

    if( !get_option<bool>( "DISABLE_NPC_PROCESSING" ) )
    {
        g->perhaps_add_random_npc( /* ignore_spawn_timers_and_rates = */ false );
    }

    // process avatar activities (ignoring user input)
    {
        AI_PROF_SCOPE( "game::process_activity" );
        u.process_activity();
    }

    // Process NPC sound events before they move or they hear themselves talking
    if( !get_option<bool>( "DISABLE_NPC_PROCESSING" ) ) {
        for( npc &guy : all_npcs() ) {
            cata_timer process_sounds_timer( string_format( "Processing sounds for %s", guy.get_name() ) );
            if( rl_dist( guy.pos_bub(), u.pos_bub() ) < MAX_VIEW_DISTANCE ) {
                sounds::process_sound_markers( &guy );
            }
        }
    }

    music::deactivate_music_id( music::music_id::sound );

    {
        cata_timer process_sound_markers_timer( "Process sound markers" );
        // Process sound events into sound markers for display to the player.
        sounds::process_sound_markers( &u );
    }

    if( u.is_deaf() ) {
        sfx::do_hearing_loss();
    }

    // avatar processes human input through handle_action()
    if( !u.has_effect( effect_sleep ) || uquit == QUIT_WATCH ) {
        if( u.get_moves() > 0 || uquit == QUIT_WATCH ) {
            cata_timer player_turn_timer( "player_turn" );
            while( u.get_moves() > 0 || uquit == QUIT_WATCH ) {
                cata_timer player_action_timer( "player_action" );

                // handle_action() may cause map updates, creatures to die
                m.process_falling();
                cleanup_dead();
                if( !get_option<bool>( "DISABLE_NPC_PROCESSING" ) )
                {
                    mon_info_update();
                }
                // Process any new sounds the player caused during their turn.
                for( npc &guy : all_npcs() ) {
                    if( rl_dist( guy.pos_bub(), u.pos_bub() ) < MAX_VIEW_DISTANCE ) {
                        sounds::process_sound_markers( &guy );
                    }
                }
                explosion_handler::process_explosions();
                sounds::process_sound_markers( &u );
                if( !u.activity && uquit != QUIT_WATCH
                    && ( !u.has_distant_destination() || calendar::once_every( 10_seconds ) ) ) {
                    wait_popup_reset();
                    ui_manager::redraw();
                }

                if( queue_screenshot ) {
                    take_screenshot();
                    queue_screenshot = false;
                }

                if( handle_action() ) {
                    ++moves_since_last_save;
                    u.action_taken();
                }

                if( is_game_over() ) {
                    return turn_handler::cleanup_at_end();
                }

                if( uquit == QUIT_WATCH ) {
                    break;
                }

                // avatar processes moves for activities started by handle_action()
                while( u.get_moves() > 0 && u.activity ) {
                    cata_timer player_activity_timer( string_format( "do turn for %s", u.activity.id().str() ) );
                    u.process_activity();
                }
            }
            // Reset displayed sound markers now that the turn is over.
            // We only want this to happen if the player had a chance to examine the sounds.
            sounds::reset_markers();
        } else {
            // Rate limit key polling to 10 times a second.
            static auto start = std::chrono::time_point_cast<std::chrono::milliseconds>(
                                    std::chrono::steady_clock::now() );
            const auto now = std::chrono::time_point_cast<std::chrono::milliseconds>(
                                 std::chrono::steady_clock::now() );
            if( ( now - start ).count() > 100 ) {
                cata_timer player_handle_key_blocking_activity_timer( "handle_key_blocking_activity" );
                handle_key_blocking_activity();
                start = now;
            }

            // The monster/creature visibility snapshot is refreshed unconditionally
            // after monmove() later this turn, so recomputing it here for a blocking
            // activity is redundant.  This halves mon_info_update()'s per-turn cost
            // during long waits/crafts.
            // If player is performing a task, a monster is dangerously close,
            // and monster can reach to the player or it has some sort of a ranged attack,
            // warn them regardless of previous safemode warnings
            if( u.activity ) {
                for( std::pair<const distraction_type, std::string> &dist : u.activity.get_distractions() ) {
                    if( cancel_activity_or_ignore_query( dist.first, dist.second ) ) {
                        break;
                    }
                }
            }
        }
    }

    if( driving_view_offset.x() != 0 || driving_view_offset.y() != 0 ) {
        // Still have a view offset, but might not be driving anymore,
        // or the option has been deactivated,
        // might also happen when someone dives from a moving car.
        // or when using the handbrake.
        vehicle *veh = veh_pointer_or_null( m.veh_at( u.pos_bub() ) );
        calc_driving_offset( veh );
    }

    if( !get_option<bool>( "DISABLE_NPC_PROCESSING" ) )
    {
        scent_map &scent = get_scent();
        // No-scent debug mutation has to be processed here or else it takes time to start working
        if( !u.has_flag( json_flag_NO_SCENT ) ) {
            scent.set( u.pos_bub(), u.scent, u.get_type_of_scent() );
            overmap_buffer.set_scent( u.pos_abs_omt(),  u.scent );
        }
        {
            AI_PROF_SCOPE( "game::scent_update" );
            scent.update( u.pos_bub(), m );
        }
    }

    {
        AI_PROF_SCOPE( "game::build_floor_caches" );
        cata_timer build_floor_cache_timer( "build_floor_cache" );
        // We need floor cache before checking falling 'n stuff
        m.build_floor_caches();
    }
    {
        AI_PROF_SCOPE( "game::process_falling" );
        // Timer in method.
        m.process_falling();
    }
    {
        cata_timer vehmove_timer( "vehmove" );
        m.vehmove();
    }
    {
        cata_timer process_fields_timer( "process_fields" );
        m.process_fields();
    }
    {
        cata_timer process_items_timer( "process_items" );
        m.process_items();
    }
    {
        cata_timer process_explosions_timer( "process_explosions" );
        explosion_handler::process_explosions();
    }
    m.creature_in_field( u );

    {
        cata_timer process_sounds_timer( "process_sounds" );
        // Apply sounds from previous turn to monster and NPC AI.
        sounds::process_sounds();
    }
    const int levz = m.get_abs_sub().z();
    {
        cata_timer build_map_cache_timer( "build_map_cache" );
        // Update vision caches for monsters. If this turns out to be expensive,
        // consider a stripped down cache just for monsters.
        // While a long activity runs, defer the (expensive) avatar FoV rebuild; nothing
        // needs it until the activity completes.
        const bool defer_fov = get_option<bool>( "LAZY_ACTIVITY_FOV" ) &&
                               static_cast<bool>( u.activity );
        AI_PROF_SCOPE( defer_fov ? "game::build_map_cache (fov deferred)"
                                 : "game::build_map_cache" );
        m.build_map_cache( levz, true, defer_fov );
    }
    if( !get_option<bool>( "DISABLE_NPC_PROCESSING" ) ) {
        AI_PROF_SCOPE( "game::monmove" );
        cata_timer monmove_timer( "monmove" );
        // process monster and npc turn
        monmove();
    }
    if( !get_option<bool>( "DISABLE_NPC_PROCESSING" ) ) {
        if( calendar::once_every( time_between_npc_OM_moves ) ) {
            AI_PROF_SCOPE( "game::overmap_npc_move" );
            cata_timer overmap_npc_move_timer( "overmap_npc_move" );
            overmap_npc_move();
        }
    }
    {
        cata_timer furniture_terrain_emit_fields_timer( "furniture_terrain_emit_fields" );
        m.furniture_terrain_emit_fields();
    }
    // required after monsters move and fields emit
    // Timer called in method.
    mon_info_update();
    {
        cata_timer process_turn_timer( "process_turn" );
        // replenish avatar moves
        u.process_turn();
    }

    if( u.get_moves() < 0 && get_option<bool>( "FORCE_REDRAW" ) ) {
        cata_timer refresh_display_timer( "refresh_display" );
        ui_manager::redraw();
        refresh_display();
    }

    if( levz >= 0 && !u.is_underwater() ) {
        cata_timer handle_weather_effects_timer( "handle_weather_effects" );
        handle_weather_effects( weather.weather_id );
    }

    {
        AI_PROF_SCOPE( "game::handle_progress_ui" );
        handle_progress_ui();
    }

    m.invalidate_visibility_cache();

    {
        AI_PROF_SCOPE( "game::update_bodytemp" );
        cata_timer update_body_timer( "update_bodytemp" );
        u.update_bodytemp();
        u.update_body_wetness( *weather.weather_precise );
        u.apply_wetness_morale( weather.temperature );
    }
    if( calendar::once_every( 1_minutes ) ) {
        cata_timer update_morale_timer( "update_morale" );
        u.update_morale();
        if( !get_option<bool>( "DISABLE_NPC_PROCESSING" ) ) {
            for( npc &guy : all_npcs() ) {
                cata_timer process_npc_morale_timer( string_format( "process_npc_morale for: %s",
                                                     guy.get_name() ) );
                guy.update_morale();
                guy.check_and_recover_morale();
            }
        }
    }

    if( calendar::once_every( 9_turns ) ) {
        cata_timer check_and_recover_morale_timer( "check_and_recover_morale" );
        u.check_and_recover_morale();
    }

    if( calendar::once_every( 1_days ) ) {
        cata_timer player_mod_trauma_timer( "player_mod_trauma" );
        u.mod_trauma( -1 );
        for( npc &guy : all_npcs() ) {
            cata_timer npc_mod_trauma_timer( string_format( "process_npc_mod_trauma for: %s",
                                             guy.get_name() ) );
            guy.mod_trauma( -1 );
        }
    }

    {
        cata_timer sfx_timer( "sfx" );
        if( !u.is_deaf() ) {
            sfx::remove_hearing_loss();
        }
        sfx::do_danger_music();
        sfx::do_vehicle_engine_sfx();
        sfx::do_vehicle_exterior_engine_sfx();
        sfx::do_low_stamina_sfx();
    }

    // reset player noise
    u.volume = 0;

    // Calculate bionic power balance
    u.power_balance = u.get_power_level() - u.power_prev_turn;
    u.power_prev_turn = u.get_power_level();

#if defined(__EMSCRIPTEN__)
    // This will cause a prompt to be shown if the window is closed, until the
    // game is saved.
    EM_ASM( window.game_unsaved = true; );
#endif

    debug_menu::debug_capture::tick_if_active();
    return false;
}
