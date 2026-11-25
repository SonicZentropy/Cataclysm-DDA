#pragma once
#ifndef CATA_SRC_SPECTATOR_EXPORT_H
#define CATA_SRC_SPECTATOR_EXPORT_H

#include <string>

// Opt-in spectator frame export. Enabled with CDDA_SPECTATOR=1 in the
// environment. Each rendered world frame is emitted as one JSON line:
// in the browser via window.boydSpectatorFrame(text), natively to
// spectator-frames.jsonl in the working directory.
namespace spectator_export
{
bool enabled();
void begin_frame( int columns, int rows, int center_x, int center_y, int center_z, int turn,
                  int tile_w, int tile_h );
void add_sprite( int world_x, int world_y, int world_z, int sprite_index, bool foreground, int light );
void add_tile_id( int world_x, int world_y, int world_z, const std::string &id, int light );
void add_sprite_px( int x, int y, int w, int h, int sprite_index, int light );
void set_atlas( const std::string &json );
bool image_mode();
void end_frame();
} // namespace spectator_export

#endif // CATA_SRC_SPECTATOR_EXPORT_H
