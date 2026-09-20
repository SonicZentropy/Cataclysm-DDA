Attribute Mechanics

This mod uses an enchantment-based approach to track newly added attributes.

The attributes that should be added are:

    Qi Max (base 100)

    Qi Power (base 100)

    Metal/Wood/Water/Fire/Earth/Ice/Wind/Lightning polarization (base 1)

Here is a numerical design reference:

    A breakthrough across a major realm may increase values by an order of magnitude

    Within a single realm, early/mid/late stages also have power divisions measured in multiples, but they are not insurmountable

Cultivation

Cultivation is heavily influenced by cultivation arts, but overall there are some commonalities:

    You cannot cultivate too many times in a single day, to prevent the game from turning into a boring meditation simulator. (Implemented: a single meditation cast ≈ 16 minutes; about 4 consecutive sessions fill mental fatigue, and gains are cut off to zero as one "round"; slow fatigue recovery makes roughly 2 rounds per day natural. See magic/meditation.json and vitamins/qi_fatigue.json.)

    Polarization in non-native attributes (except for generating attributes) hinders cultivation. (Implemented, see "Polarization Hinders Cultivation" below.)

Polarization Hinders Cultivation (Implemented)

Determining the "native system" = the five-phase element of the currently practiced breathing art (judged by the art, not by identifying the main cultivation system). Among the five phases, aside from itself and its generating phase, the rest are exactly the two overcoming-adjacent positions (the one that overcomes me + the one I overcome), so "non-native and non-generating" is exactly these two overcoming channels. Meditation experience in the shared resolution EOC is divided by the overcoming hindrance divisor = the product of the polarization of these two overcoming channels, with a divisor cap of 4 (at most slowed to 1/4) and a minimum of 1 (no penalty):
Practiced System	What Overcomes Me	What I Overcome	Hindrance Divisor
Wood	Metal (Metal overcomes Wood)	Earth (Wood overcomes Earth)	polarization_metal × polarization_earth
Fire	Water (Water overcomes Fire)	Metal (Fire overcomes Metal)	polarization_water × polarization_metal
Earth	Wood (Wood overcomes Earth)	Water (Earth overcomes Water)	polarization_wood × polarization_water
Metal	Fire (Fire overcomes Metal)	Wood (Metal overcomes Wood)	polarization_fire × polarization_wood
Water	Earth (Earth overcomes Water)	Fire (Water overcomes Fire)	polarization_earth × polarization_fire

    Specializing in one path or stacking only generating combinations (e.g., Fire + Earth, Fire generates Earth) keeps both overcoming channels at neutral 1, divisor 1, no penalty—encouraging specialization and generating pairings.

    Mixing two overcoming systems (e.g., Fire + Water) raises the corresponding overcoming channel (carrier trait native system +0.3→1.3), increasing the divisor and slowing things down the more imbalanced it becomes.

    Implementation: each five-phase breathing art's effect_str points to its own phase wrapper EOC (EOC_immortal_path_meditate_phase_<art>), which first sets u_qi_pol_hinder and then run_eocs the shared resolution EOC; basic breathing arts/demonic arts go through _phase_neutral (divisor 1). Neutral breathing arts have no five-phase bias and are not penalized.

Attribute Channel Implementation

This fork has no string-keyed enchantment channel (`u_enchant_val` does not exist here), so the attributes are implemented purely in JSON by deriving them from the character's realm stage and carrier traits. Each attribute has a jmath read function in `jmath/qi_formulas.json`, and the formulas read `u_spell_level('realm_qi_refining')` and `u_has_trait(...)` directly, so they are always in sync with no recompute pass:
Attribute	Read Function	Base	Formula / Sources
Qi Max	immortal_path_qi_max()	100	(100 + Qi Refining stage × 20 + Still as the Deep × 30) × (1 + u_qi_max_mult)
Qi Power	immortal_path_qi_power()	100	(100 + Qi Refining stage × 8) × (1 + u_qi_power_mult)
Attribute polarization (eight systems)	immortal_path_polarization_<phase>()	1	1 + carrier trait × 0.3, times (1 + u_polarization_<phase>_mult)

    Real enchantments are still used for the non-attribute passives (HP regen, stamina regen, melee damage, armor, knockback/knockdown resist, cold resistance, MOD_HEALTH), which the engine already supports via the mutation `enchantments` `values` array. Only the new attributes (qi cap, qi power, polarization) are derived in jmath.
    The reserved `u_*_mult` variables are the multiplicative channel for future elixirs/magic tools: an unset variable reads as 0, i.e. ×1, so nothing is required until such content exists. Adding a new additive source means adding a term to the relevant jmath formula (or, for a trait, a `u_has_trait` term).

    Polarization base 1 = neutral: even without cultivating a system, you can still cast that system's spells, just without bias bonuses. Ice/Wind/Lightning currently have no supporting cultivation arts; the channels are in place first, with values fixed at 1, reserved for later.

    For spell power formulas, see spell-design: power = base × (qi_power/100) × corresponding polarization; proficiency does not enter power.
