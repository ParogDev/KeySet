local mock = require("tests.wow_mock")

local function smallSet()
	return {
		id = "test-set",
		title = "Test Set",
		class = "HUNTER",
		version = "v1",
		bars = {
			{ prefix = "ACTIONBUTTON", label = "Action Bar 1" },
			{ prefix = "MULTIACTIONBAR1BUTTON", label = "Action Bar 2" },
		},
		binds = {
			{ key = "1", command = "ACTIONBUTTON1" },
			{ key = "R", command = "MULTIACTIONBAR1BUTTON1" },
			{ key = "ALT-1", command = "RAIDTARGET8" },
		},
		slots = {
			{ bar = "ACTIONBUTTON", index = 1, kind = "macro", name = "Shoot", level = 1 },
			{ bar = "ACTIONBUTTON", index = 2, kind = "spell", names = { "Serpent Sting" }, level = 4 },
			{ bar = "ACTIONBUTTON", index = 3, kind = "spell", names = { "Arcane Shot", "Summon Hawk" }, level = 6 },
			{ bar = "ACTIONBUTTON", index = 4, kind = "spell", names = { "Aimed Shot" }, level = 20 },
			{ bar = "ACTIONBUTTON", index = 12, kind = "manual", text = "Mount" },
			{ bar = "MULTIACTIONBAR1BUTTON", index = 1, kind = "macro", name = "Mark", level = 6 },
		},
		macros = {
			{ name = "Shoot", lines = { "#showtooltip Auto Shot", "/cast !Auto Shot" } },
			{ name = "Mark", lines = { "/petattack", "/cast Hunter's Mark" } },
		},
	}
end

describe("KeySet apply", function()
	local W, ns, A, set

	before_each(function()
		W = mock.install()
		set = smallSet()
		ns = W.loadAddon(".", { [set.id] = set })
		A = ns.Apply
		W.level = 10
		W.known = { ["Serpent Sting"] = 1978, ["Arcane Shot"] = 3044 }
		W.bindings = { ["1"] = "ACTIONBUTTON1", R = "REPLY" }
	end)

	it("sets keys, creates macros and places what is known", function()
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.equal("ACTIONBUTTON1", W.bindings["1"])
		assert.equal("MULTIACTIONBAR1BUTTON1", W.bindings.R)
		assert.equal("RAIDTARGET8", W.bindings["ALT-1"])
		assert.equal(2, #W.macros.char)
		assert.same({ "macro", "Shoot" }, W.actions[1])
		assert.same({ "spell", 1978 }, W.actions[2])
		assert.same({ "spell", 3044 }, W.actions[3])
		assert.is_nil(W.actions[4])
		assert.same({ "macro", "Mark" }, W.actions[61])
		assert.is_nil(W.cursor)
		local s = A.summary(plan)
		assert.same({ set = 2, same = 1, cleared = 0, failed = 0 }, s.binds)
		assert.equal(2, s.macros.create)
		assert.equal(4, s.slots.place)
		assert.equal(1, s.slots.manual)
		assert.same({ "Action Bar 1 slot 4: Aimed Shot: from level 20" }, s.skipped)
	end)

	it("empties a slot reserved for a later level that holds a leftover, and says so", function()
		W.actions[4] = { "spell", 3044 } -- an older layout's Arcane Shot where Aimed Shot goes at 20
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.is_nil(W.actions[4])
		assert.is_nil(W.cursor)
		assert.equal(1, A.summary(plan).slots.clear)
		assert.same({ "Action Bar 1 slot 4: Arcane Shot" }, A.summary(plan).emptied)
		assert.matches(
			"Action Bar 1 slot 4: Arcane Shot %-> empty until Aimed Shot %(from level 20%)",
			table.concat(A.report(plan), "\n")
		)
		local again = A.summary(assert(A.apply(set, ns.char.macros, false)))
		assert.equal(0, again.slots.clear)
		assert.equal(1, again.slots.level)
	end)

	it("places a spell known below its slot's level (a legacy talent) instead of clearing it", function()
		W.known["Aimed Shot"] = 19434 -- talent points came early: known at 10, slot is for 20
		W.actions[4] = { "spell", 19434 } -- the user dragged it there already
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.same({ "spell", 19434 }, W.actions[4])
		local s = A.summary(plan)
		assert.equal(0, s.slots.clear or 0)
		assert.equal(0, s.slots.level or 0)
		assert.same({}, s.skipped)
		W.actions[4] = nil
		assert(A.apply(set, ns.char.macros, false))
		assert.same({ "spell", 19434 }, W.actions[4])
	end)

	it("still clears a slot below its level whose spell is not known", function()
		W.actions[4] = { "spell", 1978 }
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.is_nil(W.actions[4])
		assert.same({ "Action Bar 1 slot 4: Serpent Sting" }, A.summary(plan).emptied)
	end)

	it("places a macro slot below its level when the spell it names is known, and holds it when not", function()
		set.slots[#set.slots + 1] = {
			bar = "MULTIACTIONBAR1BUTTON",
			index = 2,
			kind = "macro",
			name = "Stun",
			level = 30,
			spell = "Intimidation",
		}
		set.macros[#set.macros + 1] = { name = "Stun", lines = { "#showtooltip Intimidation", "/cast Intimidation" } }
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.is_nil(W.actions[62])
		assert.matches("Action Bar 2 slot 2: Stun: from level 30", table.concat(A.summary(plan).skipped, "\n"))
		W.known.Intimidation = 19577
		plan = assert(A.apply(set, ns.char.macros, false))
		assert.same({ "macro", "Stun" }, W.actions[62])
		assert.is_nil(table.concat(A.summary(plan).skipped, "\n"):find("Stun", 1, true))
	end)

	it("a preview names the slot it would empty and changes nothing", function()
		W.actions[4] = { "spell", 3044 }
		local plan = A.plan(set, ns.char.macros, false)
		assert.same({ "spell", 3044 }, W.actions[4])
		assert.matches(
			"Action Bar 1 slot 4: Arcane Shot %-> empty until Aimed Shot",
			table.concat(A.report(plan), "\n")
		)
	end)

	it("places the stance pages of Action Bar 1 in their own action slots and binds nothing new", function()
		set.bars[#set.bars + 1] = { prefix = "ACTIONPAGE8BUTTON", label = "Action Bar 1, Defensive Stance page" }
		set.slots[#set.slots + 1] =
			{ bar = "ACTIONPAGE8BUTTON", index = 2, kind = "spell", names = { "Serpent Sting" } }
		set.slots[#set.slots + 1] = { bar = "ACTIONPAGE7BUTTON", index = 3, kind = "spell", names = { "Arcane Shot" } }
		set.slots[#set.slots + 1] = { bar = "ACTIONPAGE9BUTTON", index = 1, kind = "macro", name = "Shoot" }
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.same({ "spell", 1978 }, W.actions[86])
		assert.same({ "spell", 3044 }, W.actions[75])
		assert.same({ "macro", "Shoot" }, W.actions[97])
		assert.equal(7, A.summary(plan).slots.place)
		assert.equal("ACTIONBUTTON1", W.bindings["1"])
	end)

	it("saves the set to the character's binding set, the account's left as it was", function()
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.is_true(plan.switched)
		assert.same({ 2 }, W.loaded)
		assert.equal("REPLY", W.saved[1].R)
		assert.equal("MULTIACTIONBAR1BUTTON1", W.saved[2].R)
	end)

	it("starts the character's bindings as a copy of the account's, so keys the set does not touch survive", function()
		W.bindings.F1 = "TARGETSELF"
		W.bindings.B = "OPENALLBAGS"
		assert(A.apply(set, ns.char.macros, false))
		assert.equal("TARGETSELF", W.saved[2].F1)
		assert.equal("OPENALLBAGS", W.saved[2].B)
		assert.equal("TARGETSELF", W.bindings.F1)
	end)

	it("places the highest rank the spellbook lists, not the one a lookup by name returns", function()
		W.book = {
			{ name = "Serpent Sting", spellID = 1978, subName = "Rank 1" },
			{ name = "Serpent Sting", spellID = 13549, subName = "Rank 3" },
			{ name = "Serpent Sting", spellID = 13550, subName = "Rank 4", itemType = 2 }, -- not trained yet
			{ name = "Serpent Sting", spellID = 13548, subName = "Rank 2" },
		}
		assert(A.apply(set, ns.char.macros, false))
		assert.same({ "spell", 13549 }, W.actions[2])
	end)

	it("swaps an older rank on the bar for the highest one and counts it", function()
		W.book = {
			{ name = "Serpent Sting", spellID = 1978, subName = "Rank 1" },
			{ name = "Serpent Sting", spellID = 13549, subName = "Rank 3" },
		}
		W.actions[2] = { "spell", 1978 }
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.same({ "spell", 13549 }, W.actions[2])
		local s = A.summary(plan)
		assert.equal(1, s.rankUps)
		W.actions[2] = { "spell", 13549 }
		local again = A.plan(set, ns.char.macros, false)
		for _, slot in ipairs(again.slots) do
			if slot.slot == 2 then
				assert.equal("same", slot.state)
			end
		end
	end)

	it("takes a slot whose id the spellbook does not list as a rank (an override) as the same spell", function()
		W.book = { { name = "Serpent Sting", spellID = 13549, subName = "Rank 3" } }
		W.actions[2] = { "spell", 99999 }
		W.spellNames[99999] = "Serpent Sting"
		local plan = A.plan(set, ns.char.macros, false)
		for _, slot in ipairs(plan.slots) do
			if slot.slot == 2 then
				assert.equal("same", slot.state)
			end
		end
		assert.is_nil(A.summary(plan).rankUps)
	end)

	it("does not reload the bindings when the character already has its own", function()
		W.bindingSet = 2
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.is_false(plan.switched)
		assert.same({}, W.loaded)
	end)

	it("a second run changes nothing, and fills a slot once the spell is trained", function()
		assert(A.apply(set, ns.char.macros, false))
		local again = A.summary(assert(A.apply(set, ns.char.macros, false)))
		assert.equal(0, again.binds.set)
		assert.equal(0, again.macros.create)
		assert.equal(2, again.macros.same)
		assert.equal(0, again.slots.place)
		W.level = 25
		W.known["Aimed Shot"] = 19434
		W.known["Summon Hawk"] = 1260001
		local later = A.summary(assert(A.apply(set, ns.char.macros, false)))
		assert.equal(2, later.slots.place)
		assert.same({ "spell", 19434 }, W.actions[4])
		assert.same({ "spell", 1260001 }, W.actions[3])
		assert.same({}, later.skipped)
	end)

	it("names a spell that is not learned at the level the page gives", function()
		W.known["Serpent Sting"] = nil
		local s = A.summary(assert(A.apply(set, ns.char.macros, false)))
		assert.same({
			"Action Bar 1 slot 2: Serpent Sting: not learned yet",
			"Action Bar 1 slot 4: Aimed Shot: from level 20",
		}, s.skipped)
	end)

	it("refuses in combat and on another class, changing nothing", function()
		W.combat = true
		local plan, why = A.apply(set, ns.char.macros, false)
		assert.is_nil(plan)
		assert.matches("in combat", why)
		W.combat = false
		W.class = "ROGUE"
		plan, why = A.apply(set, ns.char.macros, false)
		assert.is_nil(plan)
		assert.matches("HUNTER set", why)
		assert.equal("REPLY", W.bindings.R)
		assert.equal(0, #W.macros.char)
		assert.same({}, W.saved)
	end)

	it("leaves a macro it did not create alone, and its slot empty, unless told to overwrite", function()
		W.macros.char[1] = { name = "Mark", body = "/say mine" }
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.equal("/say mine", W.macros.char[1].body)
		assert.is_nil(W.actions[61])
		local s = A.summary(plan)
		assert.equal(1, s.macros.foreign)
		assert.equal(1, s.slots.nomacro)
		assert.matches("did not create it", table.concat(A.report(plan), "\n"))

		plan = assert(A.apply(set, ns.char.macros, true))
		assert.equal("/petattack\n/cast Hunter's Mark", W.macros.char[1].body)
		assert.same({ "macro", "Mark" }, W.actions[61])
		assert.matches("Mark: replaced a macro KeySet did not create", table.concat(A.report(plan), "\n"))
	end)

	it("keeps the user's edit of a macro it created, and updates an untouched one when the set changes", function()
		assert(A.apply(set, ns.char.macros, false))
		W.macros.char[1].body = "/cast Hunter's Mark" -- Mark, edited by the user
		set.macros[1].lines = { "/cast !Auto Shot" } -- Shoot, changed on the page
		local s = A.summary(assert(A.apply(set, ns.char.macros, false)))
		assert.equal(1, s.macros.kept)
		assert.equal(1, s.macros.update)
		assert.equal("/cast Hunter's Mark", W.macros.char[1].body)
		assert.equal("/cast !Auto Shot", W.macros.char[2].body)
	end)

	it("gives a #showtooltip macro the ? icon and a macro that casts nothing the icon the set names", function()
		set.macros[#set.macros + 1] = { name = "PetBack", icon = "ability_seal", lines = { "/petfollow" } }
		assert(A.apply(set, ns.char.macros, false))
		local byName = {}
		for _, m in ipairs(W.macros.char) do
			byName[m.name] = m
		end
		assert.equal(134400, byName.Shoot.icon)
		assert.equal(132310, byName.PetBack.icon)
	end)

	it("sets the icon on a macro it made before icons, and leaves it alone after", function()
		set.macros[#set.macros + 1] = { name = "CheetahOff", lines = { "/cancelaura Aspect of the Cheetah" } }
		assert(A.apply(set, ns.char.macros, false))
		set.macros[#set.macros].icon = "ability_mount_jungletiger"
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.matches("CheetahOff: sets its icon", table.concat(A.report(plan), "\n"))
		assert.equal(132242, W.macros.char[1].icon)
		assert.equal(0, A.summary(assert(A.apply(set, ns.char.macros, false))).macros.update or 0)
	end)

	it("reads a body the client returns with a line end after the last line as unchanged, and updates it", function()
		W.bodyTail = "\r\n"
		set.macros[#set.macros + 1] = { name = "CheetahOff", lines = { "/cancelaura Aspect of the Cheetah" } }
		assert(A.apply(set, ns.char.macros, false))
		assert.equal(3, A.summary(assert(A.apply(set, ns.char.macros, false))).macros.same)
		set.macros[#set.macros].icon = "ability_mount_jungletiger"
		set.macros[1].lines = { "#showtooltip Auto Shot", "/cast !Auto Shot", "/startattack" }
		local s = A.summary(assert(A.apply(set, ns.char.macros, false)))
		assert.equal(2, s.macros.update)
		assert.equal(0, s.macros.kept or 0)
		assert.equal(132242, W.macros.char[1].icon)
	end)

	it("says how a kept macro differs from what KeySet wrote", function()
		assert(A.apply(set, ns.char.macros, false))
		W.macros.char[1].body = "/cast Hunter's Mark" -- Mark, edited by the user
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.matches(
			"Mark: kept your edited version, 19 bytes in game, 30 as KeySet wrote it",
			table.concat(A.report(plan), "\n")
		)
	end)

	it("names an icon the client has no file for and keeps the ? on that macro", function()
		set.macros[#set.macros + 1] = { name = "PetBack", icon = "no_such_icon", lines = { "/petfollow" } }
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.matches("icon no_such_icon of PetBack is not a file on this client", table.concat(plan.problems, "\n"))
		assert.equal(134400, W.macros.char[2].icon)
	end)

	it("uses an identical account macro instead of making a copy", function()
		W.macros.account[1] = { name = "Mark", body = "/petattack\n/cast Hunter's Mark" }
		local s = A.summary(assert(A.apply(set, ns.char.macros, false)))
		assert.equal(1, s.macros.account)
		assert.equal(1, #W.macros.char)
		assert.same({ "macro", "Mark" }, W.actions[61])
	end)

	it("says so when the character has no macro slot left", function()
		for i = 1, 29 do
			W.macros.char[i] = { name = string.format("A%02d", i), body = "" }
		end
		local s = A.summary(assert(A.apply(set, ns.char.macros, false)))
		assert.equal(1, s.macros.create)
		assert.equal(1, s.macros.full)
		assert.equal(1, s.slots.nomacro)
	end)

	it("reports a key or a slot the client refused", function()
		W.refuseKey.R = true
		_G.PlaceAction = function() end
		local plan = assert(A.apply(set, ns.char.macros, false))
		local s = A.summary(plan)
		assert.equal(1, s.binds.failed)
		assert.equal(4, s.slots.failed)
		assert.matches("R: the client refused MULTIACTIONBAR1BUTTON1", table.concat(A.report(plan), "\n"))
	end)

	it("reads the macro limits from Constants.MacroConsts, with no legacy MAX_*_MACROS global", function()
		assert.is_nil(_G.MAX_CHARACTER_MACROS)
		assert.is_nil(_G.MAX_ACCOUNT_MACROS)
		assert.same({ 120, 30 }, { A.macroLimits() })
		_G.Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 1 } }
		local s = A.summary(assert(A.apply(set, ns.char.macros, false)))
		assert.equal(1, s.macros.create)
		assert.equal(1, s.macros.full)
		assert.same({}, s.problems)
	end)

	it("names missing macro limits and still sets keys and places spells", function()
		_G.Constants = {}
		local plan = assert(A.apply(set, ns.char.macros, false))
		local s = A.summary(plan)
		assert.equal(2, s.binds.set)
		assert.equal(0, #W.macros.char)
		assert.equal(2, s.macros.nolimit)
		assert.same({ "spell", 1978 }, W.actions[2])
		assert.equal(2, s.slots.nomacro)
		assert.equal(1, #s.problems)
		assert.matches("Macros skipped: macro limit constants missing on this client", s.problems[1])
		assert.matches("macro limit constants missing", table.concat(A.report(plan), "\n"))
	end)

	it("a client API missing in one part stops that part only and is named", function()
		_G.CreateMacro = nil
		local plan = assert(A.apply(set, ns.char.macros, false))
		local s = A.summary(plan)
		assert.equal(2, s.binds.set)
		assert.equal("MULTIACTIONBAR1BUTTON1", W.saved[2].R)
		assert.equal(2, s.macros.failed)
		assert.equal(0, s.macros.create)
		assert.same({ "spell", 3044 }, W.actions[3])
		assert.equal(2, s.slots.nomacro)
		assert.equal(1, #s.problems)
		assert.matches("^Macros stopped: .*CreateMacro", s.problems[1])

		_G.SetBinding = nil
		W.bindings = {}
		s = A.summary(assert(A.apply(set, ns.char.macros, false)))
		assert.equal(0, s.binds.set)
		assert.matches("^Keys stopped: .*SetBinding", s.problems[1])
	end)

	it("clears an old key on a command the set binds, keeps the set's keys and leaves other commands alone", function()
		-- from before: SHIFT-F2 on the button the set puts on R, F9 on a marker the set puts on ALT-1, and keys on
		-- commands the set does not bind
		W.bindings["SHIFT-F2"] = "MULTIACTIONBAR1BUTTON1"
		W.bindings.F9 = "RAIDTARGET8"
		W.bindings["SHIFT-F3"] = "MULTIACTIONBAR1BUTTON9"
		W.bindings.M = "TOGGLEWORLDMAP"
		set.binds[#set.binds + 1] = { key = "CTRL-R", command = "MULTIACTIONBAR1BUTTON1" }
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.is_nil(W.bindings["SHIFT-F2"])
		assert.is_nil(W.bindings.F9)
		assert.equal("MULTIACTIONBAR1BUTTON1", W.bindings.R)
		assert.equal("MULTIACTIONBAR1BUTTON1", W.bindings["CTRL-R"])
		assert.equal("RAIDTARGET8", W.bindings["ALT-1"])
		assert.equal("ACTIONBUTTON1", W.bindings["1"])
		assert.equal("MULTIACTIONBAR1BUTTON9", W.bindings["SHIFT-F3"])
		assert.equal("TOGGLEWORLDMAP", W.bindings.M)
		assert.is_nil(W.saved[2]["SHIFT-F2"])
		local s = A.summary(plan)
		assert.equal(2, s.binds.cleared)
		assert.equal(0, s.binds.failed)
		local text = table.concat(A.report(plan), "\n")
		assert.matches("SHIFT%-F2: cleared, it did the same as R %(MULTIACTIONBAR1BUTTON1%)", text)
		assert.matches("F9: cleared, it did the same as ALT%-1 %(RAIDTARGET8%)", text)
		assert.matches("2 old keys cleared", text)
		assert.equal(0, A.summary(assert(A.apply(set, ns.char.macros, false))).binds.cleared)
	end)

	it("keeps an old key that the set binds to another command, and lets the set rebind it", function()
		W.bindings.R = "MULTIACTIONBAR1BUTTON1"
		W.bindings["1"] = "MULTIACTIONBAR1BUTTON1"
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.equal("ACTIONBUTTON1", W.bindings["1"])
		assert.equal("MULTIACTIONBAR1BUTTON1", W.bindings.R)
		assert.equal(0, A.summary(plan).binds.cleared)
	end)

	it("preview lists the old keys it would clear and clears nothing", function()
		W.bindings["SHIFT-F2"] = "MULTIACTIONBAR1BUTTON1"
		local plan = A.plan(set, ns.char.macros, false)
		assert.equal("MULTIACTIONBAR1BUTTON1", W.bindings["SHIFT-F2"])
		assert.equal(1, A.summary(plan).binds.cleared)
		local text = table.concat(A.report(plan), "\n")
		assert.matches("SHIFT%-F2: to clear, it does the same as R %(MULTIACTIONBAR1BUTTON1%)", text)
		assert.matches("1 old keys to clear", text)
	end)

	it("names a key the client refused to clear", function()
		W.bindings["SHIFT-F2"] = "MULTIACTIONBAR1BUTTON1"
		W.refuseKey["SHIFT-F2"] = true
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.equal(1, A.summary(plan).binds.failed)
		assert.matches(
			"SHIFT%-F2: the client refused to clear it %(MULTIACTIONBAR1BUTTON1, also on R%)",
			table.concat(A.report(plan), "\n")
		)
	end)

	it("names a missing GetBindingKey and still sets the keys", function()
		_G.GetBindingKey = nil
		W.bindings["SHIFT-F2"] = "MULTIACTIONBAR1BUTTON1"
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.equal("MULTIACTIONBAR1BUTTON1", W.bindings.R)
		assert.equal("MULTIACTIONBAR1BUTTON1", W.bindings["SHIFT-F2"])
		assert.matches("GetBindingKey missing", table.concat(plan.problems, "\n"))
	end)

	it("empties a slot of its bars the set names nothing for, and leaves other bars alone", function()
		W.actions[5] = { "spell", 3044 } -- Action Bar 1 slot 5: not in the set
		W.actions[70] = { "macro", "Old" } -- Action Bar 2 slot 10
		W.actions[30] = { "spell", 1978 } -- Right Action Bar 1: not a bar of the set
		local preview = A.plan(set, ns.char.macros, false)
		assert.same({ "spell", 3044 }, W.actions[5])
		local text = table.concat(A.report(preview), "\n")
		assert.matches("Action Bar 1 slot 5: Arcane Shot %-> empty %(the set leaves it empty%)", text)
		assert.matches("Action Bar 2 slot 10: Old %-> empty", text)
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.is_nil(W.actions[5])
		assert.is_nil(W.actions[70])
		assert.same({ "spell", 1978 }, W.actions[30])
		assert.equal(2, A.summary(plan).slots.clear)
		assert.is_nil(W.cursor)
	end)

	it("keeps a slot that already holds the row's spell when the lookup does not know it", function()
		W.known["Serpent Sting"] = nil
		W.actions[2] = { "spell", 1978 }
		_G.C_Spell.GetSpellName = function(id)
			return id == 1978 and "Serpent Sting" or nil
		end
		assert(A.apply(set, ns.char.macros, false))
		assert.same({ "spell", 1978 }, W.actions[2])
	end)

	it("empties a slot whose spell is not learned when it holds something else", function()
		W.known["Serpent Sting"] = nil
		W.actions[2] = { "spell", 3044 }
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.is_nil(W.actions[2])
		assert.matches(
			"Action Bar 1 slot 2: [^\n]- %-> empty until Serpent Sting %(not learned yet%)",
			table.concat(A.report(plan), "\n")
		)
	end)

	it("empties a macro slot whose macro could not be made, unless it already holds that macro", function()
		for i = 1, 30 do
			W.macros.char[i] = { name = string.format("A%02d", i), body = "" }
		end
		W.actions[1] = { "spell", 3044 }
		W.actions[61] = { "macro", "Mark" }
		local s = A.summary(assert(A.apply(set, ns.char.macros, false)))
		assert.equal(2, s.macros.full)
		assert.is_nil(W.actions[1])
		assert.same({ "macro", "Mark" }, W.actions[61])
		assert.equal(1, s.slots.nomacro)
	end)

	it("empties a reserved slot that holds something, and leaves the mount slot alone", function()
		set.slots[#set.slots + 1] =
			{ bar = "ACTIONBUTTON", index = 6, kind = "manual", text = "Reserved: the next cooldown" }
		W.actions[6] = { "spell", 3044 }
		W.actions[12] = { "spell", 1978 }
		assert(A.apply(set, ns.char.macros, false))
		assert.is_nil(W.actions[6])
		assert.same({ "spell", 1978 }, W.actions[12])
	end)

	it("deletes a macro it made that no set of the class uses, untouched, so a new one fits", function()
		for i = 1, 29 do
			W.macros.char[i] = { name = string.format("A%02d", i), body = "" }
		end
		W.macros.char[30] = { name = "Gone", body = "/cast Gone" }
		W.macros.char[29] = { name = "Edited", body = "/cast Mine" }
		W.macros.char[28] = { name = "Other", body = "/cast Other" }
		ns.char.macros.Gone = "/cast Gone"
		ns.char.macros.Edited = "/cast Edited"
		ns.char.macros.Other = "/cast Other"
		local other =
			{ id = "other-spec", class = "HUNTER", macros = { { name = "Other", lines = { "/cast Other" } } } }
		local preview = A.plan(set, ns.char.macros, false, { [set.id] = set, [other.id] = other })
		assert.matches("Gone: to delete", table.concat(A.report(preview), "\n"))
		assert.equal(1, preview.macros[1] and preview.macros[1].state == "delete" and 1 or 0)
		local plan = assert(A.apply(set, ns.char.macros, false, { [set.id] = set, [other.id] = other }))
		local s = A.summary(plan)
		assert.equal(1, s.macros.delete)
		assert.equal(1, s.macros.create)
		assert.equal(1, s.macros.full)
		assert.is_nil(ns.char.macros.Gone)
		local names = {}
		for _, m in ipairs(W.macros.char) do
			names[m.name] = true
		end
		assert.is_nil(names.Gone)
		assert.is_true(names.Edited)
		assert.is_true(names.Other)
	end)

	it("prints what a replaced slot held", function()
		W.actions[2] = { "spell", 3044 }
		C_Spell.GetSpellInfo("Arcane Shot")
		local plan = assert(A.apply(set, ns.char.macros, false))
		assert.matches("Action Bar 1 slot 2: Arcane Shot %-> Serpent Sting", table.concat(A.report(plan), "\n"))
		assert.matches("R: REPLY %-> MULTIACTIONBAR1BUTTON1", table.concat(A.report(plan), "\n"))
	end)
end)

describe("KeySet command and selftest", function()
	local W, ns

	before_each(function()
		W = mock.install()
		ns = W.loadAddon(".")
		W.level = 12
		W.known = { ["Raptor Strike"] = 2973, ["Serpent Sting"] = 1978 }
	end)

	it("loads the shipped hunter set with slots the client has", function()
		local set = ns.Sets["hunter-beast-mastery"]
		assert.equal("HUNTER", set.class)
		for _, slot in ipairs(set.slots) do
			assert.is_number(ns.Apply.BAR_OFFSET[slot.bar])
		end
		for _, macro in ipairs(set.macros) do
			assert.is_true(#ns.Apply.bodyOf(macro) <= 255)
		end
	end)

	it("picks the rogue set of the active spec group, and a named set whatever the spec", function()
		W.class = "ROGUE"
		W.specGroup = 1
		assert.equal("rogue-combat", ns.pickSet().id)
		W.specGroup = 2
		assert.equal("rogue-deathmark", ns.pickSet().id)
		assert.equal("rogue-combat", ns.pickSet("rogue-combat").id)
		-- naming the other spec's set changes nothing
		W.combat = false
		W.chat = {}
		assert.is_nil(ns.run(true, "rogue-combat"))
		assert.matches("is for spec 1 and spec 2 is active", W.chat[#W.chat])
		W.specGroup = nil
		local set, why = ns.pickSet()
		assert.is_nil(set)
		assert.matches("active spec is unknown", why)
	end)

	it("keeps every poison the user put on Right Action Bar 2 below the Elixir, in both rogue sets", function()
		W.class = "ROGUE"
		W.level = 60
		for _, id in ipairs({ "rogue-combat", "rogue-deathmark" }) do
			-- Right Action Bar 2 is action slots 37 to 48; slots 5 to 12 hold the user's poison items
			for index = 5, 12 do
				W.actions[36 + index] = { "item", 6947 + index }
			end
			assert(ns.Apply.apply(ns.Sets[id], ns.char.macros, false))
			for index = 5, 12 do
				assert.same({ "item", 6947 + index }, W.actions[36 + index], id .. " slot " .. index)
			end
		end
	end)

	it("preview changes nothing; apply does and records it for the selftest", function()
		SlashCmdList.KEYSET("preview")
		assert.same({}, W.bindings)
		assert.equal(0, #W.macros.char)
		assert.matches("preview, nothing changed", W.chat[1])
		SlashCmdList.KEYSET("apply")
		assert.equal(17, #W.macros.char)
		assert.equal("MULTIACTIONBAR1BUTTON1", W.bindings.R)
		assert.same({ "spell", 2973 }, W.actions[64])
		W.fire("PLAYER_LOGOUT")
		local st = KeySetDB.selftest
		assert.equal("0.5.2", st.version)
		assert.same({}, st.lastApply.problems)
		for _, line in ipairs(W.chat) do
			assert.is_nil(line:find("stopped", 1, true))
		end
		local binds = #ns.Sets["hunter-beast-mastery"].binds
		assert.is_true(binds > 50)
		assert.equal(binds, st.sets["hunter-beast-mastery"].binds)
		assert.is_true(st.lastApply.applied)
		assert.equal(binds, st.lastApply.binds.set)
		assert.equal(st.sets["hunter-beast-mastery"].version, st.lastApply.setVersion)
		assert.is_true(#st.lastApply.skipped > 20)
		assert.is_nil(st.lastError)
	end)

	it("picks the priest's set by the active spec and leaves Discipline to its name", function()
		local class, active = W.class, ns.activeSpec
		W.class = "PRIEST"
		for group, id in ipairs({ "priest-shadow", "priest-holy" }) do
			ns.activeSpec = function()
				return group
			end
			assert.equal(ns.Sets[id], ns.pickSet())
		end
		assert.equal(ns.Sets["priest-discipline"], ns.pickSet("priest-discipline"))
		W.class, ns.activeSpec = class, active
	end)

	it("loads every shipped set, one per class and spec group, with slots the client has", function()
		local classes = {}
		for id, set in pairs(ns.Sets) do
			local which = set.class .. (set.spec and (" " .. set.spec) or "")
			assert.is_nil(classes[which], "two sets for " .. which)
			classes[which] = id
			local bodies = {}
			for _, macro in ipairs(set.macros) do
				bodies[macro.name] = ns.Apply.bodyOf(macro)
			end
			for _, slot in ipairs(set.slots) do
				assert.is_number(ns.Apply.BAR_OFFSET[slot.bar], id)
				if slot.spell then
					-- the spell that lifts a macro slot's level gate is one the macro casts
					assert.equal("macro", slot.kind, id .. " " .. tostring(slot.name))
					assert.truthy(bodies[slot.name]:find(slot.spell, 1, true), id .. " " .. slot.name)
				end
			end
			for _, macro in ipairs(set.macros) do
				assert.is_true(#ns.Apply.bodyOf(macro) <= 255, id .. " " .. macro.name)
			end
		end
		assert.same({
			HUNTER = "hunter-beast-mastery",
			["ROGUE 1"] = "rogue-combat",
			["ROGUE 2"] = "rogue-deathmark",
			["PRIEST 1"] = "priest-shadow",
			["PRIEST 2"] = "priest-holy",
			PRIEST = "priest-discipline", -- no spec group: applied by name only
			WARRIOR = "warrior-protection",
			PALADIN = "paladin-protection",
			DRUID = "druid-feral",
		}, classes)
	end)

	it("every shipped set starts with the same core keys", function()
		local core = {
			F1 = "TARGETSELF",
			F2 = "TARGETPARTYMEMBER1",
			F5 = "TARGETPARTYMEMBER4",
			B = "OPENALLBAGS",
			["CTRL-C"] = "TOGGLECHARACTER0",
			M = "TOGGLEWORLDMAP",
		}
		local hunter = ns.Sets["hunter-beast-mastery"].binds
		for id, set in pairs(ns.Sets) do
			local head = {}
			for i = 1, 13 do
				head[set.binds[i].key] = set.binds[i].command
				assert.same(hunter[i], set.binds[i], id .. " bind " .. i)
			end
			for key, command in pairs(core) do
				assert.equal(command, head[key], id .. " " .. key)
			end
		end
	end)

	it("sets the core keys at login on a class with no set, in the account set it uses, once", function()
		W.class = "MAGE"
		W.bindingSet = 1
		W.bindings = { F1 = "NONE", C = "TOGGLECHARACTER0", ["1"] = "ACTIONBUTTON1" }
		W.fire("PLAYER_ENTERING_WORLD")
		assert.equal("TARGETSELF", W.bindings.F1)
		assert.equal("TOGGLECHARACTER0", W.bindings["CTRL-C"])
		assert.equal("TOGGLECHARACTER0", W.bindings.C)
		assert.equal("OPENALLBAGS", W.bindings.B)
		assert.equal("ACTIONBUTTON1", W.bindings["1"])
		assert.equal("TARGETSELF", W.saved[1].F1)
		assert.is_nil(W.saved[2])
		assert.matches("core keys set on this character %(account bindings%): F1, F2", W.chat[1])
		W.fire("PLAYER_LOGOUT")
		local st = KeySetDB.selftest
		assert.equal("applied", st.core.state)
		assert.equal(13, #st.core.changed)
		assert.same({}, st.core.failed)
		assert.is_string(KeySetCharDB.core)
		-- a key the user changes afterwards stays changed at the next login
		W.bindings.F1 = "NONE"
		local again = W.loadAddon(".") -- KeySetCharDB carries over, as SavedVariables do
		W.fire("PLAYER_ENTERING_WORLD")
		assert.equal("NONE", W.bindings.F1)
		assert.equal("done", again.selftest.core.state)
	end)

	it("sets only the core keys that are missing, on a character applied before them", function()
		W.bindingSet = 2
		W.bindings = { F1 = "NONE", F2 = "MULTIACTIONBAR1BUTTON2", B = "OPENALLBAGS" }
		local result = ns.runCore()
		assert.equal("character", result.bindingSet)
		assert.equal("TARGETPARTYMEMBER1", W.bindings.F2)
		assert.is_nil(table.concat(result.changed, ","):find("^B,"))
		assert.equal(12, #result.changed)
		assert.equal("TARGETSELF", W.saved[2].F1)
	end)

	it("waits for the end of combat, and names a key the client refused", function()
		W.combat = true
		W.refuseKey["CTRL-C"] = true
		W.fire("PLAYER_ENTERING_WORLD")
		assert.equal("combat", ns.selftest.core.state)
		assert.is_nil(W.bindings.F1)
		W.combat = false
		W.fire("PLAYER_REGEN_ENABLED")
		assert.equal("TARGETSELF", W.bindings.F1)
		assert.same({ "CTRL-C" }, ns.selftest.core.failed)
		assert.matches("refused these core keys: CTRL%-C", W.chat[#W.chat])
		-- not marked done, so the next login tries again
		assert.is_nil(KeySetCharDB.core)
	end)

	it("names sets whose core keys differ, and sets nothing", function()
		ns.Sets["rogue-combat"].binds[1] = { key = "F1", command = "TARGETPARTYMEMBER1" }
		local result = ns.runCore()
		assert.equal("broken", result.state)
		assert.matches("core keys of sets .* differ", result.why)
		assert.same({}, W.bindings)
	end)

	it("does nothing on a class with no set", function()
		W.class = "MAGE"
		SlashCmdList.KEYSET("apply")
		assert.matches("no set for this class", W.chat[1])
		assert.same({}, W.bindings)
		assert.same({}, W.saved)
	end)
end)
