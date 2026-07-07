local UI = require("functions/ui")
local Fonts = require("functions/fonts")
local RNG = require("functions/rng")
local Tween = require("functions/tween")

local SeedInput = {}

local input_text = ""
local cursor_blink = 0
local placeholder = "Leave empty for random seed"
local input_pop = { scale = 1 }
local title_anim = { alpha = 0, y_off = -20 }
local start_glow = 0
local text_selected = false

function SeedInput:init()
	input_text = ""
	cursor_blink = 0
	input_pop = { scale = 1 }
	start_glow = 0
	text_selected = false
	love.keyboard.setKeyRepeat(true)

	title_anim = { alpha = 0, y_off = -20 }
	Tween.to(title_anim, 0.5, { alpha = 1, y_off = 0 }, "outCubic")
end

function SeedInput:cleanup()
	love.keyboard.setKeyRepeat(false)
end

function SeedInput:update(dt)
	cursor_blink = cursor_blink + dt
	input_pop.scale = input_pop.scale + (1.0 - input_pop.scale) * math.min(1, 10 * dt)

	if #input_text > 0 then
		start_glow = math.min(1, start_glow + dt * 3)
	else
		start_glow = math.max(0, start_glow - dt * 3)
	end
end

function SeedInput:draw()
	local W, H = love.graphics.getDimensions()
	UI.drawBackdrop()

	local margin = math.max(30, W * 0.06)
	local left_w = math.min(430, W * 0.42)
	local top = math.max(78, H * 0.16)

	love.graphics.setFont(Fonts.get(14))
	UI.setColor(UI.colors.accent)
	love.graphics.print("run setup", margin, top - 32)

	love.graphics.setFont(Fonts.get(48))
	love.graphics.setColor(UI.colors.text[1], UI.colors.text[2], UI.colors.text[3], title_anim.alpha)
	love.graphics.printf("Name the roll", margin, top, left_w, "left")

	love.graphics.setFont(Fonts.get(17))
	UI.setColor(UI.colors.text_dim)
	love.graphics.printf(
		"Use a seed when you want the same shop order, boss sequence, and dice outcomes. Leave it blank when you just want a fresh table.",
		margin,
		top + 72,
		left_w,
		"left"
	)

	local info_y = top + 178
	UI.drawPanel(margin, info_y, left_w, 118, { color = UI.colors.panel_deep, radius = 6 })
	love.graphics.setFont(Fonts.get(13))
	UI.setColor(UI.colors.text_dim)
	love.graphics.printf("Players look here first when they care about sharing a run.", margin + 16, info_y + 16, left_w - 32, "left")
	love.graphics.setFont(Fonts.get(18))
	UI.setColor(UI.colors.accent)
	love.graphics.printf("Same seed, same route.", margin + 16, info_y + 66, left_w - 32, "left")

	local panel_w = math.min(440, W - margin * 2 - left_w - 42)
	panel_w = math.max(360, panel_w)
	local px = W - margin - panel_w
	local py = math.max(94, H * 0.22)
	UI.drawPanel(px, py, panel_w, 300, { color = UI.colors.panel, border = UI.colors.accent_dim, border_width = 1, radius = 7 })

	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf("seed", px + 24, py + 22, panel_w - 48, "left")

	local box_w, box_h = panel_w - 48, 58
	local box_x = px + 24
	local box_y = py + 50
	love.graphics.push()
	local bx_cx = box_x + box_w / 2
	local bx_cy = box_y + box_h / 2
	love.graphics.translate(bx_cx, bx_cy)
	love.graphics.scale(input_pop.scale, input_pop.scale)
	love.graphics.translate(-bx_cx, -bx_cy)
	UI.drawPanel(box_x, box_y, box_w, box_h, { color = UI.colors.panel_deep, border = UI.colors.accent, border_width = 1, radius = 5 })

	if #input_text > 0 then
		local font = Fonts.get(24)
		love.graphics.setFont(font)
		local text_w = font:getWidth(input_text)
		local text_y = box_y + (box_h - font:getHeight()) / 2
		if text_selected then
			love.graphics.setColor(UI.colors.blue[1], UI.colors.blue[2], UI.colors.blue[3], 0.35)
			UI.roundRect("fill", box_x + 14, text_y - 2, text_w + 4, font:getHeight() + 4, 3)
		end
		UI.setColor(UI.colors.text)
		love.graphics.printf(input_text, box_x + 16, text_y, box_w - 32, "left")
		if not text_selected then
			local cursor_alpha = 0.45 + 0.55 * math.sin(cursor_blink * math.pi * 2)
			love.graphics.setColor(UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], cursor_alpha)
			love.graphics.rectangle("fill", box_x + 16 + text_w, box_y + 12, 2, box_h - 24)
		end
	else
		love.graphics.setFont(Fonts.get(16))
		UI.setColor(UI.colors.text_dark)
		love.graphics.printf("blank = random seed", box_x + 16, box_y + 20, box_w - 32, "left")
	end
	love.graphics.pop()

	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf("A-Z and 0-9, up to 16 characters", box_x, box_y + box_h + 10, box_w, "left")

	local btn_y = box_y + 104
	local start_label = #input_text > 0 and "Start seeded run" or "Start random run"
	self._start_hovered = UI.drawButton(start_label, box_x, btn_y, box_w, 52, {
		font = Fonts.get(19),
		color = UI.colors.green,
		hover_color = UI.colors.green_light,
		radius = 5,
	})

	local small_w = (box_w - 12) / 2
	self._paste_hovered = UI.drawButton("Paste", box_x, btn_y + 66, small_w, 44, {
		font = Fonts.get(16),
		color = UI.colors.panel_light,
		hover_color = UI.colors.panel_hover,
		radius = 5,
	})
	self._back_hovered = UI.drawButton("Back", box_x + small_w + 12, btn_y + 66, small_w, 44, {
		font = Fonts.get(16),
		color = UI.colors.red,
		hover_color = UI.colors.red_flash,
		radius = 5,
	})
end

function SeedInput:getSeed()
	if #input_text > 0 then
		return input_text:upper()
	else
		return RNG.generateSeed()
	end
end

local function pasteClipboard()
	local clip = love.system.getClipboardText() or ""
	local filtered = clip:upper():gsub("[^A-Z0-9]", "")
	if #filtered > 0 then
		input_text = filtered:sub(1, 16)
		input_pop.scale = 1.06
	end
end

function SeedInput:mousepressed(x, y, button)
	if button ~= 1 then
		return nil
	end
	text_selected = false
	if self._start_hovered then
		self:cleanup()
		return "confirm_seed"
	elseif self._paste_hovered then
		pasteClipboard()
		return nil
	elseif self._back_hovered then
		self:cleanup()
		return "back_to_menu"
	end
	return nil
end

function SeedInput:keypressed(key)
	local ctrl = love.keyboard.isDown("lgui")
		or love.keyboard.isDown("rgui")
		or love.keyboard.isDown("lctrl")
		or love.keyboard.isDown("rctrl")

	if key == "return" then
		text_selected = false
		self:cleanup()
		return "confirm_seed"
	elseif key == "escape" then
		text_selected = false
		self:cleanup()
		return "back_to_menu"
	elseif key == "backspace" then
		if text_selected or ctrl then
			input_text = ""
			text_selected = false
		else
			input_text = input_text:sub(1, -2)
		end
	elseif key == "v" and ctrl then
		text_selected = false
		pasteClipboard()
	elseif key == "a" and ctrl then
		if #input_text > 0 then
			text_selected = true
		end
	elseif key == "c" and ctrl then
		if #input_text > 0 then
			love.system.setClipboardText(input_text:upper())
		end
	end
	return nil
end

function SeedInput:textinput(text)
	local filtered = text:upper():gsub("[^A-Z0-9]", "")
	if #filtered == 0 then
		return
	end

	if text_selected then
		input_text = ""
		text_selected = false
	end

	if #input_text + #filtered <= 16 then
		input_text = input_text .. filtered
		input_pop.scale = 1.06
	end
end

return SeedInput
