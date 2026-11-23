# Disabling the wounds system

The upstream wounds system (`src/wound.{h,cpp}`, `bodypart::add_wound` and
friends) is the only source of wound state in this fork, and it is fragile in
its current form.  For debugging and for saves that got wedged by it, the fork
ships a single switch that turns it off completely.

## Option

| Option | Page | Default |
|---|---|---|
| `DISABLE_WOUNDS` ("Disable wounds") | **Options → Debug** | off |

## Behaviour while enabled

* **No new wounds, from any source.**  `bodypart::add_wound()` and
  `bodypart::add_or_worsen_wound()` (both overloads) return immediately, which
  covers combat (`Character::apply_random_wound_from_damage` →
  `Character::apply_wound`), dialogue effects (`u_add_wound`), Lua
  (`services.wounds.add`), wound treatment (`ACT_TREAT_WOUND`) and the debug
  medical UI.
* **Existing wounds are removed.**  `Character::update_wounds()` clears every
  body part before doing any per-turn wound work, so any wound already on the
  avatar or an NPC is gone on their next turn.  `Character::remove_all_wounds()`
  is the helper; it also refreshes perceived-pain morale.
* Turning the option back off restores normal behaviour immediately; nothing is
  recorded about the wounds that were removed.

## Entry points

* **Options → Debug → Disable wounds** — plain boolean, applies on the next turn.
* **Debug menu → Game… → Toggle disable wounds** (hotkey `w`), and the same
  action in the ImGui debug console (category `Game`, search
  `wound wounds bleeding disable debug`) — flips the option, saves it, and
  clears the avatar's wounds immediately.

`DEBUG_WOUNDS` (`debugmode::DF_WOUNDS`) still logs the debug-path messages from
`bodypart.cpp`; with the option on those calls are not reached because the
add paths return first.
