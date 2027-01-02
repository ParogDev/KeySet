# KeySet

A World of Warcraft: Forever addon that applies a written keybind set to the character you are on: key bindings,
macros and action bar slots, with one command.

## Commands

| Command | What it does |
|---|---|
| `/keyset` | Lists the sets in the addon |
| `/keyset preview` | Prints what `apply` would change. Changes nothing |
| `/keyset apply` | Applies the set for this character's class |
| `/keyset apply overwrite` | Also replaces macros of the same name that KeySet did not write |
| `/keyset pad` | Prints what the controller slots (Blizzard's Gamepad UI) hold and what the set would put there |
| `/keyset pad apply` | Makes the controller slots match the set, replacing what they hold. Run it after training. Priest Shadow only |

`preview` and `apply` take a set name when a class has more than one: `/keyset apply hunter-beast-mastery`.

## What apply does

1. Creates the set's macros as character macros. A macro that is already right is left alone. A macro with the same
   name that KeySet did not create, or one you edited after KeySet created it, is kept and named in the output.
2. Sets every key in the set and saves them to the character's own bindings (Character Specific Key Bindings).
   Other characters keep theirs. On the first apply the character starts from a copy of the account's keys. The output lists each key with what it did before. A key you had on the same
   button or command before (Shift-F2 on the button the set puts on Alt-F) is cleared, so one press does one job.
   Only commands the set binds are looked at: the rest of the keyboard stays as it is. `preview` lists the keys it
   would clear.
3. Places spells and macros on the action bar slots. A spell that is not learned yet, or that the set gives a later
   level for, is skipped and listed. Run the command again after training and the slot is filled. A spell you
   already know is placed even below the set's level (a talent learned early with legacy talents), and so is a
   macro for a talent spell you know. A spell slot takes the highest rank you know, and a slot holding an older
   rank of the same spell is swapped for it.
4. Lists the slots that are yours to fill (food, mount, potions).

It refuses in combat and on a class the set is not for. It never presses a key or casts anything.

## Sets

| Set | Class |
|---|---|
| `hunter-beast-mastery` | Hunter, level 1 to 60 |
| `rogue-combat` | Rogue, level 1 to 60, with the stealth page of Action Bar 1 |
| `priest-shadow` | Priest, Shadow (spec 1), with Shadowform |
| `priest-holy` | Priest, Holy (spec 2), with the same keys as Shadow |
| `priest-discipline` | Priest, Discipline, with the same keys as Shadow. Not tied to a spec: `/keyset apply priest-discipline` |
| `warrior-protection` | Warrior, level 1 to 60, with a page of Action Bar 1 for each stance |
| `paladin-protection` | Paladin, level 1 to 60 |
| `druid-feral` | Druid, level 1 to 29, with a page of Action Bar 1 for Cat Form, Prowl and Bear Form |

Every set starts with the same core keys, so they are the same on every character: F1 Target Self, F2 to F5 the
party members, B Open All Bags, Ctrl-C the Character pane, P Spellbook, N Talents, M World Map, L Quest Log,
O Social, K Professions. No set takes these keys for a spell.

Spells are found by their English names, so the sets work on an enUS client.

The files under `Sets/` are generated from a written keybind page by a script outside this repository. Don't edit
them by hand.

## Limits

- Hidden bars are not switched on: show them in Options, Action Bars.
- On the keyboard bars, items (food, potions, mount) are not placed. `/keyset pad apply` does place them on the
  controller, where the set has a slot for them: the best drink, else food, and a mount you can ride. It reads what an item
  restores from its English text. Run it again when you carry something better.
- The addon needs a client restart when first installed.

## License

MIT. See `LICENSE`.
