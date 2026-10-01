local boyd = require("boyd")

return boyd.ModDefinition {
    id = "judgement_day",
    name = "Judgment Day",
    version = "0.1.0",
    authors = { "Cataclysm-BOYD" },
    description = "An ending questline for Hub 01, the Exodii, and Balthazar. "
        .. "MindOverMatter and Xedra Evolved are recommended for the intended "
        .. "experience, but are optional.",
    dependencies = { "dda" },
}
