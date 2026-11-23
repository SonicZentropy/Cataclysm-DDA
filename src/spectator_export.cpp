#include "spectator_export.h"

#include <cstdlib>
#include <fstream>
#include <string>

#if defined(__EMSCRIPTEN__)
#    include <emscripten/em_asm.h>
#endif

namespace spectator_export
{
namespace
{
bool active = false;
bool pending = false;
std::string frame;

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

void begin_frame( int columns, int rows, int center_x, int center_y, int center_z, int turn )
{
    if( pending ) {
        end_frame();
    }
    frame.clear();
    frame.reserve( 16384 );
    frame = "{\"v\":1,\"turn\":" + std::to_string( turn ) +
            ",\"w\":" + std::to_string( columns ) +
            ",\"h\":" + std::to_string( rows ) +
            ",\"cam\":{\"x\":" + std::to_string( center_x ) +
            ",\"y\":" + std::to_string( center_y ) +
            ",\"z\":" + std::to_string( center_z ) + "},\"tiles\":[";
    pending = true;
}

void add_sprite( int x, int y, int sprite_index, bool foreground, int light )
{
    if( !pending ) {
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

void end_frame()
{
    if( !pending ) {
        return;
    }
    frame += "],\"messages\":[]}";
    emit( frame );
    pending = false;
}

} // namespace spectator_export
