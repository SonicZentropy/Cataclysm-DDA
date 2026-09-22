local content = {}

function content.register(mod, behaviour)
    mod:mutation_category {
        id = "LUA_TUTORIAL_CAT",
        name = "Lua Adept",
        mutagen_message = "A sensation of logical clarity flows through your mind.",
        memorial_message = "Mastered the paradigms of pure Lua architecture.",
        skip_consistency_test = true,
    }

    local modifier = mod:character_modifier {
        id = "mod_lua_first_crafting_efficiency",
        description = "Increases crafting and learning speed through methodical Lua scripting understanding.",
        operation = "multiply",
    }
    modifier:evaluate_with(behaviour.eval_craft_speed)
end

return content
