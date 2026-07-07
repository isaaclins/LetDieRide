local UI = require("functions/ui")
local Fonts = require("functions/fonts")
local Tween = require("functions/tween")
local Particles = require("functions/particles")
local CoinAnim = require("functions/coin_anim")

local GameOver = {}

local time_elapsed = 0
local title_anim = { y = 0, scale = 1, alpha = 0 }
local stats_anims = {}
local seed_anim = { alpha = 0 }
local btn_anims = {}
local shake = { x = 0, y = 0, intensity = 0 }
local drift_spawned = false
local go_focus = 1

local function getDieColor(die)
	if die.color == "blue" then
		return UI.colors.die_blue
	elseif die.color == "green" then
		return UI.colors.die_green
	elseif die.color == "red" then
		return UI.colors.die_red
	end
	return UI.colors.die_black
end

local function drawDiceGrid(dice, x, y, w, die_size, prefix)
	local gap = 8
	local max_per_row = math.max(1, math.floor((w + gap) / (die_size + gap)))
	for i, die in ipairs(dice or {}) do
		local row = math.floor((i - 1) / max_per_row)
		local col = (i - 1) % max_per_row
		local dx = x + col * (die_size + gap)
		local dy = y + row * (die_size + 24)
		UI.drawDie(dx, dy, die_size, die.value, getDieColor(die), nil, false, false, die.glow_color, false, die.items, nil, nil, nil, die.stickers)
		love.graphics.setFont(Fonts.get(9))
		UI.setColor(UI.colors.text_dim)
		love.graphics.printf(prefix .. i, dx - 8, dy + die_size + 3, die_size + 16, "center")
	end
	return math.max(1, math.ceil(#(dice or {}) / max_per_row))
end

function GameOver:init()
	time_elapsed = 0
	drift_spawned = false
	go_focus = 1

	title_anim = { y = -200, scale = 2.0, alpha = 0 }
	Tween.to(title_anim, 0.7, { y = 0, scale = 1.0, alpha = 1 }, "outElastic", function()
		shake.intensity = 10
	end)

	stats_anims = {}
	for i = 1, 5 do
		stats_anims[i] = { alpha = 0, y_off = 20, count_val = 0 }
	end

	seed_anim = { alpha = 0 }

	btn_anims = {}
	for i = 1, 2 do
		btn_anims[i] = { alpha = 0, y_off = 30 }
	end
end

function GameOver:update(dt)
	time_elapsed = time_elapsed + dt

	if shake.intensity > 0 then
		shake.intensity = shake.intensity * (1 - dt * 6)
		shake.x = (math.random() - 0.5) * shake.intensity * 2
		shake.y = (math.random() - 0.5) * shake.intensity * 2
		if shake.intensity < 0.3 then
			shake.intensity = 0
			shake.x = 0
			shake.y = 0
		end
	end

	for i, sa in ipairs(stats_anims) do
		local reveal_at = 0.8 + (i - 1) * 0.3
		if time_elapsed > reveal_at and sa.alpha < 1 then
			sa.alpha = math.min(1, sa.alpha + dt * 4)
			sa.y_off = sa.y_off * math.max(0, 1 - dt * 8)
		end
	end

	local seed_reveal = 0.8 + #stats_anims * 0.3
	if time_elapsed > seed_reveal then
		seed_anim.alpha = math.min(1, seed_anim.alpha + dt * 3)
	end

	local btn_reveal = seed_reveal + 0.4
	for i, ba in ipairs(btn_anims) do
		local at = btn_reveal + (i - 1) * 0.15
		if time_elapsed > at and ba.alpha < 1 then
			ba.alpha = math.min(1, ba.alpha + dt * 4)
			ba.y_off = ba.y_off * math.max(0, 1 - dt * 8)
		end
	end

	if not drift_spawned and time_elapsed > 0.5 then
		drift_spawned = true
		local W, H = love.graphics.getDimensions()
		Particles.drift(0, 0, W, H, { 0.9, 0.15, 0.15, 0.25 }, 40)
	end
end

function GameOver:draw(player)
	local W, H = love.graphics.getDimensions()

	love.graphics.push()
	love.graphics.translate(shake.x, shake.y)

	UI.drawBackdrop()
	love.graphics.setColor(UI.colors.red[1], UI.colors.red[2], UI.colors.red[3], 0.08)
	love.graphics.circle("fill", W * 0.22, H * 0.26, math.max(W, H) * 0.28)

	local margin = W < 1120 and 32 or 56
	local top = H < 620 and 62 or 82
	local left_w = math.min(380, W * 0.36)
	local right_x = margin + left_w + 28
	local right_w = W - right_x - margin
	local content_h = H - top - 92

	love.graphics.setFont(Fonts.get(13))
	UI.setColor(UI.colors.red)
	love.graphics.print("run ended", margin, top)
	love.graphics.setFont(Fonts.get((W < 1400 or H < 760) and 54 or 68))
	UI.setColor(UI.colors.text)
	love.graphics.printf("The table caught up.", margin, top + 20 + title_anim.y * 0.05, left_w, "left")

	local stat_y = top + 154
	local stat_h = 70
	local round_value = math.floor(UI.lerp(0, player.round, math.min(1, math.max(0, (time_elapsed - 1.0) / 0.55))))
	UI.drawMetric("round reached", tostring(round_value), margin, stat_y, left_w, stat_h, {
		value_font = Fonts.get(34),
		value_color = UI.colors.accent,
	})
	UI.drawMetric("final chips", UI.abbreviate(player.currency), margin, stat_y + stat_h + 12, left_w, stat_h, {
		value_font = Fonts.get(34),
		value_color = UI.colors.green_light,
	})

	if player.seed and #player.seed > 0 then
		UI.drawPanel(margin, stat_y + (stat_h + 12) * 2, left_w, 54, { color = UI.colors.panel_deep, radius = 5 })
		love.graphics.setFont(Fonts.get(11))
		UI.setColor(UI.colors.text_dark)
		love.graphics.print("seed", margin + 14, stat_y + (stat_h + 12) * 2 + 10)
		love.graphics.setFont(Fonts.get(15))
		UI.setColor(UI.colors.text_dim)
		love.graphics.print(player.seed, margin + 14, stat_y + (stat_h + 12) * 2 + 28)
	end

	UI.drawModalPanel(right_x, top, right_w, content_h, {
		label = "run recap",
		title = "What you built",
		border = UI.colors.red,
		border_width = 1,
	})

	local y = top + 88
	local pad = 22
	UI.drawSectionLabel("active dice", right_x + pad, y, right_w - pad * 2, UI.colors.accent)
	y = y + 24
	local die_size = W < 1120 and 42 or 50
	local dice_rows = drawDiceGrid(player.dice_pool or {}, right_x + pad, y, right_w - pad * 2, die_size, "A")
	y = y + dice_rows * (die_size + 24) + 14

	if #(player.dice_bench or {}) > 0 then
		UI.drawSectionLabel("bench dice", right_x + pad, y, right_w - pad * 2, UI.colors.text_dark)
		y = y + 22
		local bench_size = math.max(30, die_size - 10)
		local bench_rows = drawDiceGrid(player.dice_bench or {}, right_x + pad, y, right_w - pad * 2, bench_size, "B")
		y = y + bench_rows * (bench_size + 24) + 14
	end

	UI.drawRule(right_x + pad, y, right_w - pad * 2, 0.28)
	y = y + 18
	UI.drawSectionLabel("relics, die mods, stickers", right_x + pad, y, right_w - pad * 2, UI.colors.accent)
	y = y + 24

	local item_names = {}
	for _, item in ipairs(player.relic_loadout or player.items or {}) do
		item_names[#item_names + 1] = item.name
	end
	local function collectDieMods(prefix, dice)
		for di, die in ipairs(dice or {}) do
			for _, item in ipairs(die.items or {}) do
				item_names[#item_names + 1] = prefix .. di .. ": " .. item.name
			end
			for _, sticker in pairs(die.stickers or {}) do
				if (sticker.stacks or 0) > 0 then
					item_names[#item_names + 1] = prefix .. di .. ": " .. sticker.name .. " x" .. tostring(sticker.stacks)
				end
			end
		end
	end
	collectDieMods("A", player.dice_pool)
	collectDieMods("B", player.dice_bench)
	if #item_names == 0 then
		love.graphics.setFont(Fonts.get(15))
		UI.setColor(UI.colors.text_dark)
		love.graphics.printf("No relics, die mods, or stickers this run.", right_x + pad, y, right_w - pad * 2, "left")
	else
		love.graphics.setFont(Fonts.get(14))
		UI.setColor(UI.colors.text_dim)
		love.graphics.printf(table.concat(item_names, "  /  "), right_x + pad, y, right_w - pad * 2, "left")
	end

	local btn_w, btn_h = 210, 46
	local btn_gap = 14
	local total_w = btn_w * 2 + btn_gap
	local btn_x = right_x + right_w - total_w - 22
	local btn_y = top + content_h - 90

	local ba1 = btn_anims[1] or { alpha = 1, y_off = 0 }
	self._retry_hovered = UI.drawButton("Play again", btn_x, btn_y + ba1.y_off, btn_w, btn_h, {
		font = Fonts.get(20),
		color = UI.colors.green,
		hover_color = UI.colors.green_light,
	})
	if go_focus == 1 then
		UI.drawFocusRect(btn_x, btn_y + ba1.y_off, btn_w, btn_h, 5)
	end

	local ba2 = btn_anims[2] or { alpha = 1, y_off = 0 }
	self._menu_hovered = UI.drawButton("Menu", btn_x + btn_w + btn_gap, btn_y + ba2.y_off, btn_w, btn_h, {
		font = Fonts.get(20),
		color = UI.colors.panel_light,
		hover_color = UI.colors.panel_hover,
	})
	if go_focus == 2 then
		UI.drawFocusRect(btn_x + btn_w + btn_gap, btn_y + ba2.y_off, btn_w, btn_h, 5)
	end

	love.graphics.pop()
end

function GameOver:mousepressed(x, y, button)
	if button ~= 1 then
		return nil
	end

	if self._retry_hovered then
		return "start_game"
	elseif self._menu_hovered then
		return "restart"
	end
	return nil
end

function GameOver:keypressed(key)
	if time_elapsed < 2.0 then
		return nil
	end
	if key == "up" or key == "down" then
		go_focus = go_focus == 1 and 2 or 1
		return nil
	elseif key == "return" or key == "space" then
		return go_focus == 1 and "start_game" or "restart"
	elseif key == "escape" then
		return "restart"
	end
	return nil
end

return GameOver
