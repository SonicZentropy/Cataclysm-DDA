#pragma once
#ifndef CATA_SRC_EXPLOSION_LIGHT_H
#define CATA_SRC_EXPLOSION_LIGHT_H

// NOTE: The full explosion_light visual subsystem is intentionally dropped from
// the BOYD port.  This is the minimal BOYD-side declaration surface required by
// the Lua-first Platform runtime, which registers explosion-light catalogs
// transactionally through the native generic_factory.  It carries data only; the
// renderer/animation entry points are not part of this build.

#include <array>
#include <cstdint>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "type_id.h"

class JsonObject;
struct explosion_light;
template <typename T> class generic_factory;

generic_factory<explosion_light> &get_all_explosion_lights();

// One keyframe in the colour ramp a blast sweeps through.
struct light_stop {
    std::array<uint8_t, 3> color = { { 255, 255, 255 } };
    uint8_t alpha = 150;
};

// Easing applied to the hue blend between consecutive stops and to the alpha ramps.
enum class vfx_easing : int {
    linear,
    ease_in,
    ease_out,
    smoothstep,
    last
};

template <typename E> struct enum_traits;
template<>
struct enum_traits<vfx_easing> {
    static constexpr vfx_easing last = vfx_easing::last;
};

struct explosion_light {
    public:
        void load( const JsonObject &jo, std::string_view src );
        void check() const;

        std::vector<light_stop> stops;
        vfx_easing easing = vfx_easing::linear;
        float wave_travel = 0.38f;
        float wave_gap = 0.25f;
        float rise = 0.05f;
        float fade = 0.1f;
        float blend = 0.05f;
        float spread_jitter = 0.07f;
        float color_jitter = 0.05f;
        float flicker = 0.18f;
        float duration_base_ms = 120.0f;
        float duration_per_tile_ms = 45.0f;
        float duration_min_ms = 150.0f;
        float duration_max_ms = 900.0f;
        float screen_shake_magnitude = 0.0f;
        float screen_shake_duration_ms = 0.0f;
        bool shockwave = false;
        float shockwave_strength = 0.0f;
        float shockwave_speed = 1.0f;
        float shockwave_thickness = 1.5f;
        std::array<uint8_t, 3> color_a = { { 255, 215, 70 } };
        std::array<uint8_t, 3> color_b = { { 210, 40, 0 } };
        uint8_t alpha_a = 150;
        uint8_t alpha_b = 70;

        // Used by generic_factory
        explosion_light_str_id id;
        std::vector<std::pair<explosion_light_str_id, mod_id>> src;
        bool was_loaded = false;
};

#endif // CATA_SRC_EXPLOSION_LIGHT_H
