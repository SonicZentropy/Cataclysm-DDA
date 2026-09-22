local boyd = require("boyd")
local tasks_mod = require("runtime.tasks_and_state")
local probe = require("runtime.hook_probe")

local ui = {}
local mod_ref = nil

local function sandbox_reminder(task)
    if task and task.payload and task.payload.text then
        boyd.presentation.notice(task.payload.text)
    end
end

function ui.configure(mod)
    mod_ref = mod
    mod:handler("lua_first_sandbox_reminder", sandbox_reminder, 1)
end

local function show_chapter_dialog(title, text)
    boyd.presentation.notice("[" .. title .. "]\n\n" .. text)
end

function ui.open_codex_menu(context)
    while true do
        local choice = boyd.presentation.choose("=== boyd Lua Native Mod Developer Tutorial & Debug Terminal ===", {
            {
                id = "chapter_1",
                label = "1. Zero-Configuration Discovery & mod.lua Metadata",
                description = "Directory-as-Mod, the main.lua entry point, and native boyd.ModDefinition metadata",
            },
            {
                id = "chapter_2",
                label = "2. Native Items & Tools",
                description = "ItemDefinition, qualities/materials/durability, and named on_use behavior callbacks",
            },
            {
                id = "chapter_3",
                label = "3. Recipes, Uncrafting & Proficiencies",
                description = "RecipeDefinition, tool qualities, reusable requirements, and reversible uncrafting",
            },
            {
                id = "chapter_4",
                label = "4. Monsters & Behavior-Tree AI",
                description = "MonsterDefinition, species, custom attacks, harvest tables, and behavior trees",
            },
            {
                id = "chapter_5",
                label = "5. Mutations & Character Modifiers",
                description = "MutationCategory, traits, and named Lua character modifiers",
            },
            {
                id = "chapter_6",
                label = "6. Magic & Dynamic Policies",
                description = "MagicType, energy source, leveling experience, and casting-failure policies",
            },
            {
                id = "chapter_7",
                label = "7. Emissions & Dynamic Environment",
                description = "EmissionDefinition, static fallback, and dynamic profile policies",
            },
            {
                id = "chapter_8",
                label = "8. Delayed Tasks, Hooks & Persistent State",
                description = "boyd.tasks, boyd.state.character/world, and lifecycle hooks",
            },
            {
                id = "sandbox",
                label = "🛠️ Interactive Developer Sandbox",
                description = "Spawn example items, summon the tutorial monster, test delayed tasks and state updates",
            },
            {
                id = "inspector",
                label = "📊 Live State Inspector",
                description = "Inspect the character and world persistent variables and environment data in the save",
            },
            {
                id = "diagnostics",
                label = "🧪 Run Native Self-Diagnostics",
                description = "Run local API integrity assertion tests and view the diagnostic report",
            },
            {
                id = "exit",
                label = "🚪 Close Developer Codex",
                description = "Close the terminal and return to the game world",
            },
        })

        if not choice or choice == "exit" then
            break
        elseif choice == "chapter_1" then
            show_chapter_dialog(
                "Chapter 1: Zero-Configuration Discovery & mod.lua Metadata",
                "• Zero-config discovery: just place main.lua in the Mod root; no modinfo.json is required.\n" ..
                "• mod.lua: optional advanced metadata returning boyd.ModDefinition { id, name, version, dependencies }.\n" ..
                "• Module layout: put data definitions in content/ and behavior logic in runtime/, loaded with local require.\n" ..
                "• Transactions and safety: Platform v1 stages content in a load-time transaction with conflict rollback; Lua receives generation-safe handles."
            )
        elseif choice == "chapter_2" then
            show_chapter_dialog(
                "Chapter 2: Native Items & Tools",
                "• Item definition: boyd.content.Item { id, name, description, symbol }.\n" ..
                "• Properties: :mass_grams(), :volume_ml(), :price_cents(), :material(), :quality().\n" ..
                "• Use behavior: :on_use(handler_id, label) binds an item to a named Lua handler.\n" ..
                "• Example items: lua_first_omnitool (multitool vibro-blade), lua_first_nano_tonic (nano injector)."
            )
        elseif choice == "chapter_3" then
            show_chapter_dialog(
                "Chapter 3: Recipes, Uncrafting & Proficiencies",
                "• Basic recipe: boyd.content.Recipe { id, result, skill, difficulty, duration_moves, autolearn }.\n" ..
                "• Components and tools: :component_any({ choices }), :tool_any({ choices }).\n" ..
                "• Uncrafting: set uncraft = true to break an item back into base parts.\n" ..
                "• Tool qualities and proficiencies: supports custom boyd.content.ToolQuality and boyd.content.Proficiency."
            )
        elseif choice == "chapter_4" then
            show_chapter_dialog(
                "Chapter 4: Monsters & Behavior-Tree AI",
                "• Monster definition: boyd.content.Monster { id, name, symbol, color, hp, speed, default_faction }.\n" ..
                "• Attacks and harvest: :attack() binds a MonsterAttack, :harvest() binds a HarvestDefinition table.\n" ..
                "• Behavior trees: built from boyd.content.Behavior nodes.\n" ..
                "• Policy callbacks: :when() tests execution conditions, :score() evaluates utility score."
            )
        elseif choice == "chapter_5" then
            show_chapter_dialog(
                "Chapter 5: Mutations & Character Modifiers",
                "• Mutation category: boyd.content.MutationCategory { id, name, threshold_mutation, mutagen_message }.\n" ..
                "• Mutation traits: boyd.content.MutationType { id } declares a stable trait id.\n" ..
                "• Character modifiers: boyd.content.CharacterModifier { id, description, operation }.\n" ..
                "• Dynamic calculation: :evaluate_with(handler_id) binds a named Lua function computing a multiplier or bonus."
            )
        elseif choice == "chapter_6" then
            show_chapter_dialog(
                "Chapter 6: Magic & Dynamic Policies",
                "• Magic type: boyd.content.MagicType { id, energy, cannot_cast_message, failure_cost_fraction }.\n" ..
                "• Experience and leveling: :progression() binds level and required-experience policies.\n" ..
                "• Casting and failure: :casting_experience() computes cast XP, :on_failure() triggers failure backlash."
            )
        elseif choice == "chapter_7" then
            show_chapter_dialog(
                "Chapter 7: Emissions & Dynamic Environment",
                "• Field emission: boyd.content.Emission { id, field, intensity, quantity, chance }.\n" ..
                "• Static fallback: provides default gas/particle emission parameters.\n" ..
                "• Dynamic profile: :profile(handler_id) binds a named policy that dynamically adjusts smoke and concentration from position and environment."
            )
        elseif choice == "chapter_8" then
            show_chapter_dialog(
                "Chapter 8: Delayed Tasks, Hooks & Persistent State",
                "• Persistent state: boyd.state.character.get/set and boyd.state.world.get/set are written to the save automatically.\n" ..
                "• Delayed tasks: boyd.tasks.after(turns, handler_id, payload, version, owner) schedules a one-shot countdown task.\n" ..
                "• Recurring tasks: world-level/character-level persistent tasks resume across save/load.\n" ..
                "• Native hooks: boyd.runtime.hook(hook_name, handler_id) listens to real-time in-game combat, crafting, and other events."
            )
        elseif choice == "sandbox" then
            while true do
                local sb_choice = boyd.presentation.choose("=== Interactive Developer Sandbox ===", {
                    { id = "task_demo", label = "⏳ Schedule a 5-turn delayed task", description = "Use boyd.tasks.after to set a world-level reminder task" },
                    { id = "tonic_demo", label = "💊 Tonic gameplay notes", description = "Battery consumption, stamina pulses, and cooldown rules" },
                    { id = "inc_state", label = "📈 Manually increment the character persistent counter", description = "Increments boyd.state.character['dev_sandbox_counter']" },
                    { id = "hook_probe_toggle", label = "🎣 Toggle hook probe verbose mode", description = "Emit a notice for every native hook firing, or view the counters in the Live State Inspector" },
                    { id = "back", label = "⬅️ Back to main menu", description = "Return to the developer codex main menu" },
                })
                if not sb_choice or sb_choice == "back" then
                    break
                elseif sb_choice == "task_demo" then
                    mod_ref:after(5, "lua_first_sandbox_reminder", sandbox_reminder, {
                        text = "[Sandbox task reminder] The 5-turn delayed task fired on time!",
                    }, { version = 1, scope = "world" })
                    boyd.presentation.notice("5-turn delayed task scheduled! Wait 5 turns in-game to see the effect.")
                elseif sb_choice == "tonic_demo" then
                    boyd.presentation.notice("Carry a purification cell and use the tonic device: restores 100 stamina every ten seconds, three times, with a sixty-second cooldown. Remaining pulses resume after save/reload.")
                elseif sb_choice == "inc_state" then
                    local cur = boyd.state.character.get("dev_sandbox_counter", 0) + 1
                    boyd.state.character.set("dev_sandbox_counter", cur)
                    boyd.presentation.notice("Character persistent counter updated to: " .. cur)
                elseif sb_choice == "hook_probe_toggle" then
                    probe.toggle()
                end
            end
        elseif choice == "inspector" then
            local charm_uses = boyd.state.character.get("cleanwater_charm_uses", 0)
            local crafts = boyd.state.character.get("lua_first_crafts_total", 0)
            local melees = boyd.state.character.get("lua_first_melee_encounters", 0)
            local tonic_ticks = boyd.state.character.get("lua_first_tonic_ticks", 0)
            local tonic_active = boyd.state.character.get("tonic_active", false)
            local tonic_task = boyd.state.character.get("tonic_task", 0)
            local custom_counter = boyd.state.character.get("dev_sandbox_counter", 0)
            local world_init = boyd.state.world.get("cleanwater_example_initialized", false)
            local world_reminders = boyd.state.world.get("cleanwater_example_reminders", 0)
            local dim = boyd.services.gameplay.environment.dimension()

            local info = "[Character State]\n" ..
                "• Clean-water charm uses (cleanwater_charm_uses): " .. tostring(charm_uses) .. "\n" ..
                "• Crafting events total (lua_first_crafts_total): " .. tostring(crafts) .. "\n" ..
                "• Melee encounters total (lua_first_melee_encounters): " .. tostring(melees) .. "\n" ..
                "• Nano-recovery pulses (lua_first_tonic_ticks): " .. tostring(tonic_ticks) .. "\n" ..
                "• Nano-tonic active (tonic_active): " .. tostring(tonic_active) .. "\n" ..
                "• Nano-tonic pending task (tonic_task): " .. tostring(tonic_task) .. "\n" ..
                "• Sandbox debug counter (dev_sandbox_counter): " .. tostring(custom_counter) .. "\n\n" ..
                "[World State]\n" ..
                "• World-ready initialized (initialized): " .. tostring(world_init) .. "\n" ..
                "• World reminders fired (reminders): " .. tostring(world_reminders) .. "\n" ..
                "• Current dimension (dimension): " .. tostring(dim) .. "\n\n" ..
                probe.report_lines()

            boyd.presentation.notice(info)
        elseif choice == "diagnostics" then
            local report = tasks_mod.run_diagnostics()
            boyd.presentation.notice(report)
        end
    end

    return 0
end

return ui
