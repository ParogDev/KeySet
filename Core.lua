-- Addon entry: SavedVariables, the selftest contract and the /keyset command. The work is Apply.lua; the bind
-- sets are generated data under Sets/.
local ADDON, ns = ...

KeySet = ns

local A = ns.Apply
ns.Sets = ns.Sets or {}

-- The version the code says it is: a junction-linked checkout has the packager's unreplaced token in the .toc.
ns.VERSION = "0.5.0"

local function version()
	local ok, v = pcall(C_AddOns.GetAddOnMetadata, ADDON, "Version")
	if not ok or type(v) ~= "string" or v:find("@", 1, true) then
		return ns.VERSION
	end
	return v
end
ns.version = version

function ns.initDB(saved, savedChar)
	local db = type(saved) == "table" and saved or {}
	db.selftest = db.selftest or {}
	ns.db = db
	KeySetDB = db
	-- per character: the macro texts KeySet last wrote (so a later edit by the user is told apart)
	local char = type(savedChar) == "table" and savedChar or {}
	char.macros = char.macros or {}
	ns.char = char
	KeySetCharDB = char
	return db
end

local selftest = {}
ns.selftest = selftest

function selftest.snapshot(phase)
	local okB, buildVersion, buildNumber, _, interface = pcall(GetBuildInfo)
	local sets = {}
	local okPad, pad = pcall(A.padState)
	for id, set in pairs(ns.Sets) do
		sets[id] = {
			pad = set.pad and #set.pad.slots or nil,
			version = set.version,
			class = set.class,
			spec = set.spec,
			binds = #set.binds,
			slots = #set.slots,
			macros = #set.macros,
		}
	end
	ns.db.selftest = {
		phase = phase,
		version = version(),
		build = okB and (tostring(buildVersion) .. "." .. tostring(buildNumber)) or "GetBuildInfo failed",
		interface = okB and interface or nil,
		project = WOW_PROJECT_ID,
		loadedAt = selftest.loadedAt,
		savedAt = date("%Y-%m-%d %H:%M:%S"),
		sets = sets,
		activeSpec = ns.activeSpec() or "unknown",
		-- the last /keyset apply or preview of this session, else the last apply this character saved
		lastApply = selftest.lastApply or ns.char.lastApply,
		lastPad = selftest.lastPad or ns.char.lastPad,
		-- what this character's controller slots hold now, and whether a stance or form swaps a bar
		pad = okPad and pad or { broken = tostring(pad) },
		lastError = selftest.lastError,
		-- the wand on Y test: every press of Y it caught, and what the client did next, with the buttons held
		wand = { on = ns.wand.on, why = ns.wand.why, log = ns.wand.log },
		-- the core keys at this login: done, applied (with the keys changed), combat or broken (why)
		core = selftest.core,
	}
	return ns.db.selftest
end

local function say(line)
	DEFAULT_CHAT_FRAME:AddMessage(line)
end

-- The active spec group (1 or 2): each has its own action bars on Forever, the Stealth page included. nil and the
-- broken link when the client does not say.
function ns.activeSpec()
	local info = C_SpecializationInfo
	if type(info) ~= "table" or type(info.GetActiveSpecGroup) ~= "function" then
		return nil, "C_SpecializationInfo.GetActiveSpecGroup missing on this client"
	end
	local group = info.GetActiveSpecGroup()
	if type(group) ~= "number" then
		return nil, "C_SpecializationInfo.GetActiveSpecGroup returned " .. tostring(group)
	end
	return group
end

-- The set to use: the one named, else the only one for this character's class, else the one of the class whose
-- `spec` is the active spec group. nil and the reason otherwise.
function ns.pickSet(id)
	if id and id ~= "" then
		local set = ns.Sets[id]
		if not set then
			return nil, "no set named '" .. id .. "'. /keyset lists them."
		end
		return set
	end
	local _, class = UnitClass("player")
	local mine = {}
	for _, set in pairs(ns.Sets) do
		if set.class == class then
			mine[#mine + 1] = set
		end
	end
	if #mine == 1 then
		return mine[1]
	end
	if #mine == 0 then
		return nil, "no set for this class (" .. tostring(class) .. "). Nothing was changed."
	end
	local group, broken = ns.activeSpec()
	if not group then
		return nil, "more than one set for this class and the active spec is unknown (" .. broken .. "): name one."
	end
	local found
	for _, set in ipairs(mine) do
		if set.spec == group then
			if found then
				return nil, string.format("two sets for spec %d of this class: name one. /keyset lists them.", group)
			end
			found = set
		end
	end
	if not found then
		return nil, string.format("no set for spec %d of this class: name one. /keyset lists them.", group)
	end
	return found
end

local function run(doApply, id, overwrite)
	local set, why = ns.pickSet(id)
	local plan
	if set then
		why = A.refusal(set)
		-- a set for the other spec group would overwrite and empty this spec's bars
		local group = ns.activeSpec()
		if not why and set.spec and group and set.spec ~= group then
			why = string.format(
				"%s is for spec %d and spec %d is active: switch spec first. Nothing was changed.",
				set.title,
				set.spec,
				group
			)
		end
		if not why then
			if doApply then
				plan, why = A.apply(set, ns.char.macros, overwrite, ns.Sets)
			else
				plan = A.plan(set, ns.char.macros, overwrite, ns.Sets)
			end
		end
	end
	if not plan then
		say("KeySet: " .. tostring(why))
		return nil, why
	end
	local lines, summary = A.report(plan)
	for _, line in ipairs(lines) do
		say(line)
	end
	summary.at = date("%Y-%m-%d %H:%M:%S")
	selftest.lastApply = summary
	if doApply then
		ns.char.lastApply = summary
		-- each spec has its own bars: keep the last apply of each, so both can be checked after one /reload
		local group = ns.activeSpec()
		if group then
			ns.char.lastApplyBySpec = ns.char.lastApplyBySpec or {}
			ns.char.lastApplyBySpec[group] = summary
		end
	end
	return plan
end
ns.run = run

-- /keyset pad [apply]: the gamepad slots of this class's set. Without "apply" it only reports. Apply replaces what
-- the slots hold, so one command is enough after every trainer visit.
local function runPad(doApply)
	local set, why = ns.pickSet()
	local plan
	if set then
		why = A.refusal(set)
		local group = ns.activeSpec()
		if not why and set.spec and group and set.spec ~= group then
			why = string.format("%s is for spec %d and spec %d is active.", set.title, set.spec, group)
		end
		if not why then
			plan, why = A.planPad(set, ns.char.macros)
		end
	end
	if not plan then
		say("KeySet: " .. tostring(why))
		return nil, why
	end
	if doApply then
		A.applyPad(plan)
	end
	local lines = A.reportPad(plan)
	for _, line in ipairs(lines) do
		say(line)
	end
	lines.at = date("%Y-%m-%d %H:%M:%S")
	selftest.lastPad = lines
	if doApply then
		ns.char.lastPad = lines
	end
	return plan
end
ns.runPad = runPad

SLASH_KEYSET1 = "/keyset"
SlashCmdList.KEYSET = function(msg)
	local words = {}
	for w in (type(msg) == "string" and msg or ""):lower():gmatch("%S+") do
		words[#words + 1] = w
	end
	local verb = table.remove(words, 1)
	if verb == "apply" or verb == "preview" then
		local overwrite, id = false, nil
		for _, w in ipairs(words) do
			if w == "overwrite" then
				overwrite = true
			else
				id = w
			end
		end
		local ok, err = pcall(run, verb == "apply", id, overwrite)
		if ok then
			selftest.lastError = nil
		else
			selftest.lastError = { where = verb, error = tostring(err), at = date("%Y-%m-%d %H:%M:%S") }
			say("KeySet: stopped on an error: " .. tostring(err))
		end
		return
	end
	if verb == "pad" then
		local ok, err
		if words[1] == "wand" then
			ok, err = pcall(ns.toggleWand)
		else
			ok, err = pcall(runPad, words[1] == "apply")
		end
		if ok then
			selftest.lastError = nil
		else
			selftest.lastError = { where = "pad", error = tostring(err), at = date("%Y-%m-%d %H:%M:%S") }
			say("KeySet: stopped on an error: " .. tostring(err))
		end
		return
	end
	say("KeySet " .. version() .. ". Sets:")
	for id, set in pairs(ns.Sets) do
		say(string.format("  %s: %s (%s), %d keys, %d macros", id, set.title, set.version, #set.binds, #set.macros))
	end
	say("  /keyset preview: what apply would change. /keyset apply: set keys, macros and bars for this character.")
	say("  Add 'overwrite' to replace macros of the same name that KeySet did not write.")
	say("  /keyset pad: what would change on the controller. /keyset pad apply: make the controller match the set.")
end

-- The wand on bare Y (test, off by default, /keyset pad wand). Blizzard's Y starts a melee swing on a living enemy
-- and its ranged version is for hunters only. While one is targeted, a low priority override sends PAD3 to a secure
-- button of KeySet's own. Menus bind PAD3 with high priority, so they win. A dead or absent target drops the
-- override and Y is Blizzard's again. The triggers are no modifiers a macro can test, so the button reads the pad
-- and passes Y with a trigger or shoulder on to what Blizzard has there. Nothing of Blizzard's is changed.
local WAND_WHEN = "[@target,harm,nodead] on; [@softinteract,exists] off; [@softenemy,harm,nodead] on; off"
local WAND_LOG_MAX = 150

-- Runs in the secure environment on every press. `buttons` counts from 1 or from 0: Y itself is down, so it tells.
-- An unreadable pad casts nothing, because a guess could fire the wand instead of Shield.
local WAND_PICK = [[
	if not down then return self:GetAttribute("ks-layer") end
	local state = GetGamePadState()
	local held = state and state.buttons
	if not held then
		self:SetAttribute("ks-layer", "unreadable")
		return false
	end
	local y, base = self:GetAttribute("ks-y"), 1
	if not held[y + 1] and held[y] then base = 0 end
	self:SetAttribute("ks-base", held[y + base] and base or "y not down")
	local zl, zr = held[self:GetAttribute("ks-zl") + base], held[self:GetAttribute("ks-zr") + base]
	local l, r = held[self:GetAttribute("ks-l") + base], held[self:GetAttribute("ks-r") + base]
	local layer = "wand"
	if l and r then layer = "shortcuts"
	elseif l then layer = "friendly"
	elseif r then layer = "hostile"
	elseif zl and zr then layer = "both"
	elseif zl then layer = "left"
	elseif zr then layer = "right" end
	self:SetAttribute("ks-layer", layer)
	return layer
]]

local wand = { on = false, log = {} }
ns.wand = wand

local function wandLog(text)
	if not wand.on then
		return
	end
	local held = {}
	for _, key in ipairs({ "PADLTRIGGER", "PADRTRIGGER", "PADLSHOULDER", "PADRSHOULDER", "PAD3" }) do
		if IsKeyDown(key) then
			held[#held + 1] = key
		end
	end
	wand.log[#wand.log + 1] = string.format("%.2f %s [%s]", GetTime(), text, table.concat(held, " "))
	if #wand.log > WAND_LOG_MAX then
		table.remove(wand.log, 1)
	end
end

local WAND_EVENTS = {
	START_AUTOREPEAT_SPELL = "wand started",
	STOP_AUTOREPEAT_SPELL = "wand stopped",
	PLAYER_ENTER_COMBAT = "MELEE started",
	LOOT_OPENED = "loot opened",
	GOSSIP_SHOW = "talk opened",
	MERCHANT_SHOW = "merchant opened",
	QUEST_GREETING = "quest talk opened",
}

local function wandEvent(_, event, ...)
	if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
		local addon, call = ...
		if addon == ADDON then
			wandLog(event .. " " .. tostring(call))
		end
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		local _, _, spellID = ...
		if issecretvalue and issecretvalue(spellID) then
			wandLog("cast (secret)")
		else
			wandLog("cast " .. tostring(C_Spell.GetSpellName(spellID)))
		end
	else
		wandLog(WAND_EVENTS[event])
	end
end

-- Creates the secure button once. nil and the broken link when the client lacks a part.
local function wandBuild()
	if wand.button then
		return wand.button
	end
	local index = C_GamePad and C_GamePad.ButtonBindingToIndex
	if not index then
		return nil, "C_GamePad.ButtonBindingToIndex is missing on this client"
	end
	local keys = { y = "PAD3", zl = "PADLTRIGGER", zr = "PADRTRIGGER", l = "PADLSHOULDER", r = "PADRSHOULDER" }
	local attributes = { useOnKeyDown = true, ["*type-wand"] = "macro", ["*macrotext-wand"] = "/cast !Shoot" }
	for short, key in pairs(keys) do
		local i = index(key)
		if not i then
			return nil, "the client has no gamepad button " .. key
		end
		attributes["ks-" .. short] = i
	end
	-- page 1 only: the page turns in Blizzard's own code, which a secure button cannot read in a fight
	for layer, bar in pairs({ left = "LEFT", right = "RIGHT", both = "BOTTOM" }) do
		local slot, broken = A.padSlot(1, bar, 5)
		if not slot then
			return nil, broken
		end
		attributes["*type-" .. layer], attributes["*action-" .. layer] = "action", slot
	end
	local unit = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
	local bars = { friendly = "FriendlyTargetingActionBar", hostile = "HostileTargetingActionBar" }
	bars.shortcuts = "ShortcutsActionBar"
	if C_CVar.GetCVar("GamepadSwapTargetModifiers") == "1" then
		bars.friendly, bars.hostile = bars.hostile, bars.friendly
	end
	for layer, name in pairs(bars) do
		local right = unit and unit[name] and unit[name].Right
		local target = right and right.ActionButton1 and right.ActionButton1:GetName()
		if not target then
			return nil, "Blizzard's " .. name .. " has no named Y button"
		end
		-- "1" is the button going down: Blizzard's pad buttons act on that only
		attributes["*type-" .. layer] = "macro"
		attributes["*macrotext-" .. layer] = "/click " .. target .. " LeftButton 1"
	end

	local button = CreateFrame("Button", "KeySetPadWand", UIParent, "SecureActionButtonTemplate")
	button:RegisterForClicks("AnyDown", "AnyUp")
	for key, value in pairs(attributes) do
		button:SetAttribute(key, value)
	end
	local header = CreateFrame("Frame", "KeySetPadWandHeader", UIParent, "SecureHandlerStateTemplate")
	header:SetAttribute(
		"_onstate-enemy",
		[[
			if newstate == "on" then
				self:SetBindingClick(false, "PAD3", "KeySetPadWand")
			else
				self:ClearBindings()
			end
		]]
	)
	SecureHandlerWrapScript(button, "OnClick", header, WAND_PICK)
	button:SetScript("PostClick", function(self, _, down)
		if down then
			local layer, base = self:GetAttribute("ks-layer"), self:GetAttribute("ks-base")
			wandLog(string.format("Y -> %s, base %s", tostring(layer), tostring(base)))
		end
	end)
	local events = CreateFrame("Frame")
	events:SetScript("OnEvent", wandEvent)
	for event in pairs(WAND_EVENTS) do
		events:RegisterEvent(event)
	end
	events:RegisterEvent("ADDON_ACTION_BLOCKED")
	events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
	events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	wand.button, wand.header = button, header
	return button
end

-- Turns the wand on Y on or off for this character. False and the reason when it cannot.
function ns.setWand(on)
	if InCombatLockdown() then
		return false, "in combat. Run it again after the fight."
	end
	if on then
		local set, none = ns.pickSet()
		if not (set and set.pad and set.class == "PRIEST") then
			return false, none or "this is for the priest's controller set."
		end
		local built, broken = wandBuild()
		if not built then
			return false, broken
		end
		RegisterStateDriver(wand.header, "enemy", WAND_WHEN)
	elseif wand.header then
		UnregisterStateDriver(wand.header, "enemy")
		ClearOverrideBindings(wand.header)
	end
	wand.on = on
	ns.char.wandOnY = on or nil
	return true
end

function ns.toggleWand()
	local on = not wand.on
	local ok, why = ns.setWand(on)
	wand.why = why
	if not ok then
		say("KeySet: wand on Y not changed: " .. why)
	elseif on then
		say("KeySet: wand on Y is ON while a living enemy is targeted. /keyset pad wand turns it off.")
	else
		say("KeySet: wand on Y is OFF. Y is Blizzard's again.")
	end
end

local frame = CreateFrame("Frame")
ns.frame = frame

-- The core keys on every character at login, a class with no set included; once per core table, so a key the
-- user changes later stays changed. In combat it waits for the fight to end.
local coreSettled = false
function ns.runCore()
	if coreSettled then
		return selftest.core
	end
	local ok, result = pcall(A.applyCore, ns.Sets, ns.char)
	if not ok then
		result = { state = "broken", why = tostring(result) }
	end
	result.at = date("%Y-%m-%d %H:%M:%S")
	selftest.core = result
	if result.state == "combat" then
		frame:RegisterEvent("PLAYER_REGEN_ENABLED")
		return result
	end
	coreSettled = true
	if result.state == "broken" then
		say("KeySet: core keys not set: " .. tostring(result.why))
	elseif result.state == "applied" then
		if #result.changed > 0 then
			say(
				string.format(
					"KeySet: core keys set on this character (%s bindings): %s",
					result.bindingSet,
					table.concat(result.changed, ", ")
				)
			)
		end
		if #result.failed > 0 then
			say("KeySet: the client refused these core keys: " .. table.concat(result.failed, ", "))
		end
	end
	return result
end

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		if ... == ADDON then
			ns.initDB(KeySetDB, KeySetCharDB)
		end
	elseif event == "PLAYER_LOGIN" then
		selftest.loadedAt = date("%Y-%m-%d %H:%M:%S")
		if ns.char.wandOnY then
			local ran, ok, why = pcall(ns.setWand, true)
			if not (ran and ok) then
				wand.why = tostring(why or ok)
				say("KeySet: wand on Y is off: " .. wand.why)
			end
		end
		selftest.snapshot("login")
	elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
		ns.runCore()
	elseif event == "PLAYER_LOGOUT" then
		selftest.snapshot("logout")
	end
end)
