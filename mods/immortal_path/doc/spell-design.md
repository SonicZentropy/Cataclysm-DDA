## Classification

In the setting, the various released spells are actually divided into spells, secret arts, and divine abilities.
- Spells basically have no learning requirements
- Secret arts often require learning a specific cultivation art before they can be learned, and are generally recorded at the same time in the cultivation art's manual
- Divine abilities are special abilities derived from cultivation arts; they cannot be learned but are obtained directly

> **First Example · Fireball Technique (Spell)**: `immortal_path_fireball`. Positioned as a "spell"——anyone who can guide qi into the body can practice it, so **no `spell_class` is set** (reading a fragmented scroll will not turn someone into a cultivator out of thin air); the casting threshold is naturally borne by `energy_source: qi` (cannot cast without qi). Fragmented scrolls are more common and cheaper than complete five-phase cultivation art lineages.

### Levels

Overall, arts can still be improved through practice. But unlike mods such as high magic, the influence of art proficiency on effects should be kept within a reasonable range, mainly saving time to a certain extent and increasing success rate; it will not improve just because you train a lot. Instead, your **Qi Power** and **Attribute Polarization** serve as the absolute criteria. **Qi Power** is mainly raised by realm and equipment, while **Attribute Polarization** is largely tied to cultivation arts/equipment with attribute bias.

### Power Formula (Implemented)

Both Qi Power and Attribute Polarization are derived in pure JSON by jmath read functions (`jmath/qi_formulas.json`) from the character's realm stage and carrier traits (this fork has no string-key enchantment channel):

- **Qi Power** `immortal_path_qi_power()` = `(100 + Qi Refining stage × 8) × (1 + u_qi_power_mult)`, base 100. The realm raises it by stage (stage ×8; Qi Refining perfection is 100 + 104 = 204, about 2.0). The reserved `u_qi_power_mult` channel is for future magical treasures/pills (unset = ×1). Spell damage takes **power coefficient = qi_power / 100** (base cultivator 1.0, Qi Refining perfection about 2.0).
- **Attribute Polarization** `immortal_path_polarization_<phase>()` = `(1 + u_has_trait(<phase carrier trait>) × 0.3) × (1 + u_polarization_<phase>_mult)`, base 1 (neutral, no bias). The eight systems (Metal, Wood, Water, Fire, Earth, Ice, Wind, Lightning) each have an independent function; five-phase cultivation art carrier traits each add +0.3 to their own system (→1.3). Ice/Wind/Lightning currently have no cultivation arts, so their formulas contribute only the base 1.

**Paradigm** (taking the Fireball Technique as an example, `damage_type: heat`, Fire phase):
```
min_damage = round( base minimum × (qi_power/100) × polarization_fire )
max_damage = round( base maximum × (qi_power/100) × polarization_fire )
```
- An ordinary person who has only read a fragmented scroll: coefficient 1.0, polarization 1 → base power.
- Qi Refining perfection + practicing a Fire-phase cultivation art: coefficient ≈2, polarization ≈1.3 → about 2.6 times. Power is driven by "realm × cultivation art" and has nothing to do with number of practices, which perfectly matches the setting that "proficiency only saves time/increases success rate."
- `max_level` is retained, and the spell still levels up with practice——the engine uses this to reduce casting time and increase success rate, but it does **not** enter the damage formula.
