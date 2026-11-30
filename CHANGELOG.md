# Changelog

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
