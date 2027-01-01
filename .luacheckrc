-- luacheck for a WoW: Forever addon. Run from this folder (tools\lua.ps1 does): the generated globals list
-- lives in the scaffolding root; standalone (CI in this repo) falls back to a short list.
std = "lua51"
max_line_length = 140
codes = true
ignore = {
	"212/self", -- unused self
	"212/_.*", -- unused args named _x
	"211/_.*", -- unused locals named _x
}

local ok, wow = pcall(dofile, "../../tools/luacheck-wow-globals.lua")
if ok and type(wow) == "table" then
	read_globals = {}
	for _, g in ipairs(wow.read_globals) do
		if g ~= "SlashCmdList" then
			read_globals[#read_globals + 1] = g
		end
	end
else
	-- CI in this repo runs standalone: every global the addon touches must be here.
	read_globals = {
		"CreateFrame", "C_AddOns", "C_Spell", "C_SpellBook", "C_ActionBar", "C_KeyBindings", "GetBuildInfo", "WOW_PROJECT_ID", "date",
		"Enum", "Constants", "UnitClass", "UnitLevel", "InCombatLockdown", "GetNumMacros", "GetMacroInfo", "GetMacroBody", "DeleteMacro", "C_SpecializationInfo",
		"GetFileIDFromPath", "CreateMacro", "EditMacro", "PickupMacro", "GetBindingAction", "GetBindingKey", "SetBinding", "SaveBindings", "LoadBindings",
		"GetCurrentBindingSet", "GetActionInfo", "PlaceAction", "PickupAction", "ClearCursor", "GetCursorInfo", "C_CVar", "C_GamepadUI",
		"C_GamePad", "IsKeyDown", "GetTime", "issecretvalue", "ClearOverrideBindings",
	}
end
-- FrameXML globals the generated list doesn't carry (it is built from the C API lists).
for _, g in ipairs({
	"DEFAULT_CHAT_FRAME", "Constants", "UIParent", "GamepadMainActionBarFrame", "RegisterStateDriver", "UnregisterStateDriver",
	"SecureHandlerWrapScript",
}) do
	read_globals[#read_globals + 1] = g
end

globals = { "KeySet", "KeySetDB", "KeySetCharDB", "SLASH_KEYSET1", "SlashCmdList" }

-- generated data: macro texts are one line each
files["Sets/"] = { max_line_length = false }
files["tests/"] = { std = "+busted", globals = { "KeySet", "KeySetDB", "KeySetCharDB", "_G" } }
exclude_files = { ".luacheckrc", ".release/" }
