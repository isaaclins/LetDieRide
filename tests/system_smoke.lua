package.path = "./?.lua;./?/init.lua;" .. package.path

love = love or {}
love.timer = love.timer or { getTime = function() return 0 end }
love.math = love.math or {}
love.math.newRandomGenerator = love.math.newRandomGenerator or function(seed)
	local state = seed or 1
	local generator = {}
	function generator:setSeed(next_seed)
		state = next_seed or 1
		math.randomseed(state)
	end
	function generator:random(a, b)
		if a and b then
			return math.random(a, b)
		elseif a then
			return math.random(a)
		end
		return math.random()
	end
	function generator:getState()
		return tostring(state)
	end
	function generator:setState(next_state)
		state = tonumber(next_state) or state
		math.randomseed(state)
	end
	generator:setSeed(state)
	return generator
end

local Player = require("objects/player")
local Die = require("objects/die")
local Shop = require("objects/shop")
local ScoreContext = require("functions/score_context")
local RoundScoring = require("functions/round_scoring")
local RNG = require("functions/rng")
local SaveLoad = require("functions/saveload")
local ShopState = require("states/shop_state")
local createBoosts = require("content/boosts")
local createBosses = require("content/bosses")
local createDiceTypes = require("content/dice_types")
local createHands = require("content/hands")
local createItems = require("content/items")
local createStickers = require("content/stickers")

local function assertEqual(actual, expected, label)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)), 2)
	end
end

local function assertTrue(value, label)
	if not value then
		error(label or "assertion failed", 2)
	end
end

local function findByName(list, name)
	for _, entry in ipairs(list) do
		if entry.name == name then
			return entry
		end
	end
	error("missing content: " .. tostring(name), 2)
end

local function sourceByLabel(context, label)
	for _, source in ipairs(context.score_mult_sources or {}) do
		if source.label == label then
			return source
		end
	end
	return nil
end

local function bonusSourceByLabel(context, label)
	for _, source in ipairs(context.bonus_sources or {}) do
		if source.label == label then
			return source
		end
	end
	return nil
end

local items = createItems()
local boosts = createBoosts()
local stickers = createStickers()
local bosses = createBosses()

local function testBoostUseAndLimit()
	local player = Player:new()
	player:resetRoundFlags()
	player:addBoost(findByName(boosts, "Free Spin"):clone())
	player:addBoost(findByName(boosts, "Emergency Toss"):clone())

	local ok = player:useBoost(1, { player = player, phase = "boost_use" })
	assertTrue(ok, "free spin should be usable")
	assertEqual(#player.boosts, 1, "used boost should leave tray")
	assertEqual(player.round_flags.free_spin, true, "free spin should arm a free reroll")

	local ok2 = player:useBoost(1, { player = player, phase = "boost_use" })
	assertEqual(ok2, false, "default boost limit should block second boost")

	local rig = findByName(items, "Boost Rig"):clone()
	player:addItem(rig)
	player:startNewRound()
	assertEqual(player:getBoostUseLimit(), 2, "boost rig should add a second boost use")

	local scorer = Player:new()
	scorer:resetRoundFlags()
	scorer.rerolls_remaining = 3
	scorer:addBoost(findByName(boosts, "Cash Out"):clone())
	local used = scorer:useBoost(1, { player = scorer, phase = "boost_use" })
	assertTrue(used, "cash out should be usable with rerolls")
	local context = ScoreContext.new(scorer, {})
	scorer:applyBoosts(context)
	local cash_source = bonusSourceByLabel(context, "Cash Out")
	assertTrue(cash_source and cash_source.amount == 60, "cash out should label its bonus")
end

local function testRelicSourcesAndActiveOnlyEffects()
	local calm = findByName(items, "Calm Core"):clone()
	local last = findByName(items, "Last Chance"):clone()
	local player = Player:new()
	player.round_flags = { rerolls_spent_this_round = 0 }
	player.rerolls_remaining = 1
	player.relic_shelf = { calm }
	player.relic_loadout = {}
	player.items = player.relic_loadout

	local inactive_context = ScoreContext.new(player, {})
	player:applyItems(inactive_context)
	assertEqual(inactive_context.score_mult, 1, "inactive relic should not affect score")

	player.relic_loadout = { calm }
	player.items = player.relic_loadout
	local calm_context = ScoreContext.new(player, {})
	player:applyItems(calm_context)
	assertTrue(sourceByLabel(calm_context, "Calm Core"), "calm core source should be labeled")

	player.relic_loadout = { last }
	player.items = player.relic_loadout
	player.rerolls_remaining = 0
	local last_context = ScoreContext.new(player, {})
	player:applyItems(last_context)
	assertTrue(sourceByLabel(last_context, "Last Chance"), "last chance source should be labeled")
end

local function testSaveRoundTripAndMigration()
	local player = Player:new()
	player.hands = createHands()
	player:initializeHandPlaybook("all")
	player.hand_slots = 2
	player:setActiveHandNames({ "High Roll", "Pair" })
	player:getHandByName("Pair"):setBranch("greedy")
	player.relic_slots = 3
	player.boost_slots = 2
	player.active_dice_slots = 2
	player.dice_bench_slots = 2
	player.dice_pool = {
		Die:new({ name = "Normal Die", die_type = "Normal" }),
		Die:new({ name = "Normal Die", die_type = "Normal" }),
	}
	local bench_die = Die:new({ name = "Bench Die", die_type = "Normal", value = 6 })
	local sticker_ok = bench_die:addSticker(findByName(stickers, "Odd Todd"):clone(), 1)
	assertTrue(sticker_ok, "bench test die should accept a sticker")
	player.dice_bench = { bench_die }
	player:addItem(findByName(items, "Calm Core"):clone())
	player:addBoost(findByName(boosts, "Momentum Boost"):clone())

	local data = SaveLoad.buildSaveData("round", player, "seed-state", "The Lockdown", {
		suppress_abilities = true,
		round_target = 123,
		boss_locked_dice = { player.dice_pool[2] },
	}, nil, {
		sub_state = "scoring",
		round_score = 180,
		round_target = 123,
		currency_earned = 18,
	})
	assertEqual(data.version, 9, "save version should be bumped")
	assertEqual(data.hand_slots, 2, "save should include hand slots")
	assertEqual(data.active_hand_names[1], "High Roll", "save should include active hand names")
	assertEqual(data.active_hand_names[2], "Pair", "save should include multiple active hand names")
	assertEqual(data.active_dice_slots, 2, "save should include active dice slots")
	assertEqual(data.dice_bench_slots, 2, "save should include bench slots")
	assertEqual(#data.dice_bench, 1, "save should include bench dice")
	assertEqual(data.relic_shelf_names[1], "Calm Core", "save should include relic shelf")
	assertEqual(data.boosts[1].id, "momentum_boost", "save should include boost id")
	assertEqual(data.boss_context.suppress_abilities, true, "save should include boss flags")
	assertEqual(data.boss_context.round_target, 123, "save should include locked round target")
	assertEqual(data.boss_context.boss_locked_indices[1], 2, "save should serialize boss-locked dice")
	assertEqual(data.round_state.sub_state, "scoring", "save should include round sub-state")
	assertEqual(data.round_state.currency_earned, 18, "save should include paid result state")

	local restored = SaveLoad.restorePlayer(data, Player, Die, createDiceTypes, createItems, createHands, createBoosts)
	assertEqual(#restored.relic_shelf, 1, "restore should rebuild relic shelf")
	assertEqual(restored.relic_loadout[1].name, "Calm Core", "restore should rebuild active relic")
	assertEqual(restored.boosts[1].name, "Momentum Boost", "restore should rebuild boost")
	assertEqual(restored.active_dice_slots, 2, "restore should keep active slots")
	assertEqual(restored.dice_bench_slots, 2, "restore should keep bench slots")
	assertEqual(#restored.dice_bench, 1, "restore should rebuild bench dice")
	assertTrue(restored.dice_bench[1]:hasSticker("odd_todd"), "restore should keep bench die stickers")
	assertEqual(restored.hand_slots, 2, "restore should keep hand slots")
	assertEqual(restored.active_hand_names[1], "High Roll", "restore should keep active hand 1")
	assertEqual(restored.active_hand_names[2], "Pair", "restore should keep active hand 2")
	assertEqual(restored:getHandByName("Pair").branch_id, "greedy", "restore should keep hand branch")

	local shop_data = SaveLoad.buildSaveData("shop", player, "seed-state", nil, nil, {
		route = "training",
		route_board_open = false,
	})
	assertEqual(shop_data.shop_state.route, "training", "save should include selected shop route")
	assertEqual(shop_data.shop_state.route_board_open, false, "save should include route board state")

	local old_data = {
		version = 3,
		round = 2,
		currency = 0,
		dice_pool = {},
		hands = {},
		item_names = { "Lucky Penny", "High Roller" },
		item_states = {
			{ name = "Lucky Penny", triggered_this_round = false },
			{ name = "High Roller", triggered_this_round = true },
		},
	}
	local migrated = SaveLoad.restorePlayer(old_data, Player, Die, createDiceTypes, createItems, createHands, createBoosts)
	assertEqual(#migrated.relic_shelf, 2, "old item_names should migrate into relic shelf")
	assertEqual(#migrated.relic_loadout, 2, "old item_names should remain equipped")
	assertEqual(migrated.items, migrated.relic_loadout, "legacy items alias should point at relic loadout")
	assertEqual(#migrated.active_hand_names, #migrated.hands, "old saves should migrate all hands active")
end

local function testCurrencyUsesLockedTarget()
	local player = Player:new()
	player.currency = 0
	player.rerolls_remaining = 0

	local earned, breakdown = player:earnCurrency(220, 110)
	assertEqual(breakdown[1].amount, 13, "round reward should use locked target override")
	assertEqual(earned, 35, "total payout should use locked target override")
end

local function testDiceBenchLoadoutFlow()
	local player = Player:new()
	player.hands = createHands()
	player.active_dice_slots = 2
	player.dice_bench_slots = 3
	local plain = Die:new({ name = "Plain", die_type = "Normal", value = 2 })
	local stickered = Die:new({ name = "Stickered", die_type = "Normal", value = 1 })
	assertTrue(stickered:addSticker(findByName(stickers, "Odd Todd"):clone(), 1), "stickered die should accept odd todd")
	player.dice_pool = { plain, stickered }
	player.dice_bench = {}

	local ok, msg = player:benchDie(2)
	assertTrue(ok, "benchDie should move an active die")
	assertEqual(msg, "Die benched", "benchDie should return a useful message")
	assertEqual(#player.dice_pool, 1, "benchDie should remove from active dice")
	assertEqual(#player.dice_bench, 1, "benchDie should add to bench")
	assertTrue(player.dice_bench[1]:hasSticker("odd_todd"), "benchDie should keep stickers attached")

	local result = RoundScoring.compute(player, { log_label = "bench_test" })
	assertEqual(result.combo[1].hand.name, "High Roll", "bench dice should not create scored pairs")
	assertEqual(result.mult_bonus, 0, "bench stickers should not apply while inactive")

	local replacement = Die:new({ name = "Replacement", die_type = "Normal", value = 6 })
	local replaced, benched = player:replaceDie(1, replacement)
	assertTrue(replaced, "replaceDie should replace an active die")
	assertTrue(benched, "replaceDie should bench the old active die when there is room")
	assertEqual(player.dice_pool[1].name, "Replacement", "replacement should become active")
	assertEqual(#player.dice_bench, 2, "replacement should preserve old die on bench")

	local restored, unbench_msg = player:unbenchDie(1)
	assertTrue(restored, "unbenchDie should move bench die active when space exists")
	assertEqual(unbench_msg, "Die active", "unbenchDie should return a useful message")
	assertEqual(#player.dice_pool, 2, "unbenchDie should fill active row")
	assertTrue(player.dice_pool[2]:hasSticker("odd_todd"), "unbenchDie should keep stickers attached")
end

local function testAbilityAdjustedValuesAreScored()
	local dice_types = createDiceTypes()
	local normal = findByName(dice_types, "Normal Die"):clone()
	local echo = findByName(dice_types, "Echo Die"):clone()
	normal.value = 6
	echo.value = 1

	local player = Player:new()
	player.dice_pool = { normal, echo }
	player.hands = createHands()
	player.round_flags = { rerolls_spent_this_round = 0, boosts_used_this_round = 0 }

	RNG.setSeed("ECHO-PURITY")
	local rng_state = RNG.getState()
	local preview = RoundScoring.compute(player, { log_label = "echo_purity", collect_ability_results = true })
	assertEqual(echo.value, 1, "score computation should not mutate echo dice")
	assertEqual(RNG.getState(), rng_state, "score computation should not consume RNG for echo dice")
	assertTrue(preview.combo[1] and preview.combo[1].hand.name == "High Roll", "unresolved echo should score visible values only")

	echo.value = 6
	local result = RoundScoring.compute(player, { log_label = "test", collect_ability_results = true })
	assertTrue(result.combo[1] and result.combo[1].hand.name == "Pair", "post-roll echo values should score as a pair")
end

local function testHandPlaybookActiveOnlyScoring()
	local player = Player:new()
	player.hands = createHands()
	player:initializeHandPlaybook("all")
	player.hand_slots = 1
	player:setActiveHandNames({ "High Roll" })
	player.dice_pool = {
		Die:new({ name = "Normal Die", die_type = "Normal", value = 3 }),
		Die:new({ name = "Normal Die", die_type = "Normal", value = 3 }),
	}
	player.round_flags = { rerolls_spent_this_round = 0, boosts_used_this_round = 0 }

	local high_only = RoundScoring.compute(player, { log_label = "hand_playbook_high" })
	assertEqual(high_only.combo[1].hand.name, "High Roll", "inactive pair should not score")

	player:setActiveHandNames({ "Pair" })
	local pair_only = RoundScoring.compute(player, { log_label = "hand_playbook_pair" })
	assertEqual(pair_only.combo[1].hand.name, "Pair", "active pair should score")

	player:setActiveHandNames({ "High Roll" })
	local ok = player:cycleHandSlot(1)
	assertTrue(ok, "cycleHandSlot should find another known hand")
	assertEqual(player.active_hand_names[1], "Pair", "cycleHandSlot should move to the next known hand")
end

local function testHandBranchShapesScoring()
	local player = Player:new()
	player.hands = createHands()
	player:initializeHandPlaybook("all")
	player.hand_slots = 1
	player:setActiveHandNames({ "Pair" })
	player.dice_pool = {
		Die:new({ name = "Normal Die", die_type = "Normal", value = 3 }),
		Die:new({ name = "Normal Die", die_type = "Normal", value = 3 }),
	}
	player.round_flags = { rerolls_spent_this_round = 0, boosts_used_this_round = 0 }

	local pair = player:getHandByName("Pair")
	pair:setBranch(nil)
	local core = RoundScoring.compute(player, { log_label = "branch_core" })
	pair:setBranch("greedy")
	local greedy = RoundScoring.compute(player, { log_label = "branch_greedy" })

	assertTrue(greedy.score > core.score, "greedy branch should change pair scoring")
	assertEqual(pair:getBranchLabel(), "Greedy", "branch label should describe selected branch")

	local ok, msg = player:cycleHandBranch("Pair")
	assertTrue(ok, "cycleHandBranch should change a known hand")
	assertEqual(msg, "Core branch", "cycleHandBranch should wrap back to core from greedy")
end

local function testBossRulesRespectBench()
	local collector = findByName(bosses, "The Collector")
	assertTrue(collector.bench_rule and collector.bench_rule:find("bench"), "bosses should explain their bench rule")

	local player = Player:new()
	player.dice_pool = {
		Die:new({ name = "Rare Active", die_type = "Normal", value = 6 }),
	}
	player.dice_bench = {
		Die:new({ name = "Rare Bench", die_type = "Normal", value = 6 }),
	}

	local context = { player = player }
	collector:applyModifier(context)
	collector:revertModifier(context)

	assertEqual(#player.dice_bench, 1, "collector should not remove bench dice")
	assertEqual(player.dice_bench[1].name, "Rare Bench", "collector should leave bench die identity intact")
	assertEqual(player.dice_pool[1].name, "Normal Die", "collector should replace the active die")
end

local function testShopRoutePurchasePaths()
	local dice_types = createDiceTypes()
	local player = Player:new()
	player.hands = createHands()
	player:initializeHandPlaybook("all")
	player.currency = 999
	player.free_choice_used = true
	player.dice_pool = {
		Die:new({ name = "Normal Die", die_type = "Normal", value = 2 }),
	}
	player.dice_bench = {}

	local dice_shop = Shop:new()
	dice_shop.free_choice_used = true
	dice_shop.dice_inventory = {
		{ die = findByName(dice_types, "Heavy Die"):clone(), cost = 1 },
	}
	local die_ok = dice_shop:buyDie(player, 1, { zone = "active", index = 1 })
	assertTrue(die_ok, "dice route should replace a die")
	assertEqual(player.dice_pool[1].name, "Heavy Die", "dice route should install purchased die")

	local sticker_shop = Shop:new()
	sticker_shop.items_inventory = {
		{
			kind = "sticker",
			data = findByName(stickers, "Odd Todd"):clone(),
			name = "Odd Todd",
			cost = 1,
		},
	}
	local sticker_ok = sticker_shop:buySticker(player, 1, { zone = "active", index = 1 })
	assertTrue(sticker_ok, "sticker route should apply a sticker")
	assertTrue(player.dice_pool[1]:hasSticker("odd_todd"), "sticker route should mutate target die")

	local boost_shop = Shop:new()
	boost_shop.items_inventory = {
		{
			kind = "boost",
			data = findByName(boosts, "Free Spin"):clone(),
			name = "Free Spin",
			cost = 1,
		},
	}
	local boost_ok = boost_shop:buyItem(player, 1)
	assertTrue(boost_ok, "boost route should add a boost")
	assertEqual(player.boosts[1].name, "Free Spin", "boost route should fill boost tray")

	local relic_shop = Shop:new()
	relic_shop.items_inventory = {
		{
			kind = "item",
			data = findByName(items, "Calm Core"):clone(),
			name = "Calm Core",
			cost = 1,
		},
	}
	local relic_ok = relic_shop:buyItem(player, 1)
	assertTrue(relic_ok, "relic route should add a relic")
	assertEqual(player.relic_shelf[1].name, "Calm Core", "relic route should add to shelf")

	local training_shop = Shop:new()
	local pair = player:getHandByName("Pair")
	training_shop.free_choice_used = true
	training_shop.hand_upgrades = {
		{ hand = pair, cost = pair:getUpgradeCost() },
	}
	local train_ok = training_shop:buyHandUpgrade(player, 1, 1)
	assertTrue(train_ok, "training route should upgrade a hand")
	assertEqual(pair.upgrade_level, 1, "training route should increase upgrade level")
end

local function testShopStateOfferRoundTrip()
	local player = Player:new()
	player.hands = createHands()
	player:initializeHandPlaybook("all")
	player.currency = 100
	player.dice_pool = {
		Die:new({ name = "Normal Die", die_type = "Normal", value = 2 }),
		Die:new({ name = "Normal Die", die_type = "Normal", value = 3 }),
	}
	player.dice_bench = {}

	RNG.setSeed("SHOP-OFFERS-A")
	ShopState:init(player, createDiceTypes(), createItems(), createStickers(), createBoosts())
	ShopState:setRoute("training")
	local saved = ShopState:getSaveState()
	assertTrue(saved.offers and #saved.offers.dice > 0, "shop save should include dice offers")
	assertTrue(#saved.offers.items > 0, "shop save should include item route offers")
	assertTrue(#saved.offers.hands > 0, "shop save should include training offers")

	RNG.setSeed("SHOP-OFFERS-B")
	ShopState:init(player, createDiceTypes(), createItems(), createStickers(), createBoosts())
	ShopState:restoreSaveState(saved)
	local restored = ShopState:getSaveState()

	assertEqual(restored.route, "training", "shop restore should keep selected route")
	assertEqual(restored.route_board_open, false, "shop restore should keep route board substate")
	assertEqual(#restored.offers.dice, #saved.offers.dice, "shop restore should keep dice offer count")
	assertEqual(#restored.offers.items, #saved.offers.items, "shop restore should keep item offer count")
	assertEqual(#restored.offers.hands, #saved.offers.hands, "shop restore should keep hand offer count")
	for i, offer in ipairs(saved.offers.dice) do
		assertEqual(restored.offers.dice[i].name, offer.name, "shop restore should keep dice offer name")
	end
	for i, offer in ipairs(saved.offers.items) do
		assertEqual(restored.offers.items[i].kind, offer.kind, "shop restore should keep item offer kind")
		assertEqual(restored.offers.items[i].name, offer.name, "shop restore should keep item offer name")
	end
	for i, offer in ipairs(saved.offers.hands) do
		assertEqual(restored.offers.hands[i].name, offer.name, "shop restore should keep training offer name")
	end
end

testBoostUseAndLimit()
testRelicSourcesAndActiveOnlyEffects()
testSaveRoundTripAndMigration()
testCurrencyUsesLockedTarget()
testAbilityAdjustedValuesAreScored()
testDiceBenchLoadoutFlow()
testHandPlaybookActiveOnlyScoring()
testHandBranchShapesScoring()
testBossRulesRespectBench()
testShopRoutePurchasePaths()
testShopStateOfferRoundTrip()

print("system smoke tests passed")
