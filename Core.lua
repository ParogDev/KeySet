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
-- The client may not have read an item in the bags yet: then it runs once more a second later (`again`) and goes
-- with what it knows by then.
local function runPad(doApply, again)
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
	if plan.waiting and not again then
		say("KeySet: reading the items in your bags, one second.")
		C_Timer.After(1, function()
			ns.padCommand(doApply, true)
		end)
		return plan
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

function ns.padCommand(doApply, again)
	local ok, err = pcall(runPad, doApply, again)
	if ok then
		selftest.lastError = nil
	else
		selftest.lastError = { where = "pad", error = tostring(err), at = date("%Y-%m-%d %H:%M:%S") }
		say("KeySet: stopped on an error: " .. tostring(err))
	end
end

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
		ns.padCommand(words[1] == "apply")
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
		selftest.snapshot("login")
	elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
		ns.runCore()
	elseif event == "PLAYER_LOGOUT" then
		selftest.snapshot("logout")
	end
end)
