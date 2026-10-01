-- Judgment Day: ending epilogue snippets.
--
-- Each coda is a snippet category appended to a native faction at the moment
-- its ending resolves (and re-applied on load).  The category id is what
-- services.factions.add_epilogue references.

local epilogues = {}

function epilogues.register(mod)
    local iron = mod:snippet_category { id = "jd_epilogue_iron_crown" }
    iron:text(
        "Those who saw you after the rift closed did not see a person. They saw "
        .. "the machine Balthazar built, and the armies it led. The Iron Crown "
        .. "did not rule. It endured, and it never stopped.")

    local horizon = mod:snippet_category { id = "jd_epilogue_horizon" }
    horizon:text(
        "Hub 01's core flared once and went quiet. Melchior no longer answered "
        .. "the intercom. Somewhere in the dark, a mind that could see every "
        .. "possible future chose to stop looking.")

    local exodus = mod:snippet_category { id = "jd_epilogue_exodus" }
    exodus:text(
        "The gate held just long enough. Rubik left a crate of anaesthetic and a "
        .. "note in a language no one here could read. The world went on without "
        .. "you, and the storms did not care.")

    local quiet = mod:snippet_category { id = "jd_epilogue_quiet_coast" }
    quiet:text(
        "The rift closed and the storms thinned to ordinary weather. The coast "
        .. "is quiet now. Something was spent to make it so, and no two survivors "
        .. "agree on what.")
end

return epilogues
