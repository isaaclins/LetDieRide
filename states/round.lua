local UI = require("functions/ui")
local Scoring = require("functions/scoring")
local Fonts = require("functions/fonts")
local Tween = require("functions/tween")
local Particles = require("functions/particles")
local Toast = require("functions/toast")
local Settings = require("functions/settings")
local Verbose = require("functions/verbose")
local Tutorial = require("states/tutorial")
local CoinAnim = require("functions/coin_anim")
local StickerEffects = require("functions/sticker_effects")
local ScoreContext = require("functions/score_context")
local RoundScoring = require("functions/round_scoring")

local Round = {}

local sort_modes = {
	{ key = "default", label = "Default" },
	{ key = "value_asc", label = "Val 1-6" },
	{ key = "value_desc", label = "Val 6-1" },
	{ key = "type", label = "Type" },
	{ key = "even_first", label = "Even 1st" },
	{ key = "odd_first", label = "Odd 1st" },
}

local hand_colors = {
	{ 1.00, 0.40, 0.70, 1 }, -- hot pink (avoids all die glows)
	{ 1.00, 0.65, 0.40, 1 }, -- warm peach
	{ 0.30, 0.95, 0.75, 1 }, -- aquamarine
	{ 0.75, 0.55, 1.00, 1 }, -- lavender
	{ 0.85, 1.00, 0.35, 1 }, -- lime
}

local sub_state = "pre_roll"
local pre_roll_timer = 0
local score_display_timer = 0
local round_score = 0
local round_target = 0
local round_combo = {}
local round_hand_total = 0
local round_bonus = 0
local round_bonus_sources = {}
local round_mult_bonus = 0
local round_score_mult = 1
local round_score_mult_sources = {}
local currency_earned = 0
local currency_breakdown = {}
local wild_selecting = false
local wild_die_index = nil
local bulk_wild_selecting = false
local boss_context = nil
local dice_ability_results = {}
local preview_combo = {}
local preview_score = 0
local preview_bonus = 0
local preview_bonus_sources = {}
local preview_mult_bonus = 0
local preview_score_mult = 1
local preview_score_mult_sources = {}
local selected_die_index = nil
local tooltip_visible = true
local last_input_keyboard = false
local last_mouse_x, last_mouse_y = 0, 0
local chaos_status = { aborted = false, trigger_count = 0, chaos_score = 0 }

local die_anims = {}
local pre_roll_anim = { scale = 0, alpha = 0, target_count = 0 }
local score_panel_anim = { alpha = 0, scale = 0.8 }
local preview_panel_anim = { x_off = -240, alpha = 0 }
local hand_ref_anim = { x_off = 240, alpha = 0 }
local scoring_shake = { x = 0, y = 0, intensity = 0 }
local score_countup = { value = 0 }
local shown_preview = false
local shown_hand_ref = false

local die_colors_map = {
	black = UI.colors.die_black,
	blue = UI.colors.die_blue,
	green = UI.colors.die_green,
	red = UI.colors.die_red,
}

local function resetDieAnims(player)
	die_anims = {}
	for i = 1, #player.dice_pool do
		die_anims[i] = {
			hover_scale = 1,
			y_off = 0,
			lock_flash = 0,
			lock_click = 0,
			lock_click_mode = 0,
			unlock_twist = 0,
			close_twist = 0,
			bounce = 0,
			pop_scale = 1,
			echo_flash = 0,
		}
	end
end

local function getKeybind(action)
	return Settings.get("keybind_" .. action)
end

local function isKey(key, action)
	return key == getKeybind(action)
end

local function getRoundTarget(player)
	if round_target and round_target > 0 then
		return round_target
	end
	return player:getTargetScore()
end

local function getHandColor(index)
	return hand_colors[((index - 1) % #hand_colors) + 1]
end

local function buildDieHandMap(combo, dice_pool)
	local die_hand_index = {}
	local used = {}
	for ci, entry in ipairs(combo) do
		local match_counts = {}
		for _, v in ipairs(entry.matched) do
			match_counts[v] = (match_counts[v] or 0) + 1
		end
		for i, die in ipairs(dice_pool) do
			if not used[i] then
				local v = die.value
				if match_counts[v] and match_counts[v] > 0 then
					die_hand_index[i] = ci
					used[i] = true
					match_counts[v] = match_counts[v] - 1
				end
			end
		end
	end
	return die_hand_index
end

local function getActiveHandNames(combo)
	local names = {}
	for _, entry in ipairs(combo) do
		names[entry.hand.name] = true
	end
	return names
end

local function getStickerSummary(die)
	local entries = {}
	local total_stacks = 0
	for id, st in pairs(die.stickers or {}) do
		local stacks = st.stacks or 0
		if stacks > 0 then
			total_stacks = total_stacks + stacks
			local label = st.name or id
			table.insert(entries, label .. " x" .. stacks)
		end
	end
	table.sort(entries)
	return entries, total_stacks
end

local function formatDiceState(dice_pool)
	local parts = {}
	for i, die in ipairs(dice_pool or {}) do
		parts[#parts + 1] = string.format(
			"#%d:%s=%d%s",
			i,
			tostring(die.name),
			tonumber(die.value) or -1,
			die.locked and "(L)" or ""
		)
	end
	return table.concat(parts, " | ")
end

local function restoreBossContext(player, saved_context)
	local context = { player = player }
	if not saved_context then
		return context
	end
	context.invert_dice = saved_context.invert_dice or false
	context.suppress_abilities = saved_context.suppress_abilities or false
	context.collector_active = saved_context.collector_active or false
	context.miser_active = saved_context.miser_active or false
	context.round_target = tonumber(saved_context.round_target)
	context.boss_locked_dice = {}
	for _, idx in ipairs(saved_context.boss_locked_indices or {}) do
		local die = player.dice_pool and player.dice_pool[idx]
		if die then
			table.insert(context.boss_locked_dice, die)
		end
	end
	if #context.boss_locked_dice == 0 then
		context.boss_locked_dice = nil
	end
	return context
end

local function copyArray(list)
	local out = {}
	for i, value in ipairs(list or {}) do
		out[i] = value
	end
	return out
end

local function copySourceList(list)
	local out = {}
	for i, source in ipairs(list or {}) do
		out[i] = {
			label = source.label,
			amount = source.amount,
			factor = source.factor,
			count = source.count,
		}
	end
	return out
end

local function copyCurrencyBreakdown(list)
	local out = {}
	for i, entry in ipairs(list or {}) do
		out[i] = {
			label = entry.label,
			amount = entry.amount,
		}
	end
	return out
end

local function serializeCombo(combo)
	local out = {}
	for i, entry in ipairs(combo or {}) do
		out[i] = {
			hand_name = entry.hand and entry.hand.name,
			is_x_of_a_kind = entry.hand and entry.hand.is_x_of_a_kind or false,
			matched = copyArray(entry.matched),
			score = entry.score or 0,
		}
	end
	return out
end

local function restoreCombo(player, saved_combo)
	local out = {}
	for i, entry in ipairs(saved_combo or {}) do
		local hand = nil
		if entry.hand_name and player and player.getHandByName then
			hand = player:getHandByName(entry.hand_name)
		end
		if not hand then
			hand = {
				name = entry.hand_name or "Saved hand",
				is_x_of_a_kind = entry.is_x_of_a_kind or false,
			}
		end
		out[i] = {
			hand = hand,
			matched = copyArray(entry.matched),
			score = entry.score or 0,
		}
	end
	return out
end

local function normalizeSavedSubState(value)
	if value == "pre_roll" or value == "choosing" or value == "scoring" then
		return value
	end
	return "choosing"
end

local function restoreRoundSaveState(player, saved_state)
	if type(saved_state) ~= "table" then
		return
	end

	sub_state = normalizeSavedSubState(saved_state.sub_state)
	pre_roll_timer = math.max(0, tonumber(saved_state.pre_roll_timer) or 0)
	score_display_timer = math.max(0, tonumber(saved_state.score_display_timer) or 0)
	round_score = tonumber(saved_state.round_score) or round_score or 0
	round_target = tonumber(saved_state.round_target) or round_target or getRoundTarget(player)
	round_combo = restoreCombo(player, saved_state.round_combo)
	round_hand_total = tonumber(saved_state.round_hand_total) or 0
	round_bonus = tonumber(saved_state.round_bonus) or 0
	round_bonus_sources = copySourceList(saved_state.round_bonus_sources)
	round_mult_bonus = tonumber(saved_state.round_mult_bonus) or 0
	round_score_mult = tonumber(saved_state.round_score_mult) or 1
	round_score_mult_sources = copySourceList(saved_state.round_score_mult_sources)
	currency_earned = tonumber(saved_state.currency_earned) or 0
	currency_breakdown = copyCurrencyBreakdown(saved_state.currency_breakdown)
	dice_ability_results = copyArray(saved_state.dice_ability_results)
	if boss_context then
		boss_context.round_target = round_target
	end
end

function Round:init(player, boss, opts)
	opts = opts or {}
	local resume = opts.resume == true
	local saved_round_state = resume and opts.round_state or nil
	sub_state = resume and normalizeSavedSubState(saved_round_state and saved_round_state.sub_state) or "pre_roll"
	pre_roll_timer = resume and 0 or 1.2
	score_display_timer = 0
	round_score = 0
	round_target = 0
	round_combo = {}
	round_hand_total = 0
	round_bonus = 0
	round_bonus_sources = {}
	round_mult_bonus = 0
	round_score_mult = 1
	round_score_mult_sources = {}
	currency_earned = 0
	currency_breakdown = {}
	wild_selecting = false
	wild_die_index = nil
	bulk_wild_selecting = false
	dice_ability_results = {}
	preview_combo = {}
	preview_score = 0
	preview_bonus = 0
	preview_bonus_sources = {}
	preview_mult_bonus = 0
	preview_score_mult = 1
	preview_score_mult_sources = {}
	shown_preview = false
	shown_hand_ref = false
	selected_die_index = nil
	last_input_keyboard = false

	if resume then
		boss_context = restoreBossContext(player, opts.boss_context)
	else
		player:startNewRound()

		boss_context = { player = player }
		if boss then
			boss:applyModifier(boss_context)
		end
	end

	chaos_status = StickerEffects.getGuardStatus()
	player.chaos_pressure = chaos_status.chaos_score or 0
	round_target = (boss_context and boss_context.round_target) or player:getTargetScore()
	if boss_context then
		boss_context.round_target = round_target
	end
	if player.sticker_instant_death then
		sub_state = "scoring"
		round_score = 0
		round_combo = {}
		currency_breakdown = {}
		dice_ability_results = { "Cursed fate triggered: " .. (player.sticker_death_reason or "sticker") }
		score_display_timer = 2.5
	end
	if resume and saved_round_state then
		restoreRoundSaveState(player, saved_round_state)
	end

	resetDieAnims(player)

	pre_roll_anim = { scale = 2.0, alpha = 0, target_count = 0 }
	Tween.to(pre_roll_anim, 0.5, { scale = 1.0, alpha = 1 }, "outElastic")

	score_panel_anim = { alpha = 0, scale = 0.8 }
	preview_panel_anim = { x_off = -240, alpha = 0 }
	hand_ref_anim = { x_off = 240, alpha = 0 }
	scoring_shake = { x = 0, y = 0, intensity = 0 }
	score_countup = { value = 0 }
	if resume and sub_state == "choosing" then
		self:updatePreview(player)
		self:slideInPanels()
	end
end

function Round:update(dt, player)
	if scoring_shake.intensity > 0 then
		scoring_shake.intensity = scoring_shake.intensity * (1 - dt * 8)
		scoring_shake.x = (math.random() - 0.5) * scoring_shake.intensity * 2
		scoring_shake.y = (math.random() - 0.5) * scoring_shake.intensity * 2
		if scoring_shake.intensity < 0.3 then
			scoring_shake.intensity = 0
			scoring_shake.x = 0
			scoring_shake.y = 0
		end
	end

	local mx, my = love.mouse.getPosition()
	if mx ~= last_mouse_x or my ~= last_mouse_y then
		last_input_keyboard = false
		last_mouse_x, last_mouse_y = mx, my
	end
	local W, H = love.graphics.getDimensions()
	local count = #player.dice_pool
	if count > 0 then
		local layout = getDiceLayout(count, W, H)
		for i, da in ipairs(die_anims) do
			local dx, dy = getDiePosition(layout, i, count)
			local hovered = UI.pointInRect(mx, my, dx, dy, layout.die_size, layout.die_size)
			local target_scale = hovered and 1.08 or 1.0
			local target_y = hovered and -4 or 0
			da.hover_scale = da.hover_scale + (target_scale - da.hover_scale) * math.min(1, 10 * dt)
			da.y_off = da.y_off + (target_y - da.y_off) * math.min(1, 10 * dt)
			da.lock_flash = math.max(0, da.lock_flash - dt * 4)
			da.lock_click = math.max(0, (da.lock_click or 0) - dt)
			da.unlock_twist = math.max(0, (da.unlock_twist or 0) - dt)
			da.close_twist = math.max(0, (da.close_twist or 0) - dt)
			if da.lock_click <= 0 then
				da.lock_click_mode = 0
			end
			da.bounce = da.bounce * math.max(0, 1 - dt * 6)
			da.pop_scale = da.pop_scale + (1.0 - da.pop_scale) * math.min(1, 8 * dt)
			da.echo_flash = math.max(0, (da.echo_flash or 0) - dt * 1.8)
		end
	end

	if sub_state == "pre_roll" then
		pre_roll_timer = pre_roll_timer - dt
		local target = getRoundTarget(player)
		local progress = 1 - math.max(0, pre_roll_timer / 1.2)
		pre_roll_anim.target_count = math.floor(target * math.min(1, progress * 2))
		pre_roll_timer = math.max(0, pre_roll_timer)
	elseif sub_state == "rolling" then
		local all_done = player:updateDiceRolls(dt)
		if all_done and not player:anyDiceRolling() then
			StickerEffects.dispatchForPlayer("onPostRoll", player, { player = player, phase = "post_roll" })
			if boss_context and boss_context.invert_dice then
				for _, die in ipairs(player.dice_pool) do
					if not die.locked then
						die.value = 7 - die.value
					end
				end
			end
			for i, die in ipairs(player.dice_pool) do
				if die.die_type == "echo" and die.ability then
					local result = die:triggerAbility({ dice_pool = player.dice_pool })
					if result == "echo" and die_anims[i] then
						die_anims[i].echo_flash = 1.0
						die_anims[i].pop_scale = 1.2
						die_anims[i].bounce = 8
					end
				end
			end

			for i, da in ipairs(die_anims) do
				da.bounce = math.max(da.bounce, 6)
				da.pop_scale = math.max(da.pop_scale, 1.12)
			end

			sub_state = "choosing"
			Verbose.log("roll", "post_roll -> " .. formatDiceState(player.dice_pool))
			chaos_status = StickerEffects.getGuardStatus()
			player.chaos_pressure = chaos_status.chaos_score or 0
			self:applySortMode(player)
			self:updatePreview(player)
			self:slideInPanels()
			if Tutorial:isActive() then
				Tutorial:notifySubState("choosing")
			end
		end
	elseif sub_state == "rerolling" then
		local all_done = player:updateDiceRolls(dt)
		if all_done and not player:anyDiceRolling() then
			StickerEffects.dispatchForPlayer("onPostRoll", player, { player = player, phase = "post_reroll" })
			if boss_context and boss_context.invert_dice then
				for _, die in ipairs(player.dice_pool) do
					if not die.locked then
						die.value = 7 - die.value
					end
				end
			end
			for i, die in ipairs(player.dice_pool) do
				if not die.locked and die.die_type == "echo" and die.ability then
					local result = die:triggerAbility({ dice_pool = player.dice_pool })
					if result == "echo" and die_anims[i] then
						die_anims[i].echo_flash = 1.0
						die_anims[i].pop_scale = 1.2
						die_anims[i].bounce = 8
					end
				end
			end
			for i, die in ipairs(player.dice_pool) do
				if not die.locked then
					local da = die_anims[i]
					if da then
						da.bounce = 5
						da.pop_scale = 1.1
					end
				end
			end
			sub_state = "choosing"
			Verbose.log("roll", "post_reroll -> " .. formatDiceState(player.dice_pool))
			chaos_status = StickerEffects.getGuardStatus()
			player.chaos_pressure = chaos_status.chaos_score or 0
			self:applySortMode(player)
			self:updatePreview(player)
		end
	elseif sub_state == "scoring" then
		score_display_timer = score_display_timer + dt
		if Tutorial:isActive() then
			Tutorial:notifySubState("scoring", { timer = score_display_timer })
		end
	end
end

function Round:slideInPanels()
	if not shown_preview then
		shown_preview = true
		preview_panel_anim = { x_off = -240, alpha = 0 }
		Tween.to(preview_panel_anim, 0.4, { x_off = 0, alpha = 1 }, "outCubic")
	end
	if not shown_hand_ref then
		shown_hand_ref = true
		hand_ref_anim = { x_off = 240, alpha = 0 }
		Tween.to(hand_ref_anim, 0.4, { x_off = 0, alpha = 1 }, "outCubic")
	end
end

function Round:applySortMode(player)
	local mode = Settings.get("dice_sort_mode") or "default"
	if mode == "default" and #player.dice_pool > 0 then
		local values = player:getDiceValues()
		local scoring_hands = player.getActiveHands and player:getActiveHands() or player.hands
		local combo = Scoring.findOptimalCombination(values, scoring_hands)
		if combo and #combo > 0 then
			local hand_map = buildDieHandMap(combo, player.dice_pool)
			for i, die in ipairs(player.dice_pool) do
				die._combo_index = hand_map[i]
			end
		else
			for _, die in ipairs(player.dice_pool) do
				die._combo_index = nil
			end
		end
		player:sortDice("combo")
	else
		player:sortDice(mode)
	end
	resetDieAnims(player)
end

function Round:draw(player, boss)
	local W, H = love.graphics.getDimensions()

	love.graphics.push()
	love.graphics.translate(scoring_shake.x, scoring_shake.y)

	UI.setColor(UI.colors.bg)
	love.graphics.rectangle("fill", 0, 0, W, H)

	self:drawTopBar(player, boss, W)
	self:drawDice(player, W, H)
	self:drawHandReference(player, W, H)
	self:drawScorePreview(player, W, H)
	self:drawBulkWildButton(player, W, H)
	self:drawActions(player, W, H)

	if sub_state == "pre_roll" then
		self:drawPreRoll(player, boss, W, H)
	elseif sub_state == "scoring" then
		self:drawScoring(player, W, H)
	end

	if wild_selecting then
		self:drawWildSelector(W, H)
	end

	if bulk_wild_selecting then
		self:drawBulkWildSelector(player, W, H)
	end

	love.graphics.pop()
end

function Round:updatePreview(player)
	if not player or #player.dice_pool == 0 then
		return
	end
	local result = RoundScoring.compute(player, {
		log_label = "preview",
		boss_context = boss_context,
		preserve_item_triggers = true,
		collect_ability_results = false,
	})
	chaos_status = result.chaos_status
	preview_combo = result.combo
	preview_bonus = result.bonus
	preview_bonus_sources = result.bonus_sources or {}
	preview_mult_bonus = result.mult_bonus
	preview_score_mult = result.score_mult
	preview_score_mult_sources = result.score_mult_sources
	preview_score = result.score
end

local function countWildDice(player)
	local total, unlocked = 0, 0
	for _, die in ipairs(player.dice_pool) do
		if die.die_type == "wild" then
			total = total + 1
			if not die.locked then
				unlocked = unlocked + 1
			end
		end
	end
	return total, unlocked
end

function getDiePosition(layout, i, count)
	local row = math.floor((i - 1) / layout.per_row)
	local col = (i - 1) % layout.per_row
	local items_in_row = math.min(layout.per_row, count - row * layout.per_row)
	local row_w = items_in_row * layout.die_size + (items_in_row - 1) * layout.gap
	local row_x = layout.left_margin + (layout.avail_w - row_w) / 2
	local dx = row_x + col * (layout.die_size + layout.gap)
	local dy = layout.base_y + row * layout.row_h
	return dx, dy
end

function Round:drawDice(player, W, H)
	local count = #player.dice_pool
	local layout = getDiceLayout(count, W, H)
	local mx, my = love.mouse.getPosition()
	local t = love.timer.getTime()

	local tooltip_die = nil
	local tooltip_dx, tooltip_dy, tooltip_s = 0, 0, 0

	local die_hand_index = {}
	local active_combo = nil
	if sub_state == "choosing" and #preview_combo > 0 then
		active_combo = preview_combo
	elseif sub_state == "scoring" and #round_combo > 0 then
		active_combo = round_combo
	end
	if active_combo then
		die_hand_index = buildDieHandMap(active_combo, player.dice_pool)
	end

	for i, die in ipairs(player.dice_pool) do
		local dx, dy = getDiePosition(layout, i, count)
		local da = die_anims[i]
			or {
				hover_scale = 1,
				y_off = 0,
				lock_flash = 0,
				lock_click = 0,
				lock_click_mode = 0,
				unlock_twist = 0,
				close_twist = 0,
				bounce = 0,
				pop_scale = 1,
			}
		local hovered = UI.pointInRect(mx, my, dx - 4, dy - 4, layout.die_size + 8, layout.die_size + 8)
		local dot_color = die_colors_map[die.color] or UI.colors.die_black
		local is_selected = (i == selected_die_index and sub_state == "choosing")
		local show_selection = is_selected and (last_input_keyboard or hovered)

		local sel_float = 0
		if show_selection then
			sel_float = -4 - 3 * math.sin(t * 3)
		end

		local scale = da.hover_scale * da.pop_scale
		local s = layout.die_size * scale
		local cx = dx + layout.die_size / 2
		local cy = dy + layout.die_size / 2
		local draw_x = cx - s / 2
		local draw_y = cy - s / 2 + da.y_off + math.sin(t * 12 + i) * da.bounce + sel_float

		if show_selection then
			local pulse = 0.5 + 0.5 * math.sin(t * 4)
			love.graphics.setColor(UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], 0.15 + 0.1 * pulse)
			UI.roundRect("fill", draw_x - 9, draw_y - 9, s + 18, s + 18, s * 0.15 + 6)
		end

		local is_boss_locked = false
		if boss_context and boss_context.boss_locked_dice then
			for _, ld in ipairs(boss_context.boss_locked_dice) do
				if ld == die then
					is_boss_locked = true
					break
				end
			end
		end
		local lock_click_mode = da.lock_click_mode or 0
		local lock_click = da.lock_click or 0
		local draw_locked_visual = die.locked or (lock_click_mode == -1 and lock_click > 0)
		local unlock_twist = da.unlock_twist or 0
		local unlock_twist_dur = 0.18
		local close_twist = da.close_twist or 0
		local close_twist_dur = 0.18
		local rotate_angle = 0
		if unlock_twist > 0 then
			local p = unlock_twist / unlock_twist_dur
			rotate_angle = math.rad(3.0) * p * p
		end
		if close_twist > 0 then
			local p = 1 - (close_twist / close_twist_dur)
			rotate_angle = rotate_angle - math.rad(3.0) * math.sin(math.pi * 2 * p)
		end
		if rotate_angle ~= 0 then
			love.graphics.push()
			love.graphics.translate(draw_x + s / 2, draw_y + s / 2)
			love.graphics.rotate(rotate_angle)
			UI.drawDie(
				-s / 2,
				-s / 2,
				s,
				die.value,
				dot_color,
				nil,
				draw_locked_visual,
				hovered,
				die.glow_color,
				is_boss_locked,
				die.items,
				lock_click,
				lock_click_mode,
				die.locked,
				die.stickers
			)
			love.graphics.pop()
		else
			UI.drawDie(
				draw_x,
				draw_y,
				s,
				die.value,
				dot_color,
				nil,
				draw_locked_visual,
				hovered,
				die.glow_color,
				is_boss_locked,
				die.items,
				lock_click,
				lock_click_mode,
				die.locked,
				die.stickers
			)
		end

		local hi = die_hand_index[i]
		if hi then
			local hc = getHandColor(hi)
			local ho = 5
			love.graphics.setColor(hc[1], hc[2], hc[3], 0.10)
			UI.roundRect("fill", draw_x - ho, draw_y - ho, s + ho * 2, s + ho * 2, s * 0.15 + ho * 0.5)
			love.graphics.setLineWidth(3)
			love.graphics.setColor(hc[1], hc[2], hc[3], 0.85)
			UI.roundRect("line", draw_x - ho, draw_y - ho, s + ho * 2, s + ho * 2, s * 0.15 + ho * 0.5)
			love.graphics.setLineWidth(1)
		end

		if show_selection then
			local pulse = 0.5 + 0.5 * math.sin(t * 4)
			love.graphics.setLineWidth(2.5)
			love.graphics.setColor(UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], 0.6 + 0.3 * pulse)
			UI.roundRect("line", draw_x - 8, draw_y - 8, s + 16, s + 16, s * 0.15 + 5)
			love.graphics.setLineWidth(1)
		end

		if da.lock_flash > 0 then
			love.graphics.setColor(1, 0.3, 0.3, da.lock_flash * 0.3)
			UI.roundRect("fill", draw_x, draw_y, s, s, s * 0.15)
		end

		if (da.echo_flash or 0) > 0 then
			local ef = da.echo_flash
			local ring_expand = (1 - ef) * s * 0.4
			love.graphics.setColor(0.3, 0.7, 0.9, ef * 0.5)
			UI.roundRect(
				"fill",
				draw_x - ring_expand / 2,
				draw_y - ring_expand / 2,
				s + ring_expand,
				s + ring_expand,
				s * 0.15 + ring_expand * 0.3
			)
			love.graphics.setLineWidth(2)
			love.graphics.setColor(0.3, 0.7, 0.9, ef * 0.8)
			UI.roundRect(
				"line",
				draw_x - ring_expand / 2,
				draw_y - ring_expand / 2,
				s + ring_expand,
				s + ring_expand,
				s * 0.15 + ring_expand * 0.3
			)
			love.graphics.setLineWidth(1)
		end

		love.graphics.setFont(Fonts.get(layout.label_font))
		UI.setColor(UI.colors.text_dim)
		love.graphics.printf(die.name, dx - 4, dy + layout.die_size + 4, layout.die_size + 8, "center")

		local sticker_entries, sticker_total = getStickerSummary(die)

		if die.ability_name ~= "None" and die.ability_name ~= "Broken" then
			UI.setColor(die.glow_color or UI.colors.accent_dim)
			love.graphics.printf(
				die.ability_name,
				dx - 4,
				dy + layout.die_size + 4 + layout.label_font + 2,
				layout.die_size + 8,
				"center"
			)
		end

		if sticker_total > 0 then
			love.graphics.setFont(Fonts.get(math.max(9, layout.label_font - 1)))
			love.graphics.setColor(0.35, 0.90, 1.0, 0.95)
			love.graphics.printf(
				"Stickers: " .. tostring(#sticker_entries) .. " (" .. tostring(sticker_total) .. "x)",
				dx - 4,
				dy + layout.die_size + 4 + layout.label_font + 14,
				layout.die_size + 8,
				"center"
			)
		end

		local allow_tooltip = (sub_state == "choosing" or sub_state == "scoring") and not wild_selecting and not bulk_wild_selecting
		local show_for_hover = allow_tooltip and hovered and tooltip_visible
		local show_for_select = (sub_state == "choosing") and show_selection and tooltip_visible
		if show_for_hover or show_for_select then
			tooltip_die = { die = die, index = i, hand_index = die_hand_index[i], boss_locked = is_boss_locked }
			tooltip_dx = draw_x
			tooltip_dy = draw_y
			tooltip_s = s
		end
	end

	if tooltip_die and tooltip_visible then
		self:drawDieTooltip(tooltip_die, tooltip_dx, tooltip_dy, tooltip_s, W, H)
	end
end

local hand_examples = {
	["High Roll"] = { 6 },
	["Pair"] = { 3, 3 },
	["Two Pair"] = { 2, 2, 5, 5 },
	["X of a Kind"] = { 4, 4, 4 },
	["Small Straight"] = { 2, 3, 4, 5 },
	["Full House"] = { 3, 3, 3, 6, 6 },
	["Large Straight"] = { 1, 2, 3, 4, 5 },
	["All Even"] = { 2, 4, 6, 2, 4 },
	["All Odd"] = { 1, 3, 5, 1, 3 },
	["Three Pairs"] = { 1, 1, 3, 3, 5, 5 },
	["Two Triplets"] = { 2, 2, 2, 5, 5, 5 },
	["Full Run"] = { 1, 2, 3, 4, 5, 6 },
	["Pyramid"] = { 2, 4, 4, 4, 6, 6, 6, 6, 6 },
}

local function getScoringButtonDelay()
	if #currency_breakdown > 0 then
		return 1.6 + #currency_breakdown * 0.2 + 0.6
	end
	return 2.0
end

function Round:calculateScore(player)
	local result = RoundScoring.compute(player, {
		log_label = "score",
		boss_context = boss_context,
		collect_ability_results = true,
	})
	chaos_status = result.chaos_status
	dice_ability_results = result.ability_results or {}
	round_combo = result.combo
	round_hand_total = result.hand_total
	round_bonus = result.bonus
	round_bonus_sources = result.bonus_sources or {}
	round_mult_bonus = result.mult_bonus
	round_score_mult = result.score_mult
	round_score_mult_sources = result.score_mult_sources
	round_score = result.score
	return result.score
end

local function isDieBossLocked(die)
	if boss_context and boss_context.boss_locked_dice then
		for _, ld in ipairs(boss_context.boss_locked_dice) do
			if ld == die then
				return true
			end
		end
	end
	return false
end

local function doLockDie(self, player, idx)
	StickerEffects.resetOnInput(player)
	local die = player.dice_pool[idx]
	if not die then
		return
	end
	if isDieBossLocked(die) then
		Toast.error("Boss locked this die")
		return
	end

	if die.die_type == "wild" and not die.locked then
		wild_selecting = true
		wild_die_index = idx
		return
	end

	local was_locked = die.locked
	player:lockDie(idx)
	Verbose.logf(
		"input",
		"toggle lock idx=%d die=%s %s->%s",
		idx,
		tostring(die.name),
		tostring(was_locked),
		tostring(die.locked)
	)
	local da = die_anims[idx]
	if da then
		da.pop_scale = die.locked and 1.025 or 0.985
		da.lock_flash = 1.0
		if (not was_locked) and die.locked then
			da.lock_click = 0.20
			da.lock_click_mode = 1
			da.unlock_twist = 0
			da.close_twist = 0.18
		elseif was_locked and (not die.locked) then
			da.lock_click = 0.20
			da.lock_click_mode = -1
			da.unlock_twist = 0.18
			da.close_twist = 0
		end
	end
	self:updatePreview(player)
	if Tutorial:isActive() then
		Tutorial:notifyAction("lock")
	end
end

local RNG = require("functions/rng")

local function doReroll(player, opts)
	opts = opts or {}
	StickerEffects.resetOnInput(player)
	if player.round_flags and player.round_flags.free_spin and not opts.allow_empty then
		opts.free = true
		player.round_flags.free_spin = false
	end
	if player.rerolls_remaining <= 0 and not opts.free and not opts.allow_empty then
		Verbose.log("input", "reroll denied: no rerolls left")
		return false
	end
	Verbose.logf(
		"input",
		"reroll start rerolls=%d dice=%s",
		player.rerolls_remaining,
		formatDiceState(player.dice_pool)
	)

	for _, die in ipairs(player.dice_pool) do
		if not die.locked and die.die_type == "glass" then
			if RNG.random() < 0.10 then
				local insured = false
				insured = player:consumeItemChargeByName("Insurance")
				if not insured then
					die.die_type = "broken"
					die.ability = nil
					die.ability_name = "Broken"
					die.ability_desc = "This die has shattered. Only rolls 1s."
					die.glow_color = nil
					die.name = "Broken Die"
					die.weights = { 1, 0, 0, 0, 0, 0 }
				end
			end
		end
	end

	player:rerollUnlocked(opts)
	Verbose.logf("input", "reroll spent -> rerolls=%d", player.rerolls_remaining)
	sub_state = "rerolling"
	if Tutorial:isActive() then
		Tutorial:notifyAction("reroll")
	end
	return true
end

local function useBoost(self, player, index)
	local context = {
		player = player,
		round_state = self,
		phase = "boost_use",
	}
	local ok, msg = player:useBoost(index, context)
	if not ok then
		Toast.error(msg)
		return
	end
	Toast.success(msg)
	if context.request_reroll then
		doReroll(player, context.request_reroll)
	else
		self:updatePreview(player)
	end
end

local function doScore(self, player)
	StickerEffects.resetOnInput(player)
	local score = self:calculateScore(player)
	local target = getRoundTarget(player)
	Verbose.logf("input", "score submitted=%d target=%d", score, target)
	StickerEffects.dispatchForPlayer("onRoundEnd", player, { player = player, score = score, phase = "round_end" })
	sub_state = "scoring"
	score_display_timer = 0
	score_panel_anim = { alpha = 0, scale = 0.8 }
	selected_die_index = nil
	if score >= target then
		currency_earned, currency_breakdown = player:earnCurrency(score, target)
		local earn_context = { player = player, phase = "earn", currency_breakdown = currency_breakdown }
		player:applyItems(earn_context)
		currency_earned = 0
		for _, entry in ipairs(currency_breakdown) do
			currency_earned = currency_earned + entry.amount
		end
	else
		currency_breakdown = {}
	end
	if Tutorial:isActive() then
		Tutorial:notifyAction("score")
	end
end

local function startInitialRoll(player)
	if sub_state ~= "pre_roll" then
		return false
	end
	pre_roll_timer = 0
	sub_state = "rolling"
	player:rollAllDice()
	return true
end

local function cycleSortMode(self, player)
	local current = Settings.get("dice_sort_mode") or "default"
	local next_mode = sort_modes[1].key
	for i, mode in ipairs(sort_modes) do
		if mode.key == current then
			next_mode = sort_modes[(i % #sort_modes) + 1].key
			break
		end
	end
	Settings.set("dice_sort_mode", next_mode)
	Settings.save()
	self:applySortMode(player)
	self:updatePreview(player)
end

local function applyBulkWild(self, player, value)
	local skipped = 0
	for i, die in ipairs(player.dice_pool) do
		if die.die_type == "wild" then
			if isDieBossLocked(die) then
				skipped = skipped + 1
			else
				die.value = value
				die.wild_choice = value
				if not die.locked then
					player:lockDie(i)
					local da = die_anims[i]
					if da then
						da.pop_scale = 1.025
						da.lock_flash = 1.0
						da.lock_click = 0.20
						da.lock_click_mode = 1
						da.unlock_twist = 0
						da.close_twist = 0.18
					end
				end
			end
		end
	end
	if skipped > 0 then
		Toast.error(skipped .. " wild " .. (skipped == 1 and "die" or "dice") .. " boss locked")
	end
	bulk_wild_selecting = false
	self:updatePreview(player)
end

function Round:mousepressed(x, y, button, player)
	if button ~= 1 then
		return nil
	end

	if sub_state == "pre_roll" then
		startInitialRoll(player)
		return nil
	end

	if bulk_wild_selecting then
		for v = 1, 6 do
			local rect = self._bulk_wild_values and self._bulk_wild_values[v]
			if rect and UI.pointInRect(x, y, rect.x, rect.y, rect.w, rect.h) then
				applyBulkWild(self, player, v)
				return nil
			end
		end
		return nil
	end

	if wild_selecting then
		for v = 1, 6 do
			local rect = self._wild_values and self._wild_values[v]
			if rect and UI.pointInRect(x, y, rect.x, rect.y, rect.w, rect.h) then
				player.dice_pool[wild_die_index].value = v
				player.dice_pool[wild_die_index].wild_choice = v
				wild_selecting = false
				wild_die_index = nil
				self:updatePreview(player)
				return nil
			end
		end
		return nil
	end

	if sub_state == "choosing" then
		StickerEffects.resetOnInput(player)
		local W, H = love.graphics.getDimensions()
		local count = #player.dice_pool
		local layout = getDiceLayout(count, W, H)

		for i, die in ipairs(player.dice_pool) do
			local dx, dy = getDiePosition(layout, i, count)
			if UI.pointInRect(x, y, dx, dy, layout.die_size, layout.die_size) then
				selected_die_index = i
				last_input_keyboard = false
				doLockDie(self, player, i)
				return nil
			end
		end

		if self._bulk_wild_hovered then
			bulk_wild_selecting = true
			return nil
		end

		for _, btn in ipairs(self._sort_buttons or {}) do
			if btn.hovered then
				Settings.set("dice_sort_mode", btn.mode_key)
				Settings.save()
				self:applySortMode(player)
				self:updatePreview(player)
				return nil
			end
		end

			for i, btn in pairs(self._boost_buttons or {}) do
				if btn.hovered then
					useBoost(self, player, i)
					return nil
				end
			end

			local free_spin = player.round_flags and player.round_flags.free_spin
			if self._reroll_hovered and (player.rerolls_remaining > 0 or free_spin) then
				doReroll(player)
				return nil
			end

		if self._score_hovered then
			doScore(self, player)
			return nil
		end
	end

	if sub_state == "scoring" and score_display_timer > getScoringButtonDelay() then
		local target = getRoundTarget(player)
		if round_score >= target then
			if self._continue_hovered then
				return "to_shop"
			end
		else
			if self._game_over_hovered then
				return "game_over"
			end
		end
	end

	return nil
end

function Round:keypressed(key, player)
	if sub_state == "pre_roll" then
		if key == "return" or key == "space" or isKey(key, "score") then
			startInitialRoll(player)
			return "handled"
		end
		return nil
	end

	if bulk_wild_selecting then
		if key == "escape" then
			bulk_wild_selecting = false
			return "handled"
		end
		local v = tonumber(key)
		if v and v >= 1 and v <= 6 then
			applyBulkWild(self, player, v)
			return "handled"
		end
		return nil
	end

	if wild_selecting then
		if key == "escape" then
			wild_selecting = false
			wild_die_index = nil
			return "handled"
		end
		local v = tonumber(key)
		if v and v >= 1 and v <= 6 then
			player.dice_pool[wild_die_index].value = v
			player.dice_pool[wild_die_index].wild_choice = v
			wild_selecting = false
			wild_die_index = nil
			self:updatePreview(player)
			return "handled"
		end
		return nil
	end

	if sub_state == "choosing" then
		StickerEffects.resetOnInput(player)
		local count = #player.dice_pool
		local shift_held = love.keyboard.isDown("lshift") or love.keyboard.isDown("rshift")

		if isKey(key, "select_next") and shift_held then
			last_input_keyboard = true
			if not selected_die_index then
				selected_die_index = count
			elseif selected_die_index > 1 then
				selected_die_index = selected_die_index - 1
			else
				selected_die_index = count
			end
		elseif isKey(key, "select_next") then
			last_input_keyboard = true
			if not selected_die_index then
				selected_die_index = 1
			else
				selected_die_index = (selected_die_index % count) + 1
			end
		elseif isKey(key, "show_tooltip") then
			tooltip_visible = not tooltip_visible
		elseif isKey(key, "move_left") then
			last_input_keyboard = true
			if not selected_die_index then
				selected_die_index = count
			elseif selected_die_index > 1 then
				selected_die_index = selected_die_index - 1
			else
				selected_die_index = count
			end
		elseif isKey(key, "move_right") then
			last_input_keyboard = true
			if not selected_die_index then
				selected_die_index = 1
			elseif selected_die_index < count then
				selected_die_index = selected_die_index + 1
			else
				selected_die_index = 1
			end
		elseif isKey(key, "toggle_lock") then
			last_input_keyboard = true
			if selected_die_index and selected_die_index >= 1 and selected_die_index <= count then
				doLockDie(self, player, selected_die_index)
			end
		elseif key == "f1" then
			useBoost(self, player, 1)
		elseif key == "f2" then
			useBoost(self, player, 2)
		elseif isKey(key, "reroll") then
			doReroll(player)
		elseif isKey(key, "score") then
			doScore(self, player)
		elseif isKey(key, "sort_cycle") then
			cycleSortMode(self, player)
		elseif tonumber(key) then
			last_input_keyboard = true
			local idx = tonumber(key)
			if idx == 0 then
				idx = 10
			end
			if idx >= 1 and idx <= count then
				selected_die_index = idx
				doLockDie(self, player, idx)
			end
		end
	elseif sub_state == "scoring" and score_display_timer > getScoringButtonDelay() then
		if key == "return" or key == "space" or isKey(key, "score") then
			if round_score >= getRoundTarget(player) then
				return "to_shop"
			else
				return "game_over"
			end
		end
	end
	return nil
end

local function getRoundLayout(W, H)
	local narrow = W < 1120
	local gap = narrow and 12 or 18
	local left_w = narrow and 218 or 252
	local right_w = narrow and 224 or 252
	local top_h = 64
	local side_y = 94
	local action_h = 116
	local side_h = math.max(280, H - side_y - action_h - 16)
	local center_x = 16 + left_w + gap
	local center_w = W - center_x - right_w - gap - 16
	return {
		gap = gap,
		top_h = top_h,
		side_y = side_y,
		side_h = side_h,
		left_x = 16,
		left_w = left_w,
		right_x = W - right_w - 16,
		right_w = right_w,
		center_x = center_x,
		center_w = center_w,
		action_y = H - action_h,
		action_h = action_h,
	}
end

function Round:drawTopBar(player, boss, W)
	local L = getRoundLayout(W, love.graphics.getHeight())
	UI.drawPanel(12, 12, W - 24, L.top_h, { color = UI.colors.panel_deep, radius = 6 })

	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dark)
	love.graphics.print("round", 28, 24)
	love.graphics.setFont(Fonts.get(24))
	UI.setColor(UI.colors.text)
	love.graphics.print(tostring(player.round), 28, 40)

	local round_label = player:isBossRound() and boss and boss.name or "standard table"
	love.graphics.setFont(Fonts.get(13))
	UI.setColor(player:isBossRound() and UI.colors.red or UI.colors.text_dim)
	love.graphics.print(round_label, 74, 48)

	local target = getRoundTarget(player)
	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf("target", W * 0.36, 24, W * 0.20, "center")
	love.graphics.setFont(Fonts.get(28))
	UI.setColor(UI.colors.accent)
	love.graphics.printf(UI.abbreviate(target), W * 0.36, 38, W * 0.20, "center")

	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf("rerolls", W * 0.68, 24, 120, "right")
	love.graphics.setFont(Fonts.get(24))
	UI.setColor(UI.colors.text)
	love.graphics.printf(tostring(player.rerolls_remaining), W * 0.68, 40, 120, "right")

	UI.setColor(UI.colors.green)
	local font = Fonts.get(24)
	love.graphics.setFont(font)
	local coin_scale = font:getHeight() / CoinAnim.getHeight()
	CoinAnim.drawWithAmount(UI.abbreviate(player.currency), 0, 38, "right", W - 28, coin_scale)

	if player.seed and #player.seed > 0 then
		love.graphics.setFont(Fonts.get(11))
		UI.setColor(UI.colors.text_dark)
		love.graphics.print("seed " .. player.seed, 74, 26)
	end
end

function getDiceLayout(count, W, H)
	local L = getRoundLayout(W, H)
	local gap = W < 1120 and 10 or 14
	local per_row = math.max(1, math.min(count, W < 1120 and 5 or 6))
	local die_size = math.min(112, math.max(58, math.floor((L.center_w - (per_row - 1) * gap) / per_row)))
	local rows = math.ceil(count / per_row)
	local label_font = die_size >= 92 and 13 or (die_size >= 72 and 11 or 9)
	local row_h = die_size + label_font + 24
	local available_top = L.side_y + 66
	local available_bottom = L.action_y - 28
	local desired_y = H * 0.42 - (rows - 1) * row_h / 2
	local base_y = math.max(available_top, math.min(desired_y, available_bottom - rows * row_h))

	return {
		die_size = die_size,
		gap = gap,
		per_row = per_row,
		rows = rows,
		label_font = label_font,
		row_h = row_h,
		base_y = base_y,
		left_margin = L.center_x,
		avail_w = L.center_w,
	}
end

function Round:drawScorePreview(player, W, H)
	if sub_state ~= "choosing" then
		return
	end

	local L = getRoundLayout(W, H)
	local target = getRoundTarget(player)
	local score = preview_score or 0
	local pct = target > 0 and score / target or 0
	local won = score >= target

	UI.drawPanel(L.left_x, L.side_y, L.left_w, L.side_h, { color = UI.colors.panel, border = UI.colors.accent_dim, border_width = 1, radius = 6 })
	UI.drawSectionLabel("can this roll clear?", L.left_x + 14, L.side_y + 14, L.left_w - 28, UI.colors.accent)

	love.graphics.setFont(Fonts.get(54))
	UI.setColor(won and UI.colors.green_light or UI.colors.text)
	love.graphics.printf(UI.abbreviate(score), L.left_x + 14, L.side_y + 38, L.left_w - 28, "left")

	love.graphics.setFont(Fonts.get(14))
	UI.setColor(UI.colors.text_dim)
	love.graphics.printf("needed " .. UI.abbreviate(target), L.left_x + 16, L.side_y + 98, L.left_w - 32, "left")
	UI.drawProgressBar(L.left_x + 16, L.side_y + 122, L.left_w - 32, 10, math.min(1.25, pct) / 1.25, {
		fill_color = won and UI.colors.green or UI.colors.accent,
	})

	local status = won and "winning hand" or "not enough yet"
	love.graphics.setFont(Fonts.get(18))
	UI.setColor(won and UI.colors.green_light or UI.colors.orange)
	love.graphics.printf(status, L.left_x + 16, L.side_y + 146, L.left_w - 32, "left")

	local y = L.side_y + 184
	UI.drawRule(L.left_x + 16, y - 12, L.left_w - 32, 0.35)
	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dark)
	love.graphics.print("score plan", L.left_x + 16, y)
	y = y + 22

	if #preview_combo == 0 then
		love.graphics.setFont(Fonts.get(14))
		UI.setColor(UI.colors.text_dim)
		love.graphics.printf("Roll first, then this rail shows the best scoring path.", L.left_x + 16, y, L.left_w - 32, "left")
	else
		for ci, entry in ipairs(preview_combo) do
			if y > L.side_y + L.side_h - 54 then
				break
			end
			local hc = getHandColor(ci)
			love.graphics.setColor(hc[1], hc[2], hc[3], 0.16)
			UI.roundRect("fill", L.left_x + 14, y - 3, L.left_w - 28, 28, 4)
			love.graphics.setFont(Fonts.get(13))
			love.graphics.setColor(hc[1], hc[2], hc[3], 1)
			love.graphics.printf(Scoring.comboEntryName(entry), L.left_x + 22, y + 3, L.left_w - 82, "left")
			UI.setColor(UI.colors.text)
			love.graphics.printf(UI.abbreviate(entry.score), L.left_x + 16, y + 3, L.left_w - 30, "right")
			y = y + 32
		end
	end

	local bonus_y = L.side_y + L.side_h - 46
	if preview_bonus > 0 or preview_mult_bonus > 0 or preview_score_mult > 1 then
		love.graphics.setFont(Fonts.get(12))
		UI.setColor(UI.colors.text_dim)
		local bits = {}
		if preview_bonus > 0 then
			if #preview_bonus_sources > 0 then
				for _, source in ipairs(preview_bonus_sources) do
					bits[#bits + 1] = ScoreContext.formatBonusSource(source)
				end
			else
				bits[#bits + 1] = "+" .. UI.abbreviate(preview_bonus) .. " bonus"
			end
		end
		if preview_mult_bonus > 0 then
			bits[#bits + 1] = "x" .. string.format("%.1f", 1 + preview_mult_bonus)
		end
		if preview_score_mult > 1 then
			for _, source in ipairs(preview_score_mult_sources) do
				bits[#bits + 1] = ScoreContext.formatSource(source)
			end
		end
		love.graphics.printf(table.concat(bits, "  "), L.left_x + 16, bonus_y, L.left_w - 32, "left")
	end
end

function Round:drawBulkWildButton(player, W, H)
	if sub_state ~= "choosing" then
		return
	end
	local wild_total = countWildDice(player)
	if wild_total == 0 then
		return
	end
	local L = getRoundLayout(W, H)
	local btn_x = L.left_x + 16
	local btn_y = L.side_y + L.side_h + 10
	if btn_y + 38 > L.action_y - 8 then
		btn_y = L.action_y - 48
	end
	self._bulk_wild_hovered = UI.drawButton("Set all wild", btn_x, btn_y, L.left_w - 32, 36, {
		font = Fonts.get(14),
		color = UI.colors.accent_dim,
		hover_color = UI.colors.accent,
		radius = 5,
	})
end

function Round:drawHandReference(player, W, H)
	local L = getRoundLayout(W, H)
	UI.drawPanel(L.right_x, L.side_y, L.right_w, L.side_h, { color = UI.colors.panel, border = UI.colors.panel_light, border_width = 1, radius = 6 })
	UI.drawSectionLabel("hands players check here", L.right_x + 14, L.side_y + 14, L.right_w - 28, UI.colors.accent)

	local dice_count = #player.dice_pool
	local visible_hands = {}
	local hands = player.getActiveHands and player:getActiveHands() or player.hands
	for _, hand in ipairs(hands) do
		if (hand.min_dice or 1) <= dice_count then
			table.insert(visible_hands, hand)
		end
	end

	local active_names = {}
	if sub_state == "choosing" and #preview_combo > 0 then
		active_names = getActiveHandNames(preview_combo)
	elseif sub_state == "scoring" and #round_combo > 0 then
		active_names = getActiveHandNames(round_combo)
	end

	local line_h = math.max(17, math.min(22, math.floor((L.side_h - 54) / math.max(#visible_hands, 1))))
	local font_size = line_h <= 18 and 11 or 12
	local y = L.side_y + 44
	for _, hand in ipairs(visible_hands) do
		local active = active_names[hand.name]
		if active then
			love.graphics.setColor(UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], 0.13)
			UI.roundRect("fill", L.right_x + 10, y - 2, L.right_w - 20, line_h, 4)
		end
		love.graphics.setFont(Fonts.get(font_size))
		if active then
			UI.setColor(UI.colors.accent_soft)
		elseif hand.upgrade_level and hand.upgrade_level > 0 then
			UI.setColor(UI.colors.green_light)
		else
			UI.setColor(UI.colors.text_dim)
		end
		local name = hand.name
		if hand.upgrade_level and hand.upgrade_level > 0 then
			name = "Lv." .. hand.upgrade_level .. " " .. name
		end
		love.graphics.printf(name, L.right_x + 14, y, L.right_w - 86, "left")
		UI.setColor(active and UI.colors.text or UI.colors.text_dark)
		love.graphics.printf(hand:getDisplayScore(), L.right_x + 8, y, L.right_w - 20, "right")
		y = y + line_h
	end
end

function Round:drawBoostTray(player, W, H)
	local L = getRoundLayout(W, H)
	local slot_count = math.max(player.boost_slots or 0, 2)
	local slot_w = math.min(126, (L.center_w - (slot_count - 1) * 8) / slot_count)
	local slot_h = 34
	local total_w = slot_count * slot_w + (slot_count - 1) * 8
	local x = L.center_x + (L.center_w - total_w) / 2
	local y = L.action_y - 42
	local mx, my = love.mouse.getPosition()
	self._boost_buttons = {}

	love.graphics.setFont(Fonts.get(11))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf("boost tray", L.center_x, y - 16, L.center_w, "center")

	for i = 1, slot_count do
		local bx = x + (i - 1) * (slot_w + 8)
		local boost = player.boosts and player.boosts[i]
		local hovered = UI.pointInRect(mx, my, bx, y, slot_w, slot_h)
		local color = boost and (hovered and UI.colors.blue_hover or UI.colors.panel_light) or UI.colors.panel_deep
		love.graphics.setColor(color[1], color[2], color[3], boost and 1 or 0.45)
		UI.roundRect("fill", bx, y, slot_w, slot_h, 5)
		love.graphics.setFont(Fonts.get(12))
		if boost then
			UI.setColor(UI.colors.text)
			love.graphics.printf(boost.name, bx + 6, y + 5, slot_w - 12, "center")
			self._boost_buttons[i] = { x = bx, y = y, w = slot_w, h = slot_h, hovered = hovered }
		else
			UI.setColor(UI.colors.text_dark)
			love.graphics.printf("empty", bx, y + 7, slot_w, "center")
		end
	end

	local active = {}
	if player.round_flags and player.round_flags.free_spin then
		active[#active + 1] = "Free Spin armed"
	end
	for _, boost in ipairs(player.active_boosts or {}) do
		active[#active + 1] = boost.name
	end
	if #active > 0 then
		love.graphics.setFont(Fonts.get(11))
		UI.setColor(UI.colors.accent)
		love.graphics.printf(table.concat(active, "  /  "), L.center_x, y + slot_h + 4, L.center_w, "center")
	end
end

function Round:drawActions(player, W, H)
	if sub_state ~= "choosing" then
		return
	end
	local L = getRoundLayout(W, H)
	local action_x = L.center_x
	local action_w = L.center_w
	local btn_w = math.min(188, (action_w - 24) / 2)
	local btn_h = 50
	local btn_y = L.action_y + 26
	local center_x = action_x + action_w / 2

	self:drawSortButtons(W, L.action_y + 2)
	self:drawBoostTray(player, W, H)

	local free_spin = player.round_flags and player.round_flags.free_spin
	local reroll_label = free_spin and "Reroll  free" or ("Reroll  " .. player.rerolls_remaining)
	self._reroll_hovered = UI.drawButton(reroll_label, center_x - btn_w - 12, btn_y, btn_w, btn_h, {
		font = Fonts.get(20),
		disabled = player.rerolls_remaining <= 0 and not free_spin,
		color = UI.colors.blue,
		hover_color = UI.colors.blue_hover,
		radius = 5,
	})
	self._score_hovered = UI.drawButton("Score", center_x + 12, btn_y, btn_w, btn_h, {
		font = Fonts.get(20),
		color = UI.colors.green,
		hover_color = UI.colors.green_light,
		radius = 5,
	})

	local kn = Settings.getKeyName
	local hint = kn(getKeybind("toggle_lock")) .. " lock  |  " .. kn(getKeybind("reroll")) .. " reroll  |  " .. kn(getKeybind("score")) .. " score  |  " .. kn(getKeybind("sort_cycle")) .. " sort"
	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf(hint, action_x, btn_y + btn_h + 12, action_w, "center")
end

function Round:drawPreRoll(player, boss, W, H)
	local progress = 1 - math.max(0, pre_roll_timer / 1.2)
	local scrim_alpha = 0.18 + (1 - progress) * 0.54
	love.graphics.setColor(0, 0, 0, scrim_alpha)
	love.graphics.rectangle("fill", 0, 0, W, H)

	local panel_w = math.min(460, W - 80)
	local is_boss = player:isBossRound() and boss ~= nil
	local panel_h = is_boss and 262 or 156
	local px = (W - panel_w) / 2
	local py = is_boss and math.max(92, H * 0.25) or H * 0.32
	UI.drawPanel(px, py, panel_w, panel_h, { color = UI.colors.panel_deep, border = UI.colors.accent, border_width = 1, radius = 7 })

	love.graphics.setFont(Fonts.get(16))
	UI.setColor(UI.colors.text_dim)
	love.graphics.printf("next target", px, py + 22, panel_w, "center")
	love.graphics.setFont(Fonts.get(44))
	UI.setColor(UI.colors.text)
	love.graphics.printf("Round " .. player.round, px, py + 48, panel_w, "center")
	love.graphics.setFont(Fonts.get(26))
	UI.setColor(UI.colors.accent)
	love.graphics.printf(UI.abbreviate(getRoundTarget(player)), px, py + 96, panel_w, "center")
	if is_boss then
		UI.drawRule(px + 30, py + 132, panel_w - 60, 0.45)
		love.graphics.setFont(Fonts.get(12))
		UI.setColor(UI.colors.text_dark)
		love.graphics.printf("boss threat", px + 24, py + 144, panel_w - 48, "center")
		love.graphics.setFont(Fonts.get(20))
		UI.setColor(UI.colors.red)
		love.graphics.printf(boss.name, px + 24, py + 160, panel_w - 48, "center")
		love.graphics.setFont(Fonts.get(12))
		UI.setColor(UI.colors.text_dim)
		love.graphics.printf(boss.description or "", px + 28, py + 187, panel_w - 56, "center")
		UI.setColor(UI.colors.accent_soft)
		love.graphics.printf(boss.bench_rule or boss.scope_note or "", px + 28, py + 207, panel_w - 56, "center")
	end
	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf("Press Space or click to roll", px + 20, py + panel_h - 27, panel_w - 40, "center")
end

local function drawRoundValuePicker(self, title, subtitle, W, H, field_name, glow_color)
	UI.drawScrim(0.72)
	local panel_w = math.min(460, W - 56)
	local panel_h = 206
	local px = (W - panel_w) / 2
	local py = (H - panel_h) / 2
	UI.drawModalPanel(px, py, panel_w, panel_h, {
		label = "wild die",
		title = title,
		border = glow_color or UI.colors.accent,
		border_width = 1,
	})

	love.graphics.setFont(Fonts.get(13))
	UI.setColor(UI.colors.text_dim)
	love.graphics.printf(subtitle, px + 20, py + 76, panel_w - 40, "left")

	local die_size = 48
	local gap = 12
	local total = 6 * die_size + 5 * gap
	local start_x = px + (panel_w - total) / 2
	local die_y = py + 108
	local mx, my = love.mouse.getPosition()
	self[field_name] = {}
	for v = 1, 6 do
		local ddx = start_x + (v - 1) * (die_size + gap)
		local hovered = UI.pointInRect(mx, my, ddx, die_y, die_size, die_size)
		UI.drawDie(ddx, die_y, die_size, v, UI.colors.die_black, nil, false, hovered, glow_color or UI.colors.accent)
		self[field_name][v] = { x = ddx, y = die_y, w = die_size, h = die_size }
	end

	UI.drawKeyHint("Press 1-6 to select  |  Esc to cancel", px, py + panel_h - 30, panel_w)
end

function Round:drawSortButtons(W, sort_y)
	local current_sort = Settings.get("dice_sort_mode") or "default"
	local sort_font = Fonts.get(11)
	local sort_btn_h = 26
	local sort_btn_gap = 5
	local mx, my = love.mouse.getPosition()
	local L = getRoundLayout(W, love.graphics.getHeight())

	local btn_widths = {}
	local total_w = 0
	for i, mode in ipairs(sort_modes) do
		local w = math.max(54, sort_font:getWidth(mode.label) + 16)
		btn_widths[i] = w
		total_w = total_w + w
	end
	total_w = total_w + (#sort_modes - 1) * sort_btn_gap

	local label_font = Fonts.get(11)
	local label_text = "Sort"
	local label_w = label_font:getWidth(label_text) + 10
	local full_w = math.min(L.center_w, label_w + total_w)
	local start_x = L.center_x + (L.center_w - full_w) / 2

	love.graphics.setFont(label_font)
	UI.setColor(UI.colors.text_dark)
	love.graphics.print(label_text, start_x, sort_y + 7)

	self._sort_buttons = {}
	local sx = start_x + label_w
	for i, mode in ipairs(sort_modes) do
		local w = btn_widths[i]
		local is_active = mode.key == current_sort
		local hovered = UI.pointInRect(mx, my, sx, sort_y, w, sort_btn_h)
		local color = is_active and UI.colors.accent or (hovered and UI.colors.panel_hover or UI.colors.panel_light)
		UI.setColor(color)
		UI.roundRect("fill", sx, sort_y, w, sort_btn_h, 4)
		love.graphics.setFont(sort_font)
		UI.setColor(is_active and UI.colors.panel_deep or (hovered and UI.colors.text or UI.colors.text_dim))
		love.graphics.printf(mode.label, sx, sort_y + (sort_btn_h - sort_font:getHeight()) / 2, w, "center")
		self._sort_buttons[i] = { x = sx, y = sort_y, w = w, h = sort_btn_h, hovered = hovered, mode_key = mode.key }
		sx = sx + w + sort_btn_gap
	end
end

function Round:drawScoring(player, W, H)
	if score_display_timer < 0.3 then
		UI.drawScrim((score_display_timer / 0.3) * 0.48)
		return
	end

	UI.drawScrim(0.58)
	local target = getRoundTarget(player)
	local won = round_score >= target
	local panel_w = math.min(560, W - 64)
	local panel_h = won and 430 or 340
	if #round_combo > 2 then
		panel_h = panel_h + math.min(72, (#round_combo - 2) * 24)
	end
	panel_h = math.min(panel_h, H - 116)
	local px = (W - panel_w) / 2
	local py = math.max(36, (H - panel_h) / 2 - 18)
	local panel_progress = math.min(1, (score_display_timer - 0.3) / 0.3)
	local ps = 0.92 + 0.08 * Tween.easing.outBack(panel_progress)

	love.graphics.push()
	love.graphics.translate(px + panel_w / 2, py + panel_h / 2)
	love.graphics.scale(ps, ps)
	love.graphics.translate(-(px + panel_w / 2), -(py + panel_h / 2))
	UI.drawModalPanel(px, py, panel_w, panel_h, {
		label = "round result",
		title = won and "Target met" or "Target missed",
		border = won and UI.colors.green or UI.colors.red,
		border_width = 1,
	})

	local pad = 22
	local y = py + 84
	local t = UI.clamp((score_display_timer - 0.6) / 1.0, 0, 1)
	local display_score = round_score

	UI.drawMetric("score", UI.abbreviate(display_score), px + pad, y, (panel_w - pad * 2 - 12) / 2, 76, {
		value_font = Fonts.get(36),
		value_color = won and UI.colors.green_light or UI.colors.text,
	})
	UI.drawMetric("target", UI.abbreviate(target), px + pad + (panel_w - pad * 2 + 12) / 2, y, (panel_w - pad * 2 - 12) / 2, 76, {
		value_font = Fonts.get(36),
		value_color = UI.colors.accent,
	})
	y = y + 94

	if t >= 1 and scoring_shake.intensity == 0 and score_display_timer < 2.0 then
		scoring_shake.intensity = math.min(8, round_score / 50)
		if won then
			Particles.burst(W / 2, py + 118, UI.colors.accent, 30)
		end
	end

	UI.drawSectionLabel("score plan", px + pad, y, panel_w - pad * 2, UI.colors.accent)
	y = y + 22
	for ci, entry in ipairs(round_combo) do
		if y > py + panel_h - 148 then
			break
		end
		local hc = getHandColor(ci)
		love.graphics.setColor(hc[1], hc[2], hc[3], 0.15)
		UI.roundRect("fill", px + pad, y, panel_w - pad * 2, 26, 4)
		love.graphics.setFont(Fonts.get(13))
		love.graphics.setColor(hc[1], hc[2], hc[3], 1)
		love.graphics.printf(Scoring.comboEntryName(entry), px + pad + 10, y + 5, panel_w - pad * 2 - 80, "left")
		UI.setColor(UI.colors.text)
		love.graphics.printf(UI.abbreviate(entry.score), px + pad, y + 5, panel_w - pad * 2 - 10, "right")
		y = y + 32
	end

	local bonuses = {}
	if round_bonus > 0 then
		if #round_bonus_sources > 0 then
			for _, source in ipairs(round_bonus_sources) do
				bonuses[#bonuses + 1] = ScoreContext.formatBonusSource(source)
			end
		else
			bonuses[#bonuses + 1] = "+" .. UI.abbreviate(round_bonus) .. " bonus"
		end
	end
	if round_mult_bonus > 0 then
		bonuses[#bonuses + 1] = "x" .. string.format("%.1f", 1 + round_mult_bonus) .. " item mult"
	end
	if round_score_mult > 1 then
		for _, source in ipairs(round_score_mult_sources) do
			bonuses[#bonuses + 1] = ScoreContext.formatSource(source)
		end
	end
	if #bonuses > 0 then
		love.graphics.setFont(Fonts.get(12))
		UI.setColor(UI.colors.green_light)
		love.graphics.printf(table.concat(bonuses, "  /  "), px + pad, y, panel_w - pad * 2, "left")
		y = y + 24
	end

	if won then
		UI.drawRule(px + pad, y, panel_w - pad * 2, 0.28)
		y = y + 14
		UI.drawSectionLabel("chips earned", px + pad, y, panel_w - pad * 2, UI.colors.accent)
		y = y + 22
		love.graphics.setFont(Fonts.get(13))
		for _, entry in ipairs(currency_breakdown) do
			if y > py + panel_h - 72 then
				break
			end
			UI.setColor(UI.colors.text_dim)
			love.graphics.printf(entry.label, px + pad, y, panel_w - pad * 2, "left")
			UI.setColor(UI.colors.accent)
			local cs = love.graphics.getFont():getHeight() / CoinAnim.getHeight()
			CoinAnim.drawStaticWithAmount("+" .. UI.abbreviate(entry.amount), px + pad, y, "right", panel_w - pad * 2, cs)
			y = y + 22
		end
		UI.setColor(UI.colors.green_light)
		love.graphics.printf("Total", px + pad, y + 4, panel_w - pad * 2, "left")
		local total_cs = love.graphics.getFont():getHeight() / CoinAnim.getHeight()
		CoinAnim.drawStaticWithAmount(UI.abbreviate(currency_earned), px + pad, y + 4, "right", panel_w - pad * 2, total_cs)
	else
		love.graphics.setFont(Fonts.get(16))
		UI.setColor(UI.colors.red)
		love.graphics.printf(UI.abbreviate(target) .. " was needed to continue.", px + pad, y + 8, panel_w - pad * 2, "left")
	end

	if #dice_ability_results > 0 then
		love.graphics.setFont(Fonts.get(12))
		UI.setColor(UI.colors.text_dark)
		love.graphics.printf(table.concat(dice_ability_results, "  /  "), px + pad, py + panel_h - 34, panel_w - pad * 2, "center")
	end
	love.graphics.pop()

	local btn_delay = getScoringButtonDelay()
	if score_display_timer > btn_delay then
		if won then
			self._continue_hovered = UI.drawButton("Continue", (W - 210) / 2, py + panel_h + 18, 210, 48, {
				font = Fonts.get(20),
				color = UI.colors.green,
				hover_color = UI.colors.green_light,
			})
		else
			self._game_over_hovered = UI.drawButton("End run", (W - 210) / 2, py + panel_h + 18, 210, 48, {
				font = Fonts.get(20),
				color = UI.colors.red,
				hover_color = { 0.95, 0.30, 0.30, 1 },
			})
		end
	end
end

function Round:drawWildSelector(W, H)
	drawRoundValuePicker(self, "Choose a value", "Set this wild die, then lock it into the score plan.", W, H, "_wild_values", UI.colors.accent)
end

function Round:drawBulkWildSelector(player, W, H)
	local wild_total = countWildDice(player)
	drawRoundValuePicker(self, "Set all wild dice", tostring(wild_total) .. " wild dice will take this value and lock.", W, H, "_bulk_wild_values", UI.colors.accent_soft)
end

function Round:drawDieTooltip(info, dx, dy, s, W, H)
	local die = info.die
	local hi = info.hand_index
	local tip_w = 240
	local pad = 12
	local has_ability = die.ability_name ~= "None" and die.ability_name ~= "Broken"
	local has_combo_info = (sub_state == "choosing" and #preview_combo > 0) or (sub_state == "scoring" and #round_combo > 0)
	local mod_items = die.items or {}
	local sticker_entries, sticker_total = getStickerSummary(die)
	local desc_font = Fonts.get(11)
	local desc_lines = 0
	if has_ability and die.ability_desc and #die.ability_desc > 0 then
		local _, wraps = desc_font:getWrap(die.ability_desc, tip_w - pad * 2)
		desc_lines = #wraps
	end
	local tip_h = pad + 26
		+ (has_ability and (18 + desc_lines * 13 + 8) or 0)
		+ (#mod_items > 0 and (20 + #mod_items * 14 + 6) or 0)
		+ (#sticker_entries > 0 and (20 + #sticker_entries * 14 + 6) or 0)
		+ 34
		+ (has_combo_info and 20 or 0)
		+ pad
	local tip_x = UI.clamp(dx + s / 2 - tip_w / 2, 8, W - tip_w - 8)
	local tip_y = dy - tip_h - 12
	if tip_y < 78 then
		tip_y = dy + s + 12
	end
	tip_y = UI.clamp(tip_y, 8, H - tip_h - 8)
	local border_color = die.glow_color or UI.colors.accent
	UI.drawModalPanel(tip_x, tip_y, tip_w, tip_h, { border = border_color, border_width = 1, rule = false })
	local y = tip_y + pad
	love.graphics.setFont(Fonts.get(15))
	UI.setColor(UI.colors.text)
	love.graphics.printf(die.name, tip_x + pad, y, tip_w - pad * 2, "left")
	y = y + 24
	if has_ability then
		love.graphics.setFont(Fonts.get(12))
		love.graphics.setColor(border_color[1], border_color[2], border_color[3], border_color[4] or 1)
		love.graphics.printf(die.ability_name, tip_x + pad, y, tip_w - pad * 2, "left")
		y = y + 16
		love.graphics.setFont(desc_font)
		UI.setColor(UI.colors.text_dim)
		love.graphics.printf(die.ability_desc, tip_x + pad, y, tip_w - pad * 2, "left")
		y = y + desc_lines * 13 + 8
	end
	if #mod_items > 0 then
		love.graphics.setFont(Fonts.get(11))
		UI.setColor(UI.colors.item_scope_diemod)
		love.graphics.print("die mods", tip_x + pad, y)
		y = y + 16
		UI.setColor(UI.colors.text_dim)
		for _, mod in ipairs(mod_items) do
			love.graphics.printf((mod.icon or "*") .. " " .. mod.name, tip_x + pad, y, tip_w - pad * 2, "left")
			y = y + 14
		end
		y = y + 6
	end
	if #sticker_entries > 0 then
		love.graphics.setFont(Fonts.get(11))
		UI.setColor(UI.colors.item_scope_diemod)
		love.graphics.print("stickers (" .. sticker_total .. "x)", tip_x + pad, y)
		y = y + 16
		UI.setColor(UI.colors.text_dim)
		for _, line in ipairs(sticker_entries) do
			love.graphics.printf(line, tip_x + pad, y, tip_w - pad * 2, "left")
			y = y + 14
		end
		y = y + 6
	end
	UI.drawRule(tip_x + pad, y, tip_w - pad * 2, 0.28)
	y = y + 8
	love.graphics.setFont(Fonts.get(13))
	UI.setColor(UI.colors.text)
	love.graphics.printf("Value " .. tostring(die.value), tip_x + pad, y, tip_w - pad * 2, "left")
	if die.locked then
		UI.setColor(info.boss_locked and UI.colors.purple or UI.colors.red)
		love.graphics.printf(info.boss_locked and "boss locked" or "locked", tip_x + pad, y, tip_w - pad * 2, "right")
	end
	y = y + 18
	if has_combo_info then
		if hi then
			local hc = getHandColor(hi)
			local combo_ref = (sub_state == "scoring") and round_combo or preview_combo
			local entry = combo_ref[hi]
			love.graphics.setColor(hc[1], hc[2], hc[3], 1)
			love.graphics.printf(Scoring.comboEntryName(entry), tip_x + pad, y, tip_w - pad * 2, "left")
		else
			UI.setColor(UI.colors.text_dark)
			love.graphics.printf("Not matched", tip_x + pad, y, tip_w - pad * 2, "left")
		end
	end
end

function Round:drawHandTooltip(hand, ref_x, ref_y, ref_w, mx, my)
	local example = hand_examples[hand.name]
	if not example then
		return
	end
	local die_size = 28
	local die_gap = 6
	local dice_row_w = #example * die_size + (#example - 1) * die_gap
	local pad = 12
	local tip_w = math.max(dice_row_w + pad * 2, 184)
	local tip_h = die_size + pad * 2 + 42
	local tip_x = ref_x - tip_w - 10
	if tip_x < 8 then
		tip_x = ref_x + ref_w + 10
	end
	local tip_y = UI.clamp(my - tip_h / 2, 8, love.graphics.getHeight() - tip_h - 8)
	UI.drawModalPanel(tip_x, tip_y, tip_w, tip_h, { border = UI.colors.accent_dim, border_width = 1, rule = false })
	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.accent)
	love.graphics.printf(hand.name, tip_x + pad, tip_y + 10, tip_w - pad * 2, "left")
	love.graphics.setFont(Fonts.get(11))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf(hand:getDisplayScore(), tip_x + pad, tip_y + 10, tip_w - pad * 2, "right")
	local dice_x = tip_x + (tip_w - dice_row_w) / 2
	local dice_y = tip_y + 36
	for j, val in ipairs(example) do
		UI.drawDie(dice_x + (j - 1) * (die_size + die_gap), dice_y, die_size, val, UI.colors.die_black)
	end
end

function Round:getBossContext()
	return boss_context
end

function Round:getSaveState(player)
	local saved_sub_state = sub_state
	if saved_sub_state == "rolling" or saved_sub_state == "rerolling" then
		saved_sub_state = "choosing"
	end
	saved_sub_state = normalizeSavedSubState(saved_sub_state)

	return {
		sub_state = saved_sub_state,
		pre_roll_timer = pre_roll_timer,
		score_display_timer = score_display_timer,
		round_score = round_score,
		round_target = getRoundTarget(player),
		round_combo = serializeCombo(round_combo),
		round_hand_total = round_hand_total,
		round_bonus = round_bonus,
		round_bonus_sources = copySourceList(round_bonus_sources),
		round_mult_bonus = round_mult_bonus,
		round_score_mult = round_score_mult,
		round_score_mult_sources = copySourceList(round_score_mult_sources),
		currency_earned = currency_earned,
		currency_breakdown = copyCurrencyBreakdown(currency_breakdown),
		dice_ability_results = copyArray(dice_ability_results),
	}
end

function Round:setBossContext(ctx)
	boss_context = ctx
end

return Round
