local mock = require("tests.wow_mock")

-- The client's numbers for the buttons, counted from 0 as C_GamePad.ButtonBindingToIndex does.
local INDEX = { PAD3 = 2, PADLSHOULDER = 7, PADRSHOULDER = 8, PADLTRIGGER = 9, PADRTRIGGER = 10 }

describe("KeySet wand on Y", function()
	local W, ns, driver, pick, cleared, held, keyDown

	local function chat()
		return table.concat(W.chat, "\n")
	end

	-- Runs the secure snippet as the client would, with `base` as the first index of its button list.
	local function press(base, ...)
		held = {}
		for i = 0, 15 do
			held[i + base] = false
		end
		for _, key in ipairs({ "PAD3", ... }) do
			held[INDEX[key] + base] = true
		end
		local chunk = assert(loadstring("local self, button, down = ...\n" .. pick))
		setfenv(chunk, {
			GetGamePadState = function()
				return held and { buttons = held }
			end,
		})
		return chunk(ns.wand.button, "LeftButton", true)
	end

	before_each(function()
		W = mock.install()
		W.class = "PRIEST"
		driver, pick, cleared, keyDown = nil, nil, 0, {}
		local plainFrame = _G.CreateFrame
		_G.CreateFrame = function(kind, name)
			local f = plainFrame(kind, name)
			f.attributes = {}
			function f:SetAttribute(k, v)
				self.attributes[k] = v
			end
			function f:GetAttribute(k)
				return self.attributes[k]
			end
			function f:RegisterForClicks() end
			function f:RegisterUnitEvent(e)
				self:RegisterEvent(e)
			end
			return f
		end
		_G.C_CVar = {
			GetCVar = function()
				return "0"
			end,
		}
		_G.C_GamePad = {
			ButtonBindingToIndex = function(key)
				return INDEX[key]
			end,
		}
		_G.C_GamepadUI = {
			GetFirstGamepadActionStorageSlotIndex = function()
				return 181
			end,
			IsValidGamepadActionStorageSlotIndex = function()
				return true
			end,
		}
		_G.Constants.GamepadActionBarConstants = {
			NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT = 4,
			NUM_PAGEABLE_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT_STANDARD_PAGE = 32,
			NUM_SLOTS_PER_GAMEPAD_ACTION_BAR = 8,
		}
		local unit = {}
		for _, name in ipairs({ "FriendlyTargetingActionBar", "HostileTargetingActionBar", "ShortcutsActionBar" }) do
			unit[name] = {
				Right = {
					ActionButton1 = {
						GetName = function()
							return name .. "Y"
						end,
					},
				},
			}
		end
		_G.GamepadMainActionBarFrame = { PageUnit = unit }
		_G.IsKeyDown = function(key)
			return keyDown[key] or false
		end
		_G.GetTime = function()
			return 1
		end
		_G.RegisterStateDriver = function(_, state, when)
			driver = { state, when }
		end
		_G.UnregisterStateDriver = function()
			driver = nil
		end
		_G.ClearOverrideBindings = function()
			cleared = cleared + 1
		end
		_G.SecureHandlerWrapScript = function(_, _, _, body)
			pick = body
		end
		local set = { id = "p", title = "P", class = "PRIEST", version = "v", pad = { slots = {} } }
		set.bars, set.binds, set.slots, set.macros = {}, {}, {}, {}
		ns = W.loadAddon(".", { p = set })
	end)

	it("is off until asked, and one command turns it on and off", function()
		assert.is_nil(driver)
		SlashCmdList.KEYSET("pad wand")
		assert.equal("enemy", driver[1])
		assert.is_true(ns.char.wandOnY)
		assert.matches("ON", chat())
		SlashCmdList.KEYSET("pad wand")
		assert.is_nil(driver)
		assert.equal(1, cleared)
		assert.is_nil(ns.char.wandOnY)
	end)

	it("sends Y to the wand and Y with a trigger to its own slot, whichever number the list starts at", function()
		SlashCmdList.KEYSET("pad wand")
		local at = ns.wand.button.attributes
		for base = 0, 1 do
			assert.equal("wand", press(base))
			assert.equal("left", press(base, "PADLTRIGGER"))
			assert.equal("right", press(base, "PADRTRIGGER"))
			assert.equal("both", press(base, "PADLTRIGGER", "PADRTRIGGER"))
			assert.equal("hostile", press(base, "PADRSHOULDER"))
			assert.equal("friendly", press(base, "PADLSHOULDER"))
			assert.equal("shortcuts", press(base, "PADLSHOULDER", "PADRSHOULDER"))
		end
		assert.equal("/cast !Shoot", at["*macrotext-wand"])
		assert.equal(ns.Apply.padSlot(1, "LEFT", 5), at["*action-left"])
		assert.equal(ns.Apply.padSlot(1, "RIGHT", 5), at["*action-right"])
		assert.equal(ns.Apply.padSlot(1, "BOTTOM", 5), at["*action-both"])
		assert.equal("/click HostileTargetingActionBarY LeftButton 1", at["*macrotext-hostile"])
	end)

	it("casts nothing when the pad cannot be read", function()
		SlashCmdList.KEYSET("pad wand")
		local chunk = assert(loadstring("local self, button, down = ...\n" .. pick))
		setfenv(chunk, { GetGamePadState = function() end })
		assert.is_false(chunk(ns.wand.button, "LeftButton", true))
		assert.equal("unreadable", ns.wand.button:GetAttribute("ks-layer"))
	end)

	it("records what the client did, with the buttons held", function()
		SlashCmdList.KEYSET("pad wand")
		keyDown.PADRTRIGGER = true
		W.fire("START_AUTOREPEAT_SPELL")
		W.fire("PLAYER_ENTER_COMBAT")
		W.fire("ADDON_ACTION_BLOCKED", "SomeoneElse", "x")
		local wand = ns.selftest.snapshot("test").wand
		assert.is_true(wand.on)
		assert.same({ "1.00 wand started [PADRTRIGGER]", "1.00 MELEE started [PADRTRIGGER]" }, wand.log)
	end)

	it("refuses in combat and names a missing part", function()
		W.combat = true
		SlashCmdList.KEYSET("pad wand")
		assert.is_nil(driver)
		assert.matches("in combat", chat())
		W.combat = false
		_G.GamepadMainActionBarFrame = nil
		SlashCmdList.KEYSET("pad wand")
		assert.is_nil(driver)
		assert.matches("has no named Y button", chat())
	end)
end)
