local UI = require("functions/ui")
local Fonts = require("functions/fonts")
local Tween = require("functions/tween")

local Tutorial = {}

local step = 0
local active = false
local waiting_for = nil
local anim = { highlight_x = 0, highlight_y = 0, highlight_w = 0, highlight_h = 0, alpha = 0 }
local panel_anim = { alpha = 0, y_off = 20 }
local step_ready = false
local skip_hovered = false
local paused_for_step = false
local completed = false
local pending_advance = false
local advance_delay = 0

local steps = {}

local function buildSteps(W, H)
	local narrow = W < 1120
	local gap = narrow and 12 or 18
	local left_w = narrow and 218 or 252
	local right_w = narrow and 224 or 252
	local side_y = 94
	local action_h = 116
	local action_y = H - action_h
	local center_x = 16 + left_w + gap
	local center_w = W - center_x - right_w - gap - 16
	local shop_margin = 18
	local shop_gap = W < 1120 and 12 or 16
	local shop_top = 178
	local shop_bottom = 84
	local shop_col_w = (W - shop_margin * 2 - shop_gap * 2) / 3

	steps = {
		-- 1: Welcome
		{
			title = "Read the table from left to right.",
			body = "The left rail answers whether this roll clears. The middle is your dice. The right rail is the hand table.",
			highlight = nil,
			wait_for = "click",
			phase = "intro",
		},
		-- 2: Wait for pre_roll to finish
		{
			title = "",
			body = "",
			highlight = nil,
			wait_for = "sub_state:choosing",
			phase = "round",
			silent = true,
		},
		-- 3: Target score
		{
			title = "Target first.",
			body = "This is the number your score must beat. The top bar keeps round, target, rerolls, and chips visible.",
			highlight = function()
				return { x = 12, y = 12, w = W - 24, h = 64 }
			end,
			wait_for = "click",
			phase = "round",
		},
		-- 4: Rerolls
		{
			title = "Rerolls",
			body = "Rerolls live in the top bar and on the action button. Use them to reshape the hand before scoring.",
			highlight = function()
				return { x = W * 0.66, y = 12, w = W * 0.18, h = 64 }
			end,
			wait_for = "click",
			phase = "round",
		},
		-- 5: Dice
		{
			title = "Your Dice",
			body = "The dice sit in the center because this is where you make the round. Pink outlines show the dice currently scoring.",
			highlight = function()
				return { x = center_x, y = side_y + 60, w = center_w, h = math.max(160, action_y - side_y - 86) }
			end,
			wait_for = "click",
			phase = "round",
		},
		-- 6: Hand reference
		{
			title = "Hand reference",
			body = "Players check the right rail when they ask, \"what hand do I have?\" Active hands highlight as the dice change.",
			highlight = function()
				return { x = W - right_w - 16, y = side_y, w = right_w, h = math.max(280, H - side_y - action_h - 16) }
			end,
			wait_for = "click",
			phase = "round",
		},
		-- 7: Score preview
		{
			title = "Can this roll clear?",
			body = "The left rail answers the main question immediately: current score, needed target, progress, and the score plan.",
			highlight = function()
				return { x = 16, y = side_y, w = left_w, h = math.max(280, H - side_y - action_h - 16) }
			end,
			wait_for = "click",
			phase = "round",
		},
		-- 8: Lock a die
		{
			title = "Lock a die.",
			body = "Click a die to lock it. Locked dice keep their value when you reroll the rest.",
			highlight = function()
				return { x = center_x, y = side_y + 60, w = center_w, h = math.max(160, action_y - side_y - 86) }
			end,
			wait_for = "action:lock",
			phase = "round",
			arrow_text = "Lock a die",
		},
		-- 9: Reroll
		{
			title = "Reroll the rest.",
			body = "The left action spends one reroll. Locked dice stay still; unlocked dice roll again.",
			highlight = function()
				return { x = center_x, y = action_y + 22, w = center_w / 2 - 10, h = 58 }
			end,
			wait_for = "action:reroll",
			phase = "round",
			arrow_text = "Click Reroll",
		},
		-- 10: After reroll
		{
			title = "The plan updates.",
			body = "After every roll, the left rail recalculates the best score path. Keep shaping until the rail says it clears.",
			highlight = function()
				return { x = 16, y = side_y, w = left_w, h = math.max(280, H - side_y - action_h - 16) }
			end,
			wait_for = "click",
			phase = "round",
		},
		-- 11: Score button
		{
			title = "Score when it clears.",
			body = "The right action submits the hand. If the score beats the target, you earn chips and visit the shop.",
			highlight = function()
				return { x = center_x + center_w / 2 + 10, y = action_y + 22, w = center_w / 2 - 10, h = 58 }
			end,
			wait_for = "action:score",
			phase = "round",
			arrow_text = "Click Score",
		},
		-- 12: Wait for scoring animation
		{
			title = "",
			body = "",
			highlight = nil,
			wait_for = "sub_state:scoring_done",
			phase = "round",
			silent = true,
		},
		-- 13: Score result
		{
			title = "The result explains the payout.",
			body = "The score panel shows the scoring hand, target result, and chip breakdown before you continue.",
			highlight = function()
				local panel_w = math.min(520, W - 80)
				local px = (W - panel_w) / 2
				return { x = px - 10, y = H * 0.12 - 10, w = panel_w + 20, h = 380 }
			end,
			wait_for = "state:shop",
			phase = "round",
			arrow_text = "Continue to the shop",
		},
		-- 15: Shop - hand upgrades
		{
			title = "Change dice.",
			body = "The left shop column answers, \"which die would solve this faster?\" Your first die or hand upgrade is free.",
			highlight = function()
				return { x = shop_margin, y = shop_top, w = shop_col_w, h = H - shop_top - shop_bottom }
			end,
			wait_for = "click",
			phase = "shop",
		},
		-- 16: Shop - dice
		{
			title = "Add powers.",
			body = "The middle column is for relics and stickers. Relics stay with you; stickers attach to a chosen die.",
			highlight = function()
				return { x = shop_margin + shop_col_w + shop_gap, y = shop_top, w = shop_col_w, h = H - shop_top - shop_bottom }
			end,
			wait_for = "click",
			phase = "shop",
		},
		-- 17: Shop - items
		{
			title = "Raise scoring.",
			body = "The right column upgrades the hands you already make. This is the fastest route when a hand keeps appearing.",
			highlight = function()
				return { x = shop_margin + (shop_col_w + shop_gap) * 2, y = shop_top, w = shop_col_w, h = H - shop_top - shop_bottom }
			end,
			wait_for = "click",
			phase = "shop",
		},
		-- 18: Shop - extra die
		{
			title = "Grow the pool.",
			body = "The dice shelf shows your build at all times. The plus slot buys another die when you have room.",
			highlight = function()
				local count = 5
				local max_total = W * 0.7
				local die_size = math.min(60, math.floor((max_total - count * 8) / (count + 1)))
				local gap = math.min(12, math.floor((max_total - (count + 1) * die_size) / math.max(count, 1)))
				local total = (count + 1) * die_size + count * gap
				local start_x = (W - total) / 2
				local gx = start_x + count * (die_size + gap)
				return { x = gx - 5, y = 75, w = die_size + 10, h = die_size + 25 }
			end,
			wait_for = "click",
			phase = "shop",
		},
		-- 19: Shop - continue
		{
			title = "Leave when the build is better.",
			body = "When the next target feels covered, start the next round from the bottom action.",
			highlight = function()
				local btn_w = 220
				return { x = (W - btn_w) / 2, y = H - 70, w = btn_w, h = 54 }
			end,
			wait_for = "action:continue",
			phase = "shop",
			arrow_text = "Click Next round",
		},
		-- 20: Done
		{
			title = "You know where to look.",
			body = "Left asks if the roll clears. Center changes the dice. Right explains hands. Shop choices follow the same logic.",
			highlight = nil,
			wait_for = "click",
			phase = "outro",
		},
	}
end

function Tutorial:init()
	step = 1
	active = true
	completed = false
	paused_for_step = false
	pending_advance = false
	advance_delay = 0

	local W, H = love.graphics.getDimensions()
	buildSteps(W, H)

	anim = { highlight_x = W / 2, highlight_y = H / 2, highlight_w = 0, highlight_h = 0, alpha = 0 }
	Tween.to(anim, 0.3, { alpha = 1 }, "outCubic")
	panel_anim = { alpha = 0, y_off = 20 }
	Tween.to(panel_anim, 0.4, { alpha = 1, y_off = 0 }, "outCubic")

	step_ready = true
	self:applyStep()
end

function Tutorial:isActive()
	return active
end

function Tutorial:isCompleted()
	return completed
end

function Tutorial:getPhase()
	if step < 1 or step > #steps then
		return nil
	end
	return steps[step].phase
end

function Tutorial:isSilent()
	if step < 1 or step > #steps then
		return false
	end
	return steps[step].silent == true
end

function Tutorial:shouldBlockInput()
	if not active then
		return false
	end
	if step < 1 or step > #steps then
		return false
	end
	local s = steps[step]
	if s.silent then
		return false
	end
	if s.wait_for == "click" then
		return true
	end
	return false
end

function Tutorial:applyStep()
	if step < 1 or step > #steps then
		return
	end
	local W, H = love.graphics.getDimensions()
	buildSteps(W, H)

	local s = steps[step]
	if s.highlight then
		local r = s.highlight()
		Tween.to(anim, 0.35, {
			highlight_x = r.x,
			highlight_y = r.y,
			highlight_w = r.w,
			highlight_h = r.h,
		}, "outCubic")
	else
		Tween.to(anim, 0.35, {
			highlight_x = 0,
			highlight_y = 0,
			highlight_w = W,
			highlight_h = H,
		}, "outCubic")
	end

	panel_anim = { alpha = 0, y_off = 15 }
	Tween.to(panel_anim, 0.3, { alpha = 1, y_off = 0 }, "outCubic")
	step_ready = true
end

function Tutorial:advance()
	if not active then
		return
	end
	step = step + 1
	if step > #steps then
		self:finish()
		return
	end
	self:applyStep()
end

function Tutorial:finish()
	active = false
	completed = true
	step = 0
end

function Tutorial:update(dt)
	if not active then
		return
	end
	if advance_delay > 0 then
		advance_delay = advance_delay - dt
		if advance_delay <= 0 then
			advance_delay = 0
			if pending_advance then
				pending_advance = false
				self:advance()
			end
		end
	end
end

function Tutorial:notifyAction(action)
	if not active then
		return
	end
	if pending_advance then
		return
	end
	if step < 1 or step > #steps then
		return
	end
	local s = steps[step]

	if s.wait_for == "action:" .. action then
		pending_advance = true
		advance_delay = 0.3
	end
end

function Tutorial:notifySubState(sub_state, extra)
	if not active then
		return
	end
	if pending_advance then
		return
	end
	if step < 1 or step > #steps then
		return
	end
	local s = steps[step]

	if s.wait_for == "sub_state:" .. sub_state then
		pending_advance = true
		advance_delay = 0.15
	end

	if s.wait_for == "sub_state:scoring_done" and sub_state == "scoring" then
		if extra and extra.timer and extra.timer > 2.0 then
			pending_advance = true
			advance_delay = 0.1
		end
	end
end

function Tutorial:notifyStateChange(new_state)
	if not active then
		return
	end
	if pending_advance then
		return
	end
	if step < 1 or step > #steps then
		return
	end
	local s = steps[step]
	if s.wait_for == "state:" .. new_state then
		pending_advance = true
		advance_delay = 0.5
	end
end

function Tutorial:draw()
	if not active then
		return
	end
	if step < 1 or step > #steps then
		return
	end
	local s = steps[step]
	if s.silent then
		return
	end

	local W, H = love.graphics.getDimensions()

	if anim.highlight_w > 0 and anim.highlight_h > 0 then
		if anim.highlight_w >= W - 1 and anim.highlight_h >= H - 1 then
			love.graphics.setColor(0, 0, 0, 0.75 * anim.alpha)
			love.graphics.rectangle("fill", 0, 0, W, H)
		else
			UI.drawSpotlight(
				anim.highlight_x,
				anim.highlight_y,
				anim.highlight_w,
				anim.highlight_h,
				0.7 * anim.alpha,
				10
			)
		end
	end

	local panel_w = 340
	local panel_x, panel_y

	if s.highlight then
		local r = s.highlight()
		local center_x = r.x + r.w / 2
		panel_x = math.max(12, math.min(center_x - panel_w / 2, W - panel_w - 12))

		if r.y > H * 0.5 then
			panel_y = r.y - 160
		else
			panel_y = r.y + r.h + 16
		end
		panel_y = math.max(12, math.min(panel_y, H - 200))
	else
		panel_x = (W - panel_w) / 2
		panel_y = H * 0.3
	end

	panel_y = panel_y + panel_anim.y_off

	love.graphics.setColor(1, 1, 1, panel_anim.alpha)
	local arrow = s.arrow_text or "Click to continue"
	UI.drawTutorialPanel(panel_x, panel_y, panel_w, s.title, s.body, { arrow_text = arrow })

	local visible_step = 0
	local visible_total = 0
	for i, st in ipairs(steps) do
		if not st.silent then
			visible_total = visible_total + 1
			if i <= step then
				visible_step = visible_total
			end
		end
	end
	local step_text = visible_step .. " / " .. visible_total
	love.graphics.setFont(Fonts.get(11))
	love.graphics.setColor(
		UI.colors.text_dark[1],
		UI.colors.text_dark[2],
		UI.colors.text_dark[3],
		panel_anim.alpha * 0.7
	)
	love.graphics.printf(step_text, 0, H - 30, W * 0.5, "center")

	local skip_font = Fonts.get(14)
	local skip_text = "Skip Tutorial"
	local skip_w = skip_font:getWidth(skip_text) + 20
	local skip_x = W - skip_w - 12
	local skip_y = H - 36
	local mx, my = love.mouse.getPosition()
	skip_hovered = UI.pointInRect(mx, my, skip_x, skip_y, skip_w, 28)

	love.graphics.setFont(skip_font)
	if skip_hovered then
		love.graphics.setColor(UI.colors.red[1], UI.colors.red[2], UI.colors.red[3], panel_anim.alpha)
	else
		love.graphics.setColor(
			UI.colors.text_dim[1],
			UI.colors.text_dim[2],
			UI.colors.text_dim[3],
			panel_anim.alpha * 0.7
		)
	end
	love.graphics.printf(skip_text, skip_x, skip_y + 4, skip_w, "center")
end

function Tutorial:mousepressed(x, y, button)
	if not active then
		return false
	end
	if step < 1 or step > #steps then
		return false
	end

	if skip_hovered then
		self:finish()
		return true
	end

	local s = steps[step]
	if s.silent then
		return false
	end

	if s.wait_for == "click" then
		self:advance()
		return true
	end

	return false
end

function Tutorial:keypressed(key)
	if not active then
		return false
	end
	if step < 1 or step > #steps then
		return false
	end
	local s = steps[step]
	if s.silent then
		return false
	end

	if key == "escape" then
		self:finish()
		return true
	end

	if s.wait_for == "click" then
		if key == "return" or key == "space" then
			self:advance()
			return true
		end
	end

	return false
end

return Tutorial
