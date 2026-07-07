local UI = require("functions/ui")
local Fonts = require("functions/fonts")
local Settings = require("functions/settings")

local SettingsState = {}

local dragging = nil
local from_pause = false
local sub_view = "main"
local listening_action = nil
local settings_focus = 1
local kb_focus = 1

local main_focus_items = {
	{ type = "slider", key = "master_volume" },
	{ type = "slider", key = "music_volume" },
	{ type = "toggle", key = "pause_on_unfocus" },
	{ type = "toggle", key = "screenshake" },
	{ type = "toggle", key = "show_fps" },
	{ type = "toggle", key = "vsync" },
	{ type = "toggle", key = "fullscreen" },
	{ type = "button", action = "back" },
	{ type = "button", action = "keys" },
	{ type = "button", action = "reset" },
}

local keybind_actions = {
	{ setting = "keybind_select_next", label = "Select Next Die" },
	{ setting = "keybind_move_left", label = "Move Left" },
	{ setting = "keybind_move_right", label = "Move Right" },
	{ setting = "keybind_toggle_lock", label = "Toggle Lock" },
	{ setting = "keybind_reroll", label = "Reroll" },
	{ setting = "keybind_score", label = "Score / Confirm" },
	{ setting = "keybind_sort_cycle", label = "Cycle Sort Mode" },
	{ setting = "keybind_show_tooltip", label = "Toggle Die Info" },
}

function SettingsState:init(opts)
	opts = opts or {}
	from_pause = opts.from_pause or false
	dragging = nil
	sub_view = "main"
	listening_action = nil
	settings_focus = 1
	kb_focus = 1
end

local function drawSlider(label, x, y, w, value, key)
	local row_h = 58
	UI.drawRow(x, y, w, row_h, { color = UI.colors.panel_light, radius = 5 })

	local h = 8
	local knob_r = 12
	local track_x = x + 16
	local track_w = w - 32
	local track_y = y + 36

	love.graphics.setFont(Fonts.get(15))
	UI.setColor(UI.colors.text)
	love.graphics.print(label, x + 16, y + 11)

	local pct_text = tostring(math.floor(value * 100)) .. "%"
	UI.setColor(UI.colors.accent)
	love.graphics.printf(pct_text, x + 16, y + 11, w - 32, "right")

	UI.setColor(UI.colors.panel_light)
	UI.roundRect("fill", track_x, track_y, track_w, h, 4)

	local fill_w = value * track_w
	UI.setColor(UI.colors.accent)
	UI.roundRect("fill", track_x, track_y, fill_w, h, 4)

	local knob_x = track_x + fill_w
	local knob_y = track_y + h / 2
	love.graphics.setColor(1, 1, 1, 1)
	love.graphics.circle("fill", knob_x, knob_y, knob_r)
	UI.setColor(UI.colors.accent)
	love.graphics.circle("fill", knob_x, knob_y, knob_r - 2)

	return {
		key = key,
		x = x,
		y = track_y - knob_r,
		w = w,
		h = h + knob_r * 2,
		track_x = track_x,
		track_w = track_w,
	}
end

local function drawToggle(label, x, y, w, value, key)
	local row_h = 42
	local hovered = UI.drawRow(x, y, w, row_h, { color = UI.colors.panel_light, radius = 5 })
	love.graphics.setFont(Fonts.get(15))
	UI.setColor(UI.colors.text)
	love.graphics.print(label, x + 14, y + 12)

	local switch = UI.drawSwitch(x + w - 60, y + 9, value)

	return {
		key = key,
		x = x,
		y = y,
		w = w,
		h = row_h,
		is_toggle = true,
		hovered = hovered,
		switch = switch,
	}
end

function SettingsState:draw()
	local W, H = love.graphics.getDimensions()

	if from_pause then
		UI.drawScrim(0.76)
	else
		UI.drawBackdrop()
	end

	if sub_view == "keybinds" then
		self:drawKeybindsView(W, H)
	else
		self:drawMainView(W, H)
	end
end

function SettingsState:drawMainView(W, H)
	local panel_w = math.min(760, W - 48)
	local panel_h = math.min(540, H - 48)
	local px = (W - panel_w) / 2
	local py = (H - panel_h) / 2

	UI.drawModalPanel(px, py, panel_w, panel_h, { label = "game controls", title = "Settings" })

	local content_y = py + 88
	local gap = 18
	local col_w = (panel_w - 54 - gap) / 2
	local left_x = px + 18
	local right_x = left_x + col_w + gap
	local row_y = content_y

	self._sliders = {}
	self._toggles = {}

	UI.drawSectionLabel("sound", left_x, row_y - 24, col_w, UI.colors.accent)
	local s1 = drawSlider("Master volume", left_x, row_y, col_w, Settings.get("master_volume"), "master_volume")
	table.insert(self._sliders, s1)
	row_y = row_y + 68

	local s2 = drawSlider("Music volume", left_x, row_y, col_w, Settings.get("music_volume"), "music_volume")
	table.insert(self._sliders, s2)
	row_y = row_y + 82

	UI.drawPanel(left_x, row_y, col_w, 86, { color = UI.colors.panel_deep, radius = 5 })
	love.graphics.setFont(Fonts.get(13))
	UI.setColor(UI.colors.text_dim)
	love.graphics.printf("Audio changes apply immediately. Settings save when you leave this screen.", left_x + 14, row_y + 16, col_w - 28, "left")

	row_y = content_y
	UI.drawSectionLabel("table behavior", right_x, row_y - 24, col_w, UI.colors.accent)
	local t1 = drawToggle(
		"Pause when window loses focus",
		right_x,
		row_y,
		col_w,
		Settings.get("pause_on_unfocus"),
		"pause_on_unfocus"
	)
	table.insert(self._toggles, t1)
	row_y = row_y + 50

	local t2 = drawToggle("Screen shake", right_x, row_y, col_w, Settings.get("screenshake"), "screenshake")
	table.insert(self._toggles, t2)
	row_y = row_y + 50

	local t3 = drawToggle("Show FPS", right_x, row_y, col_w, Settings.get("show_fps"), "show_fps")
	table.insert(self._toggles, t3)
	row_y = row_y + 50

	local t4 = drawToggle("VSync", right_x, row_y, col_w, Settings.get("vsync"), "vsync")
	table.insert(self._toggles, t4)
	row_y = row_y + 50

	local t5 = drawToggle("Fullscreen", right_x, row_y, col_w, Settings.get("fullscreen"), "fullscreen")
	table.insert(self._toggles, t5)

	local btn_w, btn_h = 138, 44
	local btn_gap = 12
	local btn_row_y = py + panel_h - 62
	local total_btn_w = btn_w * 3 + btn_gap * 2
	local btn_start_x = px + (panel_w - total_btn_w) / 2

	self._back_hovered =
		UI.drawButton("Back", btn_start_x, btn_row_y, btn_w, btn_h, { font = Fonts.get(18), color = UI.colors.blue })

	self._keybinds_hovered = UI.drawButton(
		"Keybinds",
		btn_start_x + btn_w + btn_gap,
		btn_row_y,
		btn_w,
		btn_h,
		{ font = Fonts.get(18), color = UI.colors.accent_dim, hover_color = UI.colors.accent }
	)

	self._reset_hovered = UI.drawButton(
		"Reset",
		btn_start_x + (btn_w + btn_gap) * 2,
		btn_row_y,
		btn_w,
		btn_h,
		{ font = Fonts.get(18), color = UI.colors.red, hover_color = { 0.95, 0.30, 0.30, 1 } }
	)

	local focus_rects = {
		{ x = left_x, y = content_y, w = col_w, h = 58 },
		{ x = left_x, y = content_y + 68, w = col_w, h = 58 },
		{ x = right_x, y = content_y, w = col_w, h = 42 },
		{ x = right_x, y = content_y + 50, w = col_w, h = 42 },
		{ x = right_x, y = content_y + 100, w = col_w, h = 42 },
		{ x = right_x, y = content_y + 150, w = col_w, h = 42 },
		{ x = right_x, y = content_y + 200, w = col_w, h = 42 },
		{ x = btn_start_x, y = btn_row_y, w = btn_w, h = btn_h },
		{ x = btn_start_x + btn_w + btn_gap, y = btn_row_y, w = btn_w, h = btn_h },
		{ x = btn_start_x + (btn_w + btn_gap) * 2, y = btn_row_y, w = btn_w, h = btn_h },
	}
	if settings_focus >= 1 and settings_focus <= #focus_rects then
		local r = focus_rects[settings_focus]
		UI.drawFocusRect(r.x, r.y, r.w, r.h)
	end
end

function SettingsState:drawKeybindsView(W, H)
	local panel_w = math.min(720, W - 48)
	local panel_h = math.min(520, H - 48)
	local px = (W - panel_w) / 2
	local py = (H - panel_h) / 2

	UI.drawModalPanel(px, py, panel_w, panel_h, { label = "keyboard", title = "Keybinds", border = UI.colors.accent_dim })

	local content_x = px + 24
	local content_w = panel_w - 48
	local row_y = py + 82
	local row_h = 40

	local mx, my = love.mouse.getPosition()
	self._keybind_buttons = {}

	for i, action in ipairs(keybind_actions) do
		local y = row_y + (i - 1) * row_h
		local current_key = Settings.get(action.setting)
		local is_listening = (listening_action == action.setting)
		UI.drawRow(content_x, y, content_w, row_h - 5, { color = is_listening and UI.colors.panel_deep or UI.colors.panel_light, radius = 5 })

		love.graphics.setFont(Fonts.get(15))
		UI.setColor(UI.colors.text)
		love.graphics.print(action.label, content_x + 12, y + 9)

		local badge_w = 112
		local badge_h = 28
		local badge_x = content_x + content_w - badge_w - 8
		local badge_y = y + 4
		local badge_hovered = UI.pointInRect(mx, my, badge_x, badge_y, badge_w, badge_h)

		if is_listening then
			local pulse = 0.6 + 0.4 * math.sin(love.timer.getTime() * 5)
			love.graphics.setColor(UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], 0.3 * pulse)
			UI.roundRect("fill", badge_x - 2, badge_y - 2, badge_w + 4, badge_h + 4, 6)
			UI.setColor(UI.colors.accent)
			UI.roundRect("fill", badge_x, badge_y, badge_w, badge_h, 4)
			UI.setColor(UI.colors.panel_deep)
			love.graphics.setFont(Fonts.get(13))
			love.graphics.printf("press key", badge_x, badge_y + 6, badge_w, "center")
		else
			if badge_hovered then
				UI.setColor(UI.colors.accent_dim)
			else
				UI.setColor(UI.colors.panel_light)
			end
			UI.roundRect("fill", badge_x, badge_y, badge_w, badge_h, 4)

			love.graphics.setFont(Fonts.get(14))
			if badge_hovered then
				UI.setColor(UI.colors.text)
			else
				UI.setColor(UI.colors.accent)
			end
			love.graphics.printf(Settings.getKeyName(current_key), badge_x, badge_y + 5, badge_w, "center")
		end

		self._keybind_buttons[i] = {
			x = badge_x,
			y = badge_y,
			w = badge_w,
			h = badge_h,
			hovered = badge_hovered,
			setting = action.setting,
		}
	end

	local btn_w, btn_h = 140, 44
	local btn_gap = 20
	local btn_row_y = py + panel_h - 62

	self._kb_back_hovered = UI.drawButton(
		"Back",
		px + panel_w / 2 - btn_w - btn_gap / 2,
		btn_row_y,
		btn_w,
		btn_h,
		{ font = Fonts.get(20), color = UI.colors.blue }
	)

	self._kb_reset_hovered = UI.drawButton(
		"Reset keys",
		px + panel_w / 2 + btn_gap / 2,
		btn_row_y,
		btn_w,
		btn_h,
		{ font = Fonts.get(16), color = UI.colors.red, hover_color = { 0.95, 0.30, 0.30, 1 } }
	)

	local kb_rects = {}
	for idx = 1, #keybind_actions do
		kb_rects[idx] = { x = content_x - 4, y = row_y + (idx - 1) * row_h - 2, w = content_w + 8, h = row_h - 4 }
	end
	kb_rects[#keybind_actions + 1] = { x = px + panel_w / 2 - btn_w - btn_gap / 2, y = btn_row_y, w = btn_w, h = btn_h }
	kb_rects[#keybind_actions + 2] = { x = px + panel_w / 2 + btn_gap / 2, y = btn_row_y, w = btn_w, h = btn_h }
	if kb_focus >= 1 and kb_focus <= #kb_rects then
		local r = kb_rects[kb_focus]
		UI.drawFocusRect(r.x, r.y, r.w, r.h)
	end
end

function SettingsState:update(dt)
	if dragging and sub_view == "main" then
		local mx = love.mouse.getX()
		local slider = dragging
		local val = (mx - slider.track_x) / slider.track_w
		val = math.max(0, math.min(1, val))
		Settings.set(slider.key, val)
	end
end

function SettingsState:mousepressed(x, y, button)
	if button ~= 1 then
		return nil
	end

	if sub_view == "keybinds" then
		return self:mouseKeybindsView(x, y)
	end

	for _, slider in ipairs(self._sliders or {}) do
		if UI.pointInRect(x, y, slider.x, slider.y, slider.w, slider.h) then
			dragging = slider
			local val = (x - slider.track_x) / slider.track_w
			val = math.max(0, math.min(1, val))
			Settings.set(slider.key, val)
			return nil
		end
	end

	for _, toggle in ipairs(self._toggles or {}) do
		if UI.pointInRect(x, y, toggle.x, toggle.y, toggle.w, toggle.h) then
			Settings.set(toggle.key, not Settings.get(toggle.key))
			if toggle.key == "fullscreen" then
				love.window.setFullscreen(Settings.get("fullscreen"))
			end
			return nil
		end
	end

	if self._back_hovered then
		Settings.save()
		return "settings_back"
	end

	if self._keybinds_hovered then
		sub_view = "keybinds"
		listening_action = nil
		return nil
	end

	if self._reset_hovered then
		Settings.reset()
		return nil
	end

	return nil
end

function SettingsState:mouseKeybindsView(x, y)
	if listening_action then
		listening_action = nil
		return nil
	end

	for _, btn in ipairs(self._keybind_buttons or {}) do
		if btn.hovered then
			listening_action = btn.setting
			return nil
		end
	end

	if self._kb_back_hovered then
		Settings.save()
		sub_view = "main"
		listening_action = nil
		return nil
	end

	if self._kb_reset_hovered then
		Settings.resetKeybinds()
		listening_action = nil
		return nil
	end

	return nil
end

function SettingsState:mousereleased(x, y, button)
	if button == 1 then
		dragging = nil
	end
end

function SettingsState:keypressed(key)
	if sub_view == "keybinds" then
		if listening_action then
			if key == "escape" then
				listening_action = nil
			else
				Settings.set(listening_action, key)
				Settings.save()
				listening_action = nil
			end
			return nil
		end
		local total = #keybind_actions + 2
		if key == "up" then
			kb_focus = kb_focus - 1
			if kb_focus < 1 then
				kb_focus = total
			end
			return nil
		elseif key == "down" then
			kb_focus = kb_focus + 1
			if kb_focus > total then
				kb_focus = 1
			end
			return nil
		elseif key == "left" then
			if kb_focus == #keybind_actions + 2 then
				kb_focus = #keybind_actions + 1
			end
			return nil
		elseif key == "right" then
			if kb_focus == #keybind_actions + 1 then
				kb_focus = #keybind_actions + 2
			end
			return nil
		elseif key == "return" or key == "space" then
			if kb_focus <= #keybind_actions then
				listening_action = keybind_actions[kb_focus].setting
			elseif kb_focus == #keybind_actions + 1 then
				Settings.save()
				sub_view = "main"
				listening_action = nil
			elseif kb_focus == #keybind_actions + 2 then
				Settings.resetKeybinds()
				listening_action = nil
			end
			return nil
		elseif key == "escape" then
			Settings.save()
			sub_view = "main"
			return nil
		end
		return nil
	end

	local item_count = #main_focus_items
	if key == "up" then
		settings_focus = settings_focus - 1
		if settings_focus < 1 then
			settings_focus = item_count
		end
		return nil
	elseif key == "down" then
		settings_focus = settings_focus + 1
		if settings_focus > item_count then
			settings_focus = 1
		end
		return nil
	elseif key == "left" or key == "right" then
		local item = main_focus_items[settings_focus]
		if item then
			if item.type == "slider" then
				local val = Settings.get(item.key)
				local delta = key == "right" and 0.05 or -0.05
				Settings.set(item.key, math.max(0, math.min(1, val + delta)))
			elseif item.type == "toggle" then
				Settings.set(item.key, not Settings.get(item.key))
				if item.key == "fullscreen" then
					love.window.setFullscreen(Settings.get("fullscreen"))
				end
			elseif item.type == "button" then
				if key == "left" and settings_focus > 8 then
					settings_focus = settings_focus - 1
				elseif key == "right" and settings_focus < item_count then
					settings_focus = settings_focus + 1
				end
			end
		end
		return nil
	elseif key == "return" or key == "space" then
		local item = main_focus_items[settings_focus]
		if item then
			if item.type == "toggle" then
				Settings.set(item.key, not Settings.get(item.key))
				if item.key == "fullscreen" then
					love.window.setFullscreen(Settings.get("fullscreen"))
				end
			elseif item.type == "button" then
				if item.action == "back" then
					Settings.save()
					return "settings_back"
				elseif item.action == "keys" then
					sub_view = "keybinds"
					kb_focus = 1
					listening_action = nil
				elseif item.action == "reset" then
					Settings.reset()
				end
			end
		end
		return nil
	elseif key == "escape" then
		Settings.save()
		return "settings_back"
	end
	return nil
end

return SettingsState
