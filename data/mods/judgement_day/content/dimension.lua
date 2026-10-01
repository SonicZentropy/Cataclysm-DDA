-- Judgment Day: the breach dimension.
--
-- A bespoke Lua dimension with its own overmap terrain, region settings, and a
-- scripted mapgen arena.  The arena is a nether-glass platform ringed by walls,
-- with the rift marked at its centre.

local boyd = require("boyd")

local dimension = {}

local BREACH_OTER = "jd_breach_ground"
local BREACH_REGION = "jd_breach_region"
local BREACH_LAYOUT = "jd_breach_layout"
local BREACH_DIMENSION = "judgement_day_breach"

-- Overmap layers run z=+10 (highest) down to z=-10; index 11 is z=0.
-- Sky is open air, the breach is the ground layer, and everything below is
-- solid rock so any stray special placement finds valid underground terrain
-- rather than open air.
local DEFAULT_OTER = {
    "open_air", "open_air", "open_air", "open_air", "open_air",
    "open_air", "open_air", "open_air", "open_air", "open_air",
    BREACH_OTER,
    "empty_rock", "empty_rock", "empty_rock", "empty_rock", "empty_rock",
    "deep_rock", "deep_rock", "deep_rock", "deep_rock", "deep_rock",
}

local BREACH_FLAG = "JUDGEMENT_DAY_BREACH"

local FLOOR = "t_nether_glass_floor"
local WALL = "t_nether_glass_wall"

function dimension.register(mod)
    mod:overmap_terrain {
        id = BREACH_OTER,
        name = "the breach",
        symbol = "~",
        color = "magenta",
        flags = { "NO_ROTATE" },
        monster_density = 0,
    }

    mod:region_settings {
        id = BREACH_REGION,
        -- Non-optional native references must be valid ids, even though this
        -- region places no cities, forests, or roads.
        cities = "no_cities",
        forest_composition = "no_forests",
        map_extras = "no_map_extras",
        terrain_furniture = "default",
        weather = "default",
        connections = {
            intra_city_road_connection = "local_road",
            inter_city_road_connection = "local_road",
            trail_connection = "forest_trail",
            sewer_connection = "sewer_tunnel",
            subway_connection = "subway_tunnel",
            rail_connection = "local_railroad",
        },
        place_roads = false,
        place_swamps = false,
        place_specials = false,
        place_railroads = false,
        neighbor_connections = false,
        default_oter = DEFAULT_OTER,
        default_groundcover = { { FLOOR, 1 } },
        -- Whitelist an unused flag so no vanilla overmap specials (including
        -- mutable ones that would otherwise try to carve tunnels) can place.
        feature_flag_settings = { whitelist = { BREACH_FLAG } },
    }

    mod:add(boyd.content.DimensionRegionLayout {
        id = BREACH_LAYOUT,
        generation_mode = "UNIFORM",
        uniform_region = BREACH_REGION,
    })

    mod:add(boyd.content.Dimension {
        id = BREACH_DIMENSION,
        region_layout = BREACH_LAYOUT,
    })
end

-- Draw the breach arena.  Runs inside the mapgen transaction.
function dimension.generate(payload)
    local context = payload and payload.context
    if context == nil then
        return
    end

    for x = 0, 23 do
        for y = 0, 23 do
            context:set_terrain_id(x, y, FLOOR)
        end
    end

    for i = 0, 23 do
        context:set_terrain_id(i, 0, WALL)
        context:set_terrain_id(i, 23, WALL)
        context:set_terrain_id(0, i, WALL)
        context:set_terrain_id(23, i, WALL)
    end

    -- The rift itself, marked across the floor.
    context:set_terrain_id(11, 11, WALL)
    context:set_terrain_id(11, 12, WALL)
    context:set_terrain_id(12, 11, WALL)
    context:set_terrain_id(12, 12, WALL)
    context:set_graffiti(12, 13, "The door is patient.")
end

function dimension.on_world_ready(_event)
    boyd.services.mapgen.on_generate(
        "jd_breach_mapgen",
        { terrain_ids = { BREACH_OTER }, z_min = -1, z_max = 1 })
end

function dimension.configure(mod)
    mod:handler("jd_breach_mapgen", dimension.generate, 1)
end

return dimension
