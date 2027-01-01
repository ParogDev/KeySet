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

	describe("items and the mount", function()
		local bags, items, mounts, later, usable

		local function chat()
			return table.concat(W.chat, "\n")
		end

		before_each(function()
			-- id -> name, class, subclass, level, what its spell says
			items = {
				[1205] = { "Melon Juice", 0, 5, 25, "Restores 835 mana over 24 sec. Must remain seated." },
				[1708] = { "Sweet Nectar", 0, 5, 35, "Restores 1,344 mana over 27 sec." },
				[8766] = { "Morning Glory Dew", 0, 5, 45, "Restores 2934 mana over 30 sec." },
				[4599] = { "Cured Ham Steak", 0, 5, 35, "Restores 1392 health over 30 sec." },
				[3827] = { "Mana Potion", 0, 1, 22, "Restores 455 to 585 mana." },
				[1710] = { "Greater Healing Potion", 0, 1, 21, "Restores 455 to 585 health." },
				[9999] = { "Slow Potion", 0, 1, 1, "Restores 900 mana per 5 sec for 1 hour." },
				[5555] = { "Reins", 15, 5, 30, "" },
			}
			bags, mounts, later, usable = {}, {}, nil, {}
			_G.MANA, _G.HEALTH = "Mana", "Health"
			_G.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 1
			_G.C_Container = {
				GetContainerNumSlots = function(bag)
					return bag == 0 and #bags or 0
				end,
				GetContainerItemInfo = function(_, slot)
					return bags[slot] and { itemID = bags[slot], stackCount = 5 }
				end,
			}
			_G.C_Item = {
				GetItemInfoInstant = function(id)
					return id, "", "", "", 1, items[id][2], items[id][3]
				end,
				GetItemInfo = function(id)
					return items[id][1], "", 1, 1, items[id][4]
				end,
				GetItemSpell = function(id)
					return "x", id + 100000
				end,
				IsUsableItem = function(id)
					return usable[id] ~= false
				end,
				PickupItem = function(id)
					W.cursor = { "item", id }
				end,
				RequestLoadItemDataByID = function() end,
			}
			_G.C_Spell.GetSpellDescription = function(id)
				return items[id - 100000][5]
			end
			_G.C_Spell.RequestLoadSpellData = function() end
			_G.C_Timer = {
				After = function(_, fn)
					later = fn
				end,
			}
			_G.C_MountJournal = {
				GetMountIDs = function()
					local ids = {}
					for id in pairs(mounts) do
						ids[#ids + 1] = id
					end
					table.sort(ids)
					return ids
				end,
				GetMountInfoByID = function(id)
					local m = mounts[id]
					return m.name, m.spell, 1, false, true, 0, m.favourite, false, nil, false, true
				end,
				GetMountUsabilityByID = function(id)
					return mounts[id].rideable
				end,
				GetNumDisplayedMounts = function()
					return 1
				end,
				GetDisplayedMountID = function()
					return 7
				end,
				Pickup = function()
					W.cursor = { "summonmount", 7 }
				end,
			}
			W.level = 39
			set.pad.slots = {
				{ page = 1, bar = "TOP", index = 1, kind = "manual", text = "Drink, or food", auto = "drink" },
				{ page = 1, bar = "TOP", index = 2, kind = "manual", text = "Mount", auto = "mount" },
				{ page = 1, bar = "TOP", index = 3, kind = "manual", text = "Mana potion", auto = "mana" },
				{ page = 1, bar = "LEFT", index = 6, kind = "manual", text = "Healing potion", auto = "health" },
			}
		end)

		after_each(function()
			_G.C_Item, _G.C_Container, _G.C_MountJournal, _G.C_Timer = nil, nil, nil, nil
		end)

		it("places the best drink and potions the level allows, and swaps in a better one later", function()
			bags = { 4599, 1205, 8766, 9999, 3827, 1710 }
			SlashCmdList.KEYSET("pad apply")
			assert.same({ "item", 1205 }, W.actions[FIRST])
			assert.same({ "item", 3827 }, W.actions[FIRST + 2])
			assert.same({ "item", 1710 }, W.actions[FIRST + 9])
			assert.is_nil(W.actions[FIRST + 1])
			assert.matches("D%-pad up: Mount: no mount you can ride yet", chat())

			bags[#bags + 1] = 1708
			SlashCmdList.KEYSET("pad apply")
			assert.same({ "item", 1708 }, W.actions[FIRST])
			assert.matches("D%-pad left: Melon Juice %-> Sweet Nectar", chat())
			SlashCmdList.KEYSET("pad apply")
			assert.matches("0 placed, 3 already right", W.chat[#W.chat - 1])
		end)

		it("takes food when there is no drink, and names every empty slot", function()
			bags = { 4599 }
			SlashCmdList.KEYSET("pad apply")
			assert.same({ "item", 4599 }, W.actions[FIRST])
			assert.matches("Mana potion: no mana potion in your bags", chat())
			assert.matches("Healing potion: no healing potion in your bags", chat())
		end)

		it("prefers a potion that can be used here", function()
			items[8888] = { "Battleground Draught", 0, 1, 35, "Restores 900 mana." }
			usable[8888] = false
			bags = { 8888, 3827 }
			SlashCmdList.KEYSET("pad apply")
			assert.same({ "item", 3827 }, W.actions[FIRST + 2])
		end)

		it("places a favourite mount it can ride, else one in the bags", function()
			bags = { 5555 }
			mounts[3] = { name = "Epic Wolf", spell = 300, rideable = false, favourite = true }
			SlashCmdList.KEYSET("pad apply")
			assert.same({ "item", 5555 }, W.actions[FIRST + 1])

			mounts[5] = { name = "Brown Horse", spell = 500, rideable = true }
			mounts[7] = { name = "Skeletal Horse", spell = 700, rideable = true, favourite = true }
			_G.C_Spell.PickupSpell = function() end -- a client that wants the journal
			SlashCmdList.KEYSET("pad apply")
			assert.same({ "summonmount", 7 }, W.actions[FIRST + 1])
			assert.matches("Reins %-> Skeletal Horse", chat())
		end)

		it("waits a second for an item the client has not read, then goes on", function()
			bags = { 1205 }
			items[1205][5] = ""
			SlashCmdList.KEYSET("pad apply")
			assert.is_nil(W.actions[FIRST])
			assert.matches("reading the items", chat())
			items[1205][5] = "Restores 835 mana over 24 sec."
			later()
			assert.same({ "item", 1205 }, W.actions[FIRST])
		end)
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

	it("places a macro another addon makes, over a potion, and names that addon while it is missing", function()
		set.pad.slots = {
			{ page = 1, bar = "TOP", index = 3, kind = "macro", name = "PolestarTarget", from = "Polestar" },
		}
		SlashCmdList.KEYSET("pad apply")
		assert.is_nil(W.actions[FIRST + 2])
		assert.matches("turn on the PolestarTarget macro in Polestar's settings", table.concat(W.chat, "\n"))
		W.macros.account = { { name = "PolestarTarget", body = "/targetexact Lotwil Veriatus" } }
		W.actions[FIRST + 2] = { "item", 929 }
		SlashCmdList.KEYSET("pad apply")
		assert.same({ "macro", "PolestarTarget" }, W.actions[FIRST + 2])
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
