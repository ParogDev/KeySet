# Changelog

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
