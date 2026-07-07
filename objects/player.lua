local Class = require("objects/class")
local StickerEffects = require("functions/sticker_effects")
local Player = Class:extend()

function Player:init()
	self.dice_pool = {}
	self.dice_bench = {}
	self.active_dice_slots = 5
	self.dice_bench_slots = 3
	self.hands = {}
	self.known_hand_names = {}
	self.active_hand_names = {}
	self.hand_slots = 6
	self.relic_shelf = {}
	self.relic_loadout = {}
	self.relic_slots = 3
	self.items = self.relic_loadout
	self.boosts = {}
	self.active_boosts = {}
	self.boost_slots = 2
	self.round_flags = {}
	self.base_rerolls = 3
	self.max_rerolls = self.base_rerolls
	self.rerolls_remaining = self.max_rerolls
	self.currency = 0
	self.round = 1
	self.score = 0
	self.max_dice = 5
	self.free_choice_used = false
	self.limit_break_count = 0
	self.interest_cap = 5
	self.sticker_instant_death = false
	self.sticker_death_reason = nil
	self.sticker_guard_tripped = false
	self.chaos_pressure = 0
end

function Player:getActiveDiceLimit()
	return self.active_dice_slots or self.max_dice or 5
end

function Player:getBenchLimit()
	return self.dice_bench_slots or 0
end

function Player:getTotalDiceCount()
	return #(self.dice_pool or {}) + #(self.dice_bench or {})
end

function Player:getHandByName(name)
	for _, hand in ipairs(self.hands or {}) do
		if hand.name == name then
			return hand
		end
	end
	return nil
end

function Player:initializeHandPlaybook(mode)
	self.known_hand_names = {}
	for _, hand in ipairs(self.hands or {}) do
		self.known_hand_names[#self.known_hand_names + 1] = hand.name
	end
	self.active_hand_names = {}
	local limit = self.hand_slots or #self.hands
	if mode == "all" then
		limit = #self.hands
	end
	for i, hand in ipairs(self.hands or {}) do
		if i <= limit then
			self.active_hand_names[#self.active_hand_names + 1] = hand.name
		end
	end
end

function Player:isHandKnown(name)
	if not self.known_hand_names or #self.known_hand_names == 0 then
		return self:getHandByName(name) ~= nil
	end
	for _, known_name in ipairs(self.known_hand_names) do
		if known_name == name then
			return true
		end
	end
	return false
end

function Player:isHandActive(name)
	if not self.active_hand_names or #self.active_hand_names == 0 then
		return self:getHandByName(name) ~= nil
	end
	for _, active_name in ipairs(self.active_hand_names) do
		if active_name == name then
			return true
		end
	end
	return false
end

function Player:getKnownHands()
	local known = {}
	if not self.known_hand_names or #self.known_hand_names == 0 then
		for _, hand in ipairs(self.hands or {}) do
			known[#known + 1] = hand
		end
		return known
	end
	for _, name in ipairs(self.known_hand_names) do
		local hand = self:getHandByName(name)
		if hand then
			known[#known + 1] = hand
		end
	end
	return known
end

function Player:getActiveHands()
	local active = {}
	if not self.active_hand_names or #self.active_hand_names == 0 then
		for _, hand in ipairs(self.hands or {}) do
			active[#active + 1] = hand
		end
		return active
	end
	for _, name in ipairs(self.active_hand_names) do
		local hand = self:getHandByName(name)
		if hand then
			active[#active + 1] = hand
		end
	end
	if #active == 0 then
		for _, hand in ipairs(self.hands or {}) do
			active[#active + 1] = hand
		end
	end
	return active
end

function Player:cycleHandSlot(slot_index)
	local known = self:getKnownHands()
	if #known == 0 then
		return false, "No hands known"
	end
	local slots = math.max(1, self.hand_slots or #known)
	slot_index = math.max(1, math.min(slot_index or 1, slots))
	self.active_hand_names = self.active_hand_names or {}
	local current = self.active_hand_names[slot_index]
	local start = 0
	for i, hand in ipairs(known) do
		if hand.name == current then
			start = i
			break
		end
	end
	for step = 1, #known do
		local idx = ((start + step - 1) % #known) + 1
		local candidate = known[idx]
		if not self:isHandActive(candidate.name) or candidate.name == current then
			self.active_hand_names[slot_index] = candidate.name
			return true, "Hand equipped"
		end
	end
	self.active_hand_names[slot_index] = nil
	return true, "Hand slot cleared"
end

function Player:cycleHandBranch(hand_name)
	local hand = self:getHandByName(hand_name)
	if not hand or not hand.cycleBranch then
		return false, "Hand branch unavailable"
	end
	local label = hand:cycleBranch()
	return true, label .. " branch"
end

function Player:setActiveHandNames(names)
	self.active_hand_names = {}
	local used = {}
	for _, name in ipairs(names or {}) do
		if self:isHandKnown(name) and not used[name] and #self.active_hand_names < (self.hand_slots or #self.hands) then
			self.active_hand_names[#self.active_hand_names + 1] = name
			used[name] = true
		end
	end
end

function Player:addDie(die)
	self.dice_pool = self.dice_pool or {}
	self.dice_bench = self.dice_bench or {}
	if #self.dice_pool < self:getActiveDiceLimit() then
		die._sort_order = die._sort_order or (#self.dice_pool + 1)
		table.insert(self.dice_pool, die)
		return true, "Die added"
	end
	if #self.dice_bench < self:getBenchLimit() then
		die.locked = false
		die.rolling = false
		table.insert(self.dice_bench, die)
		return true, "Die benched"
	end
	return false, "Dice bench is full"
end

function Player:rollAllDice()
	for _, die in ipairs(self.dice_pool) do
		if not die.locked then
			die:startRoll(0.4 + math.random() * 0.3)
		end
	end
end

function Player:rerollUnlocked(opts)
	opts = opts or {}
	if self.rerolls_remaining <= 0 then
		if not opts.free and not opts.allow_empty then
			return false
		end
	end
	local any_unlocked = false
	for _, die in ipairs(self.dice_pool) do
		if not die.locked then
			die:startRoll(0.3 + math.random() * 0.2)
			any_unlocked = true
		end
	end
	if any_unlocked and not opts.free then
		self.rerolls_remaining = self.rerolls_remaining - 1
		self.round_flags = self.round_flags or {}
		self.round_flags.rerolls_spent_this_round = (self.round_flags.rerolls_spent_this_round or 0) + 1
	end
	return any_unlocked
end

function Player:updateDiceRolls(dt)
	local all_done = true
	for _, die in ipairs(self.dice_pool) do
		if die.rolling then
			local finished = die:updateRoll(dt)
			if not finished then
				all_done = false
			end
		end
	end
	return all_done
end

function Player:anyDiceRolling()
	for _, die in ipairs(self.dice_pool) do
		if die.rolling then
			return true
		end
	end
	return false
end

function Player:lockDie(index)
	if self.dice_pool[index] then
		self.dice_pool[index]:toggleLock()
	end
end

function Player:unlockAllDice()
	for _, die in ipairs(self.dice_pool) do
		die.locked = false
	end
end

function Player:getDiceValues()
	local values = {}
	for _, die in ipairs(self.dice_pool) do
		table.insert(values, die.value)
	end
	return values
end

function Player:replaceDie(index, new_die, opts)
	opts = opts or {}
	local zone = "active"
	if type(index) == "table" then
		zone = index.zone or "active"
		index = index.index
	end
	if zone == "bench" then
		self.dice_bench = self.dice_bench or {}
		if index >= 1 and index <= #self.dice_bench then
			local old_die = self.dice_bench[index]
			StickerEffects.dispatchForDie("onBeforeDieReplace", old_die, { player = self, replacement = new_die })
			new_die._sort_order = old_die._sort_order
			new_die.locked = false
			new_die.rolling = false
			self.dice_bench[index] = new_die
			return true, false
		end
		return false, false
	end
	if index >= 1 and index <= #self.dice_pool then
		self.dice_bench = self.dice_bench or {}
		local old_die = self.dice_pool[index]
		StickerEffects.dispatchForDie("onBeforeDieReplace", self.dice_pool[index], { player = self, replacement = new_die })
		new_die._sort_order = self.dice_pool[index]._sort_order
		self.dice_pool[index] = new_die
		local benched = false
		if opts.bench_old ~= false and #self.dice_bench < self:getBenchLimit() then
			old_die.locked = false
			old_die.rolling = false
			table.insert(self.dice_bench, old_die)
			benched = true
		end
		return true, benched
	end
	return false, false
end

function Player:benchDie(index)
	self.dice_bench = self.dice_bench or {}
	if #self.dice_pool <= 1 then
		return false, "At least one die must stay active"
	end
	if #self.dice_bench >= self:getBenchLimit() then
		return false, "Dice bench is full"
	end
	local die = self.dice_pool[index]
	if not die then
		return false, "Invalid die"
	end
	die.locked = false
	die.rolling = false
	table.remove(self.dice_pool, index)
	table.insert(self.dice_bench, die)
	return true, "Die benched"
end

function Player:unbenchDie(index)
	self.dice_bench = self.dice_bench or {}
	if #self.dice_pool >= self:getActiveDiceLimit() then
		return false, "Active dice slots are full"
	end
	local die = self.dice_bench[index]
	if not die then
		return false, "Invalid bench die"
	end
	table.remove(self.dice_bench, index)
	die.locked = false
	die.rolling = false
	table.insert(self.dice_pool, die)
	return true, "Die active"
end

function Player:swapBenchWithActive(active_index, bench_index)
	self.dice_bench = self.dice_bench or {}
	local active = self.dice_pool[active_index]
	local bench = self.dice_bench[bench_index]
	if not active or not bench then
		return false, "Invalid swap"
	end
	active.locked = false
	active.rolling = false
	bench.locked = false
	bench.rolling = false
	self.dice_pool[active_index], self.dice_bench[bench_index] = bench, active
	return true, "Dice swapped"
end

function Player:sortDice(mode)
	for i, die in ipairs(self.dice_pool) do
		if not die._sort_order then
			die._sort_order = i
		end
	end

	if mode == "default" then
		table.sort(self.dice_pool, function(a, b)
			return (a._sort_order or 0) < (b._sort_order or 0)
		end)
	elseif mode == "value_asc" then
		table.sort(self.dice_pool, function(a, b)
			if a.value ~= b.value then
				return a.value < b.value
			end
			return (a._sort_order or 0) < (b._sort_order or 0)
		end)
	elseif mode == "value_desc" then
		table.sort(self.dice_pool, function(a, b)
			if a.value ~= b.value then
				return a.value > b.value
			end
			return (a._sort_order or 0) < (b._sort_order or 0)
		end)
	elseif mode == "type" then
		table.sort(self.dice_pool, function(a, b)
			if a.die_type ~= b.die_type then
				return a.die_type < b.die_type
			end
			return (a._sort_order or 0) < (b._sort_order or 0)
		end)
	elseif mode == "even_first" then
		table.sort(self.dice_pool, function(a, b)
			local a_even = a.value % 2 == 0
			local b_even = b.value % 2 == 0
			if a_even ~= b_even then
				return a_even
			end
			if a.value ~= b.value then
				return a.value < b.value
			end
			return (a._sort_order or 0) < (b._sort_order or 0)
		end)
	elseif mode == "odd_first" then
		table.sort(self.dice_pool, function(a, b)
			local a_odd = a.value % 2 == 1
			local b_odd = b.value % 2 == 1
			if a_odd ~= b_odd then
				return a_odd
			end
			if a.value ~= b.value then
				return a.value < b.value
			end
			return (a._sort_order or 0) < (b._sort_order or 0)
		end)
	elseif mode == "combo" then
		table.sort(self.dice_pool, function(a, b)
			if a.locked ~= b.locked then
				return a.locked
			end
			local ac = a._combo_index or 999
			local bc = b._combo_index or 999
			if ac ~= bc then
				return ac < bc
			end
			if a.value ~= b.value then
				return a.value > b.value
			end
			return (a._sort_order or 0) < (b._sort_order or 0)
		end)
	end
end

local function relicName(item)
	return item and item.name or ""
end

function Player:isRelicEquipped(item)
	local name = relicName(item)
	for _, equipped in ipairs(self.relic_loadout or {}) do
		if relicName(equipped) == name then
			return true
		end
	end
	return false
end

function Player:addItem(item)
	self.relic_shelf = self.relic_shelf or {}
	self.relic_loadout = self.relic_loadout or self.items or {}
	self.items = self.relic_loadout
	table.insert(self.relic_shelf, item)
	if #self.relic_loadout < (self.relic_slots or 3) then
		table.insert(self.relic_loadout, item)
		return true, "Relic equipped"
	end
	return true, "Relic shelved"
end

function Player:cycleRelicSlot(slot_index)
	self.relic_shelf = self.relic_shelf or {}
	self.relic_loadout = self.relic_loadout or self.items or {}
	self.items = self.relic_loadout
	if #self.relic_shelf == 0 then
		return false, "No relics owned"
	end
	slot_index = math.max(1, math.min(slot_index or 1, self.relic_slots or 3))
	local current = self.relic_loadout[slot_index]
	local start = 0
	for i, relic in ipairs(self.relic_shelf) do
		if current and relicName(relic) == relicName(current) then
			start = i
			break
		end
	end
	for step = 1, #self.relic_shelf do
		local idx = ((start + step - 1) % #self.relic_shelf) + 1
		local candidate = self.relic_shelf[idx]
		if not self:isRelicEquipped(candidate) or (current and relicName(candidate) == relicName(current)) then
			self.relic_loadout[slot_index] = candidate
			return true, "Relic equipped"
		end
	end
	self.relic_loadout[slot_index] = nil
	return true, "Relic slot cleared"
end

function Player:addBoost(boost)
	if #self.boosts >= (self.boost_slots or 0) then
		return false, "Boost tray is full"
	end
	table.insert(self.boosts, boost)
	return true
end

function Player:useBoost(index, context)
	local boost = self.boosts[index]
	if not boost then
		return false, "Invalid boost"
	end
	self.round_flags = self.round_flags or {}
	local boost_limit = self:getBoostUseLimit()
	if (self.round_flags.boosts_used_this_round or 0) >= boost_limit then
		return false, "No boost uses left"
	end
	local ok, msg = boost:use(context or { player = self })
	if ok == false then
		return false, msg or "Cannot use boost"
	end
	self.round_flags.boosts_used_this_round = (self.round_flags.boosts_used_this_round or 0) + 1
	table.remove(self.boosts, index)
	if boost.duration == "round" then
		table.insert(self.active_boosts, boost)
	end
	return true, msg or (boost.name .. " used")
end

function Player:getBoostUseLimit()
	self.round_flags = self.round_flags or {}
	return 1 + (self.round_flags.boost_limit_bonus or 0)
end

function Player:applyBoosts(context)
	for _, boost in ipairs(self.active_boosts or {}) do
		boost:applyScore(context)
	end
end

function Player:resetRoundFlags()
	self.round_flags = {
		rerolls_spent_this_round = 0,
		boosts_used_this_round = 0,
		boost_limit_bonus = 0,
		free_spin = false,
	}
	self.active_boosts = {}
end

function Player:forEachItem(fn)
	for _, item in ipairs(self.items) do
		fn(item, nil)
	end
	for _, die in ipairs(self.dice_pool) do
		for _, item in ipairs(die.items or {}) do
			fn(item, die)
		end
	end
end

function Player:applyItems(context)
	context = context or { player = self, dice_pool = self.dice_pool }
	for _, item in ipairs(self.items) do
		item:apply(context)
	end
	local previous_owner = context.owner_die
	for _, die in ipairs(self.dice_pool) do
		context.owner_die = die
		for _, item in ipairs(die.items or {}) do
			item:apply(context)
		end
	end
	context.owner_die = previous_owner
end

function Player:resetItemTriggers()
	self:forEachItem(function(item)
		item:resetRound()
	end)
end

function Player:consumeItemChargeByName(name)
	for _, item in ipairs(self.items) do
		if item.name == name and not item.triggered_this_round then
			item.triggered_this_round = true
			return true
		end
	end
	for _, die in ipairs(self.dice_pool) do
		for _, item in ipairs(die.items or {}) do
			if item.name == name and not item.triggered_this_round then
				item.triggered_this_round = true
				return true
			end
		end
	end
	return false
end

function Player:getItemTriggerSnapshot()
	local snapshot = { personal = {}, dice = {} }
	for i, item in ipairs(self.items) do
		snapshot.personal[i] = item.triggered_this_round
	end
	for di, die in ipairs(self.dice_pool) do
		snapshot.dice[di] = {}
		for ii, item in ipairs(die.items or {}) do
			snapshot.dice[di][ii] = item.triggered_this_round
		end
	end
	return snapshot
end

function Player:restoreItemTriggerSnapshot(snapshot)
	if not snapshot then
		return
	end
	for i, item in ipairs(self.items) do
		local v = snapshot.personal and snapshot.personal[i]
		if v ~= nil then
			item.triggered_this_round = v
		end
	end
	for di, die in ipairs(self.dice_pool) do
		local die_snapshot = snapshot.dice and snapshot.dice[di]
		if die_snapshot then
			for ii, item in ipairs(die.items or {}) do
				local v = die_snapshot[ii]
				if v ~= nil then
					item.triggered_this_round = v
				end
			end
		end
	end
end

function Player:startNewRound()
	self:resetRoundFlags()
	self.sticker_instant_death = false
	self.sticker_death_reason = nil
	self.sticker_guard_tripped = false
	self.max_rerolls = self.base_rerolls
	self.rerolls_remaining = self.max_rerolls
	self.free_choice_used = false
	self.dice_bench = self.dice_bench or {}
	self:unlockAllDice()
	self:resetItemTriggers()

	for _, die in ipairs(self.dice_pool) do
		die.wild_choice = nil
	end

	for _, item in ipairs(self.items) do
		if item.trigger_type == "passive" then
			item:apply({ player = self, dice_pool = self.dice_pool, phase = "round_start" })
		end
	end
	for _, die in ipairs(self.dice_pool) do
		for _, item in ipairs(die.items or {}) do
			if item.trigger_type == "passive" then
				item:apply({ player = self, dice_pool = self.dice_pool, owner_die = die, phase = "round_start" })
			end
		end
	end

	StickerEffects.beginRound(self)
end

function Player:getTargetScore()
	local base = 40
	local scaling = 1.35
	local target = base * (scaling ^ (self.round - 1))
	if self:isBossRound() and (self.chaos_pressure or 0) > 0 then
		local reactive = 1 + math.min(2.0, self.chaos_pressure / 120)
		target = target * reactive
	end
	return math.floor(target)
end

function Player:earnCurrency(score, target_override)
	local breakdown = {}
	local total = 0

	local target = target_override or self:getTargetScore()
	local base = math.max(5, math.floor(target / 8))
	table.insert(breakdown, { label = "Round Reward", amount = base })
	total = total + base

	if score and score >= target * 2 then
		local bonus = math.floor(score / 10)
		table.insert(breakdown, { label = "Overkill Bonus (2x+)", amount = bonus })
		total = total + bonus
	end

	if self.rerolls_remaining > 0 then
		table.insert(breakdown, {
			label = "Unused Rerolls (" .. self.rerolls_remaining .. ")",
			amount = self.rerolls_remaining,
		})
		total = total + self.rerolls_remaining
	end

	local interest = math.min(self.interest_cap or 5, math.floor(self.currency / 5))
	if interest > 0 then
		table.insert(breakdown, { label = "Interest (1 per $5)", amount = interest })
		total = total + interest
	end

	self.currency = self.currency + total
	return total, breakdown
end

function Player:applyLimitBreak()
	self.limit_break_count = self.limit_break_count + 1
	local previous_max_dice = self.max_dice or self.active_dice_slots or 5
	local previous_active_slots = self.active_dice_slots or previous_max_dice
	for _, hand in ipairs(self.hands) do
		hand.max_upgrade = hand.max_upgrade + 5
	end
	for _, die in ipairs(self.dice_pool) do
		die.max_upgrade = die.max_upgrade + 2
	end
	for _, die in ipairs(self.dice_bench or {}) do
		die.max_upgrade = die.max_upgrade + 2
	end
	self.max_dice = previous_max_dice + 2
	self.active_dice_slots = previous_active_slots + 2
	self.dice_bench_slots = (self.dice_bench_slots or 0) + 1
	self.interest_cap = self.interest_cap + 3
end

function Player:isBossRound()
	return self.round % 4 == 0
end

return Player
