-- Judgment Day: ending screens.
--
-- Each screen is selected by priority and a registered condition handler that
-- matches the ending stored in world state.  Non-lethal endings (Iron Crown,
-- Quiet Coast) keep playing and fire on eventual death; the Exodus ending is
-- shown immediately through services.gameplay.end_run.

local end_screens = {}

function end_screens.register(mod, state)
    local function condition(name, ending)
        mod:handler(name, function(_payload)
            return state.ending() == ending
        end, 1)
    end

    condition("jd_end_screen_iron_crown_condition", state.ENDING_IRON_CROWN)
    condition("jd_end_screen_horizon_condition", state.ENDING_HORIZON)
    condition("jd_end_screen_exodus_condition", state.ENDING_EXODUS)
    condition("jd_end_screen_quiet_coast_condition", state.ENDING_QUIET_COAST)

    local iron = mod:end_screen {
        id = "jd_iron_crown",
        picture = "ascii_portal_storm_win",
        priority = 150,
        last_words_label = "Final transmission",
    }
    iron:condition("jd_end_screen_iron_crown_condition")
    iron:info(0, 0, "THE IRON CROWN")
    iron:info(0, 2, "Your body is a fortress now, and Balthazar speaks through it.")
    iron:info(0, 3, "The armies you lead will outlast the man you were.")

    local horizon = mod:end_screen {
        id = "jd_horizon",
        picture = "ascii_portal_storm_win",
        priority = 151,
        last_words_label = "Last thought",
    }
    horizon:condition("jd_end_screen_horizon_condition")
    horizon:info(0, 0, "THE HORIZON")
    horizon:info(0, 2, "Melchior saw every future and chose this one.")
    horizon:info(0, 3, "Hub 01 hums on, wearing what is left of you.")

    local exodus = mod:end_screen {
        id = "jd_exodus",
        picture = "ascii_tombstone",
        priority = 152,
        last_words_label = "Left behind",
    }
    exodus:condition("jd_end_screen_exodus_condition")
    exodus:info(0, 0, "THE EXODUS")
    exodus:info(0, 2, "The gate closed behind you. Somewhere, another deadland waits.")
    exodus:info(0, 3, "You are not the first to leave, and you will not be the last.")

    local quiet = mod:end_screen {
        id = "jd_quiet_coast",
        picture = "ascii_portal_storm_win",
        priority = 153,
        last_words_label = "Final words",
    }
    quiet:condition("jd_end_screen_quiet_coast_condition")
    quiet:info(0, 0, "THE QUIET COAST")
    quiet:info(0, 2, "You paid what the rift asked, and a little more.")
    quiet:info(0, 3, "The storms are only weather now. The coast is quiet.")
end

return end_screens
