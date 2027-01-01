-- Plans and applies a bind set (Sets/*.lua): macros first, then key bindings, then action bar slots.
-- plan() only reads the client; execute() changes it. Both name what they skip and why.
local _, ns = ...

local A = {}
ns.Apply = A

-- First action slot of each bar, minus one. From the client's MultiActionBars.lua: Right Action Bar 1 is page 3,
-- Right Action Bar 2 page 4, Action Bar 3 page 5, Action Bar 2 page 6; a page is 12 slots.
A.BAR_OFFSET = {
	ACTIONBUTTON = 0,
	MULTIACTIONBAR3BUTTON = 24,
	MULTIACTIONBAR4BUTTON = 36,
	MULTIACTIONBAR2BUTTON = 48,
	MULTIACTIONBAR1BUTTON = 60,
	-- Action Bar 1's bonus pages, which a stance swaps in (ActionBarController.lua: page 6 + the bonus bar
	-- offset). Battle Stance and Stealth are page 7, Defensive Stance 8, Berserker Stance 9. They use bar 1's keys.
	ACTIONPAGE7BUTTON = 72,
	ACTIONPAGE8BUTTON = 84,
	ACTIONPAGE9BUTTON = 96,
}

-- The "?" icon: the button then shows what the macro's #showtooltip line names.
local MACRO_ICON = 134400

local NO_LIMITS = "macro limit constants missing on this client (Constants.MacroConsts.MAX_ACCOUNT_MACROS, "
	.. "MAX_CHARACTER_MACROS)"

local function bodyOf(macro)
	return table.concat(macro.lines, "\n")
end
A.bodyOf = bodyOf

-- A macro body as compared: the client hands a body back with a line end after the last line (its macro file ends
-- every line), and a set's body has none, so line ends at the end and carriage returns are dropped.
function A.sameText(text)
	if type(text) ~= "string" then
		return text
	end
	return (text:gsub("\r", ""):gsub("\n+$", ""))
end

-- The icon file id a macro gets. A macro that casts an ability has #showtooltip and no icon in the set: it gets
-- the "?" so the button shows the spell (and stays "?" until the spell is learned). A macro that casts nothing
-- names its icon (macro.icon, an Interface\Icons file name). Returns the id, or the "?" and the broken link.
function A.macroIcon(macro)
	if not macro.icon then
		return MACRO_ICON
	end
	if type(GetFileIDFromPath) ~= "function" then
		return MACRO_ICON, "GetFileIDFromPath missing on this client, so " .. macro.name .. ' keeps the "?" icon'
	end
	local id = GetFileIDFromPath("Interface\\Icons\\" .. macro.icon)
	if type(id) ~= "number" then
		return MACRO_ICON,
			"icon " .. macro.icon .. " of " .. macro.name .. ' is not a file on this client, so it keeps the "?" icon'
	end
	return id
end

-- How many account and character macros the client holds (character macros are indexed after the account
-- ones). Forever has these in Constants.MacroConsts; the MAX_*_MACROS globals of older clients are gone.
-- nil, nil and the broken link when the client does not say.
function A.macroLimits()
	local consts = type(Constants) == "table" and Constants.MacroConsts
	local account = type(consts) == "table" and consts.MAX_ACCOUNT_MACROS
	local char = type(consts) == "table" and consts.MAX_CHARACTER_MACROS
	if type(account) ~= "number" or type(char) ~= "number" then
		return nil, nil, NO_LIMITS
	end
	return account, char
end

-- Index of the character macro and of the account macro with this name (either may be nil).
function A.findMacro(name)
	local maxAccount = A.macroLimits()
	if not maxAccount then
		return nil, nil
	end
	local numAccount, numChar = GetNumMacros()
	local charIndex, accountIndex
	for i = 1, numAccount or 0 do
		if GetMacroInfo(i) == name then
			accountIndex = i
			break
		end
	end
	for i = maxAccount + 1, maxAccount + (numChar or 0) do
		if GetMacroInfo(i) == name then
			charIndex = i
			break
		end
	end
	return charIndex, accountIndex
end

-- States: same, create, update (with a note when it replaces something), account (an identical account macro is
-- used), kept (KeySet made it and the user edited it since), foreign (same name, not KeySet's), full (no slot),
-- nolimit (the client does not say how many macros it holds, so none is touched), delete (a character macro KeySet
-- wrote that no set of this class names any more, still as KeySet wrote it: it goes first and frees its slot).
-- `sets` (id -> set, optional) are every set: a macro another set of this class names (the other spec's) stays.
function A.planMacros(set, written, overwrite, problems, sets)
	local out = {}
	local _, maxChar, broken = A.macroLimits()
	if broken then
		problems[#problems + 1] = "Macros skipped: " .. broken
		for _, macro in ipairs(set.macros) do
			out[#out + 1] = { name = macro.name, body = bodyOf(macro), state = "nolimit" }
		end
		return out
	end
	local _, numChar = GetNumMacros()
	local free = maxChar - (numChar or 0)
	local named = {}
	for _, other in pairs(sets or {}) do
		if other.class == set.class then
			for _, macro in ipairs(other.macros) do
				named[macro.name] = true
			end
		end
	end
	for _, macro in ipairs(set.macros) do
		named[macro.name] = true
	end
	local stale = {}
	for name in pairs(written) do
		if not named[name] then
			stale[#stale + 1] = name
		end
	end
	table.sort(stale)
	for _, name in ipairs(stale) do
		local charIndex = A.findMacro(name)
		if charIndex and A.sameText(GetMacroBody(charIndex)) == A.sameText(written[name]) then
			out[#out + 1] = { name = name, state = "delete", note = "deleted: KeySet made it and no set uses it now" }
			free = free + 1
		end
	end
	for _, macro in ipairs(set.macros) do
		local body = bodyOf(macro)
		local icon, iconBroken = A.macroIcon(macro)
		if iconBroken then
			problems[#problems + 1] = "Macro icon: " .. iconBroken
		end
		local item = { name = macro.name, body = body, icon = icon }
		local charIndex, accountIndex = A.findMacro(macro.name)
		if charIndex then
			local current = A.sameText(GetMacroBody(charIndex))
			local ours = A.sameText(written[macro.name])
			-- Only a named icon is compared: a #showtooltip macro reads back the icon of the spell it shows.
			local _, currentIcon = GetMacroInfo(charIndex)
			if current == body and macro.icon and not iconBroken and currentIcon ~= icon then
				item.state, item.note = "update", "sets its icon"
			elseif current == body then
				item.state = "same"
			elseif ours and current == ours then
				item.state = "update"
			elseif overwrite then
				item.state = "update"
				item.note = ours and "replaced your edit" or "replaced a macro KeySet did not create"
			else
				item.state = ours and "kept" or "foreign"
				if ours then
					item.note = string.format(
						"kept your edited version, %d bytes in game, %d as KeySet wrote it (add 'overwrite' to replace it)",
						#(current or ""),
						#ours
					)
				end
			end
		elseif accountIndex and A.sameText(GetMacroBody(accountIndex)) == body then
			item.state = "account"
		elseif free > 0 then
			free = free - 1
			item.state = "create"
		else
			item.state = "full"
		end
		out[#out + 1] = item
	end
	return out
end

-- States: same, set, clear. A "clear" row is another key the character has on a command the set binds (an old
-- SHIFT-F2 on the button the set puts on ALT-F): it is unbound, so one key does one job. `keeper` is the set's key
-- for that command. Keys the set binds, to that command or another, are never cleared here; commands the set does
-- not bind are never read.
function A.planBinds(set, problems)
	local out = {}
	local setKeys, keeper, commands = {}, {}, {}
	for _, bind in ipairs(set.binds) do
		local before = GetBindingAction(bind.key)
		if before == "" then
			before = nil
		end
		out[#out + 1] = {
			key = bind.key,
			command = bind.command,
			before = before,
			state = before == bind.command and "same" or "set",
		}
		setKeys[bind.key] = true
		if not keeper[bind.command] then
			keeper[bind.command] = bind.key
			commands[#commands + 1] = bind.command
		end
	end
	if type(GetBindingKey) ~= "function" then
		problems[#problems + 1] = "Old keys on the set's commands not cleared: GetBindingKey missing on this client"
		return out
	end
	for _, command in ipairs(commands) do
		-- the client returns every key bound to the command, in the context its action uses (Blizzard_Keybindings.lua)
		local keys = { GetBindingKey(command, nil, C_KeyBindings.GetBindingContextForAction(command)) }
		for _, key in ipairs(keys) do
			if type(key) == "string" and key ~= "" and not setKeys[key] then
				out[#out + 1] = { key = key, command = command, keeper = keeper[command], state = "clear" }
			end
		end
	end
	return out
end

-- What an action slot holds: kind ("spell", "macro", other client types) and a name to compare and print.
-- For a spell the third value is its id, so two ranks of one spell (same name) tell apart.
function A.describeSlot(slot)
	local kind, id = GetActionInfo(slot)
	if not kind then
		return nil
	end
	if kind == "spell" then
		return kind, C_Spell.GetSpellName(id) or ("spell " .. tostring(id)), id
	end
	if kind == "macro" then
		return kind, C_ActionBar.GetActionText(slot) or (GetMacroInfo(id)) or "macro"
	end
	local name
	if kind == "item" and C_Item then
		name = C_Item.GetItemInfo(id)
	elseif kind == "summonmount" and C_MountJournal then
		name = C_MountJournal.GetMountInfoByID(id)
	end
	return kind, name or (kind .. " " .. tostring(id)), id
end

-- The highest rank of a spell the character knows, read from the spellbook: every rank shares the name, and
-- C_Spell.GetSpellInfo(name) need not hand back the highest one (the druid's bars kept low ranks, 0.1.19). The entry with
-- the highest "Rank N" subtext wins, the higher id on a tie. Nil when the spellbook API is missing or has no entry.
-- The second return is every learned rank's id of that name (id -> true), so an older rank on a bar is told from an
-- id the client merely reports differently (an override): only an id in that list is an older rank.
function A.highestRank(name)
	local book = C_SpellBook
	local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
	if not (book and bank and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo) then
		return nil
	end
	local learned = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
	local bestID, bestRank
	local ranks = {}
	for line = 1, book.GetNumSpellBookSkillLines() or 0 do
		local info = book.GetSpellBookSkillLineInfo(line)
		if info and info.itemIndexOffset and info.numSpellBookItems then
			for index = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
				local item = book.GetSpellBookItemInfo(index, bank)
				-- a spell the trainer has not taught yet is listed too, as a future spell: skip it
				if item and item.name == name and item.spellID and (not learned or item.itemType == learned) then
					ranks[item.spellID] = true
					local rank = tonumber(type(item.subName) == "string" and item.subName:match("(%d+)") or nil) or 0
					if not bestID or rank > bestRank or (rank == bestRank and item.spellID > bestID) then
						bestID, bestRank = item.spellID, rank
					end
				end
			end
		end
	end
	return bestID, ranks
end

-- True when a bar holding spell `haveID` holds an older rank of `name` than `wantID`: both are learned ranks the
-- spellbook lists. Any other id (an override, a fallback lookup) is taken as the same spell.
function A.olderRank(name, haveID, wantID)
	if haveID == nil or haveID == wantID then
		return false
	end
	local _, ranks = A.highestRank(name)
	return ranks ~= nil and ranks[haveID] == true and ranks[wantID] == true
end

-- The spell a slot should hold now: the last name in the row that the character knows, at its highest rank.
local function knownSpell(names)
	for i = #names, 1, -1 do
		local id = A.highestRank(names[i])
		if not id then
			local info = C_Spell.GetSpellInfo(names[i])
			id = info and info.spellID
		end
		if id then
			return names[i], id
		end
	end
end

local MACRO_UNUSABLE = {
	foreign = "a macro with that name exists and KeySet did not create it",
	full = "no free character macro slot",
	failed = "the macro could not be created",
	nolimit = "the client's macro limits are unknown, so no macro was made",
}

-- What sits in a slot the set cannot fill now (a spell not learned, a macro that could not be made, a reserved
-- key) is a leftover, and goes: a key waits empty for its spell. The slot keeps it only when it already holds
-- what the set names.
local function clearLeftover(item, haveKind, haveName)
	if haveKind and not (haveKind == item.kind and haveName == item.want) then
		item.state, item.before = "clear", haveName or haveKind
	end
end

-- States: same, place, clear (holds a leftover the set cannot replace now, or a slot of the set's bars it leaves
-- empty), manual (the user places it), level, unlearned, nomacro, nobar.
function A.planSlots(set, macroPlan)
	local macroState = {}
	for _, m in ipairs(macroPlan) do
		macroState[m.name] = m.state
	end
	local labels = {}
	for _, bar in ipairs(set.bars) do
		labels[bar.prefix] = bar.label
	end
	local keys = {}
	for _, bind in ipairs(set.binds) do
		keys[bind.command] = bind.key
	end
	local level = UnitLevel("player") or 0
	local out = {}
	for _, slot in ipairs(set.slots) do
		local offset = A.BAR_OFFSET[slot.bar]
		local key = keys[slot.bar .. slot.index]
		local item = {
			where = string.format(
				"%s slot %d%s",
				labels[slot.bar] or slot.bar,
				slot.index,
				key and (" (" .. key .. ")") or ""
			),
			kind = slot.kind,
		}
		if not offset then
			item.state, item.why = "nobar", "bar " .. slot.bar .. " has no known action slots"
		elseif slot.kind == "manual" then
			item.state, item.want = "manual", slot.text
			if type(slot.text) == "string" and slot.text:lower():find("^reserved") then
				-- a key kept for a spell to come holds nothing until then
				item.slot = offset + slot.index
				local haveKind, haveName = A.describeSlot(item.slot)
				if haveKind then
					item.state, item.before, item.why = "clear", haveName or haveKind, "kept empty for it"
				end
			end
		else
			item.slot = offset + slot.index
			if slot.kind == "macro" then
				item.want = slot.name
			else
				item.want, item.spellID = knownSpell(slot.names)
			end
			local haveKind, haveName, haveID = A.describeSlot(item.slot)
			-- legacy talents hand out points early, so a talent spell can be known below its slot's level:
			-- a known spell (or the spell a macro slot names) is placed, the level gates only what is not known
			local known
			if slot.kind == "spell" then
				known = item.want ~= nil
			elseif slot.spell then
				known = knownSpell({ slot.spell }) ~= nil
			end
			if slot.level and level < slot.level and not known then
				item.state, item.why = "level", "from level " .. slot.level
				item.want = item.want or (slot.names and slot.names[#slot.names]) or slot.name
				if haveKind then
					-- a spell never changes key: whatever sits in a slot reserved for a later spell is
					-- a leftover (an older layout's copy) and goes, so the key does nothing until then
					item.state, item.before = "clear", haveName or haveKind
				end
			elseif slot.kind == "spell" and not item.want then
				item.state, item.why = "unlearned", "not learned yet"
				item.want = table.concat(slot.names, " or ")
				-- a slot already holding one of the row's spells keeps it (the spellbook lookup may lag the bar)
				local mine = false
				for _, name in ipairs(slot.names) do
					mine = mine or (haveKind == "spell" and haveName == name)
				end
				if not mine then
					clearLeftover(item, haveKind, haveName)
				end
			elseif slot.kind == "macro" and MACRO_UNUSABLE[macroState[slot.name]] then
				item.state, item.why = "nomacro", MACRO_UNUSABLE[macroState[slot.name]]
				clearLeftover(item, haveKind, haveName)
			elseif
				haveKind == slot.kind
				and haveName == item.want
				and not (slot.kind == "spell" and A.olderRank(item.want, haveID, item.spellID))
			then
				item.state = "same"
			elseif slot.kind == "spell" and haveKind == "spell" and haveName == item.want then
				-- an older rank of the same spell: the slot takes the highest one
				item.state, item.before, item.rankUp = "place", haveName .. " (older rank)", true
			else
				item.state, item.before = "place", haveName
			end
		end
		out[#out + 1] = item
	end
	-- the set owns its bars whole: a slot it names nothing for is emptied, so an older layout leaves nothing behind
	local named = {}
	for _, slot in ipairs(set.slots) do
		named[slot.bar .. slot.index] = true
	end
	for _, bar in ipairs(set.bars) do
		local offset = A.BAR_OFFSET[bar.prefix]
		for index = 1, offset and 12 or 0 do
			if not named[bar.prefix .. index] then
				local haveKind, haveName = A.describeSlot(offset + index)
				if haveKind then
					local key = keys[bar.prefix .. index]
					out[#out + 1] = {
						where = string.format("%s slot %d%s", bar.label, index, key and (" (" .. key .. ")") or ""),
						slot = offset + index,
						state = "clear",
						before = haveName or haveKind,
					}
				end
			end
		end
	end
	return out
end

-- Runs one part (keys, macros or bars) so that a client API it lacks stops that part only: the error, which
-- names the missing global, goes to plan.problems and the other parts still run.
local function part(plan, label, fn, ...)
	local ok, result = pcall(fn, ...)
	if ok then
		return result
	end
	plan.problems[#plan.problems + 1] = string.format("%s stopped: %s", label, tostring(result))
end

-- `sets` (id -> set, optional): every set, so a macro the other spec's set names is not taken for a stale one.
function A.plan(set, written, overwrite, sets)
	local plan = { set = set, problems = {} }
	plan.binds = part(plan, "Keys (reading)", A.planBinds, set, plan.problems) or {}
	plan.macros = part(plan, "Macros (reading)", A.planMacros, set, written, overwrite, plan.problems, sets) or {}
	plan.slots = part(plan, "Bars (reading)", A.planSlots, set, plan.macros) or {}
	return plan
end

-- After a part stopped half way: what it had not confirmed yet did not happen.
local function failRest(list, pending)
	for _, item in ipairs(list) do
		if pending[item.state] and not item.done then
			item.state, item.why = "failed", item.why or "this part stopped before reaching it"
		end
	end
end

local function executeMacros(plan, written)
	for _, m in ipairs(plan.macros) do
		if m.state == "delete" then
			-- the delete rows come first, so the creates after them find the slots they free
			local index = A.findMacro(m.name)
			if index then
				DeleteMacro(index)
			end
			if A.findMacro(m.name) then
				m.state = "failed"
			else
				written[m.name] = nil
			end
		elseif m.state == "create" then
			if CreateMacro(m.name, m.icon or MACRO_ICON, m.body, true) then
				written[m.name] = m.body
			else
				m.state = "failed"
			end
		elseif m.state == "update" then
			local index = A.findMacro(m.name)
			if index and EditMacro(index, nil, m.icon or MACRO_ICON, m.body) then
				written[m.name] = m.body
			else
				m.state = "failed"
			end
		end
		m.done = true
	end
end

local function executeBinds(plan)
	for _, b in ipairs(plan.binds) do
		if b.state == "set" then
			SetBinding(b.key, b.command, C_KeyBindings.GetBindingContextForAction(b.command))
			if GetBindingAction(b.key) ~= b.command then
				b.state = "failed"
			end
		elseif b.state == "clear" then
			-- no command unbinds the key, as the Key Bindings panel does
			SetBinding(b.key, nil, C_KeyBindings.GetBindingContextForAction(b.command))
			local now = GetBindingAction(b.key)
			if now ~= nil and now ~= "" then
				b.state = "failed"
			end
		end
		b.done = true
	end
	SaveBindings(Enum.BindingSet.Character)
end

-- Whether a slot already holds the item or mount of a plan entry. A placed mount may read back as its spell.
local function holdsPick(s, haveKind, haveID)
	if s.kind == "item" then
		return haveKind == "item" and haveID == s.itemID
	end
	return (haveKind == "summonmount" and haveID == s.mountID) or (haveKind == "spell" and haveID == s.spellID)
end

-- Puts a mount on the cursor: by its spell, else through the journal, which wants the place in its list.
local function pickupMount(s)
	C_Spell.PickupSpell(s.spellID)
	if GetCursorInfo() then
		return
	end
	for index = 1, C_MountJournal.GetNumDisplayedMounts() do
		if C_MountJournal.GetDisplayedMountID(index) == s.mountID then
			C_MountJournal.Pickup(index)
			return
		end
	end
end

local function executeSlots(plan)
	for _, s in ipairs(plan.slots) do
		s.done = s.state ~= "place" and s.state ~= "clear"
		if s.state == "clear" then
			ClearCursor()
			PickupAction(s.slot)
			ClearCursor()
			if A.describeSlot(s.slot) then
				s.state, s.why = "failed", "the client did not empty it (still holds " .. tostring(s.before) .. ")"
			end
			s.done = true
		elseif s.state == "place" then
			ClearCursor()
			if s.kind == "spell" then
				C_Spell.PickupSpell(s.spellID)
			elseif s.kind == "item" then
				C_Item.PickupItem(s.itemID)
			elseif s.kind == "mount" then
				pickupMount(s)
			else
				local charIndex, accountIndex = A.findMacro(s.want)
				if charIndex or accountIndex then
					PickupMacro(charIndex or accountIndex)
				end
			end
			if GetCursorInfo() then
				PlaceAction(s.slot)
			end
			ClearCursor()
			local haveKind, haveName, haveID = A.describeSlot(s.slot)
			local right
			if s.kind == "item" or s.kind == "mount" then
				right = holdsPick(s, haveKind, haveID)
			else
				right = haveKind == s.kind
					and haveName == s.want
					and not (s.kind == "spell" and A.olderRank(s.want, haveID, s.spellID))
			end
			if not right then
				s.state, s.why = "failed", "the client did not take it (slot holds " .. tostring(haveName) .. ")"
			end
			s.done = true
		end
	end
end

-- Why the set cannot be applied to this character right now, or nil.
function A.refusal(set)
	if InCombatLockdown() then
		return "in combat: bindings, macros and bars cannot change. Run it again after the fight."
	end
	local _, class = UnitClass("player")
	if class ~= set.class then
		return string.format("%s is a %s set and this character is a %s.", set.title, set.class, tostring(class))
	end
end

-- The core keys (docs/keybinds/core.md): the first `set.core` binds of every set, the same in each. nil and the
-- reason when no set carries them or two sets disagree.
function A.coreBinds(sets)
	local binds, from
	for id, set in pairs(sets) do
		local n = tonumber(set.core)
		if n and n > 0 and type(set.binds) == "table" then
			local list = {}
			for i = 1, n do
				list[i] = set.binds[i]
			end
			if not binds then
				binds, from = list, id
			else
				for i = 1, n do
					local a, b = list[i], binds[i]
					if #list ~= #binds or not a or not b or a.key ~= b.key or a.command ~= b.command then
						return nil,
							string.format("the core keys of sets '%s' and '%s' differ: regenerate the sets", from, id)
					end
				end
			end
		end
	end
	if not binds then
		return nil, "no set carries the core keys (no 'core' count): regenerate the sets"
	end
	return binds
end

-- One string per core table: a character that has it in KeySetCharDB.core is not set again, so a key the user
-- changes afterwards stays changed until core.md changes.
function A.coreVersion(binds)
	local parts = {}
	for i, b in ipairs(binds) do
		parts[i] = b.key .. "=" .. b.command
	end
	return table.concat(parts, ";")
end

-- Sets the core keys on this character, whatever its class and whether or not /keyset apply ever ran: in the
-- binding set it uses now, the account's when it has none of its own. `char` is KeySetCharDB. Returns a result
-- for the selftest: state done (already set), applied, combat (try after the fight) or broken (why).
function A.applyCore(sets, char)
	local binds, why = A.coreBinds(sets)
	if not binds then
		return { state = "broken", why = why }
	end
	local version = A.coreVersion(binds)
	if char.core == version then
		return { state = "done" }
	end
	if InCombatLockdown() then
		return { state = "combat" }
	end
	local which = GetCurrentBindingSet()
	local changed, failed = {}, {}
	for _, b in ipairs(binds) do
		if GetBindingAction(b.key) ~= b.command then
			SetBinding(b.key, b.command, C_KeyBindings.GetBindingContextForAction(b.command))
			if GetBindingAction(b.key) == b.command then
				changed[#changed + 1] = b.key
			else
				failed[#failed + 1] = b.key
			end
		end
	end
	if #changed > 0 then
		SaveBindings(which)
	end
	if #failed == 0 then
		char.core = version
	end
	return {
		state = "applied",
		changed = changed,
		failed = failed,
		bindingSet = which == Enum.BindingSet.Account and "account" or "character",
	}
end

-- Applies the set. Returns the executed plan, or nil and the reason. `written` (name -> body KeySet last wrote)
-- is updated in place. The bindings go to the character's own set, never the account's.
function A.apply(set, written, overwrite, sets)
	local why = A.refusal(set)
	if why then
		return nil, why
	end
	local switched = false
	local okSet, errSet = pcall(function()
		switched = GetCurrentBindingSet() ~= Enum.BindingSet.Character
		if switched then
			-- as Blizzard's Settings.SelectCharacterBindings: save the account set first, so the character set
			-- starts as a copy of it. Loading without that save left a new druid with no F1, bags or map (0.1.19).
			SaveBindings(Enum.BindingSet.Account)
			LoadBindings(Enum.BindingSet.Character)
		end
	end)
	local plan = A.plan(set, written, overwrite, sets)
	plan.switched = switched
	if okSet then
		part(plan, "Keys", executeBinds, plan)
	else
		plan.problems[#plan.problems + 1] = "Keys stopped: " .. tostring(errSet)
	end
	failRest(plan.binds, { set = true, clear = true })
	-- macros before the slots: a slot is found by macro name once every macro exists
	part(plan, "Macros", executeMacros, plan, written)
	failRest(plan.macros, { create = true, update = true, delete = true })
	for _, s in ipairs(plan.slots) do
		if s.kind == "macro" and s.state == "place" then
			for _, m in ipairs(plan.macros) do
				if m.name == s.want and m.state == "failed" then
					s.state, s.why = "nomacro", MACRO_UNUSABLE.failed
				end
			end
		end
	end
	part(plan, "Bars", executeSlots, plan)
	failRest(plan.slots, { place = true, clear = true })
	plan.applied = true
	return plan
end

local function count(list, state)
	local n = 0
	for _, item in ipairs(list) do
		if item.state == state then
			n = n + 1
		end
	end
	return n
end

-- Numbers and the skipped rows, small enough for the selftest.
function A.summary(plan)
	local s = {
		set = plan.set.id,
		setVersion = plan.set.version,
		applied = plan.applied == true,
		switchedToCharacterBindings = plan.switched == true,
		binds = {
			set = count(plan.binds, "set"),
			same = count(plan.binds, "same"),
			-- other keys on a command the set binds, unbound (or to unbind, in a preview)
			cleared = count(plan.binds, "clear"),
			failed = count(plan.binds, "failed"),
		},
		macros = {},
		slots = {},
		skipped = {},
		-- slots reserved for a later level that held a leftover: where, and what was taken off
		emptied = {},
		-- a part that could not run on this client, with the API or constant that was missing
		problems = plan.problems,
	}
	for _, state in ipairs({
		"create",
		"update",
		"delete",
		"same",
		"account",
		"kept",
		"foreign",
		"full",
		"failed",
		"nolimit",
	}) do
		s.macros[state] = count(plan.macros, state)
	end
	for _, state in ipairs({ "place", "clear", "same", "manual", "level", "unlearned", "nomacro", "nobar", "failed" }) do
		s.slots[state] = count(plan.slots, state)
	end
	for _, slot in ipairs(plan.slots) do
		if slot.why and slot.state ~= "clear" then
			s.skipped[#s.skipped + 1] = string.format("%s: %s: %s", slot.where, tostring(slot.want), slot.why)
		end
		if slot.rankUp then
			s.rankUps = (s.rankUps or 0) + 1
		end
		if slot.state == "clear" then
			s.emptied[#s.emptied + 1] = string.format("%s: %s", slot.where, tostring(slot.before))
		end
	end
	return s
end

local MACRO_LINE = {
	kept = "kept your edited version (add 'overwrite' to replace it)",
	foreign = "exists and KeySet did not create it: left alone (add 'overwrite' to replace it)",
	full = "not created: no free character macro slot",
	failed = "the client refused it",
	account = "your account macro is the same: used as is",
}

-- The lines printed after apply (or for a preview): what changed with its old value, then everything skipped.
function A.report(plan)
	local s = A.summary(plan)
	local did = plan.applied
	local out = {}
	local function add(fmt, ...)
		out[#out + 1] = string.format(fmt, ...)
	end
	add("KeySet: %s (%s) %s.", plan.set.title, plan.set.version, did and "applied" or "preview, nothing changed")
	for _, problem in ipairs(plan.problems) do
		add("  |cffff5555%s|r", problem)
	end
	if plan.switched then
		add("  This character now uses its own key bindings (Character Specific Key Bindings).")
	elseif not did and GetCurrentBindingSet and GetCurrentBindingSet() ~= Enum.BindingSet.Character then
		add("  Apply switches this character to its own key bindings; other characters keep theirs.")
	end
	add(
		"  Keys: %d %s, %d already right, %d %s, %d failed.",
		s.binds.set,
		did and "set" or "to set",
		s.binds.same,
		s.binds.cleared,
		did and "old keys cleared" or "old keys to clear",
		s.binds.failed
	)
	for _, b in ipairs(plan.binds) do
		if b.state == "set" then
			add("    %s: %s -> %s", b.key, b.before or "nothing", b.command)
		elseif b.state == "clear" then
			add(
				"    %s: %s, it %s the same as %s (%s)",
				b.key,
				did and "cleared" or "to clear",
				did and "did" or "does",
				b.keeper,
				b.command
			)
		elseif b.state == "failed" and b.keeper then
			add("    %s: the client refused to clear it (%s, also on %s)", b.key, b.command, b.keeper)
		elseif b.state == "failed" then
			add("    %s: the client refused %s", b.key, b.command)
		end
	end
	add(
		"  Macros: %d %s, %d %s, %d %s, %d already right.",
		s.macros.create,
		did and "created" or "to create",
		s.macros.update,
		did and "updated" or "to update",
		s.macros.delete,
		did and "deleted" or "to delete",
		s.macros.same
	)
	for _, m in ipairs(plan.macros) do
		local line = m.note or MACRO_LINE[m.state]
		if m.state == "delete" and not did then
			line = "to delete: KeySet made it and no set uses it now"
		end
		if line then
			add("    %s: %s", m.name, line)
		end
	end
	add(
		"  Bars: %d %s, %d %s, %d already right.",
		s.slots.place,
		did and "placed" or "to place",
		s.slots.clear,
		did and "emptied" or "to empty",
		s.slots.same
	)
	for _, slot in ipairs(plan.slots) do
		if slot.state == "place" and slot.before then
			add("    %s: %s -> %s", slot.where, slot.before, slot.want)
		elseif slot.state == "clear" and slot.want then
			add("    %s: %s -> empty until %s (%s)", slot.where, slot.before, tostring(slot.want), tostring(slot.why))
		elseif slot.state == "clear" then
			add("    %s: %s -> empty (the set leaves it empty)", slot.where, slot.before)
		end
	end
	if #s.skipped > 0 then
		add("  Skipped (%d). Run the command again after training:", #s.skipped)
		for _, line in ipairs(s.skipped) do
			add("    %s", line)
		end
	end
	if s.slots.manual > 0 then
		add("  Yours to place:")
		for _, slot in ipairs(plan.slots) do
			if slot.state == "manual" then
				add("    %s: %s", slot.where, slot.want)
			end
		end
	end
	if did then
		add("  Hidden bars are shown in Options, Action Bars. /reload saves everything now.")
	end
	return out, s
end

-- The gamepad slots (Blizzard's Gamepad UI): action slots of their own, apart from the keyboard bars. A page has
-- four bars of eight buttons (nothing held, left trigger, right trigger, both), less the four face buttons with
-- nothing held, which the client keeps for itself and gives no slot.
local PAD_BAR = { TOP = 0, LEFT = 1, RIGHT = 2, BOTTOM = 3 }
local PAD_HELD = { TOP = "", LEFT = "ZL + ", RIGHT = "ZR + ", BOTTOM = "ZL + ZR + " }
local PAD_BUTTON = { "D-pad left", "D-pad up", "D-pad right", "D-pad down", "Y", "X", "A", "B" }
local STANCE_CVAR = "GamepadStanceBarOverride"

-- The action slot of a gamepad button, as GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID in Blizzard's
-- ActionBindingUtil.lua computes it. nil and the broken link when the client has no such slot.
function A.padSlot(page, bar, index)
	local consts = Constants.GamepadActionBarConstants
	if not (C_GamepadUI and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex and consts) then
		return nil, "the gamepad slots are missing on this client (C_GamepadUI, Constants.GamepadActionBarConstants)"
	end
	local reserved = consts.NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT
	local perPage = consts.NUM_PAGEABLE_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT_STANDARD_PAGE - reserved
	local offset = PAD_BAR[bar] * consts.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR + index - 1
	if bar ~= "TOP" then
		offset = offset - reserved
	elseif index > consts.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR - reserved then
		return nil, "the client keeps that button for itself"
	end
	local slot = C_GamepadUI.GetFirstGamepadActionStorageSlotIndex() + perPage * (page - 1) + offset
	if not C_GamepadUI.IsValidGamepadActionStorageSlotIndex(slot) then
		return nil, "the client says action slot " .. slot .. " is no gamepad slot"
	end
	return slot
end

local function padWhere(page, bar, index)
	return (page > 1 and ("page " .. page .. ", ") or "") .. PAD_HELD[bar] .. PAD_BUTTON[index]
end

-- For the selftest: what every filled gamepad slot holds, and what the active stance or form does to the bars.
function A.padState()
	local out = { slots = {} }
	for page = 1, 3 do
		for bar in pairs(PAD_BAR) do
			for index = 1, bar == "TOP" and 4 or 8 do
				local slot, broken = A.padSlot(page, bar, index)
				if not slot then
					out.broken = broken
					return out
				end
				local kind, name = A.describeSlot(slot)
				if kind then
					out.slots[padWhere(page, bar, index)] = name
				end
			end
		end
	end
	out.stanceBar = C_CVar.GetCVar(STANCE_CVAR)
	out.bonusBar = C_ActionBar.HasBonusActionBar()
	return out
end

-- What a slot the set fills from the bags may hold (a row's `auto`): the item subclass to look in and what it must
-- restore, in order. Drink comes before food: a caster runs out of mana first.
local CONSUMABLE, FOOD_AND_DRINK, POTION = 0, 5, 1
local MISC, MOUNT = 15, 5
local PICKS = {
	drink = { subclass = FOOD_AND_DRINK, restores = { "mana", "health" }, none = "no drink or food in your bags" },
	mana = { subclass = POTION, restores = { "mana" }, none = "no mana potion in your bags" },
	health = { subclass = POTION, restores = { "health" }, none = "no healing potion in your bags" },
}

-- How much an item's spell text restores: the number right before "mana" or "health" ("Restores 455 to 585 mana").
-- "12 mana per 5 sec" is a slow buff and does not count.
local function restored(text, what)
	local word = (what == "mana" and MANA or HEALTH):lower()
	local best
	for number, rest in text:lower():gmatch("([%d,]+)%s+(%a[^%d]*)") do
		if rest:sub(1, #word) == word and not rest:find("^%a+%s+per%s") then
			local n = tonumber((number:gsub(",", "")))
			if n and (not best or n > best) then
				best = n
			end
		end
	end
	return best
end

-- Every stack in the bags of one item class and subclass that the character's level allows: { id, name, count }.
-- `load` collects what the client has not read yet.
local function bagItems(class, subclass, load)
	local found, byID = {}, {}
	local level = UnitLevel("player") or 0
	for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local id = info and info.itemID
			local itemClass, itemSubclass
			if id then
				itemClass, itemSubclass = select(6, C_Item.GetItemInfoInstant(id))
			end
			if id and byID[id] then
				byID[id].count = byID[id].count + (info.stackCount or 1)
			elseif id and itemClass == class and itemSubclass == subclass then
				local name, _, _, _, minLevel = C_Item.GetItemInfo(id)
				if not name then
					C_Item.RequestLoadItemDataByID(id)
					load.waiting = true
				elseif (minLevel or 0) <= level then
					byID[id] = { id = id, name = name, count = info.stackCount or 1 }
					found[#found + 1] = byID[id]
				end
			end
		end
	end
	return found
end

-- The best item in the bags for a slot: it restores the most, and one the client calls usable right now comes first.
-- Nil and the reason in plain words when there is none.
local function pickItem(rule, load)
	local items = bagItems(CONSUMABLE, rule.subclass, load)
	for _, item in ipairs(items) do
		local _, spellID = C_Item.GetItemSpell(item.id)
		item.text = spellID and C_Spell.GetSpellDescription(spellID) or ""
		if spellID and item.text == "" then
			C_Spell.RequestLoadSpellData(spellID)
			load.waiting = true
		end
		item.usable = C_Item.IsUsableItem(item.id) and 1 or 0
	end
	for _, what in ipairs(rule.restores) do
		local best
		for _, item in ipairs(items) do
			item.amount = restored(item.text, what)
			if item.amount then
				local better = not best
				for _, key in ipairs({ "usable", "amount", "count", "id" }) do
					if not better and item[key] ~= best[key] then
						better = item[key] > best[key]
						break
					end
				end
				best = better and item or best
			end
		end
		if best then
			return { kind = "item", itemID = best.id, want = best.name }
		end
	end
	return nil, rule.none
end

-- The mount to use: a known one this character can ride (a favourite first), else one carried in the bags.
local function pickMount(load)
	local best
	for _, mountID in ipairs(C_MountJournal.GetMountIDs() or {}) do
		local name, spellID, _, _, _, _, favourite, _, _, hide, collected = C_MountJournal.GetMountInfoByID(mountID)
		-- false: being indoors right now does not count against it
		if collected and not hide and C_MountJournal.GetMountUsabilityByID(mountID, false) then
			if not best or (favourite and not best.favourite) then
				best = { kind = "mount", mountID = mountID, spellID = spellID, want = name, favourite = favourite }
			end
		end
	end
	if best then
		return best
	end
	local item = bagItems(MISC, MOUNT, load)[1]
	if item then
		return { kind = "item", itemID = item.id, want = item.name }
	end
	return nil, "no mount you can ride yet"
end

-- Why a slot the layout cannot fill right now must still be emptied, or nil. The layout owns its slots, so nothing
-- old stays on them. An item in a slot meant for one (a drink that ran out) stays until there is a better one; only a
-- spell there is a leftover, or a macro the layout has on a button of its own (`padMacros`, by name).
local function leftover(row, haveKind, haveName, padMacros)
	if not haveKind then
		return nil
	end
	if row.kind == "manual" and not row.text:find("^Reserved") and haveKind ~= "spell" then
		return haveKind == "macro" and padMacros[haveName] or nil
	end
	if row.kind == "macro" and haveKind == "macro" and haveName == row.name then
		return nil
	end
	return true
end

-- Plans the gamepad slots of a set. It changes nothing. States: same, place (whatever the slot holds is replaced),
-- clear (a leftover where the layout has nothing to place yet), none (nothing in the bags for it), manual, level,
-- unlearned, nomacro. `waiting` is set while the client still reads an item. nil and the reason when nothing can be
-- planned. `written` is what KeySet last wrote per macro: a macro of that name which is
-- the user's own is never placed.
function A.planPad(set, written)
	if not set.pad then
		return nil, set.title .. " has no controller layout."
	end
	local macroState = {}
	for _, m in ipairs(A.planMacros(set, written or {}, false, {})) do
		macroState[m.name] = m.state
	end
	local level = UnitLevel("player") or 0
	local plan = { set = set, slots = {} }
	local padMacros = {}
	for _, row in ipairs(set.pad.slots) do
		if row.kind == "macro" then
			padMacros[row.name] = true
		end
	end
	for _, row in ipairs(set.pad.slots) do
		local slot, broken = A.padSlot(row.page, row.bar, row.index)
		if not slot then
			return nil, broken
		end
		local item = { where = padWhere(row.page, row.bar, row.index), kind = row.kind, slot = slot }
		local haveKind, haveName, haveID = A.describeSlot(slot)
		item.before = haveName
		local known = true
		if row.auto then
			local pick, none
			if row.auto == "mount" then
				pick, none = pickMount(plan)
			else
				pick, none = pickItem(PICKS[row.auto], plan)
			end
			if pick then
				item.kind, item.want = pick.kind, pick.want
				item.itemID, item.mountID, item.spellID = pick.itemID, pick.mountID, pick.spellID
				item.state = holdsPick(item, haveKind, haveID) and "same" or "place"
			else
				item.want, item.state, item.why = row.text, "none", none
			end
		elseif row.kind == "manual" then
			item.want, item.state = row.text, "manual"
		elseif row.kind == "macro" then
			item.want = row.name
			if row.spell then
				known = knownSpell({ row.spell }) ~= nil
			else
				known = not row.level or level >= row.level
			end
			if macroState[row.name] == "foreign" then
				item.state, item.why = "nomacro", MACRO_UNUSABLE.foreign
			elseif not (A.findMacro(row.name) or select(2, A.findMacro(row.name))) then
				-- `from`: another addon makes this macro, so KeySet's own apply cannot
				item.state = "nomacro"
				item.why = row.from
						and ("no such macro: turn on the " .. row.name .. " macro in " .. row.from .. "'s settings")
					or "no such macro yet: run /keyset apply first"
			end
		else
			item.want, item.spellID = knownSpell(row.names)
			known = item.want ~= nil
			item.want = item.want or row.names[1]
		end
		if not item.state then
			if not known then
				local early = row.level and level < row.level
				item.state = early and "level" or "unlearned"
				item.why = early and ("from level " .. row.level) or "not learned yet"
			elseif haveKind == row.kind and haveName == item.want then
				item.state = A.olderRank(item.want, haveID, item.spellID) and "place" or "same"
			else
				item.state = "place"
			end
		end
		if item.state ~= "same" and item.state ~= "place" and leftover(row, haveKind, haveName, padMacros) then
			item.state = "clear"
		end
		plan.slots[#plan.slots + 1] = item
	end
	if set.pad.stanceBar == "none" then
		-- a stance or form would swap one of the bars above for an empty one
		local want = tostring(Enum.GamepadStanceBarOverride.None)
		local have = C_CVar.GetCVar(STANCE_CVAR)
		plan.stance = { want = want, before = have, state = have == want and "same" or "set" }
	end
	return plan
end

function A.applyPad(plan)
	executeSlots(plan)
	if plan.stance and plan.stance.state == "set" then
		C_CVar.SetCVar(STANCE_CVAR, plan.stance.want)
		if C_CVar.GetCVar(STANCE_CVAR) ~= plan.stance.want then
			plan.stance.state = "failed"
		end
	end
	plan.applied = true
	return plan
end

function A.reportPad(plan)
	local did = plan.applied
	local out = {}
	local function add(fmt, ...)
		out[#out + 1] = string.format(fmt, ...)
	end
	add(
		"KeySet controller: %d %s, %d already right, %d %s, %d failed.",
		count(plan.slots, "place"),
		did and "placed" or "to place",
		count(plan.slots, "same"),
		count(plan.slots, "clear"),
		did and "emptied" or "to empty",
		count(plan.slots, "failed")
	)
	for _, s in ipairs(plan.slots) do
		if s.state == "clear" then
			local why = s.why and (s.want .. ", " .. s.why) or s.want
			add("  %s: %s %s (%s)", s.where, did and "removed" or "would remove", s.before, why)
		elseif s.state == "place" then
			add("  %s: %s%s", s.where, s.before and (s.before .. " -> ") or "", s.want)
		elseif s.state == "manual" and s.want:find("^Reserved") then
			add("  %s: kept empty for now", s.where)
		elseif s.state == "manual" then
			add("  %s: yours to place: %s%s", s.where, s.want, s.before and (" (holds " .. s.before .. ")") or "")
		elseif s.why then
			add("  %s: %s: %s", s.where, s.want, s.why)
		end
	end
	if plan.stance and plan.stance.state == "set" then
		add("  Gamepad option Stance bar: %s None, so a form cannot swap a bar", did and "set to" or "to set to")
	elseif plan.stance and plan.stance.state == "failed" then
		add("  Gamepad option Stance bar: the client refused None, set it in Options, Gamepad")
	end
	if not did then
		add("  Nothing changed. /keyset pad apply makes the controller match, replacing what is there.")
	end
	return out
end
