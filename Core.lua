-- Addon entry: SavedVariables, the selftest contract and the /keyset command. The work is Apply.lua; the bind
-- sets are generated data under Sets/.
local ADDON, ns = ...

KeySet = ns

local A = ns.Apply
ns.Sets = ns.Sets or {}

-- The version the code says it is: a junction-linked checkout has the packager's unreplaced token in the .toc.
ns.VERSION = "0.1.17"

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
	for id, set in pairs(ns.Sets) do
		sets[id] = {
			version = set.version,
			class = set.class,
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
		-- the last /keyset apply or preview of this session, else the last apply this character saved
		lastApply = selftest.lastApply or ns.char.lastApply,
		lastError = selftest.lastError,
	}
	return ns.db.selftest
end

local function say(line)
	DEFAULT_CHAT_FRAME:AddMessage(line)
end

-- The set to use: the one named, else the only one for this character's class. nil and the reason otherwise.
function ns.pickSet(id)
	if id and id ~= "" then
		local set = ns.Sets[id]
		if not set then
			return nil, "no set named '" .. id .. "'. /keyset lists them."
		end
		return set
	end
	local _, class = UnitClass("player")
	local found, n = nil, 0
	for _, set in pairs(ns.Sets) do
		if set.class == class then
			found, n = set, n + 1
		end
	end
	if n == 1 then
		return found
	end
	if n == 0 then
		return nil, "no set for this class (" .. tostring(class) .. "). Nothing was changed."
	end
	return nil, "more than one set for this class: name one. /keyset lists them."
end

local function run(doApply, id, overwrite)
	local set, why = ns.pickSet(id)
	local plan
	if set then
		why = A.refusal(set)
		if not why then
			if doApply then
				plan, why = A.apply(set, ns.char.macros, overwrite)
			else
				plan = A.plan(set, ns.char.macros, overwrite)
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
	end
	return plan
end
ns.run = run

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
	say("KeySet " .. version() .. ". Sets:")
	for id, set in pairs(ns.Sets) do
		say(string.format("  %s: %s (%s), %d keys, %d macros", id, set.title, set.version, #set.binds, #set.macros))
	end
	say("  /keyset preview: what apply would change. /keyset apply: set keys, macros and bars for this character.")
	say("  Add 'overwrite' to replace macros of the same name that KeySet did not write.")
end

local frame = CreateFrame("Frame")
ns.frame = frame
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		if ... == ADDON then
			ns.initDB(KeySetDB, KeySetCharDB)
		end
	elseif event == "PLAYER_LOGIN" then
		selftest.loadedAt = date("%Y-%m-%d %H:%M:%S")
		selftest.snapshot("login")
	elseif event == "PLAYER_LOGOUT" then
		selftest.snapshot("logout")
	end
end)
