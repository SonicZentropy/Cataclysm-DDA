# Judgment Day — quest guide and testing walkthrough

An ending questline for **Hub 01 / Melchior**, the **Exodii**, and **Balthazar**.
It is a Lua-first Platform Mod (`judgement_day`) and ships standalone; no JSON
manifest or EOC is required.

- **Mod id:** `judgement_day`
- **Dependencies:** `dda` only
- **Optional (soft):** `xedra_evolved`, `mindovermatter`, `magiclysm`, `Arcana`
  — the quest is fully playable with or without them. Each loaded Mod sources
  its matching quest item from that Mod's content; see
  [Mod-sourced items](#mod-sourced-items-optional). MindOverMatter also changes
  one dialogue line (a psionic flavour variant).

## Enabling it

1. Start the game with a build that has the Lua Platform enabled.
2. In **World → Mods** (or when creating a new world), enable
   **Judgment Day**. Optionally also enable MindOverMatter and Xedra Evolved.
3. On entering the world you should see:
   *"Judgment Day: the stormfront is restless. Three voices are listening."*

## The premise

Portal storms are the edge of a breach. Melchior (Hub 01's prescient AI), the
Exodii (who have survived deadlands before), and Balthazar (who has quietly
reverse-engineered the pattern to harvest it) are all converging on the same
conclusion. Five instruments — the **Five Anchors** — will open the rift. You
decide who inherits what is left.

The **Rift Index** rises over time as the story advances; you will see bands of
flavour messages as it climbs.

## The Five Anchors

| Anchor | Where | How |
|---|---|---|
| Hub 01 weather core | Robofac intercom | dialogue claim |
| LIXA resonance map | Robofac intercom | dialogue claim |
| Exodii resonator | Rubik, the Exodii merchant | dialogue claim |
| Balthazar power governor | Balthazar's bunker intercom | dialogue claim |
| Tidal anchor | Open salt water, far east | use the anchor item offshore |

---

## Honest play path

1. **Balthazar (start).** Find the Balthazar bunker and use the intercom
   (`TALK_BALTHAZAR_INTERCOM`):
   **"About those storm readings…"** → **"What do you want from me?"** →
   **"Hand over the power governor."**
   - You receive `jd_power_governor`; Act II begins; you are granted
     `jd_anchor_controller`.

2. **Hub 01.** At the Robofac intercom, choose **"About the stormfront…"**, then
   claim the **HEW weather core** and the **LIXA resonance map**. Each grants its
   item.

3. **Exodii.** Talk to Rubik (`TALK_EXODII_MERCHANT`):
   **"About the rift in the sky…"** → **"Lend me the Exodii resonator."**

4. **Ocean (fifth anchor).** Build/bring a boat and sail **east** until you are
   over deep salt water (`t_swater_dp` / `t_swater_sh`). Use the **tidal anchor**
   (`jd_tidal_anchor`). It only deploys over salt water, so a successful deploy
   implies you made the crossing.

5. **The breach.** Use `jd_anchor_controller` once — you travel into the
   `judgement_day_breach` dimension (a nether-glass arena with the rift marked at
   its centre). Use it again to open the finale menu.

> Note: the Hub/Exodii claims only appear once Act II has started (after the
> first anchor is claimed from Balthazar).

---

## Mod-sourced items (optional)

When one of these Mods is loaded, the matching quest item is no longer handed
over by the faction claim. It has **two independent routes**, and the claim
consumes the item when you deliver it:

- **Boss route (preferred):** kill the named boss and the item is yours, free
  and immediate. This still works if the faction NPC hates you.
- **Craft route (slow):** buy a component from that Mod's quest NPC for the
  faction's currency, then craft the item from rare parts. Each recipe is
  deliberately brutal — an extremely long craft and high levels in two skills —
  so the boss is the preferred path.

| Item | Mod | Boss (kill → item) | NPC sells component for | Craft skills |
|---|---|---|---|---|
| Hub 01 weather core | Xedra Evolved | Vampiric Anathema (summon the relic at a mortuary after dark) | vampire-hunter leader: `vampire_blood` ×3 | electronics 8 / computer 7 |
| LIXA resonance map | MindOverMatter | "mathematician A57" (`mon_transcendant_alpha_psion`) | PHAVIAN technician (new Lua NPC): `FMCNote` ×40 | electronics 8 / computer 8 |
| Exodii resonator | Magiclysm | black dragon | Forge Lord: `denarius` ×200 | electronics 9 / mechanics 8 |
| Balthazar power governor | Arcana | archon (`mon_archon`) | the Hermit: `CF_golden_scale` ×20 | electronics 8 / mechanics 8 |
| tidal anchor | — | — | — | mechanics 9 / fabrication 8 |

The **anointed reliquary** (needed to summon the Anathema) is given by the
vampire-hunter leader and can also be crafted, so the Xedra boss route never
depends on the NPC's goodwill. Nothing is placed and no NPC branch appears
unless the governing Mod is loaded, so a vanilla-only game is unaffected.

> The Anathema is native endgame content: holy ground, running water, and
> daylight all repel it, so the rite must be performed in a mortuary at night.
> The vampire-hunter leader offers **"Where can I find a mortuary?"** — he marks
> the nearest one on your overmap with a note and tells you roughly which way it
> lies.

---

## The four endings

| Choice | Delivery | Result |
|---|---|---|
| **Take the Iron Crown** (Balthazar) | non-lethal | Near-total machine conversion; play continues; a custom end screen fires on eventual death. |
| **Become the Horizon** (Melchior) | lethal | You merge with the core; death end screen + faction epilogues. |
| **Leave with the Exodii** | run ends | The gate closes behind you; end screen + epilogues, then return to the menu. |
| **Seal the rift and pay the price** | canvas epilogue | Play continues in a quieter, smaller world; end screen on eventual death. |

Each ending appends a coda to the relevant faction's epilogues
(`robofac` / `exodii` / `balthazar_fac`); the codas are re-applied on load.

---

## Debug / fast path

**Debug menu → Lua…** gives you the Platform debugging facilities directly:

- Open Lua console
- Reload Lua Mod scripts
- List active Lua Mods
- Toggle Lua dispatch logging (`LUA_PLATFORM_DEBUG`)
- Toggle example native hook probe (`LUA_PLATFORM_HOOK_PROBE`)

Also, the in-game **Escape menu** now offers **Quit without saving** directly
below **Save and quit**.

### Prime the quest from the Lua console

Open **Debug menu → Console → Lua** and run (it executes in this Mod's state):

```lua
local boyd = require("boyd")
local state = require("runtime.state")
state.set("anchors", 31)              -- all five anchors
state.set("in_breach", false)
state.set_act(state.ACT_BREACH)      -- 3: the controller needs Act IV, not Act II
boyd.services.message("anchors primed")
```

The Act value matters: `state.ACT_ALIGNMENT = 1`, `ACT_ANCHORS = 2`,
`ACT_BREACH = 3`, `ACT_RESOLVED = 4`. Setting the anchor bits alone does not
advance the act (in normal play `anchors.claim`/`check_complete` does).

Then spawn `jd_anchor_controller` (Debug → spawn item) and use it twice: once to
open the breach, once to pick an ending.

### Jump straight to an ending

The ending functions take a context with `:message`, so build a shim:

```lua
local boyd = require("boyd")
local ctx = { message = function(_, t) boyd.services.message(t) end }
local endings = require("runtime.endings")

endings.apply_iron_crown(ctx)   -- non-lethal conversion, keeps playing
endings.apply_quiet_coast(ctx)  -- canvas epilogue, keeps playing
endings.apply_exodus(ctx)       -- end screen, then retires to the menu
endings.apply_horizon(ctx)      -- kills the avatar -> end screen
```

---

## What to verify in an acceptance pass

- **Load:** with and without MindOverMatter / Xedra Evolved; nothing errors.
- **Claims:** Balthazar, Hub (core + LIXA), Exodii, and the ocean anchor each
  claim once and grant their item.
- **Save/load:** claim a couple of anchors, save, quit, reload — state persists;
  if an ending was already resolved, its faction epilogue is re-applied on load.
- **Breach:** `judgement_day_breach` generates the arena (nether-glass floor,
  walls, the graffiti *"The door is patient."*). No vanilla overmap specials
  should appear there.
- **Endings:** each shows its own end screen
  (`THE IRON CROWN / THE HORIZON / THE EXODUS / THE QUIET COAST`).
- **Epilogues:** after an ending, the matching faction coda is printed in the
  end-screen/epilogue flow.

## Known caveats

- The **Exodus** ending retires via `QUIT_NOSAVED`.
- The breach arena is intentionally sparse (no monsters yet); the finale is
  dialogue/menu-driven.
- Anchors are granted directly by their claim dialogues; there are no separate
  spawns or recipes.
