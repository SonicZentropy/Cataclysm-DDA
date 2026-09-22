local boyd = require("boyd")

local behaviour = {}

function behaviour.activate(context)
    local uses = boyd.state.character.get("token_uses", 0) + 1
    boyd.state.character.set("token_uses", uses)
    context:message("The Lua token answers directly from handler #" .. uses .. ".")
    return 0
end

function behaviour.world_ready(event)
    local dimension = boyd.services.gameplay.environment.dimension()
    assert(boyd.services.gameplay.strings.all_equal({ dimension, dimension }))
    assert(boyd.services.random.int(1, 1) == 1)
    if not boyd.state.world.get("first_load_seen", false) then
        boyd.state.world.set("first_load_seen", true)
        boyd.tasks.after(10, "remind", { text = "Named Lua task resumed." }, 1, "world")
    end
    if event.new_game then
        boyd.services.message(
            "Lua-first example initialized dimension '" .. dimension .. "'.")
    end
end

function behaviour.remind(task)
    boyd.services.message(task.payload.text)
end

return behaviour
