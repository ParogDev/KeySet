local mock = require("tests.wow_mock")

local FIRST = 181

local function padSet()
	return {
		id = "pad-set",
		title = "Pad Set",
		class = "PRIEST",
		version = "v1",
		bars = {},
		binds = {},
		slots = {},
		macros = { { name = "Shoot", lines = { "/cast !Shoot" } } },
		pad = {
			stanceBar = "none",
			slots = {
				{ page = 1, bar = "TOP", index = 2, kind = "spell", names = { "Mind Blast" }, level = 10 },
				{ page = 1, bar = "LEFT", index = 3, kind = "spell", names = { "Lesser Heal", "Heal" }, level = 1 },
				{ page = 1, bar = "LEFT", index = 6, kind = "manual", text = "Healing potion" },
				{ page = 1, bar = "RIGHT", index = 1, kind = "manual", text = "Reserved: Silence" },
				{ page = 1, bar = "RIGHT", index = 8, kind = "spell", names = { "Shadow Word: Death" }, level = 32 },
				{ page = 1, bar = "TOP", index = 4, kind = "macro", name = "Shoot", level = 1 },
			},
		},
	}
end

describe("KeySet controller slots", function()
	local W, ns, A, set, cvar

	before_each(function()
		W = mock.install()
		set = padSet()
		W.class, W.level = "PRIEST", 31
		W.known = { ["Mind Blast"] = 8092, ["Lesser Heal"] = 2050, ["Heal"] = 2054 }
		W.macros.char = { { name = "Shoot", body = "/cast !Shoot" } }
		cvar = "3"
		_G.C_CVar = {
			GetCVar = function()
				return cvar
			end,
			SetCVar = function(_, v)
				cvar = v
			end,
		}
		_G.C_ActionBar.HasBonusActionBar = function()
			return false
		end
		_G.C_GamepadUI = {
			GetFirstGamepadActionStorageSlotIndex = function()
				return FIRST
			end,
			IsValidGamepadActionStorageSlotIndex = function(slot)
				return slot >= FIRST and slot < FIRST + 84
			end,
		}
		_G.Enum.GamepadStanceBarOverride = { None = 1 }
		_G.Constants.GamepadActionBarConstants = {
			NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 4,
			NUM_PAGEABLE_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT_STANDARD_PAGE = 32,
			NUM_SLOTS_PER_GAMEPAD_ACTION_BAR = 8,
		}
		ns = W.loadAddon(".", { [set.id] = set })
		A = ns.Apply
	end)

	it("numbers the slots as Blizzard's ActionBindingUtil does", function()
		assert.equal(FIRST, A.padSlot(1, "TOP", 1))
		assert.equal(FIRST + 4, A.padSlot(1, "LEFT", 1))
		assert.equal(FIRST + 12, A.padSlot(1, "RIGHT", 1))
		assert.equal(FIRST + 27, A.padSlot(1, "BOTTOM", 8))
		assert.equal(FIRST + 28, A.padSlot(2, "TOP", 1))
		assert.equal(FIRST + 83, A.padSlot(3, "BOTTOM", 8))
		assert.is_nil((A.padSlot(1, "TOP", 5)))
	end)

	it("changes nothing without apply", function()
		SlashCmdList.KEYSET("pad")
		assert.same({}, W.actions)
		assert.equal("3", cvar)
		assert.matches("3 to place", table.concat(W.chat, "\n"))
	end)

	it("replaces what the slots hold, names it and turns the stance swap off", function()
		W.spellNames[585] = "Smite"
		W.actions[FIRST + 1] = { "spell", 585 }
		SlashCmdList.KEYSET("pad apply")
		assert.same({ "spell", 8092 }, W.actions[FIRST + 1])
		assert.same({ "spell", 2054 }, W.actions[FIRST + 6])
		assert.same({ "macro", "Shoot" }, W.actions[FIRST + 3])
		assert.is_nil(W.actions[FIRST + 19])
		assert.equal("1", cvar)
		local chat = table.concat(W.chat, "\n")
		assert.matches("D%-pad up: Smite %-> Mind Blast", chat)
		assert.matches("ZR %+ B: Shadow Word: Death: from level 32", chat)
		assert.matches("ZL %+ X: yours to place: Healing potion", chat)
		assert.equal("Mind Blast", ns.selftest.snapshot("test").pad.slots["D-pad up"])
	end)

	it("takes a leftover spell off slots it cannot fill, and keeps the user's potion", function()
		W.spellNames[585] = "Smite"
		W.actions[FIRST + 19] = { "spell", 585 } -- the level 32 slot
		W.actions[FIRST + 9] = { "item", 929 } -- the potion slot
		W.actions[FIRST + 12] = { "item", 159 } -- the reserved slot
		SlashCmdList.KEYSET("pad apply")
		assert.is_nil(W.actions[FIRST + 19])
		assert.same({ "item", 929 }, W.actions[FIRST + 9])
		assert.is_nil(W.actions[FIRST + 12])
		assert.matches("ZR %+ B: removed Smite %(Shadow Word: Death, from level 32%)", table.concat(W.chat, "\n"))

		W.actions[FIRST + 9] = { "spell", 585 }
		SlashCmdList.KEYSET("pad apply")
		assert.is_nil(W.actions[FIRST + 9])
	end)

	it("takes a macro that moved to another button off a hand-filled slot, and keeps the user's own macro", function()
		W.actions[FIRST + 9] = { "macro", "Shoot" } -- the potion slot
		SlashCmdList.KEYSET("pad apply")
		assert.is_nil(W.actions[FIRST + 9])
		assert.same({ "macro", "Shoot" }, W.actions[FIRST + 3])

		W.macros.char[2] = { name = "Snack", body = "/use Bread" }
		W.actions[FIRST + 9] = { "macro", "Snack" }
		SlashCmdList.KEYSET("pad apply")
		assert.same({ "macro", "Snack" }, W.actions[FIRST + 9])
	end)

	it("puts a spell on its button even when an item sits there", function()
		W.actions[FIRST + 1] = { "item", 929 }
		SlashCmdList.KEYSET("pad apply")
		assert.same({ "spell", 8092 }, W.actions[FIRST + 1])
	end)

	it("swaps an earlier spell of the row for the later one", function()
		W.spellNames[2050] = "Lesser Heal"
		W.actions[FIRST + 6] = { "spell", 2050 }
		SlashCmdList.KEYSET("pad apply")
		assert.same({ "spell", 2054 }, W.actions[FIRST + 6])
	end)

	it("never places the user's own macro of the same name", function()
		W.macros.char[1].body = "/dance"
		SlashCmdList.KEYSET("pad apply")
		assert.is_nil(W.actions[FIRST + 3])
		assert.matches("D%-pad down: Shoot: a macro with that name exists", table.concat(W.chat, "\n"))
	end)

	it("refuses in combat and names a client without gamepad slots", function()
		W.combat = true
		SlashCmdList.KEYSET("pad apply")
		assert.same({}, W.actions)
		W.combat = false
		_G.C_GamepadUI = nil
		local plan, why = ns.runPad(true)
		assert.is_nil(plan)
		assert.matches("C_GamepadUI", why)
	end)
end)
