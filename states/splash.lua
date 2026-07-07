local UI = require("functions/ui")
local Fonts = require("functions/fonts")
local SaveLoad = require("functions/saveload")
local Tween = require("functions/tween")
local Updater = require("functions/updater")

local Splash = {}

local time_elapsed = 0
local floating_dice = {}
local has_save = false
local mouse_x, mouse_y = 0, 0

local title_anim = { scale = 1.0, alpha = 0, y_off = 0 }
local subtitle_anim = { alpha = 0, chars = 0 }
local button_anims = {}
local footer_anim = { alpha = 0 }
local title_glow_time = 0
local subtitle_text = "A Yahtzee Roguelike"
local splash_focus = 1
local splash_actions = {}
local splash_btn_count = 0

local function spawnDie(W, H, start_above)
	local depth = 0.3 + math.random() * 0.7
	local size = math.floor(22 + depth * 42)
	return {
		x = math.random(size, W - size),
		y = start_above and math.random(-H, -size) or math.random(-size, H),
		value = math.random(1, 6),
		size = size,
		fall_speed = 30 + depth * 70,
		sway_speed = 0.4 + math.random() * 0.8,
		sway_amount = 15 + math.random() * 25,
		phase = math.random() * math.pi * 2,
		alpha = 1,
		depth = depth,
		rot = math.random() * math.pi * 2,
		rot_speed = (math.random() - 0.5) * 0.6,
	}
end

function Splash:init()
	time_elapsed = 0
	has_save = SaveLoad.hasSave()
	floating_dice = {}
	mouse_x, mouse_y = love.mouse.getPosition()

	local W, H = love.graphics.getDimensions()
	for i = 1, 30 do
		table.insert(floating_dice, spawnDie(W, H, false))
	end

	title_anim = { scale = 1.15, alpha = 0, y_off = -30 }
	Tween.to(title_anim, 0.8, { scale = 1.0, alpha = 1, y_off = 0 }, "outBack")

	subtitle_anim = { alpha = 0, chars = 0 }
	Tween.to(subtitle_anim, 0.6, { alpha = 1 }, "outCubic")
	Tween.to(subtitle_anim, 1.2, { chars = #subtitle_text }, "outCubic")

	button_anims = {}
	local btn_count = has_save and 5 or 4
	for i = 1, btn_count do
		local ba = { alpha = 0, y_off = 30 }
		button_anims[i] = ba
		Tween.to(ba, 0.5, { alpha = 1, y_off = 0 }, "outBack")
	end

	footer_anim = { alpha = 0 }
	Tween.to(footer_anim, 0.8, { alpha = 1 }, "outCubic")

	title_glow_time = 0
	splash_focus = 1
end

function Splash:update(dt)
	time_elapsed = time_elapsed + dt
	title_glow_time = title_glow_time + dt
	mouse_x, mouse_y = love.mouse.getPosition()

	local W, H = love.graphics.getDimensions()

	for i, d in ipairs(floating_dice) do
		d.y = d.y + d.fall_speed * dt
		d.phase = d.phase + dt * d.sway_speed
		d.rot = d.rot + dt * d.rot_speed

		if d.y > H + d.size + 20 then
			floating_dice[i] = spawnDie(W, H, true)
		end
	end
end

function Splash:draw()
	local W, H = love.graphics.getDimensions()
	UI.drawBackdrop()

	for _, d in ipairs(floating_dice) do
		local sx = d.x + math.sin(d.phase) * d.sway_amount
		love.graphics.push()
		love.graphics.translate(sx + d.size / 2, d.y + d.size / 2)
		love.graphics.rotate(d.rot)
		love.graphics.setColor(UI.colors.die_white[1], UI.colors.die_white[2], UI.colors.die_white[3], 0.26 * d.depth)
		UI.roundRect("fill", -d.size / 2, -d.size / 2, d.size, d.size, d.size * 0.12)
		love.graphics.setColor(0.05, 0.05, 0.05, 0.28 * d.depth)
		love.graphics.circle("fill", 0, 0, d.size * 0.07)
		love.graphics.pop()
	end

	local margin = math.max(32, W * 0.055)
	local content_w = math.min(560, W * 0.48)
	local title_y = math.max(78, H * 0.16)

	love.graphics.setFont(Fonts.get(18))
	UI.setColor(UI.colors.accent)
	love.graphics.print("dice roguelike", margin, title_y - 34)

	love.graphics.setFont(Fonts.get(72))
	love.graphics.setColor(UI.colors.text[1], UI.colors.text[2], UI.colors.text[3], title_anim.alpha)
	love.graphics.printf("Let Die\nRide", margin, title_y, content_w, "left")

	love.graphics.setFont(Fonts.get(18))
	UI.setColor(UI.colors.text_dim)
	love.graphics.printf(
		"Roll a pool of dice, keep the best shape, then spend the winnings before the target outruns you.",
		margin,
		title_y + 168,
		math.min(440, content_w),
		"left"
	)

	local loop_y = title_y + 250
	local chip_w = math.min(132, (content_w - 24) / 3)
	local loop = {
		{ "1", "Roll" },
		{ "2", "Lock" },
		{ "3", "Score" },
	}
	for i, entry in ipairs(loop) do
		local x = margin + (i - 1) * (chip_w + 12)
		UI.drawPanel(x, loop_y, chip_w, 72, { color = UI.colors.panel_deep, radius = 5 })
		love.graphics.setFont(Fonts.get(13))
		UI.setColor(UI.colors.accent)
		love.graphics.print(entry[1], x + 12, loop_y + 10)
		love.graphics.setFont(Fonts.get(20))
		UI.setColor(UI.colors.text)
		love.graphics.print(entry[2], x + 12, loop_y + 34)
	end

	local panel_w = math.min(340, math.max(300, W * 0.30))
	local panel_h = has_save and 430 or 360
	local px = W - margin - panel_w
	local py = math.max(70, (H - panel_h) / 2)
	UI.drawPanel(px, py, panel_w, panel_h, { color = UI.colors.panel, border = UI.colors.accent_dim, border_width = 1, radius = 7 })

	love.graphics.setFont(Fonts.get(15))
	UI.setColor(UI.colors.text_dim)
	love.graphics.printf("choose a path", px + 22, py + 22, panel_w - 44, "left")

	local btn_w = panel_w - 44
	local btn_h = 50
	local btn_x = px + 22
	local btn_y = py + 58
	local btn_idx = 1
	local focus_idx = 0
	splash_actions = {}

	if has_save then
		focus_idx = focus_idx + 1
		splash_actions[focus_idx] = "continue_game"
		local ba = button_anims[btn_idx] or { y_off = 0 }
		self._continue_hovered = UI.drawButton("Continue run", btn_x, btn_y + ba.y_off, btn_w, btn_h, {
			font = Fonts.get(22),
			color = UI.colors.accent,
			hover_color = UI.colors.accent_soft,
			text_color = UI.colors.bg,
			radius = 5,
		})
		if splash_focus == focus_idx then
			UI.drawFocusRect(btn_x, btn_y + ba.y_off, btn_w, btn_h, 5)
		end
		btn_y = btn_y + 62
		btn_idx = btn_idx + 1
	else
		self._continue_hovered = false
	end

	focus_idx = focus_idx + 1
	splash_actions[focus_idx] = "start_game"
	local ba = button_anims[btn_idx] or { y_off = 0 }
	self._new_game_hovered = UI.drawButton("New run", btn_x, btn_y + ba.y_off, btn_w, btn_h, {
		font = Fonts.get(22),
		color = UI.colors.green,
		hover_color = UI.colors.green_light,
		radius = 5,
	})
	if splash_focus == focus_idx then
		UI.drawFocusRect(btn_x, btn_y + ba.y_off, btn_w, btn_h, 5)
	end
	btn_idx = btn_idx + 1
	btn_y = btn_y + 62

	focus_idx = focus_idx + 1
	splash_actions[focus_idx] = "tutorial"
	ba = button_anims[btn_idx] or { y_off = 0 }
	self._tutorial_hovered = UI.drawButton("Learn the table", btn_x, btn_y + ba.y_off, btn_w, btn_h, {
		font = Fonts.get(20),
		color = UI.colors.blue,
		hover_color = UI.colors.blue_hover,
		radius = 5,
	})
	if splash_focus == focus_idx then
		UI.drawFocusRect(btn_x, btn_y + ba.y_off, btn_w, btn_h, 5)
	end
	btn_idx = btn_idx + 1
	btn_y = btn_y + 62

	focus_idx = focus_idx + 1
	splash_actions[focus_idx] = "open_settings"
	ba = button_anims[btn_idx] or { y_off = 0 }
	self._settings_hovered = UI.drawButton("Settings", btn_x, btn_y + ba.y_off, btn_w, btn_h, {
		font = Fonts.get(20),
		color = UI.colors.panel_light,
		hover_color = UI.colors.panel_hover,
		radius = 5,
	})
	if splash_focus == focus_idx then
		UI.drawFocusRect(btn_x, btn_y + ba.y_off, btn_w, btn_h, 5)
	end
	btn_idx = btn_idx + 1
	btn_y = btn_y + 62

	focus_idx = focus_idx + 1
	splash_actions[focus_idx] = "exit"
	ba = button_anims[btn_idx] or { y_off = 0 }
	self._exit_hovered = UI.drawButton("Exit", btn_x, btn_y + ba.y_off, btn_w, btn_h, {
		font = Fonts.get(20),
		color = UI.colors.red,
		hover_color = UI.colors.red_flash,
		radius = 5,
	})
	if splash_focus == focus_idx then
		UI.drawFocusRect(btn_x, btn_y + ba.y_off, btn_w, btn_h, 5)
	end
	splash_btn_count = focus_idx

	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dark)
	love.graphics.print("v" .. Updater.getVersion(), margin, H - 30)

	self._update_hovered = false
	if Updater.isUpdateAvailable() then
		local update_text = "v" .. Updater.getLatestVersion() .. " available"
		local tw = Fonts.get(12):getWidth(update_text)
		local tx = W - margin - tw
		local ty = H - 30
		local mx, my = love.mouse.getPosition()
		self._update_hovered = mx >= tx and mx <= tx + tw and my >= ty and my <= ty + 16
		UI.setColor(UI.colors.green)
		love.graphics.print(update_text, tx, ty)
	end
end

function Splash:mousepressed(x, y, button)
	if button == 1 then
		if self._update_hovered and Updater.isUpdateAvailable() then
			Updater.openDownloadPage()
			return nil
		elseif self._continue_hovered then
			return "continue_game"
		elseif self._new_game_hovered then
			return "start_game"
		elseif self._tutorial_hovered then
			return "tutorial"
		elseif self._settings_hovered then
			return "open_settings"
		elseif self._exit_hovered then
			return "exit"
		end
	end
	return nil
end

function Splash:keypressed(key)
	if splash_btn_count > 0 then
		if key == "up" then
			splash_focus = splash_focus - 1
			if splash_focus < 1 then
				splash_focus = splash_btn_count
			end
			return nil
		elseif key == "down" then
			splash_focus = splash_focus + 1
			if splash_focus > splash_btn_count then
				splash_focus = 1
			end
			return nil
		end
	end
	if key == "return" or key == "space" then
		if splash_actions[splash_focus] then
			return splash_actions[splash_focus]
		end
		if has_save then
			return "continue_game"
		end
		return "start_game"
	elseif key == "escape" then
		return "exit"
	end
	return nil
end

return Splash
