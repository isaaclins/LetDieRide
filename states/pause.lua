local UI = require("functions/ui")
local Fonts = require("functions/fonts")
local RNG = require("functions/rng")
local Tween = require("functions/tween")

local Pause = {}

local panel_anim = { scale = 0.8, alpha = 0 }
local btn_anims = {}
local anim_init = false
local pause_focus = 1
local pause_actions = { "resume", "settings", "save_and_menu", "save_and_exit" }

local function initAnims()
	panel_anim = { scale = 0.8, alpha = 0 }
	Tween.to(panel_anim, 0.3, { scale = 1.0, alpha = 1 }, "outBack")

	btn_anims = {}
	for i = 1, 4 do
		btn_anims[i] = { alpha = 0, y_off = 15 }
		Tween.to(btn_anims[i], 0.3, { alpha = 1, y_off = 0 }, "outCubic")
	end
	pause_focus = 1
	anim_init = true
end

function Pause:draw()
	if not anim_init then
		initAnims()
	end

	local W, H = love.graphics.getDimensions()
	love.graphics.setColor(0, 0, 0, 0.64 * panel_anim.alpha)
	love.graphics.rectangle("fill", 0, 0, W, H)

	local panel_w = math.min(420, W - 64)
	local panel_h = 330
	local px = (W - panel_w) / 2
	local py = (H - panel_h) / 2
	love.graphics.push()
	love.graphics.translate(px + panel_w / 2, py + panel_h / 2)
	love.graphics.scale(panel_anim.scale, panel_anim.scale)
	love.graphics.translate(-(px + panel_w / 2), -(py + panel_h / 2))
	UI.drawPanel(px, py, panel_w, panel_h, { color = UI.colors.panel, border = UI.colors.accent_dim, border_width = 1, radius = 7 })

	love.graphics.setFont(Fonts.get(13))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf("table paused", px + 24, py + 24, panel_w - 48, "left")
	love.graphics.setFont(Fonts.get(38))
	UI.setColor(UI.colors.text)
	love.graphics.printf("Take a beat", px + 24, py + 42, panel_w - 48, "left")

	local btn_w = panel_w - 48
	local btn_h = 44
	local btn_x = px + 24
	local btn_y = py + 104

	self._resume_hovered = UI.drawButton("Resume", btn_x, btn_y, btn_w, btn_h, {
		font = Fonts.get(20),
		color = UI.colors.green,
		hover_color = UI.colors.green_light,
		radius = 5,
	})
	if pause_focus == 1 then
		UI.drawFocusRect(btn_x, btn_y, btn_w, btn_h, 5)
	end

	self._settings_hovered = UI.drawButton("Settings", btn_x, btn_y + 54, btn_w, btn_h, {
		font = Fonts.get(18),
		color = UI.colors.panel_light,
		hover_color = UI.colors.panel_hover,
		radius = 5,
	})
	if pause_focus == 2 then
		UI.drawFocusRect(btn_x, btn_y + 54, btn_w, btn_h, 5)
	end

	self._menu_hovered = UI.drawButton("Save and menu", btn_x, btn_y + 108, btn_w, btn_h, {
		font = Fonts.get(18),
		color = UI.colors.blue,
		hover_color = UI.colors.blue_hover,
		radius = 5,
	})
	if pause_focus == 3 then
		UI.drawFocusRect(btn_x, btn_y + 108, btn_w, btn_h, 5)
	end

	self._exit_hovered = UI.drawButton("Save and exit", btn_x, btn_y + 162, btn_w, btn_h, {
		font = Fonts.get(18),
		color = UI.colors.red,
		hover_color = UI.colors.red_flash,
		radius = 5,
	})
	if pause_focus == 4 then
		UI.drawFocusRect(btn_x, btn_y + 162, btn_w, btn_h, 5)
	end

	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dark)
	local seed = RNG.getSeed()
	local footer = #seed > 0 and ("Esc resumes  |  seed " .. seed) or "Esc resumes"
	love.graphics.printf(footer, px + 24, py + panel_h - 28, panel_w - 48, "center")
	love.graphics.pop()
end

function Pause:mousepressed(x, y, button)
	if button ~= 1 then
		return nil
	end

	if self._resume_hovered then
		anim_init = false
		return "resume"
	elseif self._settings_hovered then
		return "settings"
	elseif self._menu_hovered then
		anim_init = false
		return "save_and_menu"
	elseif self._exit_hovered then
		anim_init = false
		return "save_and_exit"
	end
	return nil
end

function Pause:keypressed(key)
	if key == "up" then
		pause_focus = pause_focus - 1
		if pause_focus < 1 then
			pause_focus = 4
		end
		return nil
	elseif key == "down" then
		pause_focus = pause_focus + 1
		if pause_focus > 4 then
			pause_focus = 1
		end
		return nil
	elseif key == "return" or key == "space" then
		if pause_focus == 1 or pause_focus == 3 or pause_focus == 4 then
			anim_init = false
		end
		return pause_actions[pause_focus]
	elseif key == "escape" then
		anim_init = false
		return "resume"
	end
	return nil
end

return Pause
