-- Judgment Day: Lua-owned dialogue topics and native topic extensions.
--
-- We own the "Judgment Day" topics outright and graft an entry point onto
-- Balthazar's existing intercom conversation.  Lore is always available; the
-- optional content mods only change flavour.

local boyd = require("boyd")
local state = require("runtime.state")
local balthazar = require("runtime.balthazar")
local hub = require("runtime.hub")
local exodii = require("runtime.exodii")
local sources = require("runtime.sources")
local integration = require("runtime.integration")

local dialogue = {}

-- Responses injected into the native Balthazar intercom conversation.
local function intercom_responses(_context)
    if state.act() == state.ACT_INACTIVE then
        return {}
    end
    return {
        {
            text = "About those storm readings...",
            topic = "jd_alignment_brief",
        },
    }
end

-- Responses injected into the native Hub 01 intercom conversation.
local function hub_responses(_context)
    if state.act() < state.ACT_ANCHORS then
        return {}
    end
    return {
        {
            text = "About the stormfront...",
            topic = "jd_hub_alignment",
        },
    }
end

-- Responses injected into the native Exodii merchant conversation.
local function exodii_responses(_context)
    if state.act() < state.ACT_ANCHORS then
        return {}
    end
    return {
        {
            text = "About the rift in the sky...",
            topic = "jd_exodii_alignment",
        },
    }
end

local function register_topics()
    boyd.dialogue.register_topic {
        id = "jd_alignment_brief",
        dynamic_line = function(_context)
            if integration.has_psionics() then
                return "The intercom hums. \"You feel it too, don't you? The "
                    .. "precognition. XEDRA called it NOBLE HORIZON. Melchior calls "
                    .. "it a forecast. I call it a countdown.\""
            end
            return "The intercom hums. \"You've seen the same data I have. "
                .. "Five instruments, all measuring the same failure. The "
                .. "stormfront is not weather. It is a door.\""
        end,
        responses = {
            { text = "What do you want from me?", topic = "jd_balthazar_alignment" },
            { text = "I should go.", topic = "TALK_DONE" },
        },
    }

    boyd.dialogue.register_topic {
        id = "jd_balthazar_alignment",
        dynamic_line = function(_context)
            if balthazar.has_power_grid() then
                return "\"You already hold my governor. There is one more thing "
                    .. "I can give you: a body that will not fail when the rift "
                    .. "opens. Say the word and it is yours.\""
            end
            return "\"There is a governor in my bunker's grid that can bind the "
                .. "rift. Bring me a reason to trust you with it, and I will show "
                .. "you what I am building.\""
        end,
        responses = function(_context)
            local out = {}
            if not balthazar.has_power_grid() then
                table.insert(out, { text = "Hand over the power governor.",
                                    topic = "jd_balthazar_grid_offer" })
            end
            if balthazar.iron_crown_available() then
                table.insert(out, { text = "Give me the crown.", topic = "jd_iron_crown_confirm" })
            end
            table.insert(out, { text = "Not yet.", topic = "TALK_DONE" })
            return out
        end,
    }

    boyd.dialogue.register_topic {
        id = "jd_balthazar_grid_offer",
        dynamic_line = function(_context)
            return "\"The governor will bind the grid to your anchor array. The "
                .. "lights may not forgive me, but I was never fond of them.\""
        end,
        responses = {
            {
                text = "Take it.",
                topic = "TALK_DONE",
                on_select = function(context)
                    return balthazar.take_grid(context)
                end,
            },
            { text = "Not yet.", topic = "TALK_DONE" },
        },
    }

    boyd.dialogue.register_topic {
        id = "jd_balthazar_grid_sealed",
        dynamic_line = function(_context)
            return "\"There. Four instruments, all singing the same doomed note. "
                .. "Find the fifth at the sea.\""
        end,
        responses = {
            { text = "Understood.", topic = "TALK_DONE" },
        },
    }

    boyd.dialogue.register_topic {
        id = "jd_iron_crown_confirm",
        dynamic_line = function(_context)
            return "\"This will hurt. Most of you will still be you afterward. "
                .. "Enough of you, anyway.\""
        end,
        responses = {
            {
                text = "Do it.",
                topic = "TALK_DONE",
                on_select = function(context)
                    return balthazar.begin_iron_crown(context)
                end,
            },
            { text = "No. Not like this.", topic = "TALK_DONE" },
        },
    }

    boyd.dialogue.register_topic {
        id = "jd_iron_crown_sealed",
        dynamic_line = function(_context)
            return "The intercom is silent, but you can still hear him. You "
                .. "always will, now."
        end,
        responses = {
            { text = "Leave.", topic = "TALK_DONE" },
        },
    }

    boyd.dialogue.register_topic {
        id = "jd_iron_crown_declined",
        dynamic_line = function(_context)
            return "\"Not yet, then. The door is patient. I am not.\""
        end,
        responses = {
            { text = "Understood.", topic = "TALK_DONE" },
        },
    }

    -- Hub 01 -----------------------------------------------------------------
    boyd.dialogue.register_topic {
        id = "jd_hub_alignment",
        dynamic_line = function(_context)
            return "A voice that is not quite one voice. \"The intercom has been "
                .. "collecting the same readings. We built the instruments. We "
                .. "never asked what they were measuring. Take them.\""
        end,
        responses = function(_context)
            local out = {}
            if not state.has_anchor(state.ANCHOR_HUB) then
                table.insert(out, { text = "Hand over the HEW weather core.",
                                    topic = "jd_hub_core_offer" })
            end
            if not state.has_anchor(state.ANCHOR_LIXA) then
                table.insert(out, { text = "And the LIXA resonance map.",
                                    topic = "jd_lixa_offer" })
            end
            table.insert(out, { text = "Not yet.", topic = "TALK_DONE" })
            return out
        end,
    }

    boyd.dialogue.register_topic {
        id = "jd_hub_core_offer",
        dynamic_line = function(_context)
            return "\"The weather core. Every storm since the Cataclysm is "
                .. "recorded on it, and every storm points at the same hole in "
                .. "the world.\""
        end,
        responses = {
            {
                text = "Take it.",
                topic = "TALK_DONE",
                on_select = function(context)
                    return hub.take_core(context)
                end,
            },
            { text = "Not yet.", topic = "TALK_DONE" },
        },
    }

    boyd.dialogue.register_topic {
        id = "jd_lixa_offer",
        dynamic_line = function(_context)
            return "\"The LIXA array heard the rift before anyone saw it. This "
                .. "plate is its last recording. We have no further use for it.\""
        end,
        responses = {
            {
                text = "Take it.",
                topic = "TALK_DONE",
                on_select = function(context)
                    return hub.take_lixa(context)
                end,
            },
            { text = "Not yet.", topic = "TALK_DONE" },
        },
    }

    -- Exodii -----------------------------------------------------------------
    boyd.dialogue.register_topic {
        id = "jd_exodii_alignment",
        dynamic_line = function(_context)
            return "Rubik does not smile. \"Seen this before. Every deadland has "
                .. "a door at the end of it. You're at the door.\""
        end,
        responses = function(_context)
            local out = {}
            if not state.has_anchor(state.ANCHOR_EXODII) then
                table.insert(out, { text = "Lend me the Exodii resonator.",
                                    topic = "jd_exodii_resonator_offer" })
            end
            table.insert(out, { text = "Not yet.", topic = "TALK_DONE" })
            return out
        end,
    }

    boyd.dialogue.register_topic {
        id = "jd_exodii_resonator_offer",
        dynamic_line = function(_context)
            return "\"Old thing. Hums near thin places. Bring it back, or don't. "
                .. "Great Grey'll know either way.\""
        end,
        responses = {
            {
                text = "Take it.",
                topic = "TALK_DONE",
                on_select = function(context)
                    return exodii.take_resonator(context)
                end,
            },
            { text = "Not yet.", topic = "TALK_DONE" },
        },
    }

    -- Mod-sourced crafting components.  Buying the component needs the faction's
    -- currency and a non-hostile NPC; killing the faction boss skips all of it,
    -- so the boss route is the preferred one.
    local function buy_response(bit, text)
        return {
            text = text,
            topic = "TALK_DONE",
            on_select = function(_context)
                sources.buy_component(bit)
                return "TALK_DONE"
            end,
        }
    end

    local function trade_responses(bit, buy_text)
        return function(_context)
            return {
                buy_response(bit, buy_text),
                { text = "Not yet.", topic = "TALK_DONE" },
            }
        end
    end

    local function xedra_responses(bit)
        return function(_context)
            local out = {}
            if sources.needs_relic(bit) then
                table.insert(out, {
                    text = "Give me the reliquary.",
                    topic = "TALK_DONE",
                    on_select = function(_context)
                        sources.give_relic(bit)
                        return "TALK_DONE"
                    end,
                })
            end
            table.insert(out, buy_response(bit, "I will buy an interface module."))
            table.insert(out, {
                text = "Where can I find a mortuary?",
                topic = "TALK_DONE",
                on_select = function(_context)
                    sources.mark_ritual_site()
                    return "TALK_DONE"
                end,
            })
            table.insert(out, { text = "Not yet.", topic = "TALK_DONE" })
            return out
        end
    end

    boyd.dialogue.register_topic {
        id = "jd_src_xedra_npc",
        dynamic_line = function(_context)
            return "\"Put down the thing hunting my people - the Anathema - and the "
                .. "weather core is yours. Or buy an interface module from me and "
                .. "build your own. Take my reliquary; anoint a slab in a mortuary "
                .. "after dark and it will come. Ask, and I will mark the nearest.\""
        end,
        responses = xedra_responses(state.ANCHOR_HUB),
    }

    boyd.dialogue.register_topic {
        id = "jd_src_magiclysm_npc",
        dynamic_line = function(_context)
            return "\"The resonator? Put down a black dragon and I will hand one "
                .. "over. Otherwise buy an adapter from my forge and build one "
                .. "yourself - if you have the skill and the patience.\""
        end,
        responses = trade_responses(state.ANCHOR_EXODII,
            "I will buy an Exodii adapter."),
    }

    boyd.dialogue.register_topic {
        id = "jd_src_arcana_npc",
        dynamic_line = function(_context)
            return "\"Kill the archon that walks the temple and the governor is "
                .. "yours. Or buy a regulator from me and bind your own - the "
                .. "works take a very long time.\""
        end,
        responses = trade_responses(state.ANCHOR_BALTHAZAR,
            "I will buy an arcane regulator."),
    }

    -- The Lua-authored MindOverMatter NPC.
    boyd.dialogue.register_topic {
        id = "jd_mom_tech_topic",
        dynamic_line = function(_context)
            return "\"The LIXA plate? I can part with a resonance coupler for the "
                .. "right price. Or go bother A57 and take it off the body. Your "
                .. "funeral.\""
        end,
        responses = trade_responses(state.ANCHOR_LIXA,
            "I will buy a resonance coupler."),
    }
end

local function mod_npc_response(text, topic)
    return function(_context)
        return { { text = text, topic = topic } }
    end
end

local function extend_native_topics()
    local descriptor = {
        id = "TALK_BALTHAZAR_INTERCOM_MAIN",
        insert_before_standard_exits = true,
        responses = intercom_responses,
    }
    boyd.dialogue.extend_topic(descriptor)

    boyd.dialogue.extend_topic {
        id = "TALK_BALTHAZAR_INTERCOM",
        insert_before_standard_exits = true,
        responses = intercom_responses,
    }

    boyd.dialogue.extend_topic {
        id = "TALK_ROBOFAC_INTERCOM",
        insert_before_standard_exits = true,
        responses = hub_responses,
    }

    boyd.dialogue.extend_topic {
        id = "TALK_EXODII_MERCHANT",
        insert_before_standard_exits = true,
        responses = exodii_responses,
    }

    boyd.dialogue.extend_topic {
        id = "TALK_EXODII_MERCHANT_Talk",
        insert_before_standard_exits = true,
        responses = exodii_responses,
    }

    -- Optional Mod NPC alternative paths.  Extending a topic that does not
    -- exist is inert, so these are safe when the Mod is not loaded.
    boyd.dialogue.extend_topic {
        id = "TALK_VAMPIRE_HUNTER_LEADER",
        insert_before_standard_exits = true,
        responses = mod_npc_response("About that XEDRA instrument…",
                                     "jd_src_xedra_npc"),
    }

    boyd.dialogue.extend_topic {
        id = "TALK_FORGE_LORD",
        insert_before_standard_exits = true,
        responses = mod_npc_response("About the resonator in your vault…",
                                     "jd_src_magiclysm_npc"),
    }

    boyd.dialogue.extend_topic {
        id = "TALK_HERMIT",
        insert_before_standard_exits = true,
        responses = mod_npc_response("About the thing in your safe…",
                                     "jd_src_arcana_npc"),
    }
end

function dialogue.configure(_mod)
    register_topics()
    extend_native_topics()
end

return dialogue
