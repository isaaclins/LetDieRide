local Scoring = require("functions/scoring")
local StickerEffects = require("functions/sticker_effects")
local ScoreContext = require("functions/score_context")
local Verbose = require("functions/verbose")

local RoundScoring = {}

local function formatDiceValues(player)
	local values = player:getDiceValues()
	return values, "[" .. table.concat(values, ",") .. "]"
end

local function collectMatchedCounts(combo)
	local matched_counts = {}
	for _, entry in ipairs(combo or {}) do
		for _, v in ipairs(entry.matched or {}) do
			matched_counts[v] = (matched_counts[v] or 0) + 1
		end
	end
	return matched_counts
end

local function triggerDiceAbilities(player, context, boss_context, collect_results)
	local ability_results = {}
	if boss_context and boss_context.suppress_abilities then
		return ability_results
	end

	local ability_counts = {}
	local ability_order = {}
	for _, die in ipairs(player.dice_pool) do
		if die.ability and die.die_type ~= "echo" and die.die_type ~= "glass" then
			local result = die:triggerAbility(context)
			if collect_results and result then
				local key = die.name .. ": " .. result
				if not ability_counts[key] then
					ability_counts[key] = 0
					table.insert(ability_order, key)
				end
				ability_counts[key] = ability_counts[key] + 1
			end
		end
	end
	for _, key in ipairs(ability_order) do
		if ability_counts[key] > 1 then
			table.insert(ability_results, key .. " x" .. ability_counts[key])
		else
			table.insert(ability_results, key)
		end
	end
	return ability_results
end

local function applyGlassMultipliers(player, context, combo, boss_context, ability_results)
	if boss_context and boss_context.suppress_abilities then
		return
	end

	local matched_counts = collectMatchedCounts(combo)
	local glass_scored = 0
	for _, die in ipairs(player.dice_pool) do
		if die.die_type == "glass" and (matched_counts[die.value] or 0) > 0 then
			ScoreContext.addScoreMult(context, "Glass Die", 1.5)
			matched_counts[die.value] = matched_counts[die.value] - 1
			glass_scored = glass_scored + 1
		end
	end
	if ability_results and glass_scored > 0 then
		table.insert(ability_results, "Glass Die: x1.5" .. (glass_scored > 1 and (" x" .. glass_scored) or ""))
	end
end

function RoundScoring.compute(player, opts)
	opts = opts or {}
	local log_label = opts.log_label or "score"
	local boss_context = opts.boss_context

	local values, formatted_values = formatDiceValues(player)
	Verbose.log(log_label, "values=" .. formatted_values)

	local context = ScoreContext.new(player, player.dice_pool)
	StickerEffects.dispatchForPlayer("onPreScore", player, context)
	Verbose.logf(
		log_label,
		"after stickers bonus=%s mult_bonus=%s score_mult=%s",
		tostring(context.bonus),
		tostring(context.mult_bonus),
		tostring(context.score_mult)
	)

	local chaos_status = StickerEffects.getGuardStatus()
	player.chaos_pressure = chaos_status.chaos_score or 0

	local ability_results = triggerDiceAbilities(player, context, boss_context, opts.collect_ability_results)
	values, formatted_values = formatDiceValues(player)
	Verbose.log(log_label, "post-ability values=" .. formatted_values)

	local saved_triggers = nil
	if opts.preserve_item_triggers and player.getItemTriggerSnapshot then
		saved_triggers = player:getItemTriggerSnapshot()
	end
	player:applyItems(context)
	if saved_triggers and player.restoreItemTriggerSnapshot then
		player:restoreItemTriggerSnapshot(saved_triggers)
	end
	player:applyBoosts(context)
	Verbose.logf(
		log_label,
		"after items bonus=%s mult_bonus=%s score_mult=%s",
		tostring(context.bonus),
		tostring(context.mult_bonus),
		tostring(context.score_mult)
	)

	local scoring_hands = player.getActiveHands and player:getActiveHands() or player.hands
	local combo, hand_total = Scoring.findOptimalCombination(values, scoring_hands)
	if #combo > 0 then
		local labels = {}
		for _, entry in ipairs(combo) do
			labels[#labels + 1] = Scoring.comboEntryName(entry) .. "=" .. tostring(entry.score)
		end
		Verbose.log(log_label, "combo " .. table.concat(labels, " + "))
	end

	applyGlassMultipliers(player, context, combo, boss_context, ability_results)
	ScoreContext.normalizeSources(context, "Score mult")

	local bonus = context.bonus or 0
	local mult_bonus = context.mult_bonus or 0
	local score_mult = context.score_mult or 1
	local score = hand_total + bonus
	if mult_bonus > 0 then
		score = math.floor(score * (1 + mult_bonus))
	end
	if score_mult > 1 then
		score = math.floor(score * score_mult)
	end

	Verbose.logf(
		log_label,
		"final score=floor((%s + %s) * (1+%s) * %s) => %s",
		tostring(hand_total),
		tostring(bonus),
		tostring(mult_bonus),
		tostring(score_mult),
		tostring(score)
	)

	return {
		score = score,
		combo = combo,
		hand_total = hand_total,
		bonus = bonus,
		bonus_sources = ScoreContext.copyBonusSources(context),
		mult_bonus = mult_bonus,
		score_mult = score_mult,
		score_mult_sources = ScoreContext.copySources(context),
		ability_results = ability_results,
		chaos_status = chaos_status,
		context = context,
	}
end

return RoundScoring
