# Changelog

## 0.5.3

- Priest Holy: `Bounce` (Lesser Heal rank 1) is on R, Prayer of Mending on Shift-R and Holy Nova on Alt-R. The spell
  pressed several times in a row has the plain key.

## 0.5.2

- Priest Holy: Alt-R casts Lesser Heal rank 1 on the friend under the mouse (`Bounce`), a cheap direct heal that moves
  Prayer of Mending to the next friend. Alt-R is bound and empty in Shadow.

## 0.5.1

- Priest: Holy Nova is on Shift-R in Holy, and Fear Ward moves to Shift-5 in both Holy and Shadow. Run `/keyset apply`
  once in each spec.

## 0.5.0

- Priest: a Holy set (`priest-holy`) for spec 2, with the same keys as Shadow. Prayer of Mending is on R and Holy Nova
  on Shift-5. `/keyset apply` in the second spec now applies Holy.
- Priest Discipline is no longer tied to spec 2: `/keyset apply priest-discipline` applies it by name.
- A new set file: restart the client once after updating.

## 0.4.7

- Priest Shadow on a controller: D-pad right targets the mob or NPC of your current Polestar step, through Polestar's
  own PolestarTarget macro (turn it on in Polestar's settings). The mana potion no longer has a slot.

## 0.4.6

- Controller: `/keyset pad apply` fills the food, mana potion and mount slots too. It takes the drink that restores
  the most mana, else the best food, the best mana potion your level allows, and a mount you can ride (a favourite
  first). With nothing suitable it leaves the slot empty and says so. Run it again when you carry something better.

## 0.4.5

- Priest Shadow on a controller: Shadow Protection is back on page 1, on the D-pad down with both triggers held. Touch
  of Weakness moved to ZL + X. The healing potion no longer has a slot, so an item on ZL + X is replaced.

## 0.4.3

- Priest Shadow on a controller: Touch of Weakness is back on page 1, on the D-pad down with both triggers held, and
  Dark Sacrifice on ZR + D-pad right. Shadow Protection and Mind Control moved to page 2.

## 0.4.2

- Priest Shadow on a controller: the rotation moved off the D-pad, so the left thumb stays on the stick. Hold ZR:
  X Mind Blast, A Shadow Word: Pain, B Mind Flay, Y wand. Devouring Plague, Shadow Word: Death, Dispel Magic and Fade
  are on the same four buttons with both triggers. Food, mount, mana potion and bandage are on the bare D-pad.

## 0.4.1

- Controller slots. `/keyset pad` shows what would change on the Gamepad UI's slots. `/keyset pad apply` makes them
  match the set: it replaces what they hold, takes off old spells the set has no use for, and names each one. Run it
  again after training new ranks. Potions, food and a mount you placed in the slots meant for them stay. Keyboard
  keys and bars stay as they are.
- Priest Shadow: a layout for a Switch Pro controller. Apply also sets the Gamepad option "Stance bar" to None on
  that character, so Shadowform cannot swap a bar.

## 0.3.0

- Priest: a Shadow set (`priest-shadow`, spec 1) next to Discipline, which becomes spec 2. They
  bind the same keys. `/keyset apply` on a priest in its first spec now applies Shadow: Mind Flay
  on 4 (a macro that never cuts its own channel), Vampiric Embrace on 5, Shadowform on Shift-X. The
  keys of Discipline's talents (R, Shift-1, Shift-2, Shift-5) stay bound with empty slots.
- Priest Shadow: the Shadowform page of Action Bar 1 (action slots 73 to 84) holds the same spells
  as the bar. If the form swaps the bar, as it did in Classic, keys 1 to 9 keep working in it.
- Priest, both specs: Shadow Protection has a key, Alt-X, as the `ShadowProt` macro (the friend
  under the mouse, then a friendly target, then you). It was a click slot.
- A new set file: restart the client once after updating.

## 0.2.4

- Rogue, both specs: Pick Lock moves from Alt-middle mouse to Alt-mouse 5. Middle mouse is the ping,
  and the client pings on that button whatever modifier is held. Apply unbinds the old key.

## 0.2.3

- Rogue, both specs: Pick Lock on Alt-middle mouse (Right Action Bar 1 slot 10). Press it, then
  left-click the lock: in the world, in the bags or in the trade window.

## 0.2.2

- Rogue, both specs: Right Action Bar 2 slots 5 to 12, under the Elixir, are all yours for poison
  items. 0.2.1 kept only slots 5 and 6 and emptied the poisons below them; apply now leaves all
  eight alone, filled or not. The poison slots say "drag the poison items from your bags" (they
  are items, not spells from the professions book).

## 0.2.1

- Rogue, both specs: Garrote on Shift-T, a plain spell off Action Bar 1, so it works in and out of
  Stealth. Death Mark: Ghostly Strike moves from E to T (on Forever it lets the next Garrote go out
  without Stealth); E is reserved again. Combat: T is reserved.
- Rogue: the `PoisonMH` and `PoisonOH` macros are gone from both sets, so apply deletes them when
  they are still as KeySet wrote them. Poisons are two click slots on Right Action Bar 2 (5 and 6)
  that you fill; apply leaves them alone.

## 0.2.0

- Dual spec. A class can have one set per spec group (`spec = 1` or `2` in the set). `/keyset apply`
  picks the set of the spec you are in (`C_SpecializationInfo.GetActiveSpecGroup`); naming a set
  still works. Each spec has its own bars, so run it once in each spec. The rogue has two sets:
  Combat (spec 1) and Death Mark (spec 2, new), with the same keys and macros.
- The set owns its bars. Apply now empties a slot that holds something the set can't put there
  yet (a spell not learned, a macro it could not make, a key marked "Reserved"), and every slot of
  the set's bars that the set leaves empty. The preview lists each one before anything moves.
- Macros KeySet made that no set of the class uses any more are deleted, when they are still as
  KeySet wrote them. On the rogue, four old ones filled the 30 character macro slots, so `Potion`,
  `Burst`, `BuffFood` and `Elixir` were never made and their keys did nothing.
- Rogue: the `Opener` macro is Pick Pocket, then Garrote. It no longer tries Ambush when an
  off-hand dagger is worn.

## 0.1.21

- The core keys (F1 to F5, B, Ctrl-C, P, N, M, L, O, K) are now set on every character when it
  logs in, without `/keyset apply`. Before, they only reached a character that ran apply after
  0.1.20, so characters applied earlier, and classes with no set, still had F1 unbound and no
  Ctrl-C. A character on account bindings gets them in the account set.
- This happens once per version of the core keys: a key you change by hand afterwards stays
  changed. In combat it waits for the fight to end. Chat names the keys it set.

## 0.1.20

- Every set now binds the same core keys on every character: F1 Target Self, F2 to F5 the party
  members, B Open All Bags, Ctrl-C the Character pane, P Spellbook, N Talents, M World Map, L Quest
  Log, O Social, K Professions. No class takes them, so the druid has Target Self, its bags and
  the Character pane again. Plain C keeps each class's spell.
- Rogue and paladin: the PvP trinket (`Trinket2`, Action Bar 3 slot 12) moved from B to Shift-B,
  since B opens the bags.
- The first apply on a character keeps the account's keys. Switching to character bindings now
  saves the account set first, so the character starts from a copy of it instead of an empty set.
- Spell slots take the highest rank you know, and a slot holding an older rank of the same spell is
  swapped for it.

## 0.1.19

- New set, `druid-feral`: a Feral druid from level 1 to 29. Action Bar 1 has a page for Cat Form,
  Prowl and Bear Form, so keys 1 to 5 press that form's moves. A new set file needs a client restart.

## 0.1.18

- The mount is on Ctrl-Shift-Space on every character (hunter, paladin, priest, rogue, warrior),
  instead of Alt-R. Apply clears Alt-R from Action Bar 1 slot 12. Plain Space still jumps.

## 0.1.17

- Rogue: the food slot on `-` (both bar pages) is the `BuffFood` macro, Flank au Poivre, so
  KeySet places it instead of leaving it to drag. Right Action Bar 2 slot 4 is the `Elixir` macro,
  Elixir of Greater Agility, with no key.
- Rogue: the healing potion on Alt-backtick is the `Potion` macro, best potion in the bags first
  (Superior, then Greater), so KeySet places it.

## 0.1.16

- Paladin: Divine Protection is on R from level 6 and stays there. It used to share Z with
  Templar's Bulwark and left the bars at 22, though the two are separate spells. Z is Templar's
  Bulwark only, empty until you have it.
- Paladin: the click spells are placed on Right Action Bar 2 slots 3 to 10, with no key:
  Redemption, Sense Undead, Divine Intervention, Blessing of Sacrifice, Blessing of Wisdom, the
  Frost and Fire Resistance Auras and Greater Blessing of Kings. The set named them but never
  placed them.

## 0.1.15

- A spell you already know is placed on its slot even when you are below the level the set gives
  for it. Legacy talents give extra points, so talent spells arrive early: a level 19 warrior with
  Last Stand now gets it on Z instead of an empty key, and KeySet no longer clears it when you
  drag it there yourself. A slot whose spell you don't know yet is still held empty until its level.
- Talent macros do the same once you know their spell: Concuss (Concussion Blow), FocusStun
  (Intimidation), ColdEvis (Cold Blood), FlurryOff (Blade Flurry), PenHeal (Penance), Spirit
  (Divine Spirit), Infusion (Power Infusion) and SwiftTaunt (Swift Judgement). A set names that
  spell with `spell = "<name>"` on the macro's slot.

## 0.1.14

- A spell never changes key while you level, for muscle memory:
  - Hunter: Arcane Shot stays on 3, and Summon Hawk goes on Shift-3 at 25. Aspect of the Monkey
    is on Alt-X from level 4, and X stays empty until Aspect of the Hawk at 10.
  - Priest: Holy Fire stays on 5, and Penance goes on Shift-5 at 35.
  - Warrior: Sunder Armor is on V only, and key 2 stays empty until Shield Slam at 40.
- `/keyset apply` now empties a slot that is reserved for a spell you are not high enough level
  for yet, if something else is in it (a copy left by an older layout). The report names each one:
  `Arcane Shot -> empty until Summon Hawk (from level 25)`. `/keyset preview` lists them without
  changing anything.

## 0.1.13

- `SetFocus` (Alt-F, every set) now focuses your target when no enemy is under the mouse. The
  fallback clause had no unit, so `/focus` got an empty one and did nothing. Run `/keyset apply`
  once to rewrite the macro.

## 0.1.12

- New set `paladin-protection` for the Protection paladin: 49 keys, 44 bar slots, 13 macros.
  `/keyset preview` and `/keyset apply` now work on a paladin.
- It is a new file in the `.toc`, so restart the client: a `/reload` does not load it.

## 0.1.11

- `rogue-combat`: R is a `Ranged` macro that throws or shoots with whatever is in your ranged slot,
  so you don't drag a spell there any more.

- The mount is on Alt-R on every character (hunter, rogue, warrior, priest), instead of `=`, which
  was too far from the hand on WASD. It is still Action Bar 1 slot 12, and slot 12 of the rogue's
  Stealth page and the warrior's stance pages. `/keyset apply` clears the old `=`, so `=` does
  nothing afterwards.

## 0.1.10

- `rogue-combat`, after a check against what rank 1 rogues bind:
  - X is a `Stealth` macro (`/cast !Stealth`), so a second press no longer takes you out of
    Stealth.
  - The PvP trinket (`Trinket2`) moves from Alt-C to B.
  - Kick, Blind and Gouge are plain spells on the target, with no mouseover first.
  - New `SapNearest` on Shift-R: Sap the nearest enemy player.

## 0.1.9

- `/keyset apply` clears the old keys you had on a button the set binds to another key. Before, a
  Shift-F2 from earlier still pressed the button the set put on Alt-F, so two keys did one job. Keys
  on buttons and commands the set doesn't use are left alone. `/keyset preview` lists each key it
  would clear, and `apply` lists each one it cleared.

## 0.1.8

- `rogue-combat`: key 4 on the stealth page is the plain Distract spell, with its targeting circle.
  The `Distract` macro (`[@cursor]`) left the set. KeySet doesn't delete macros, so delete the old
  one in `/macro` if you like.

## 0.1.7

- `rogue-combat`: KeySet places the stealth page of Action Bar 1 (`Opener`, `Stun`, `Pockets`,
  `Distract`, Disarm Trap). You don't need to be in Stealth when you apply it.
- `rogue-combat`: two trinket macros, `Trinket1` (`/use 13`, Shift-5) and `Trinket2` (`/use 14`,
  Alt-C, where the PvP trinket goes).

## 0.1.6

- `warrior-protection`: `Bash` (F) stops the cast on your target, not the mob under the mouse
  (`/cast [stance:3] Pummel; Shield Bash`). A `Bash` macro KeySet already made is updated at the
  next `/keyset apply`. One you edited since, or one KeySet did not make, is kept: add `overwrite`
  to replace it.

## 0.1.5

- New set: `warrior-protection` (Protection, 5/15/31). It applies on a warrior only.
- A set can now fill the pages of Action Bar 1 that a stance swaps in: Battle Stance (action slots
  73 to 84), Defensive Stance (85 to 96) and Berserker Stance (97 to 108). The warrior set uses all
  three, so keys 1 to = do the right thing in each stance with nothing dragged by hand. The same
  page 7 is the rogue's Stealth page, which the rogue set still leaves to you.
- New file in the addon: restart the client once, a `/reload` does not load it.

## 0.1.4

- Two new sets: `rogue-combat` (Combat, 16/35/0) and `priest-discipline` (Discipline, 10 to 60).
  Each applies on its own class, as the hunter set does. The rogue's stealth page of Action Bar 1
  is not placed by KeySet: set it by hand.
- New files in the addon: restart the client once, a `/reload` does not load them.

## 0.1.3

- Macros get the icon the keybind map shows. A macro that casts a spell keeps `#showtooltip` and the
  question mark, so its button shows the spell (and stays a question mark until the spell is
  learned). A macro that casts nothing names its icon in the set and KeySet sets it: in the hunter
  set `PetAttack`, `PetBack`, `PetFocus`, `SetFocus`, `CheetahOff` (Aspect of the Cheetah's icon)
  and `Bandage`.
- Fixed: a second `/keyset apply` called every macro "kept your edited version" and changed none.
  The game returns a macro with a line end after its last line, so it never matched the set's
  text. That line end no longer counts, and a kept macro now prints both lengths.
- A macro KeySet made before this gets its icon on the next `/keyset apply`. An icon the client has
  no file for is named in red, and that macro keeps the question mark.

## 0.1.2

- Hunter Beast Mastery set: a `Bandage` macro on Ctrl-T (Action Bar 3 slot 6) that uses the best
  bandage in the bags. First Aid belongs on every character.

## 0.1.1

- Fixed: `/keyset apply` and `/keyset preview` stopped with "attempt to perform arithmetic on global
  'MAX_CHARACTER_MACROS'". Forever keeps the macro limits in `Constants.MacroConsts`.
- Keys, macros and bars now run as separate parts. When the client lacks something one part needs, that part is
  skipped, the missing API or constant is printed in red and saved in the selftest, and the other parts still run.
- Order is now keys, then macros, then bars.

## 0.1.0

- `/keyset apply` sets the key bindings, creates the macros and fills the action bar slots of a bind set for the
  current character, and prints what changed, what was skipped and why.
- `/keyset preview` prints the same list without changing anything.
- First set: Hunter Beast Mastery (57 keys, 16 macros, 59 slots).
