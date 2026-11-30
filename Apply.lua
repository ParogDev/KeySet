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
}

-- The "?" icon: the button then shows what the macro's #showtooltip line names.
local MACRO_ICON = "INV_MISC_QUESTIONMARK"

local function bodyOf(macro)
	return table.concat(macro.lines, "\n")
end
A.bodyOf = bodyOf

-- Index of the character macro and of the account macro with this name (either may be nil).
function A.findMacro(name)
	local numAccount, numChar = GetNumMacros()
	local charIndex, accountIndex
	for i = 1, numAccount or 0 do
		if GetMacroInfo(i) == name then
			accountIndex = i
			break
		end
	end
	for i = MAX_ACCOUNT_MACROS + 1, MAX_ACCOUNT_MACROS + (numChar or 0) do
		if GetMacroInfo(i) == name then
			charIndex = i
			break
		end
	end
	return charIndex, accountIndex
end

-- States: same, create, update (with a note when it replaces something), account (an identical account macro is
-- used), kept (KeySet made it and the user edited it since), foreign (same name, not KeySet's), full (no slot).
function A.planMacros(set, written, overwrite)
	local out = {}
	local _, numChar = GetNumMacros()
	local free = MAX_CHARACTER_MACROS - (numChar or 0)
	for _, macro in ipairs(set.macros) do
		local body = bodyOf(macro)
		local item = { name = macro.name, body = body }
		local charIndex, accountIndex = A.findMacro(macro.name)
		if charIndex then
			local current = GetMacroBody(charIndex)
			local ours = written[macro.name]
			if current == body then
				item.state = "same"
			elseif ours and current == ours then
				item.state = "update"
			elseif overwrite then
				item.state = "update"
				item.note = ours and "replaced your edit" or "replaced a macro KeySet did not create"
			else
				item.state = ours and "kept" or "foreign"
			end
		elseif accountIndex and GetMacroBody(accountIndex) == body then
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

function A.planBinds(set)
	local out = {}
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
	end
	return out
end

-- What an action slot holds: kind ("spell", "macro", other client types) and a name to compare and print.
function A.describeSlot(slot)
	local kind, id = GetActionInfo(slot)
	if not kind then
		return nil
	end
	if kind == "spell" then
		return kind, C_Spell.GetSpellName(id) or ("spell " .. tostring(id))
	end
	if kind == "macro" then
		return kind, C_ActionBar.GetActionText(slot) or (GetMacroInfo(id)) or "macro"
	end
	return kind, kind .. " " .. tostring(id)
end

-- The spell a slot should hold now: the last name in the row that the character knows.
local function knownSpell(names)
	for i = #names, 1, -1 do
		local info = C_Spell.GetSpellInfo(names[i])
		if info and info.spellID then
			return names[i], info.spellID
		end
	end
end

local MACRO_UNUSABLE = {
	foreign = "a macro with that name exists and KeySet did not create it",
	full = "no free character macro slot",
	failed = "the macro could not be created",
}

-- States: same, place, manual (the user places it), level, unlearned, nomacro, nobar.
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
		else
			item.slot = offset + slot.index
			if slot.kind == "macro" then
				item.want = slot.name
			else
				item.want, item.spellID = knownSpell(slot.names)
			end
			local haveKind, haveName = A.describeSlot(item.slot)
			if slot.level and level < slot.level then
				item.state, item.why = "level", "from level " .. slot.level
				item.want = item.want or slot.names[#slot.names]
			elseif slot.kind == "spell" and not item.want then
				item.state, item.why = "unlearned", "not learned yet"
				item.want = table.concat(slot.names, " or ")
			elseif slot.kind == "macro" and MACRO_UNUSABLE[macroState[slot.name]] then
				item.state, item.why = "nomacro", MACRO_UNUSABLE[macroState[slot.name]]
			elseif haveKind == slot.kind and haveName == item.want then
				item.state = "same"
			else
				item.state, item.before = "place", haveName
			end
		end
		out[#out + 1] = item
	end
	return out
end

function A.plan(set, written, overwrite)
	local macros = A.planMacros(set, written, overwrite)
	return { set = set, macros = macros, binds = A.planBinds(set), slots = A.planSlots(set, macros) }
end

local function executeMacros(plan, written)
	for _, m in ipairs(plan.macros) do
		if m.state == "create" then
			if CreateMacro(m.name, MACRO_ICON, m.body, true) then
				written[m.name] = m.body
			else
				m.state = "failed"
			end
		elseif m.state == "update" then
			local index = A.findMacro(m.name)
			if index and EditMacro(index, nil, nil, m.body) then
				written[m.name] = m.body
			else
				m.state = "failed"
			end
		end
	end
end

local function executeBinds(plan)
	for _, b in ipairs(plan.binds) do
		if b.state == "set" then
			SetBinding(b.key, b.command, C_KeyBindings.GetBindingContextForAction(b.command))
			if GetBindingAction(b.key) ~= b.command then
				b.state = "failed"
			end
		end
	end
	SaveBindings(Enum.BindingSet.Character)
end

local function executeSlots(plan)
	for _, s in ipairs(plan.slots) do
		if s.state == "place" then
			ClearCursor()
			if s.kind == "spell" then
				C_Spell.PickupSpell(s.spellID)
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
			local haveKind, haveName = A.describeSlot(s.slot)
			if haveKind ~= s.kind or haveName ~= s.want then
				s.state, s.why = "failed", "the client did not take it (slot holds " .. tostring(haveName) .. ")"
			end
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

-- Applies the set. Returns the executed plan, or nil and the reason. `written` (name -> body KeySet last wrote)
-- is updated in place. The bindings go to the character's own set, never the account's.
function A.apply(set, written, overwrite)
	local why = A.refusal(set)
	if why then
		return nil, why
	end
	local switched = GetCurrentBindingSet() ~= Enum.BindingSet.Character
	if switched then
		LoadBindings(Enum.BindingSet.Character)
	end
	-- macros before the plan for slots is used: a new macro shifts the index of the ones after it
	local plan = A.plan(set, written, overwrite)
	plan.switched = switched
	executeMacros(plan, written)
	for _, s in ipairs(plan.slots) do
		if s.kind == "macro" and s.state == "place" then
			for _, m in ipairs(plan.macros) do
				if m.name == s.want and m.state == "failed" then
					s.state, s.why = "nomacro", MACRO_UNUSABLE.failed
				end
			end
		end
	end
	executeBinds(plan)
	executeSlots(plan)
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
			failed = count(plan.binds, "failed"),
		},
		macros = {},
		slots = {},
		skipped = {},
	}
	for _, state in ipairs({ "create", "update", "same", "account", "kept", "foreign", "full", "failed" }) do
		s.macros[state] = count(plan.macros, state)
	end
	for _, state in ipairs({ "place", "same", "manual", "level", "unlearned", "nomacro", "nobar", "failed" }) do
		s.slots[state] = count(plan.slots, state)
	end
	for _, slot in ipairs(plan.slots) do
		if slot.why then
			s.skipped[#s.skipped + 1] = string.format("%s: %s: %s", slot.where, tostring(slot.want), slot.why)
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
	if plan.switched then
		add("  This character now uses its own key bindings (Character Specific Key Bindings).")
	elseif not did and GetCurrentBindingSet() ~= Enum.BindingSet.Character then
		add("  Apply switches this character to its own key bindings; other characters keep theirs.")
	end
	add(
		"  Keys: %d %s, %d already right, %d failed.",
		s.binds.set,
		did and "set" or "to set",
		s.binds.same,
		s.binds.failed
	)
	for _, b in ipairs(plan.binds) do
		if b.state == "set" then
			add("    %s: %s -> %s", b.key, b.before or "nothing", b.command)
		elseif b.state == "failed" then
			add("    %s: the client refused %s", b.key, b.command)
		end
	end
	add(
		"  Macros: %d %s, %d %s, %d already right.",
		s.macros.create,
		did and "created" or "to create",
		s.macros.update,
		did and "updated" or "to update",
		s.macros.same
	)
	for _, m in ipairs(plan.macros) do
		local line = m.note or MACRO_LINE[m.state]
		if line then
			add("    %s: %s", m.name, line)
		end
	end
	add("  Bars: %d %s, %d already right.", s.slots.place, did and "placed" or "to place", s.slots.same)
	for _, slot in ipairs(plan.slots) do
		if slot.state == "place" and slot.before then
			add("    %s: %s -> %s", slot.where, slot.before, slot.want)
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
