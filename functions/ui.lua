local UI = {}
local StickerAssets = require("functions/sticker_assets")

UI.colors = {
	bg = { 0.055, 0.064, 0.070, 1 },
	bg_alt = { 0.075, 0.092, 0.088, 1 },
	felt = { 0.075, 0.145, 0.118, 1 },
	panel = { 0.125, 0.138, 0.150, 1 },
	panel_light = { 0.190, 0.205, 0.218, 1 },
	panel_hover = { 0.235, 0.255, 0.262, 1 },
	panel_deep = { 0.085, 0.097, 0.105, 1 },
	accent = { 0.92, 0.70, 0.30, 1 },
	accent_dim = { 0.63, 0.48, 0.24, 1 },
	accent_soft = { 0.98, 0.84, 0.53, 1 },
	gold_glow = { 0.92, 0.70, 0.30, 0.25 },
	green = { 0.23, 0.68, 0.46, 1 },
	green_light = { 0.35, 0.78, 0.55, 1 },
	red = { 0.78, 0.24, 0.22, 1 },
	red_flash = { 0.92, 0.30, 0.25, 0.6 },
	blue = { 0.28, 0.56, 0.68, 1 },
	blue_hover = { 0.38, 0.66, 0.78, 1 },
	purple = { 0.56, 0.42, 0.68, 1 },
	purple_dim = { 0.36, 0.28, 0.45, 1 },
	orange = { 0.84, 0.49, 0.23, 1 },
	orange_dim = { 0.62, 0.36, 0.20, 1 },
	text = { 0.94, 0.92, 0.86, 1 },
	text_dim = { 0.74, 0.75, 0.70, 1 },
	text_dark = { 0.52, 0.55, 0.52, 1 },
	die_white = { 0.95, 0.93, 0.88, 1 },
	die_black = { 0.12, 0.13, 0.13, 1 },
	die_blue = { 0.18, 0.42, 0.72, 1 },
	die_green = { 0.16, 0.58, 0.38, 1 },
	die_red = { 0.72, 0.22, 0.21, 1 },
	locked_tint = { 0.78, 0.24, 0.22, 0.35 },
	free_badge = { 0.20, 0.63, 0.39, 1 },
	item_scope_relic = { 0.90, 0.62, 0.28, 1 },
	item_scope_diemod = { 0.32, 0.66, 0.72, 1 },
	shadow = { 0.00, 0.00, 0.00, 0.32 },
}

local dot_positions = {
	[1] = { { 0.5, 0.5 } },
	[2] = { { 0.31, 0.31 }, { 0.69, 0.69 } },
	[3] = { { 0.31, 0.31 }, { 0.5, 0.5 }, { 0.69, 0.69 } },
	[4] = { { 0.31, 0.31 }, { 0.69, 0.31 }, { 0.31, 0.69 }, { 0.69, 0.69 } },
	[5] = { { 0.31, 0.31 }, { 0.69, 0.31 }, { 0.5, 0.5 }, { 0.31, 0.69 }, { 0.69, 0.69 } },
	[6] = { { 0.31, 0.31 }, { 0.69, 0.31 }, { 0.31, 0.5 }, { 0.69, 0.5 }, { 0.31, 0.69 }, { 0.69, 0.69 } },
}

local sticker_offsets = {
	{ 0.74, 0.20 },
	{ 0.30, 0.72 },
	{ 0.24, 0.28 },
	{ 0.72, 0.70 },
}

local button_anim = {}

function UI.setColor(c)
	love.graphics.setColor(c[1], c[2], c[3], c[4] or 1)
end

function UI.lerpColor(a, b, t)
	return {
		a[1] + (b[1] - a[1]) * t,
		a[2] + (b[2] - a[2]) * t,
		a[3] + (b[3] - a[3]) * t,
		(a[4] or 1) + ((b[4] or 1) - (a[4] or 1)) * t,
	}
end

function UI.abbreviate(n)
	if n ~= n then
		return "nan"
	end
	if n == math.huge then
		return "inf"
	end
	if n == -math.huge then
		return "-inf"
	end
	local abs = math.abs(n)
	local sign = n < 0 and "-" or ""
	if abs >= 1e11 then
		local e = math.floor(math.log10(abs))
		local m = abs / (10 ^ e)
		return sign .. string.format("%.2fe%d", m, e)
	elseif abs >= 1e9 then
		return sign .. string.format("%.2fB", abs / 1e9)
	elseif abs >= 1e6 then
		return sign .. string.format("%.2fM", abs / 1e6)
	elseif abs >= 1e3 then
		return sign .. string.format("%.1fK", abs / 1e3)
	else
		return tostring(math.floor(n))
	end
end

function UI.roundRect(mode, x, y, w, h, r)
	love.graphics.rectangle(mode, x, y, w, h, r, r)
end

function UI.drawShadow(x, y, w, h, r, offset)
	offset = offset or 4
	love.graphics.setColor(0, 0, 0, 0.18)
	UI.roundRect("fill", x + offset + 1, y + offset + 2, w, h, r or 6)
	love.graphics.setColor(0, 0, 0, 0.28)
	UI.roundRect("fill", x + offset * 0.5, y + offset, w, h, r or 6)
end

function UI.drawButton(text, x, y, w, h, opts)
	opts = opts or {}
	local mx, my = love.mouse.getPosition()
	local hovered = mx >= x and mx <= x + w and my >= y and my <= y + h
	local r = opts.radius or 6
	local font = opts.font or love.graphics.getFont()

	local btn_key = text .. tostring(x) .. tostring(y)
	if not button_anim[btn_key] then
		button_anim[btn_key] = { scale = 1, hover_t = 0 }
	end
	local ba = button_anim[btn_key]

	local target_hover = (hovered and not opts.disabled) and 1 or 0
	ba.hover_t = ba.hover_t + (target_hover - ba.hover_t) * math.min(1, 12 * (love.timer.getDelta()))

	local target_scale = 1.0
	if opts.disabled then
		target_scale = 1.0
	elseif hovered and love.mouse.isDown(1) then
		target_scale = 0.97
	elseif hovered then
		target_scale = 1.02
	end
	ba.scale = ba.scale + (target_scale - ba.scale) * math.min(1, 14 * (love.timer.getDelta()))

	local cx = x + w / 2
	local cy = y + h / 2
	local sw = w * ba.scale
	local sh = h * ba.scale
	local sx = cx - sw / 2
	local sy = cy - sh / 2

	UI.drawShadow(sx, sy, sw, sh, r)

	local base_color = opts.color or UI.colors.blue
	local hover_color = opts.hover_color or UI.colors.blue_hover
	if opts.disabled then
		UI.setColor(UI.colors.panel)
	else
		UI.setColor(UI.lerpColor(base_color, hover_color, ba.hover_t))
	end
	UI.roundRect("fill", sx, sy, sw, sh, r)

	love.graphics.setColor(1, 1, 1, 0.035 * ba.hover_t)
	UI.roundRect("fill", sx, sy, sw, math.max(2, sh * 0.42), r)

	if opts.disabled then
		UI.setColor(UI.colors.text_dark)
	else
		UI.setColor(opts.text_color or UI.colors.text)
	end
	local prev_font = love.graphics.getFont()
	love.graphics.setFont(font)
	love.graphics.printf(text, sx, sy + (sh - font:getHeight()) / 2, sw, "center")
	love.graphics.setFont(prev_font)

	return hovered
end

function UI.drawDie(
	x,
	y,
	size,
	value,
	dot_color,
	body_color,
	locked,
	hovered,
	special_glow,
	boss_locked,
	die_mods,
	lock_click,
	lock_click_mode,
	lock_overlay,
	stickers
)
	local r = size * 0.15

	UI.drawShadow(x, y, size, size, r, 3)

	UI.setColor(body_color or UI.colors.die_white)
	UI.roundRect("fill", x, y, size, size, r)

	love.graphics.setColor(0, 0, 0, 0.08)
	UI.roundRect("fill", x + 2, y + size * 0.55, size - 4, size * 0.43, r * 0.6)

	love.graphics.setColor(1, 1, 1, 0.10)
	UI.roundRect("fill", x + 2, y + 2, size - 4, size * 0.35, r)

	if special_glow then
		love.graphics.setLineWidth(2.5)
		love.graphics.setColor(special_glow[1], special_glow[2], special_glow[3], (special_glow[4] or 1) * 0.5)
		UI.roundRect("line", x - 2, y - 2, size + 4, size + 4, r)
		love.graphics.setLineWidth(2)
		UI.setColor(special_glow)
		UI.roundRect("line", x - 1, y - 1, size + 2, size + 2, r)
		love.graphics.setLineWidth(1)
	end

	if hovered and not locked then
		love.graphics.setColor(1, 1, 1, 0.12)
		UI.roundRect("fill", x, y, size, size, r)
	end

	if not stickers and type(die_mods) == "table" then
		local has_numeric = die_mods[1] ~= nil
		local looks_like_stickers = false
		for _, maybe in pairs(die_mods) do
			if type(maybe) == "table" and maybe.stacks then
				looks_like_stickers = true
				break
			end
		end
		if looks_like_stickers and not has_numeric then
			stickers = die_mods
			die_mods = nil
		end
	end

	if stickers then
		local ids = {}
		for id, st in pairs(stickers) do
			if (st.stacks or 0) > 0 then
				table.insert(ids, id)
			end
		end
		table.sort(ids)

		-- Render one decal per stack so stack counts are visually faithful.
		local stack_instances = {}
		for _, id in ipairs(ids) do
			local st = stickers[id]
			local count = math.max(0, math.floor(st.stacks or 0))
			for stack_i = 1, count do
				stack_instances[#stack_instances + 1] = { st = st, stack_i = stack_i }
			end
		end

		local total_instances = #stack_instances
		for i, inst in ipairs(stack_instances) do
			local st = inst.st
			local layer_idx = i - 1
			local theta = layer_idx * 2.399963229728653 -- golden angle (spiral)
			local radius = math.min(0.22, 0.03 + 0.017 * math.sqrt(layer_idx + 1))
			local dx = math.cos(theta) * radius
			local dy = math.sin(theta) * radius
			local size_falloff = 1 - math.min(0.35, layer_idx * 0.018)
			local alpha = math.max(0.22, 0.42 - math.min(0.18, layer_idx * 0.01))
			local draw_st = {
				id = st.id,
				name = st.name,
				svg_path = st.svg_path,
				angle = (st.angle or 0) + layer_idx * 8,
				offset_x = (st.offset_x or 0) + dx,
				offset_y = (st.offset_y or 0) + dy,
				scale = math.max(0.12, (st.scale or 0.2) * size_falloff),
			}
			if total_instances <= 10 then
				alpha = math.min(0.65, alpha + 0.07)
			end
			StickerAssets.drawSticker(draw_st, x, y, size, alpha)
		end
	end

	local dot_r = size * 0.075
	local positions = dot_positions[value] or dot_positions[1]
	for _, pos in ipairs(positions) do
		local dx = x + pos[1] * size
		local dy = y + pos[2] * size
		love.graphics.setColor(0, 0, 0, 0.15)
		love.graphics.circle("fill", dx + 1, dy + 1, dot_r)
		UI.setColor(dot_color or UI.colors.die_black)
		love.graphics.circle("fill", dx, dy, dot_r)
	end

	if die_mods and #die_mods > 0 then
		local Fonts = require("functions/fonts")
		local sticker_size = math.max(11, size * 0.24)
		local sticker_font = Fonts.get(math.max(8, math.floor(sticker_size * 0.42)))
		local prev_font = love.graphics.getFont()
		love.graphics.setFont(sticker_font)
		local max_stickers = math.min(#die_mods, #sticker_offsets)
		for i = 1, max_stickers do
			local mod = die_mods[i]
			local off = sticker_offsets[i]
			local sx = x + off[1] * size - sticker_size / 2
			local sy = y + off[2] * size - sticker_size / 2
			love.graphics.setColor(1, 0.45, 0.45, 0.20)
			UI.roundRect("fill", sx + 1.5, sy + 1.5, sticker_size, sticker_size, sticker_size * 0.24)
			love.graphics.setColor(1.00, 0.86, 0.86, 0.95)
			UI.roundRect("fill", sx, sy, sticker_size, sticker_size, sticker_size * 0.24)
			love.graphics.setLineWidth(1.5)
			love.graphics.setColor(1.00, 0.50, 0.50, 0.95)
			UI.roundRect("line", sx, sy, sticker_size, sticker_size, sticker_size * 0.24)
			love.graphics.setLineWidth(1)
			UI.setColor({ 0.95, 0.36, 0.36, 1 })
			local icon = tostring((mod and mod.icon) or "?")
			love.graphics.printf(icon, sx, sy + (sticker_size - sticker_font:getHeight()) / 2, sticker_size, "center")
		end
		love.graphics.setFont(prev_font)
	end

	if locked and boss_locked then
		love.graphics.setColor(0.12, 0.05, 0.18, 0.25)
		UI.roundRect("fill", x, y, size, size, r)

		love.graphics.setLineWidth(2.5)
		love.graphics.setColor(0.58, 0.30, 0.85, 0.8)
		UI.roundRect("line", x, y, size, size, r)
		love.graphics.setLineWidth(1)

		local Fonts = require("functions/fonts")
		local prev_font = love.graphics.getFont()
		local q_font_size = math.floor(size * 0.55)
		local q_font = Fonts.get(q_font_size)
		love.graphics.setFont(q_font)

		local q_text = "?"
		local q_w = q_font:getWidth(q_text)
		local q_h = q_font:getHeight()
		local q_x = x + size / 2 - q_w / 2
		local t = love.timer.getTime()
		local bob = math.sin(t * 2.5) * 3
		local q_y = y - q_h - 4 + bob

		for i = 3, 1, -1 do
			local a = 0.12 * (1 - (i - 1) / 3)
			love.graphics.setColor(0.58, 0.30, 0.85, a)
			love.graphics.print(q_text, q_x - i, q_y - i)
			love.graphics.print(q_text, q_x + i, q_y - i)
			love.graphics.print(q_text, q_x - i, q_y + i)
			love.graphics.print(q_text, q_x + i, q_y + i)
		end

		love.graphics.setColor(0, 0, 0, 0.5)
		love.graphics.print(q_text, q_x + 1, q_y + 1)

		love.graphics.setColor(0.70, 0.40, 0.95, 0.95)
		love.graphics.print(q_text, q_x, q_y)

		love.graphics.setFont(prev_font)
	elseif locked then
		local lock_click_dur = 0.20
		local click_t = math.max(0, math.min(lock_click or 0, lock_click_dur))
		local elapsed = lock_click_dur - click_t
		local down_time = 0.13
		local top_factor = 0.30
		if elapsed > 0 then
			local mode = lock_click_mode or 1
			if mode == -1 then
				if elapsed <= down_time then
					local p = elapsed / down_time
					local eased = 1 - (1 - p) ^ 3
					top_factor = 0.30 + 0.05 * eased
				else
					local ret_p = math.min(1, (elapsed - down_time) / (lock_click_dur - down_time))
					local eased = ret_p * ret_p
					top_factor = 0.35 - 0.05 * eased
				end
			else
				if elapsed <= down_time then
					local p = elapsed / down_time
					local eased = 1 - (1 - p) ^ 3
					top_factor = 0.30 - 0.05 * eased
				else
					local up_p = math.min(1, (elapsed - down_time) / (lock_click_dur - down_time))
					local eased = up_p * up_p
					top_factor = 0.25 + 0.05 * eased
				end
			end
		end

		local cx = x + size / 2
		local outer_w = size * 0.5
		local half_w = outer_w * 0.5
		local top_y = y - size * top_factor
		local attach_y = y + size * 0.01
		local shackle_lw = math.max(2, size * 0.094)
		local corner_r = size * 0.17
		local left_x = cx - half_w + corner_r
		local right_x = cx + half_w - corner_r
		local leg_left_x = cx - half_w
		local leg_right_x = cx + half_w
		local corner_cy = top_y + corner_r

		local function drawShackleShape(offset_x, offset_y)
			local ox = offset_x or 0
			local oy = offset_y or 0
			love.graphics.line(left_x + ox, top_y + oy, right_x + ox, top_y + oy)
			love.graphics.line(leg_left_x + ox, corner_cy + oy, leg_left_x + ox, attach_y + oy)
			love.graphics.line(leg_right_x + ox, corner_cy + oy, leg_right_x + ox, attach_y + oy)
			love.graphics.arc("line", "open", left_x + ox, corner_cy + oy, corner_r, math.pi, math.pi * 1.5)
			love.graphics.arc("line", "open", right_x + ox, corner_cy + oy, corner_r, math.pi * 1.5, math.pi * 2)
		end

		love.graphics.setLineWidth(shackle_lw + 2)
		love.graphics.setColor(0.33, 0.18, 0.05, 0.70)
		drawShackleShape(1, 1)
		love.graphics.setLineWidth(shackle_lw)
		love.graphics.setColor(0.92, 0.60, 0.19, 0.92)
		drawShackleShape(0, 0)

		local inner_lw = math.max(1, shackle_lw * 0.34)
		love.graphics.setLineWidth(inner_lw)
		love.graphics.setColor(0.99, 0.89, 0.48, 0.82)
		love.graphics.line(left_x + shackle_lw * 0.22, top_y - inner_lw * 0.1, right_x - shackle_lw * 0.22, top_y - inner_lw * 0.1)
		love.graphics.setColor(0.97, 0.78, 0.31, 0.70)
		love.graphics.line(leg_left_x + shackle_lw * 0.28, corner_cy + shackle_lw * 0.25, leg_left_x + shackle_lw * 0.28, attach_y - shackle_lw * 0.20)
		love.graphics.setLineWidth(1)

		local anchor_w = size * 0.15
		local anchor_h = size * 0.055
		local anchor_y = attach_y - anchor_h * 0.30
		love.graphics.setColor(0.33, 0.18, 0.05, 0.58)
		UI.roundRect("fill", leg_left_x - anchor_w / 2 + 1, anchor_y + 1, anchor_w, anchor_h, anchor_h * 0.28)
		UI.roundRect("fill", leg_right_x - anchor_w / 2 + 1, anchor_y + 1, anchor_w, anchor_h, anchor_h * 0.28)
		love.graphics.setColor(0.93, 0.62, 0.22, 0.84)
		UI.roundRect("fill", leg_left_x - anchor_w / 2, anchor_y, anchor_w, anchor_h, anchor_h * 0.28)
		UI.roundRect("fill", leg_right_x - anchor_w / 2, anchor_y, anchor_w, anchor_h, anchor_h * 0.28)

		-- Keep shackle beneath lock/combo overlays.
		if lock_overlay ~= false then
			love.graphics.setColor(0.9, 0.10, 0.10, 0.13)
			UI.roundRect("fill", x, y, size, size, r)

			love.graphics.setLineWidth(3)
			love.graphics.setColor(0.9, 0.20, 0.20, 0.80)
			UI.roundRect("line", x, y, size, size, r)
			love.graphics.setLineWidth(1)
		end
	end
end

function UI.drawPanel(x, y, w, h, opts)
	opts = opts or {}
	local r = opts.radius or 6

	UI.drawShadow(x, y, w, h, r)
	UI.setColor(opts.color or UI.colors.panel)
	UI.roundRect("fill", x, y, w, h, r)

	love.graphics.setColor(1, 1, 1, 0.035)
	UI.roundRect("fill", x + 1, y + 1, w - 2, math.min(24, h * 0.18), r)

	if opts.border then
		love.graphics.setLineWidth(opts.border_width or 2)
		UI.setColor(opts.border)
		UI.roundRect("line", x, y, w, h, r)
		love.graphics.setLineWidth(1)
	end
end

function UI.pointInRect(px, py, x, y, w, h)
	return px >= x and px <= x + w and py >= y and py <= y + h
end

function UI.drawBadge(text, x, y, color, font, pulse)
	font = font or love.graphics.getFont()
	local tw = font:getWidth(text) + 12
	local th = font:getHeight() + 4

	if pulse then
		local glow_alpha = 0.15 + 0.15 * math.sin(love.timer.getTime() * 4)
		love.graphics.setColor(
			(color or UI.colors.free_badge)[1],
			(color or UI.colors.free_badge)[2],
			(color or UI.colors.free_badge)[3],
			glow_alpha
		)
		UI.roundRect("fill", x - 3, y - 3, tw + 6, th + 6, 7)
	end

	UI.setColor(color or UI.colors.free_badge)
	UI.roundRect("fill", x, y, tw, th, 4)
	UI.setColor(UI.colors.text)
	local prev = love.graphics.getFont()
	love.graphics.setFont(font)
	love.graphics.printf(text, x, y + 2, tw, "center")
	love.graphics.setFont(prev)
	return tw
end

function UI.drawGlow(x, y, w, h, color, intensity)
	intensity = intensity or 0.3
	local c = color or UI.colors.accent
	for i = 3, 1, -1 do
		local a = intensity * (1 - (i - 1) / 3)
		love.graphics.setColor(c[1], c[2], c[3], a)
		UI.roundRect("fill", x - i * 4, y - i * 4, w + i * 8, h + i * 8, 12 + i * 2)
	end
end

function UI.drawBackdrop()
	local W, H = love.graphics.getDimensions()
	UI.setColor(UI.colors.bg)
	love.graphics.rectangle("fill", 0, 0, W, H)

	love.graphics.setColor(UI.colors.felt[1], UI.colors.felt[2], UI.colors.felt[3], 0.58)
	love.graphics.rectangle("fill", 0, 0, W, H)

	love.graphics.setColor(UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], 0.055)
	love.graphics.circle("fill", W * 0.18, H * 0.20, math.max(W, H) * 0.34)
	love.graphics.setColor(UI.colors.blue[1], UI.colors.blue[2], UI.colors.blue[3], 0.045)
	love.graphics.circle("fill", W * 0.84, H * 0.78, math.max(W, H) * 0.40)

	love.graphics.setColor(1, 1, 1, 0.026)
	local step = 28
	for x = -step, W + step, step do
		love.graphics.line(x, 0, x - H * 0.22, H)
	end
end

function UI.drawSectionLabel(text, x, y, w, color)
	local Fonts = require("functions/fonts")
	local font = Fonts.get(11)
	local prev = love.graphics.getFont()
	love.graphics.setFont(font)
	UI.setColor(color or UI.colors.accent)
	love.graphics.printf(text, x, y, w, "left")
	love.graphics.setFont(prev)
end

function UI.drawRule(x, y, w, alpha)
	love.graphics.setColor(UI.colors.text_dark[1], UI.colors.text_dark[2], UI.colors.text_dark[3], alpha or 0.45)
	love.graphics.line(x, y, x + w, y)
end

function UI.drawMetric(label, value, x, y, w, h, opts)
	opts = opts or {}
	local Fonts = require("functions/fonts")
	local bg = opts.color or UI.colors.panel_deep
	love.graphics.setColor(bg[1], bg[2], bg[3], opts.alpha or (bg[4] or 1))
	UI.roundRect("fill", x, y, w, h, opts.radius or 5)

	love.graphics.setFont(opts.label_font or Fonts.get(10))
	UI.setColor(opts.label_color or UI.colors.text_dark)
	love.graphics.printf(label, x + 8, y + 6, w - 16, "left")

	love.graphics.setFont(opts.value_font or Fonts.get(20))
	UI.setColor(opts.value_color or UI.colors.text)
	love.graphics.printf(tostring(value), x + 8, y + h - (opts.value_font or Fonts.get(20)):getHeight() - 7, w - 16, "left")
end

function UI.drawProgressBar(x, y, w, h, pct, opts)
	opts = opts or {}
	local r = opts.radius or math.floor(h / 2)
	pct = UI.clamp(pct or 0, 0, 1)
	UI.setColor(opts.track_color or UI.colors.panel_deep)
	UI.roundRect("fill", x, y, w, h, r)
	if pct > 0 then
		UI.setColor(opts.fill_color or UI.colors.accent)
		UI.roundRect("fill", x, y, math.max(h, w * pct), h, r)
	end
end

function UI.drawScrim(alpha)
	local W, H = love.graphics.getDimensions()
	love.graphics.setColor(0, 0, 0, alpha or 0.68)
	love.graphics.rectangle("fill", 0, 0, W, H)
end

function UI.drawModalPanel(x, y, w, h, opts)
	opts = opts or {}
	UI.drawPanel(x, y, w, h, {
		color = opts.color or UI.colors.panel,
		border = opts.border or UI.colors.accent_dim,
		border_width = opts.border_width or 1,
		radius = opts.radius or 7,
	})
	if opts.label or opts.title then
		local Fonts = require("functions/fonts")
		local pad = opts.pad or 18
		if opts.label then
			love.graphics.setFont(opts.label_font or Fonts.get(11))
			UI.setColor(opts.label_color or UI.colors.accent)
			love.graphics.printf(opts.label, x + pad, y + 14, w - pad * 2, "left")
		end
		if opts.title then
			love.graphics.setFont(opts.title_font or Fonts.get(30))
			UI.setColor(opts.title_color or UI.colors.text)
			love.graphics.printf(opts.title, x + pad, y + (opts.label and 30 or 18), w - pad * 2, "left")
		end
		if opts.rule ~= false then
			local rule_y = y + (opts.rule_y or (opts.label and 68 or 56))
			UI.drawRule(x + pad, rule_y, w - pad * 2, 0.28)
		end
	end
end

function UI.drawRow(x, y, w, h, opts)
	opts = opts or {}
	local hovered = false
	if opts.hover ~= false then
		local mx, my = love.mouse.getPosition()
		hovered = UI.pointInRect(mx, my, x, y, w, h)
	end
	local color = opts.color or (hovered and UI.colors.panel_hover or UI.colors.panel_light)
	love.graphics.setColor(color[1], color[2], color[3], opts.alpha or (color[4] or 1))
	UI.roundRect("fill", x, y, w, h, opts.radius or 5)
	if opts.border then
		love.graphics.setLineWidth(opts.border_width or 1)
		UI.setColor(opts.border)
		UI.roundRect("line", x, y, w, h, opts.radius or 5)
		love.graphics.setLineWidth(1)
	end
	return hovered
end

function UI.drawTextField(text, x, y, w, h, opts)
	opts = opts or {}
	local Fonts = require("functions/fonts")
	local editing = opts.editing
	local hovered = UI.pointInRect(love.mouse.getX(), love.mouse.getY(), x, y, w, h)
	UI.drawRow(x, y, w, h, {
		color = editing and UI.colors.panel_deep or (hovered and UI.colors.panel_hover or UI.colors.panel_light),
		border = editing and UI.colors.accent or UI.colors.panel_light,
		border_width = editing and 2 or 1,
		radius = opts.radius or 5,
		hover = false,
	})
	love.graphics.setFont(opts.font or Fonts.get(14))
	UI.setColor((text and #tostring(text) > 0) and UI.colors.text or UI.colors.text_dark)
	love.graphics.printf(text or "", x + 10, y + (h - love.graphics.getFont():getHeight()) / 2, w - 20, opts.align or "left")
	return hovered
end

function UI.drawSwitch(x, y, value, opts)
	opts = opts or {}
	local w = opts.w or 46
	local h = opts.h or 24
	local r = h / 2
	local on = value == true
	local track = on and (opts.on_color or UI.colors.green) or (opts.off_color or UI.colors.panel_light)
	UI.setColor(track)
	UI.roundRect("fill", x, y, w, h, r)
	love.graphics.setColor(1, 1, 1, on and 0.10 or 0.04)
	UI.roundRect("fill", x + 1, y + 1, w - 2, h * 0.45, r)
	local knob = h - 6
	local kx = on and (x + w - knob - 3) or (x + 3)
	love.graphics.setColor(0.94, 0.92, 0.86, 1)
	love.graphics.circle("fill", kx + knob / 2, y + h / 2, knob / 2)
	return { x = x, y = y, w = w, h = h }
end

function UI.drawKeyHint(text, x, y, w, opts)
	opts = opts or {}
	local Fonts = require("functions/fonts")
	love.graphics.setFont(opts.font or Fonts.get(12))
	UI.setColor(opts.color or UI.colors.text_dark)
	love.graphics.printf(text, x, y, w, opts.align or "center")
end

function UI.drawVignette()
	local w, h = love.graphics.getDimensions()
	love.graphics.setColor(0, 0, 0, 0.45)
	love.graphics.rectangle("fill", 0, 0, w, h)
	love.graphics.setColor(0, 0, 0, 0.25)
	love.graphics.circle("fill", w / 2, h / 2, math.max(w, h) * 0.6)
end

function UI.lerp(a, b, t)
	return a + (b - a) * t
end

function UI.clamp(val, min, max)
	return math.max(min, math.min(max, val))
end

function UI.resetButtonAnims()
	button_anim = {}
end

function UI.drawFocusRect(x, y, w, h, r)
	local t = love.timer.getTime()
	local pulse = 0.5 + 0.5 * math.sin(t * 4)
	love.graphics.setLineWidth(2.5)
	love.graphics.setColor(1.0, 0.84, 0, 0.6 + 0.3 * pulse)
	UI.roundRect("line", x - 3, y - 3, w + 6, h + 6, (r or 8) + 1)
	love.graphics.setLineWidth(1)
end

function UI.drawSpotlight(hx, hy, hw, hh, dim_alpha, radius)
	dim_alpha = dim_alpha or 0.7
	radius = radius or 10
	local W, H = love.graphics.getDimensions()

	love.graphics.stencil(function()
		UI.roundRect("fill", hx, hy, hw, hh, radius)
	end, "replace", 1)

	love.graphics.setStencilTest("equal", 0)
	love.graphics.setColor(0, 0, 0, dim_alpha)
	love.graphics.rectangle("fill", 0, 0, W, H)
	love.graphics.setStencilTest()

	local t = love.timer.getTime()
	local pulse = 0.5 + 0.5 * math.sin(t * 3)
	love.graphics.setLineWidth(2.5)
	love.graphics.setColor(1.0, 0.84, 0.0, 0.5 + 0.3 * pulse)
	UI.roundRect("line", hx - 2, hy - 2, hw + 4, hh + 4, radius + 1)
	love.graphics.setLineWidth(1)
end

function UI.drawTutorialPanel(x, y, w, title, body, opts)
	opts = opts or {}
	local Fonts = require("functions/fonts")
	local title_font = opts.title_font or Fonts.get(20)
	local body_font = opts.body_font or Fonts.get(15)
	local pad = 16
	local arrow_text = opts.arrow_text or "Click to continue"

	local _, title_wraps = title_font:getWrap(title, w - pad * 2)
	local title_h = #title_wraps * title_font:getHeight()
	local _, body_wraps = body_font:getWrap(body, w - pad * 2)
	local body_h = #body_wraps * body_font:getHeight()

	local arrow_font = Fonts.get(12)
	local arrow_h = arrow_font:getHeight() + 8
	local h = pad + 12 + title_h + 8 + body_h + 10 + arrow_h + pad

	UI.drawModalPanel(x, y, w, h, { label = "learn", border = UI.colors.accent_dim, border_width = 1, rule = false })

	love.graphics.setFont(title_font)
	UI.setColor(UI.colors.accent)
	love.graphics.printf(title, x + pad, y + pad + 12, w - pad * 2, "left")

	love.graphics.setFont(body_font)
	UI.setColor(UI.colors.text)
	love.graphics.printf(body, x + pad, y + pad + 12 + title_h + 8, w - pad * 2, "left")

	love.graphics.setFont(arrow_font)
	local t = love.timer.getTime()
	local blink = 0.4 + 0.4 * math.sin(t * 3)
	love.graphics.setColor(UI.colors.text_dim[1], UI.colors.text_dim[2], UI.colors.text_dim[3], blink)
	love.graphics.printf(arrow_text, x + pad, y + h - pad - arrow_font:getHeight(), w - pad * 2, "right")

	return h
end

return UI
