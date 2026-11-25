#include "spectator_export.h"

#include <cstdlib>
#include <fstream>
#include <string>

#include "messages.h"
#include "calendar.h"

#if defined(__EMSCRIPTEN__)
#    include <emscripten/em_asm.h>
#endif

namespace spectator_export
{
namespace
{
bool active = false;
bool pending = false;
int frame_columns = 0;
int frame_rows = 0;
int frame_center_x = 0;
int frame_center_y = 0;
int frame_center_z = 0;
std::string frame;
std::string atlas_json = "[]";

void emit( const std::string &json )
{
#if defined(__EMSCRIPTEN__)
    EM_ASM( {
        if( window.boydSpectatorFrame ) {
            window.boydSpectatorFrame( UTF8ToString( $0 ) );
        }
    }, json.c_str() );
#else
    std::ofstream out( "spectator-frames.jsonl", std::ios::app );
    out << json << '\n';
#endif
}
} // namespace

bool enabled()
{
    static const bool from_env = []() {
        const char *value = std::getenv( "CDDA_SPECTATOR" );
        return value != nullptr && ( value[0] == '1' || value[0] == 't' || value[0] == 'T' );
    }();
#if defined(__EMSCRIPTEN__)
    // The page installs this callback when opened with ?spectator=1.
    static bool from_js = false;
    if( !from_js ) {
        from_js = EM_ASM_INT( { return window.boydSpectatorFrame ? 1 : 0; } ) != 0;
    }
    return from_env || from_js;
#else
    return from_env;
#endif
}

void begin_frame( int columns, int rows, int center_x, int center_y, int center_z, int turn,
                  int tile_w, int tile_h )
{
    if( pending ) {
        end_frame();
    }
    frame_columns = columns;
    frame_rows = rows;
    frame_center_x = center_x;
    frame_center_y = center_y;
    frame_center_z = center_z;
    frame.clear();
    frame.reserve( 16384 );
    frame = "{\"v\":1,\"turn\":" + std::to_string( turn ) +
            ",\"clock\":\"" + to_string_time_of_day( calendar::turn ) +
            "\",\"w\":" + std::to_string( columns ) +
            ",\"h\":" + std::to_string( rows ) +
            ",\"tileWidth\":" + std::to_string( tile_w ) +
            ",\"tileHeight\":" + std::to_string( tile_h ) +
            ",\"atlas\":" + atlas_json +
            ",\"cam\":{\"x\":" + std::to_string( center_x ) +
            ",\"y\":" + std::to_string( center_y ) +
            ",\"z\":" + std::to_string( center_z ) + "},\"tiles\":[";
    pending = true;
}

void add_sprite( int world_x, int world_y, int world_z, int sprite_index, bool foreground, int light )
{
    if( !pending ) {
        return;
    }
    // Frames are camera-relative; the raw draw position is not the viewer grid.
    if( world_z != frame_center_z ) {
        return;
    }
    const int x = world_x - frame_center_x + frame_columns / 2;
    const int y = world_y - frame_center_y + frame_rows / 2;
    if( x < 0 || y < 0 || x >= frame_columns || y >= frame_rows ) {
        return;
    }
    if( frame.back() != '[' && frame.back() != ',' ) {
        frame += ',';
    }
    frame += "{\"x\":" + std::to_string( x ) +
             ",\"y\":" + std::to_string( y ) +
             ",\"sid\":" + std::to_string( sprite_index ) +
             ",\"fg\":" + ( foreground ? "1" : "0" ) +
             ",\"light\":" + std::to_string( light ) + "}";
}

void add_tile_id( int world_x, int world_y, int world_z, const std::string &id, int light )
{
    if( !pending ) {
        return;
    }
    if( world_z != frame_center_z ) {
        return;
    }
    const int x = world_x - frame_center_x + frame_columns / 2;
    const int y = world_y - frame_center_y + frame_rows / 2;
    if( x < 0 || y < 0 || x >= frame_columns || y >= frame_rows ) {
        return;
    }
    if( frame.back() != '[' && frame.back() != ',' ) {
        frame += ',';
    }
    frame += "{\"x\":" + std::to_string( x ) +
             ",\"y\":" + std::to_string( y ) + ",\"id\":\"";
    for( const char c : id ) {
        if( c == '"' || c == '\\' ) {
            frame += '\\';
        }
        frame += c;
    }
    frame += "\",\"light\":" + std::to_string( light ) + "}";
}

void add_sprite_px( int x, int y, int w, int h, int sprite_index, int light )
{
    if( !pending ) {
        return;
    }
    if( frame.back() != '[' && frame.back() != ',' ) {
        frame += ',';
    }
    frame += "{\"x\":" + std::to_string( x ) +
             ",\"y\":" + std::to_string( y ) +
             ",\"w\":" + std::to_string( w ) +
             ",\"h\":" + std::to_string( h ) +
             ",\"sid\":" + std::to_string( sprite_index ) +
             ",\"light\":" + std::to_string( light ) + "}";
}

void set_atlas( const std::string &json )
{
    atlas_json = json;
}

bool image_mode()
{
#if defined(__EMSCRIPTEN__)
    return EM_ASM_INT( { return window.boydSpectatorImage ? 1 : 0; } ) != 0;
#else
    return false;
#endif
}

void end_frame()
{
    if( !pending ) {
        return;
    }
    if( image_mode() ) {
        // Whole-window pixels go out from the present path instead.
        pending = false;
        return;
    }
    frame += "],\"messages\":[";
    const auto msgs = Messages::recent_messages( 8 );
    bool first = true;
    for( const auto &msg : msgs ) {
        if( !first ) {
            frame += ',';
        }
        first = false;
        frame += "{\"time\":\"";
        for( const char c : msg.first ) {
            if( c == '"' || c == '\\' ) {
                frame += '\\';
            }
            if( c == '\n' ) {
                frame += ' ';
                continue;
            }
            frame += c;
        }
        frame += "\",\"text\":\"";
        for( const char c : msg.second ) {
            if( c == '"' || c == '\\' ) {
                frame += '\\';
            }
            if( c == '\n' ) {
                frame += ' ';
                continue;
            }
            frame += c;
        }
        frame += "\"}";
    }
    frame += "]}";
    emit( frame );
    pending = false;
}

} // namespace spectator_export
