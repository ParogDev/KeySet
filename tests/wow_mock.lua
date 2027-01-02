-- Minimal WoW client globals so the addon loads under busted, plus a scriptable character: class, level, known
-- spells, macros, key bindings, action slots and a cursor. Dumb tables, not a client; the real check is in game.
local M = {}

local function noop() end

local function newFrame()
	local f = { _events = {} }
	function f:RegisterEvent(e)
		self._events[e] = true
	end
	function f:SetScript(k, fn)
		self["_" .. k] = fn
	end
	M.frames[#M.frames + 1] = f
	return f
end

local function macroList(index)
	if index > 120 then
		return M.macros.char, index - 120
	end
	return M.macros.account, index
end

function M.install()
	M.frames = {}
	M.chat = {}
	M.class = "HUNTER"
	M.level = 60
	M.combat = false
	M.known = {} -- spell name -> id
	M.macros = { account = {}, char = {} } -- { name, body }, kept sorted by name like the client
	M.bindings = {} -- key -> command (the set in memory)
	M.bindingSet = 1
	M.saved = {} -- binding set -> copy of M.bindings at SaveBindings
	M.loaded = {}
	M.actions = {} -- slot -> { kind, id }
	M.cursor = nil
	M.specGroup = 1 -- C_SpecializationInfo.GetActiveSpecGroup
	M.refuseKey = {} -- key -> true: SetBinding does nothing
	M.refuseMacro = {}
	M.bodyTail = "" -- what GetMacroBody adds after the stored body
	-- icon path -> file id, for GetFileIDFromPath (any number will do: the code only compares them). Other paths
	-- get a made-up id; a path with "no_such" in it is no file.
	M.iconFiles = {
		["Interface\\Icons\\ability_seal"] = 132310,
		["Interface\\Icons\\ability_mount_jungletiger"] = 132242,
	}

	_G.CreateFrame = newFrame
	_G.DEFAULT_CHAT_FRAME = {
		AddMessage = function(_, line)
			M.chat[#M.chat + 1] = line
		end,
	}
	_G.SlashCmdList = {}
	_G.WOW_PROJECT_ID = 18
	_G.GetBuildInfo = function()
		return "1.60.1", "70888", "Nov 4 2026", 16001
	end
	_G.C_AddOns = {
		GetAddOnMetadata = function()
			return "@project-version@"
		end,
	}
	_G.date = function(fmt)
		return os.date(fmt)
	end
	_G.Enum = {
		BindingSet = { Default = 0, Account = 1, Character = 2, Current = 3 },
		SpellBookSpellBank = { Player = 0, Pet = 1 },
		SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 3, Flyout = 4 },
	}
	M.spellNames = {} -- id -> name for ids no lookup handed out (an override id on a bar)
	M.book = {} -- spellbook entries: { name, spellID, subName, itemType }, one skill line
	-- Forever has no MAX_ACCOUNT_MACROS / MAX_CHARACTER_MACROS globals (first /keyset apply in game, 0.1.0)
	_G.MAX_ACCOUNT_MACROS = nil
	_G.MAX_CHARACTER_MACROS = nil
	_G.Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
	_G.UnitClass = function()
		return "Hunter", M.class
	end
	_G.UnitLevel = function()
		return M.level
	end
	_G.InCombatLockdown = function()
		return M.combat
	end

	local names = {}
	_G.C_Spell = {
		GetSpellInfo = function(q)
			local id = M.known[q]
			if id then
				names[id] = q
				return { spellID = id, name = q }
			end
		end,
		GetSpellName = function(id)
			return names[id] or M.spellNames[id]
		end,
		PickupSpell = function(id)
			M.cursor = { "spell", id }
		end,
	}
	_G.C_SpellBook = {
		GetNumSpellBookSkillLines = function()
			return 1
		end,
		GetSpellBookSkillLineInfo = function()
			return { name = "General", itemIndexOffset = 0, numSpellBookItems = #M.book }
		end,
		GetSpellBookItemInfo = function(index, bank)
			local e = bank == 0 and M.book[index]
			if e then
				names[e.spellID] = e.name
				return { name = e.name, spellID = e.spellID, subName = e.subName, itemType = e.itemType or 1 }
			end
		end,
	}

	_G.GetNumMacros = function()
		return #M.macros.account, #M.macros.char
	end
	_G.GetMacroInfo = function(index)
		local list, i = macroList(index)
		if list[i] then
			return list[i].name, list[i].icon, list[i].body
		end
	end
	_G.GetMacroBody = function(index)
		local list, i = macroList(index)
		-- the client ends the last line too (its macros-cache.txt ends every line)
		return list[i] and list[i].body and (list[i].body .. M.bodyTail)
	end
	_G.GetFileIDFromPath = function(path)
		if path:find("no_such", 1, true) then
			return nil
		end
		return M.iconFiles[path] or 140000 + #path
	end
	_G.CreateMacro = function(name, icon, body, perCharacter)
		if M.refuseMacro[name] then
			return nil
		end
		local list = perCharacter and M.macros.char or M.macros.account
		list[#list + 1] = { name = name, icon = icon, body = body }
		table.sort(list, function(a, b)
			return a.name < b.name
		end)
		for i, m in ipairs(list) do
			if m.name == name then
				return (perCharacter and 120 or 0) + i
			end
		end
	end
	_G.EditMacro = function(index, _, icon, body)
		local list, i = macroList(index)
		if not list[i] then
			return nil
		end
		list[i].body = body
		if icon then
			list[i].icon = icon
		end
		return index
	end
	_G.DeleteMacro = function(index)
		local list, i = macroList(index)
		table.remove(list, i)
	end
	_G.C_SpecializationInfo = {
		GetActiveSpecGroup = function()
			return M.specGroup
		end,
	}
	_G.PickupMacro = function(index)
		local list, i = macroList(index)
		if list[i] then
			M.cursor = { "macro", list[i].name }
		end
	end

	_G.GetBindingAction = function(key)
		return M.bindings[key] or ""
	end
	-- every key bound to the command, as separate returns (the client gives key1, key2, ...); sorted here so a
	-- test reads the same order every run
	_G.GetBindingKey = function(command)
		local keys = {}
		for key, bound in pairs(M.bindings) do
			if bound == command then
				keys[#keys + 1] = key
			end
		end
		table.sort(keys)
		return unpack(keys)
	end
	-- a nil command unbinds the key, as the Key Bindings panel does
	_G.SetBinding = function(key, command)
		if M.refuseKey[key] then
			return false
		end
		M.bindings[key] = command
		return true
	end
	_G.GetCurrentBindingSet = function()
		return M.bindingSet
	end
	-- A character with no set of its own starts as a copy of the account set as last saved; with none saved it
	-- starts empty (no F1, no bags). Blizzard's Settings.SelectCharacterBindings saves the account set first for
	-- that reason.
	_G.LoadBindings = function(which)
		M.loaded[#M.loaded + 1] = which
		M.bindingSet = which
		local from = M.saved[which] or (which == 2 and M.saved[1]) or {}
		local copy = {}
		for k, v in pairs(from) do
			copy[k] = v
		end
		M.bindings = copy
	end
	_G.SaveBindings = function(which)
		M.bindingSet = which
		local copy = {}
		for k, v in pairs(M.bindings) do
			copy[k] = v
		end
		M.saved[which] = copy
	end
	_G.C_KeyBindings = { GetBindingContextForAction = noop }

	_G.GetActionInfo = function(slot)
		local a = M.actions[slot]
		if a then
			return a[1], a[2]
		end
	end
	_G.C_ActionBar = {
		GetActionText = function(slot)
			local a = M.actions[slot]
			return a and a[1] == "macro" and a[2] or nil
		end,
	}
	_G.ClearCursor = function()
		M.cursor = nil
	end
	_G.GetCursorInfo = function()
		if M.cursor then
			return M.cursor[1], M.cursor[2]
		end
	end
	_G.PlaceAction = function(slot)
		M.cursor, M.actions[slot] = M.actions[slot], M.cursor
	end
	_G.PickupAction = function(slot)
		M.cursor, M.actions[slot] = M.actions[slot], M.cursor
	end

	_G.KeySet = nil
	_G.KeySetDB = nil
	_G.KeySetCharDB = nil
	return M
end

-- Loads the addon in TOC order with (ADDON_NAME, namespace) as varargs, then fires ADDON_LOADED and
-- PLAYER_LOGIN the way the client does. `sets` replaces the shipped sets when given.
function M.loadAddon(dir, sets)
	local ns = {}
	local files = { "Apply.lua", "Core.lua" }
	if not sets then
		table.insert(files, 1, "Sets/DruidFeral.lua")
		table.insert(files, 1, "Sets/PaladinProtection.lua")
		table.insert(files, 1, "Sets/WarriorProtection.lua")
		table.insert(files, 1, "Sets/PriestDiscipline.lua")
		table.insert(files, 1, "Sets/PriestHoly.lua")
		table.insert(files, 1, "Sets/PriestShadow.lua")
		table.insert(files, 1, "Sets/RogueDeathmark.lua")
		table.insert(files, 1, "Sets/RogueCombat.lua")
		table.insert(files, 1, "Sets/HunterBeastMastery.lua")
	end
	ns.Sets = sets
	for _, f in ipairs(files) do
		local chunk, err = loadfile(dir .. "/" .. f)
		assert(chunk, err)
		chunk("KeySet", ns)
	end
	M.fire("ADDON_LOADED", "KeySet")
	M.fire("PLAYER_LOGIN")
	return ns
end

function M.fire(event, ...)
	for _, f in ipairs(M.frames) do
		if f._OnEvent and f._events[event] then
			f._OnEvent(f, event, ...)
		end
	end
end

return M
