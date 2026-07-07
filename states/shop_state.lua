local UI = require("functions/ui")
local Shop = require("objects/shop")
local Fonts = require("functions/fonts")
local Tween = require("functions/tween")
local Particles = require("functions/particles")
local Toast = require("functions/toast")
local Settings = require("functions/settings")
local CoinAnim = require("functions/coin_anim")
local StickerAssets = require("functions/sticker_assets")

local ShopState = {}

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

local shop = nil
local replacing_die = nil
local selected_shop_die = nil
local selected_shop_item = nil
local replace_mode = "die"
local applying_sticker = nil

local section_anims = {}
local currency_anim = { display = 0 }
local card_hovers = {}

local shop_col = 1
local shop_row = 1
local shop_mode = "grid"
local shop_route = "dice"
local replace_focus = 1
local route_board_open = true
local route_focus = 1
local shop_visible_hands = {}
local hovered_player_die = nil
local hovered_player_die_anchor_x = 0
local hovered_player_die_anchor_y = 0
local shop_player = nil
local shop_catalog = {
	dice_by_type = {},
	dice_by_name = {},
	items_by_name = {},
	stickers_by_id = {},
	stickers_by_name = {},
	boosts_by_id = {},
	boosts_by_name = {},
}

local BULK_OPTIONS = { 1, 10, 100, -1 }
local BULK_LABELS = { [1] = "x1", [10] = "x10", [100] = "x100", [-1] = "MAX" }
local bulk_index = 1

local shop_routes = {
	{ id = "dice", label = "Dice", col = 1, title = "change dice", icon = "D", summary = "Replace active dice or expand into the bench.", color = UI.colors.accent },
	{ id = "stickers", label = "Stickers", col = 2, title = "sticker lab", icon = "S", summary = "Attach stacks to active or benched dice.", color = UI.colors.item_scope_diemod },
	{ id = "boosts", label = "Boosts", col = 2, title = "boost counter", icon = "B", summary = "Carry one-shot answers for dangerous rounds.", color = UI.colors.blue },
	{ id = "relics", label = "Relics", col = 2, title = "relic shelf", icon = "R", summary = "Tune the equipped table rules.", color = UI.colors.item_scope_relic },
	{ id = "training", label = "Training", col = 3, title = "raise scoring", icon = "T", summary = "Upgrade hands and arrange the active playbook.", color = UI.colors.green },
}

local function routeById(id)
	for _, route in ipairs(shop_routes) do
		if route.id == id then
			return route
		end
	end
	return shop_routes[1]
end

local function routeIndexById(id)
	for i, route in ipairs(shop_routes) do
		if route.id == id then
			return i
		end
	end
	return 1
end

local function setShopRoute(id)
	local route = routeById(id)
	shop_route = route.id
	route_focus = routeIndexById(route.id)
	shop_col = route.col
	shop_row = 1
	shop_mode = "grid"
end

local function selectShopRoute(id)
	setShopRoute(id)
	route_board_open = false
end

local function getVisibleItemEntries()
	local entries = {}
	if not shop then
		return entries
	end
	for index, item in ipairs(shop.items_inventory or {}) do
		local visible = false
		if shop_route == "stickers" then
			visible = item.kind == "sticker"
		elseif shop_route == "boosts" then
			visible = item.kind == "boost"
		elseif shop_route == "relics" then
			visible = item.kind == "item"
		end
		if visible then
			entries[#entries + 1] = { entry = item, index = index }
		end
	end
	return entries
end

local function getVisibleItemCountForRoute(route_id)
	local count = 0
	if not shop then
		return count
	end
	for _, item in ipairs(shop.items_inventory or {}) do
		if route_id == "stickers" and item.kind == "sticker" then
			count = count + 1
		elseif route_id == "boosts" and item.kind == "boost" then
			count = count + 1
		elseif route_id == "relics" and item.kind == "item" then
			count = count + 1
		end
	end
	return count
end

local function getRouteOfferCount(route_id)
	if not shop then
		return 0
	end
	if route_id == "dice" then
		return #(shop.dice_inventory or {})
	elseif route_id == "training" then
		return #(shop.hand_upgrades or {})
	end
	return getVisibleItemCountForRoute(route_id)
end

local function pickInitialRoute()
	if not shop then
		return "dice"
	end
	local counts = { boosts = 0, relics = 0, stickers = 0 }
	for _, item in ipairs(shop.items_inventory or {}) do
		if item.kind == "boost" then
			counts.boosts = counts.boosts + 1
		elseif item.kind == "item" then
			counts.relics = counts.relics + 1
		elseif item.kind == "sticker" then
			counts.stickers = counts.stickers + 1
		end
	end
	if counts.boosts > 0 then
		return "boosts"
	elseif counts.relics > 0 then
		return "relics"
	elseif counts.stickers > 0 then
		return "stickers"
	end
	return "dice"
end

local function getColItemCount(col)
	if not shop then
		return 0
	end
	if col == 1 then
		return #shop.dice_inventory
	elseif col == 2 then
		return #getVisibleItemEntries()
	elseif col == 3 then
		return #shop_visible_hands
	end
	return 0
end

local function getExtraDieCost(player)
	local owned = player.getTotalDiceCount and player:getTotalDiceCount()
		or (#(player.dice_pool or {}) + #(player.dice_bench or {}))
	return math.floor(((owned - 5 + 1) ^ 4) / 2)
end

local die_colors_map = {
	black = UI.colors.die_black,
	blue = UI.colors.die_blue,
	green = UI.colors.die_green,
	red = UI.colors.die_red,
}

local function getActiveDiceLimit(player)
	return player.getActiveDiceLimit and player:getActiveDiceLimit() or player.max_dice or #player.dice_pool
end

local function getBenchLimit(player)
	return player.getBenchLimit and player:getBenchLimit() or player.dice_bench_slots or 0
end

local function getOwnedDiceCount(player)
	return player.getTotalDiceCount and player:getTotalDiceCount() or (#(player.dice_pool or {}) + #(player.dice_bench or {}))
end

local function getMaxSortOrder(player)
	local max_order = 0
	for _, d in ipairs(player.dice_pool or {}) do
		if (d._sort_order or 0) > max_order then
			max_order = d._sort_order or 0
		end
	end
	for _, d in ipairs(player.dice_bench or {}) do
		if (d._sort_order or 0) > max_order then
			max_order = d._sort_order or 0
		end
	end
	return max_order
end

local function createVanillaDie(player)
	local Die = require("objects/die")
	local new_die = Die:new({
		name = "Vanilla Die",
		color = "black",
		die_type = "vanilla",
		ability_name = "None",
		ability_desc = "A standard die.",
		max_upgrade = 3 + 2 * player.limit_break_count,
	})
	new_die._sort_order = getMaxSortOrder(player) + 1
	return new_die
end

local function sortActiveDice(player)
	local sort_mode = Settings.get("dice_sort_mode") or "default"
	player:sortDice(sort_mode)
end

local function buildOwnedDieTargets(player, include_bench)
	local targets = {}
	for i, die in ipairs(player.dice_pool or {}) do
		targets[#targets + 1] = { zone = "active", index = i, die = die }
	end
	if include_bench then
		for i, die in ipairs(player.dice_bench or {}) do
			targets[#targets + 1] = { zone = "bench", index = i, die = die }
		end
	end
	return targets
end

local function canBuyExtraDie(player)
	return getOwnedDiceCount(player) < (getActiveDiceLimit(player) + getBenchLimit(player))
end

local function buyExtraVanillaDie(player)
	local cost = getExtraDieCost(player)
	if not canBuyExtraDie(player) then
		return false, "Dice collection is full"
	end
	if player.currency < cost then
		return false, "Not enough currency"
	end
	local ok, msg = player:addDie(createVanillaDie(player))
	if not ok then
		return false, msg
	end
	player.currency = player.currency - cost
	sortActiveDice(player)
	if msg == "Die benched" then
		return true, "Bought a die for your bench"
	end
	return true, "Added a new die to your pool"
end

local function getHandBranchColor(hand)
	if hand and hand.branch_id == "steady" then
		return UI.colors.accent
	elseif hand and hand.branch_id == "greedy" then
		return UI.colors.green_light
	end
	return UI.colors.text_dark
end

local function rebuildShopCatalog(all_dice_types, all_items, all_stickers, all_boosts)
	shop_catalog = {
		dice_by_type = {},
		dice_by_name = {},
		items_by_name = {},
		stickers_by_id = {},
		stickers_by_name = {},
		boosts_by_id = {},
		boosts_by_name = {},
	}
	for _, die in ipairs(all_dice_types or {}) do
		shop_catalog.dice_by_type[die.die_type] = die
		shop_catalog.dice_by_name[die.name] = die
	end
	for _, item in ipairs(all_items or {}) do
		shop_catalog.items_by_name[item.name] = item
	end
	for _, sticker in ipairs(all_stickers or {}) do
		shop_catalog.stickers_by_id[sticker.id] = sticker
		shop_catalog.stickers_by_name[sticker.name] = sticker
	end
	for _, boost in ipairs(all_boosts or {}) do
		shop_catalog.boosts_by_id[boost.id] = boost
		shop_catalog.boosts_by_name[boost.name] = boost
	end
end

local function serializeShopOffers()
	local offers = {
		dice = {},
		items = {},
		hands = {},
	}
	if not shop then
		return offers
	end
	for _, entry in ipairs(shop.dice_inventory or {}) do
		local die = entry.die
		offers.dice[#offers.dice + 1] = {
			die_type = die and die.die_type,
			name = die and die.name,
			cost = entry.cost,
		}
	end
	for _, entry in ipairs(shop.items_inventory or {}) do
		local data = entry.data or {}
		offers.items[#offers.items + 1] = {
			kind = entry.kind,
			id = data.id,
			name = entry.name or data.name,
			cost = entry.cost,
			rarity = entry.rarity,
		}
	end
	for _, upgrade in ipairs(shop.hand_upgrades or {}) do
		offers.hands[#offers.hands + 1] = {
			name = upgrade.hand and upgrade.hand.name,
			cost = upgrade.cost,
		}
	end
	return offers
end

local function restoreShopOffers(saved)
	if not shop or not saved then
		return
	end

	shop.dice_inventory = {}
	for _, entry in ipairs(saved.dice or {}) do
		local template = shop_catalog.dice_by_type[entry.die_type] or shop_catalog.dice_by_name[entry.name]
		if template then
			shop.dice_inventory[#shop.dice_inventory + 1] = {
				die = template:clone(),
				cost = entry.cost or 8,
			}
		end
	end

	shop.items_inventory = {}
	for _, entry in ipairs(saved.items or {}) do
		if entry.kind == "item" then
			local item = shop_catalog.items_by_name[entry.name]
			if item then
				shop.items_inventory[#shop.items_inventory + 1] = {
					kind = "item",
					data = item,
					name = item.name,
					description = item.description,
					icon = item.icon,
					cost = entry.cost or item.cost,
					rarity = entry.rarity or "relic",
				}
			end
		elseif entry.kind == "boost" then
			local boost = shop_catalog.boosts_by_id[entry.id] or shop_catalog.boosts_by_name[entry.name]
			if boost then
				shop.items_inventory[#shop.items_inventory + 1] = {
					kind = "boost",
					data = boost,
					name = boost.name,
					description = boost.description,
					icon = boost.icon,
					cost = entry.cost or boost.cost,
					rarity = entry.rarity or boost.rarity or "boost",
				}
			end
		elseif entry.kind == "sticker" then
			local sticker = shop_catalog.stickers_by_id[entry.id] or shop_catalog.stickers_by_name[entry.name]
			if sticker then
				local restored = sticker:clone()
				shop.items_inventory[#shop.items_inventory + 1] = {
					kind = "sticker",
					data = restored,
					name = restored.name,
					description = restored.description,
					icon = "ST",
					cost = entry.cost or 12,
					rarity = entry.rarity or restored.rarity,
					stack_label = restored:getStackLabel(),
				}
			end
		end
	end

	shop.hand_upgrades = {}
	for _, entry in ipairs(saved.hands or {}) do
		local hand = shop_player and shop_player.getHandByName and shop_player:getHandByName(entry.name)
		if hand then
			shop.hand_upgrades[#shop.hand_upgrades + 1] = {
				hand = hand,
				cost = entry.cost or hand:getUpgradeCost(),
			}
		end
	end
end

function ShopState:init(player, all_dice_types, all_items, all_stickers, all_boosts)
	shop_player = player
	rebuildShopCatalog(all_dice_types, all_items, all_stickers, all_boosts)
	shop = Shop:new()
	shop:generate(player, all_dice_types, all_items, all_stickers, all_boosts)
	replacing_die = nil
	selected_shop_die = nil
	selected_shop_item = nil
	replace_mode = "die"
	applying_sticker = nil
	card_hovers = {}
	setShopRoute(pickInitialRoute())
	route_board_open = true
	shop_mode = "grid"
	replace_focus = 1
	bulk_index = 1
	hovered_player_die = nil
	hovered_player_die_anchor_x = 0
	hovered_player_die_anchor_y = 0

	local sort_mode = Settings.get("dice_sort_mode") or "default"
	player:sortDice(sort_mode)

	currency_anim = { display = player.currency }

	section_anims = {}
	for i = 1, 3 do
		section_anims[i] = { y_off = 60, alpha = 0 }
		Tween.to(section_anims[i], 0.4, { y_off = 0, alpha = 1 }, "outBack")
	end
end

function ShopState:setRoute(id)
	selectShopRoute(id)
end

function ShopState:openRouteBoard()
	route_board_open = true
	route_focus = routeIndexById(shop_route)
	replacing_die = nil
	applying_sticker = nil
end

function ShopState:getSaveState()
	return {
		route = shop_route,
		route_board_open = route_board_open,
		offers = serializeShopOffers(),
	}
end

function ShopState:restoreSaveState(saved)
	if not saved then
		return
	end
	if saved.route then
		setShopRoute(saved.route)
	end
	route_board_open = saved.route_board_open == true
	if saved.offers then
		restoreShopOffers(saved.offers)
	end
end

function ShopState:showStickerApplyOverlay(index)
	for i, item in ipairs(shop and shop.items_inventory or {}) do
		if item.kind == "sticker" and (not index or i == index) then
			setShopRoute("stickers")
			route_board_open = false
			applying_sticker = i
			replacing_die = nil
			return true
		end
	end
	return false
end

function ShopState:showDieReplaceOverlay(index)
	if shop and shop.dice_inventory and #shop.dice_inventory > 0 then
		setShopRoute("dice")
		route_board_open = false
		replacing_die = true
		selected_shop_die = index or 1
		selected_shop_item = nil
		replace_mode = "die"
		replace_focus = 1
		return true
	end
	return false
end

function ShopState:update(dt)
	for key, ch in pairs(card_hovers) do
		ch.lift = ch.lift + (ch.target_lift - ch.lift) * math.min(1, 12 * dt)
		ch.shadow = ch.shadow + (ch.target_shadow - ch.shadow) * math.min(1, 12 * dt)
	end
end

local function getCardHover(key)
	if not card_hovers[key] then
		card_hovers[key] = { lift = 0, target_lift = 0, shadow = 0, target_shadow = 0 }
	end
	return card_hovers[key]
end

local function setCardHoverState(key, hovered)
	local ch = getCardHover(key)
	ch.target_lift = hovered and -4 or 0
	ch.target_shadow = hovered and 6 or 0
end

function ShopState:draw(player)
	local W, H = love.graphics.getDimensions()

	UI.drawBackdrop()

	if route_board_open then
		self:drawRouteBoard(player, W, H)
		return
	end

	self:drawHeader(player, W)
	self:drawPlayerDice(player, W, H)
	self:drawDiceSection(player, W, H)
	self:drawItemsSection(player, W, H)
	self:drawShopHandReference(player, W, H)
	self:drawContinueButton(W, H)
	if not replacing_die and not applying_sticker and hovered_player_die then
		self:drawDieModTooltip(hovered_player_die, hovered_player_die_anchor_x, hovered_player_die_anchor_y, W, H)
	end
	if not replacing_die and not applying_sticker then
		self:drawStickerHoverPopup(W, H)
	end

	if not replacing_die and not applying_sticker then
		love.graphics.setFont(Fonts.get(11))
		UI.setColor(UI.colors.text_dark)
		local hints = "Arrows: Navigate  |  Enter: Select  |  Tab: Continue  |  Esc: Pause"
		if player.limit_break_count >= 1 then
			hints = hints .. "  |  B: Bulk (" .. BULK_LABELS[BULK_OPTIONS[bulk_index]] .. ")"
		end
		love.graphics.printf(hints, 0, H - 13, W, "center")
	end

	if replacing_die then
		self:drawDieReplaceOverlay(player, W, H)
	elseif applying_sticker then
		self:drawStickerApplyOverlay(player, W, H)
	end
end

local function getShopLayout(W, H)
	local margin = 18
	local gap = W < 1120 and 12 or 16
	local top = 206
	local bottom = 84
	local col_w = (W - margin * 2 - gap * 2) / 3
	return {
		margin = margin,
		gap = gap,
		top = top,
		bottom = bottom,
		col_w = col_w,
		col_h = H - top - bottom,
		x1 = margin,
		x2 = margin + col_w + gap,
		x3 = margin + (col_w + gap) * 2,
	}
end

function ShopState:drawHeader(player, W, opts)
	opts = opts or {}
	local route_board = opts.route_board
	UI.drawPanel(12, 12, W - 24, 62, { color = UI.colors.panel_deep, radius = 6 })
	love.graphics.setFont(Fonts.get(13))
	UI.setColor(UI.colors.text_dark)
	love.graphics.print("between rounds", 28, 24)
	love.graphics.setFont(Fonts.get(30))
	UI.setColor(UI.colors.text)
	love.graphics.print(route_board and "Routes" or "Shop", 28, 38)

	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dim)
	local header_copy = route_board and "Choose the shelf that answers this run's pressure." or "Buy the thing that solves the next target fastest."
	love.graphics.printf(header_copy, 0, 28, W, "center")

	local font = Fonts.get(24)
	love.graphics.setFont(font)
	UI.setColor(UI.colors.green)
	local hdr_cs = font:getHeight() / CoinAnim.getHeight()
	CoinAnim.drawStaticWithAmount(UI.abbreviate(player.currency), 0, 38, "right", W - 28, hdr_cs)

	if not shop.free_choice_used then
		UI.drawBadge("FREE DIE OR HAND", W - 230, 22, UI.colors.free_badge, Fonts.get(12), true)
	end

	self._route_buttons = {}
	if route_board then
		return
	end
	local gap = 6
	local max_w = math.max(380, W - 540)
	local btn_w = math.min(86, (max_w - gap * (#shop_routes - 1)) / #shop_routes)
	local btn_h = 22
	local total_w = btn_w * #shop_routes + gap * (#shop_routes - 1)
	local x = (W - total_w) / 2
	local y = 48
	local mx, my = love.mouse.getPosition()
	for i, route in ipairs(shop_routes) do
		local bx = x + (i - 1) * (btn_w + gap)
		local active = shop_route == route.id
		local hovered = UI.pointInRect(mx, my, bx, y, btn_w, btn_h)
		local color = active and UI.colors.accent or (hovered and UI.colors.panel_hover or UI.colors.panel_light)
		love.graphics.setColor(color[1], color[2], color[3], active and 0.95 or 0.75)
		UI.roundRect("fill", bx, y, btn_w, btn_h, 4)
		love.graphics.setFont(Fonts.get(11))
		UI.setColor(active and UI.colors.panel_deep or UI.colors.text)
		love.graphics.printf(route.label, bx, y + 4, btn_w, "center")
		self._route_buttons[#self._route_buttons + 1] = {
			x = bx,
			y = y,
			w = btn_w,
			h = btn_h,
			route = route.id,
			hovered = hovered,
		}
	end
end

function ShopState:drawPlayerDice(player, W, H)
	local count = #player.dice_pool
	local bench_count = #(player.dice_bench or {})
	local active_limit = getActiveDiceLimit(player)
	local bench_limit = getBenchLimit(player)
	local owned_count = getOwnedDiceCount(player)
	local has_bench_row = bench_limit > 0 or bench_count > 0
	local can_buy = owned_count < (active_limit + bench_limit)
	local has_active_ghost = count < active_limit and can_buy
	local has_bench_ghost = count >= active_limit and bench_limit > 0 and can_buy
	local slot_count = has_active_ghost and count + 1 or count
	local y = has_bench_row and 92 or 88
	local max_w = W - 80
	local gap = 8
	local die_size = math.min(has_bench_row and 42 or 54, math.max(32, math.floor((max_w - (slot_count - 1) * gap) / math.max(slot_count, 1))))
	local total_w = slot_count * die_size + (slot_count - 1) * gap
	local x = (W - total_w) / 2

	love.graphics.setFont(Fonts.get(11))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf("active dice " .. count .. "/" .. active_limit, 0, y - 18, W, "center")

	hovered_player_die = nil
	local mx, my = love.mouse.getPosition()
	self._player_die_buttons = {}
	self._bench_die_buttons = {}
	for i, die in ipairs(player.dice_pool) do
		local dx = x + (i - 1) * (die_size + gap)
		local hovered = UI.pointInRect(mx, my, dx, y, die_size, die_size)
		if hovered then
			hovered_player_die = die
			hovered_player_die_anchor_x = dx + die_size * 0.5
			hovered_player_die_anchor_y = y
		end
		local dot_color = die_colors_map[die.color] or UI.colors.die_black
		UI.drawDie(dx, y, die_size, die.value, dot_color, nil, false, hovered, die.glow_color, false, die.items, nil, nil, nil, die.stickers)
		self._player_die_buttons[i] = { x = dx, y = y, w = die_size, h = die_size, hovered = hovered }
		love.graphics.setFont(Fonts.get(9))
		UI.setColor(UI.colors.text_dim)
		local die_label = has_bench_row and ("A" .. i) or die.name
		love.graphics.printf(die_label, dx - 8, y + die_size + 3, die_size + 16, "center")
	end

	if has_active_ghost then
		local gx = x + count * (die_size + gap)
		local gy = y
		local cost = getExtraDieCost(player)
		local can_afford = player.currency >= cost
		local hovered = UI.pointInRect(mx, my, gx, gy, die_size, die_size)
		love.graphics.setColor(1, 1, 1, hovered and 0.16 or 0.08)
		UI.roundRect("fill", gx, gy, die_size, die_size, die_size * 0.12)
		love.graphics.setLineWidth(2)
		love.graphics.setColor(can_afford and UI.colors.accent[1] or UI.colors.text_dark[1], can_afford and UI.colors.accent[2] or UI.colors.text_dark[2], can_afford and UI.colors.accent[3] or UI.colors.text_dark[3], hovered and 0.85 or 0.45)
		UI.roundRect("line", gx, gy, die_size, die_size, die_size * 0.12)
		love.graphics.setLineWidth(1)
		love.graphics.setFont(Fonts.get(24))
		UI.setColor(can_afford and UI.colors.accent or UI.colors.text_dark)
		love.graphics.printf("+", gx, gy + (die_size - Fonts.get(24):getHeight()) / 2, die_size, "center")
		love.graphics.setFont(Fonts.get(9))
		UI.setColor(can_afford and UI.colors.accent or UI.colors.red)
		local ghost_cs = Fonts.get(9):getHeight() / CoinAnim.getHeight()
		CoinAnim.drawStaticWithAmount(UI.abbreviate(cost), gx - 8, gy + die_size + 3, "center", die_size + 16, ghost_cs)
		self._ghost_die = { x = gx, y = gy, w = die_size, h = die_size, hovered = hovered, cost = cost, zone = "active" }
		if shop_mode == "ghost" and not replacing_die then
			UI.drawFocusRect(gx, gy, die_size, die_size, 5)
		end
	else
		self._ghost_die = nil
	end

	if has_bench_row then
		local bench_slots = math.max(bench_limit, bench_count + (has_bench_ghost and 1 or 0))
		local bench_gap = 7
		local bench_size = math.min(28, math.max(20, math.floor((max_w - (bench_slots - 1) * bench_gap) / math.max(bench_slots, 1))))
		local bench_total_w = bench_slots * bench_size + math.max(0, bench_slots - 1) * bench_gap
		local bench_x = (W - bench_total_w) / 2
		local bench_y = y + die_size + 34

		love.graphics.setFont(Fonts.get(10))
		UI.setColor(UI.colors.text_dark)
		love.graphics.printf("bench " .. bench_count .. "/" .. bench_limit, 0, bench_y - 16, W, "center")

		for i = 1, bench_slots do
			local bx = bench_x + (i - 1) * (bench_size + bench_gap)
			local die = player.dice_bench and player.dice_bench[i]
			local hovered = UI.pointInRect(mx, my, bx, bench_y, bench_size, bench_size)
			if die then
				if hovered then
					hovered_player_die = die
					hovered_player_die_anchor_x = bx + bench_size * 0.5
					hovered_player_die_anchor_y = bench_y
				end
				local dot_color = die_colors_map[die.color] or UI.colors.die_black
				UI.drawDie(bx, bench_y, bench_size, die.value, dot_color, nil, false, hovered, die.glow_color, false, die.items, nil, nil, nil, die.stickers)
				self._bench_die_buttons[i] = { x = bx, y = bench_y, w = bench_size, h = bench_size, hovered = hovered }
			elseif has_bench_ghost and i == bench_count + 1 then
				local cost = getExtraDieCost(player)
				local can_afford = player.currency >= cost
				love.graphics.setColor(1, 1, 1, hovered and 0.16 or 0.08)
				UI.roundRect("fill", bx, bench_y, bench_size, bench_size, 4)
				love.graphics.setLineWidth(2)
				love.graphics.setColor(can_afford and UI.colors.accent[1] or UI.colors.text_dark[1], can_afford and UI.colors.accent[2] or UI.colors.text_dark[2], can_afford and UI.colors.accent[3] or UI.colors.text_dark[3], hovered and 0.85 or 0.45)
				UI.roundRect("line", bx, bench_y, bench_size, bench_size, 4)
				love.graphics.setLineWidth(1)
				love.graphics.setFont(Fonts.get(16))
				UI.setColor(can_afford and UI.colors.accent or UI.colors.text_dark)
				love.graphics.printf("+", bx, bench_y + (bench_size - Fonts.get(16):getHeight()) / 2, bench_size, "center")
				self._ghost_die = { x = bx, y = bench_y, w = bench_size, h = bench_size, hovered = hovered, cost = cost, zone = "bench" }
			else
				love.graphics.setColor(1, 1, 1, hovered and 0.11 or 0.055)
				UI.roundRect("fill", bx, bench_y, bench_size, bench_size, 4)
				love.graphics.setColor(UI.colors.text_dark[1], UI.colors.text_dark[2], UI.colors.text_dark[3], 0.32)
				UI.roundRect("line", bx, bench_y, bench_size, bench_size, 4)
			end
		end
		self._dice_bar_height = bench_y + bench_size + 8
	else
		self._dice_bar_height = y + die_size + 24
	end
end

function ShopState:drawRouteBoard(player, W, H)
	self:drawHeader(player, W, { route_board = true })
	self:drawPlayerDice(player, W, H)

	local top = math.max(self._dice_bar_height or 168, 176) + 18
	local margin = W < 1120 and 44 or 78
	local gap = W < 1120 and 12 or 16
	local cols = W < 900 and 2 or 3
	local rows = math.ceil(#shop_routes / cols)
	local board_w = W - margin * 2
	local card_w = (board_w - gap * (cols - 1)) / cols
	local available_h = H - top - 84
	local card_h = math.max(88, math.min(W < 1120 and 112 or 126, (available_h - gap * (rows - 1)) / rows))
	local board_h = rows * card_h + (rows - 1) * gap
	local start_x = margin
	local start_y = top + math.max(0, (available_h - board_h) * 0.35)
	local mx, my = love.mouse.getPosition()

	self._route_card_buttons = {}
	self._route_buttons = {}
	self._dice_buttons = {}
	self._item_buttons = {}
	self._hand_ref_buttons = {}
	self._continue_hovered = false

	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf("choose your stop", 0, start_y - 26, W, "center")

	for i, route in ipairs(shop_routes) do
		local col = (i - 1) % cols
		local row = math.floor((i - 1) / cols)
		local x = start_x + col * (card_w + gap)
		local y = start_y + row * (card_h + gap)
		local hovered = UI.pointInRect(mx, my, x, y, card_w, card_h)
		local focused = route_focus == i
		local color = hovered and UI.colors.panel_hover or UI.colors.panel
		love.graphics.setColor(color[1], color[2], color[3], focused and 1 or 0.92)
		UI.roundRect("fill", x, y, card_w, card_h, 6)
		love.graphics.setColor(route.color[1], route.color[2], route.color[3], focused and 0.96 or 0.52)
		love.graphics.setLineWidth(focused and 2 or 1)
		UI.roundRect("line", x, y, card_w, card_h, 6)
		love.graphics.setLineWidth(1)

		local badge_size = math.min(42, card_h - 48)
		love.graphics.setColor(route.color[1], route.color[2], route.color[3], 0.18)
		UI.roundRect("fill", x + 14, y + 16, badge_size, badge_size, 5)
		love.graphics.setFont(Fonts.get(20))
		UI.setColor(route.color)
		love.graphics.printf(route.icon, x + 14, y + 16 + (badge_size - Fonts.get(20):getHeight()) / 2, badge_size, "center")

		love.graphics.setFont(Fonts.get(18))
		UI.setColor(UI.colors.text)
		love.graphics.print(route.label, x + 14 + badge_size + 12, y + 15)
		love.graphics.setFont(Fonts.get(11))
		UI.setColor(UI.colors.text_dark)
		local offers = getRouteOfferCount(route.id)
		local offer_label = offers == 1 and "1 offer" or (tostring(offers) .. " offers")
		if route.id == "dice" and not shop.free_choice_used then
			offer_label = offer_label .. " / free"
		elseif route.id == "training" and not shop.free_choice_used then
			offer_label = offer_label .. " / free"
		end
		love.graphics.print(offer_label, x + 14 + badge_size + 12, y + 39)

		love.graphics.setFont(Fonts.get(W < 1120 and 11 or 12))
		UI.setColor(UI.colors.text_dim)
		love.graphics.printf(route.summary, x + 14, y + card_h - 45, card_w - 28, "left")

		if focused then
			UI.drawFocusRect(x + 3, y + 3, card_w - 6, card_h - 6, 5)
		end
		self._route_card_buttons[i] = { x = x, y = y, w = card_w, h = card_h, route = route.id, hovered = hovered }
	end

	love.graphics.setFont(Fonts.get(11))
	UI.setColor(UI.colors.text_dark)
end

function ShopState:drawDiceSection(player, W, H)
	local L = getShopLayout(W, H)
	local section_x, section_y, section_w, section_h = L.x1, L.top, L.col_w, L.col_h
	UI.drawPanel(section_x, section_y, section_w, section_h, { color = UI.colors.panel, border = UI.colors.panel_light, border_width = 1, radius = 6 })
	UI.drawSectionLabel("change dice", section_x + 14, section_y + 14, section_w - 28, UI.colors.accent)

	local card_step = 78
	local first_y = section_y + 44
	local card_h = 66
	local visible_slots = math.max(1, math.floor((section_y + section_h - first_y - card_h) / card_step) + 1)
	shop:ensureDiceOffers(visible_slots)

	self._dice_buttons = {}
	local mx, my = love.mouse.getPosition()
	for i, entry in ipairs(shop.dice_inventory) do
		local iy = first_y + (i - 1) * card_step
		if iy + card_h > section_y + section_h - 8 then
			break
		end
		local item_x = section_x + 10
		local item_w = section_w - 20
		local hovered = UI.pointInRect(mx, my, item_x, iy, item_w, card_h)
		local can_afford = not shop.free_choice_used or player.currency >= entry.cost
		love.graphics.setColor((hovered and UI.colors.panel_hover or UI.colors.panel_light)[1], (hovered and UI.colors.panel_hover or UI.colors.panel_light)[2], (hovered and UI.colors.panel_hover or UI.colors.panel_light)[3], can_afford and 1 or 0.45)
		UI.roundRect("fill", item_x, iy, item_w, card_h, 5)

		local die = entry.die
		local dot_color = die_colors_map[die.color] or UI.colors.die_black
		UI.drawDie(item_x + 8, iy + 9, 42, die.value, dot_color, nil, false, hovered, die.glow_color, false, die.items, nil, nil, nil, die.stickers)
		love.graphics.setFont(Fonts.get(14))
		UI.setColor(can_afford and UI.colors.text or UI.colors.text_dark)
		love.graphics.print(die.name, item_x + 60, iy + 8)
		love.graphics.setFont(Fonts.get(11))
		UI.setColor(UI.colors.text_dim)
		love.graphics.printf(die.ability_desc, item_x + 60, iy + 27, item_w - 112, "left")
		love.graphics.setFont(Fonts.get(13))
		if not shop.free_choice_used then
			UI.setColor(UI.colors.free_badge)
			love.graphics.printf("FREE", item_x, iy + 10, item_w - 10, "right")
		else
			UI.setColor(can_afford and UI.colors.accent or UI.colors.red)
			local dcs = Fonts.get(13):getHeight() / CoinAnim.getHeight()
			CoinAnim.drawStaticWithAmount(UI.abbreviate(entry.cost), item_x, iy + 10, "right", item_w - 10, dcs)
		end
		self._dice_buttons[i] = { x = item_x, y = iy, w = item_w, h = card_h, hovered = hovered }
		if shop_mode == "grid" and shop_col == 1 and shop_row == i and not replacing_die then
			UI.drawFocusRect(item_x, iy, item_w, card_h, 5)
		end
	end
end

function ShopState:drawItemsSection(player, W, H)
	local L = getShopLayout(W, H)
	local section_x, section_y, section_w, section_h = L.x2, L.top, L.col_w, L.col_h
	UI.drawPanel(section_x, section_y, section_w, section_h, { color = UI.colors.panel, border = UI.colors.panel_light, border_width = 1, radius = 6 })
	local route = routeById(shop_route)
	local section_label = shop_route == "training" and "active playbook" or (route.col == 2 and route.title or "power routes")
	UI.drawSectionLabel(section_label, section_x + 14, section_y + 14, section_w - 28, UI.colors.accent)

	self._item_buttons = {}
	self._hovered_sticker = nil
	self._hand_slot_buttons = {}
	self._hand_branch_buttons = {}
	local mx, my = love.mouse.getPosition()
	local card_h = 60
	local card_gap = 8
	local shelf_h = 88
	local offer_bottom = section_y + section_h - shelf_h

	if shop_route == "training" then
		local slots = player.hand_slots or #(player.active_hand_names or {})
		local slot_gap = 4
		local y = section_y + 48
		local available_h = math.max(1, section_y + section_h - 12 - y)
		local slot_h = math.max(24, math.min(40, math.floor((available_h - math.max(0, slots - 1) * slot_gap) / math.max(1, slots))))
		for i = 1, slots do
			if y + slot_h > section_y + section_h - 12 then
				break
			end
			local hand_name = player.active_hand_names and player.active_hand_names[i]
			local hand = hand_name and player:getHandByName(hand_name) or nil
			local hovered = UI.pointInRect(mx, my, section_x + 10, y, section_w - 20, slot_h)
			local branch_w = hand and math.min(82, math.max(58, (section_w - 34) * 0.24)) or 0
			local branch_h = hand and math.min(22, math.max(18, slot_h - 8)) or 0
			local branch_x = section_x + section_w - 18 - branch_w
			local branch_y = y + (slot_h - branch_h) / 2
			local branch_hovered = hand and UI.pointInRect(mx, my, branch_x, branch_y, branch_w, branch_h)
			local color = hovered and UI.colors.panel_hover or UI.colors.panel_light
			love.graphics.setColor(color[1], color[2], color[3], hand and 1 or 0.45)
			UI.roundRect("fill", section_x + 10, y, section_w - 20, slot_h, 5)
			love.graphics.setFont(Fonts.get(10))
			UI.setColor(UI.colors.text_dark)
			love.graphics.printf(tostring(i), section_x + 18, y + 7, 28, "center")
			local name_x = section_x + 58
			local name_w = math.max(88, branch_x - name_x - 8)
			if slot_h < 34 then
				love.graphics.setFont(Fonts.get(12))
				UI.setColor(hand and UI.colors.text or UI.colors.text_dark)
				love.graphics.printf(hand and hand.name or "empty", name_x, y + 7, name_w, "left")
				if hand then
					love.graphics.setFont(Fonts.get(9))
					UI.setColor(UI.colors.text_dim)
					love.graphics.printf(hand:getDisplayScore(), name_x, y + 8, name_w, "right")
				end
			else
				love.graphics.setFont(Fonts.get(14))
				UI.setColor(hand and UI.colors.text or UI.colors.text_dark)
				love.graphics.printf(hand and hand.name or "empty", name_x, y + 6, name_w, "left")
				if hand then
					love.graphics.setFont(Fonts.get(10))
					UI.setColor(UI.colors.text_dim)
					love.graphics.printf(hand:getDisplayScore(), name_x, y + slot_h - 15, name_w, "left")
				end
			end
			if hand then
				local branch_color = getHandBranchColor(hand)
				love.graphics.setColor(branch_color[1], branch_color[2], branch_color[3], branch_hovered and 0.28 or 0.16)
				UI.roundRect("fill", branch_x, branch_y, branch_w, branch_h, 4)
				love.graphics.setColor(branch_color[1], branch_color[2], branch_color[3], branch_hovered and 0.95 or 0.62)
				UI.roundRect("line", branch_x, branch_y, branch_w, branch_h, 4)
				love.graphics.setFont(Fonts.get(10))
				UI.setColor(branch_color)
				love.graphics.printf(hand:getBranchLabel(), branch_x + 4, branch_y + math.max(2, (branch_h - Fonts.get(10):getHeight()) / 2), branch_w - 8, "center")
				self._hand_branch_buttons[i] = {
					x = branch_x,
					y = branch_y,
					w = branch_w,
					h = branch_h,
					hovered = branch_hovered,
					hand_name = hand.name,
				}
			end
			self._hand_slot_buttons[i] = { x = section_x + 10, y = y, w = section_w - 20, h = slot_h, hovered = hovered }
			y = y + slot_h + slot_gap
		end
		return
	end

	local visible_items = getVisibleItemEntries()
	for i, item_ref in ipairs(visible_items) do
		local item = item_ref.entry
		local iy = section_y + 44 + (i - 1) * (card_h + card_gap)
		if iy + card_h > offer_bottom then
			break
		end
		local item_x = section_x + 10
		local item_w = section_w - 20
		local hovered = UI.pointInRect(mx, my, item_x, iy, item_w, card_h)
		local can_afford = player.currency >= item.cost
		love.graphics.setColor((hovered and UI.colors.panel_hover or UI.colors.panel_light)[1], (hovered and UI.colors.panel_hover or UI.colors.panel_light)[2], (hovered and UI.colors.panel_hover or UI.colors.panel_light)[3], can_afford and 1 or 0.45)
		UI.roundRect("fill", item_x, iy, item_w, card_h, 5)

			local is_sticker = item.kind == "sticker"
			local is_boost = item.kind == "boost"
			love.graphics.setFont(Fonts.get(13))
			UI.setColor(is_sticker and UI.colors.item_scope_diemod or (is_boost and UI.colors.blue or UI.colors.item_scope_relic))
			love.graphics.print(is_sticker and "sticker" or (is_boost and "boost" or "relic"), item_x + 10, iy + 7)
		love.graphics.setFont(Fonts.get(15))
		UI.setColor(can_afford and UI.colors.text or UI.colors.text_dark)
		love.graphics.print(item.name, item_x + 10, iy + 24)
		love.graphics.setFont(Fonts.get(10))
		UI.setColor(UI.colors.text_dim)
			local desc = is_sticker and (item.stack_label or "UNSTACKABLE") or item.description
		love.graphics.printf(desc, item_x + 10, iy + 43, item_w - 80, "left")
		UI.setColor(can_afford and UI.colors.accent or UI.colors.red)
		local ics = Fonts.get(13):getHeight() / CoinAnim.getHeight()
		CoinAnim.drawStaticWithAmount(UI.abbreviate(item.cost), item_x, iy + 10, "right", item_w - 10, ics)
		if is_sticker and hovered then
			self._hovered_sticker = item
		end
		self._item_buttons[i] = { x = item_x, y = iy, w = item_w, h = card_h, hovered = hovered, entry_index = item_ref.index }
			if shop_mode == "grid" and shop_col == 2 and shop_row == i and not replacing_die then
				UI.drawFocusRect(item_x, iy, item_w, card_h, 5)
			end
		end

	if #visible_items == 0 then
		love.graphics.setFont(Fonts.get(13))
		UI.setColor(UI.colors.text_dark)
		love.graphics.printf("No offers on this route.", section_x + 16, section_y + 72, section_w - 32, "center")
	end

	local shelf_y = section_y + section_h - shelf_h + 8
	UI.drawRule(section_x + 14, shelf_y - 8, section_w - 28, 0.25)
	local bottom_label = shop_route == "boosts" and "boost tray" or "active relics"
	UI.drawSectionLabel(bottom_label, section_x + 14, shelf_y, section_w - 28, shop_route == "boosts" and UI.colors.blue or UI.colors.item_scope_relic)
	self._relic_slot_buttons = {}
	local slots = shop_route == "boosts" and (player.boost_slots or 2) or (player.relic_slots or 3)
	local slot_gap = 6
	local slot_w = (section_w - 20 - (slots - 1) * slot_gap) / slots
	local slot_h = 38
	local slot_y = shelf_y + 24
	for i = 1, slots do
		local sx = section_x + 10 + (i - 1) * (slot_w + slot_gap)
		local relic = shop_route == "boosts" and (player.boosts and player.boosts[i]) or (player.relic_loadout and player.relic_loadout[i])
		local hovered = UI.pointInRect(mx, my, sx, slot_y, slot_w, slot_h)
		local color = relic and (hovered and UI.colors.panel_hover or UI.colors.panel_light) or UI.colors.panel_deep
		love.graphics.setColor(color[1], color[2], color[3], relic and 1 or 0.45)
		UI.roundRect("fill", sx, slot_y, slot_w, slot_h, 5)
		love.graphics.setFont(Fonts.get(10))
		UI.setColor(relic and UI.colors.text or UI.colors.text_dark)
		love.graphics.printf(relic and relic.name or "empty", sx + 4, slot_y + 7, slot_w - 8, "center")
		if shop_route ~= "boosts" then
			self._relic_slot_buttons[i] = { x = sx, y = slot_y, w = slot_w, h = slot_h, hovered = hovered }
		end
	end
end

function ShopState:drawShopHandReference(player, W, H)
	local L = getShopLayout(W, H)
	local section_x, section_y, section_w, section_h = L.x3, L.top, L.col_w, L.col_h
	UI.drawPanel(section_x, section_y, section_w, section_h, { color = UI.colors.panel, border = UI.colors.panel_light, border_width = 1, radius = 6 })
	UI.drawSectionLabel("raise scoring", section_x + 14, section_y + 14, section_w - 28, UI.colors.accent)

	shop_visible_hands = {}
	local upgrade_index_map = {}
	for i, upgrade in ipairs(shop.hand_upgrades) do
		table.insert(shop_visible_hands, upgrade.hand)
		upgrade_index_map[upgrade.hand] = i
	end

	local bulk_active = player.limit_break_count >= 1
	local cur_bulk = bulk_active and BULK_OPTIONS[bulk_index] or 1
	self._bulk_buttons = {}

	local count = #shop_visible_hands
	local card_gap = 8
	local card_h = math.max(54, math.min(72, math.floor((section_h - 52 - math.max(0, count - 1) * card_gap) / math.max(count, 1))))
	local mx, my = love.mouse.getPosition()
	self._hand_ref_buttons = {}

	for i, hand in ipairs(shop_visible_hands) do
		local card_x = section_x + 10
		local card_y = section_y + 44 + (i - 1) * (card_h + card_gap)
		local card_w = section_w - 20
		if card_y + card_h > section_y + section_h - 8 then
			break
		end
		local upgrade_idx = upgrade_index_map[hand]
		local maxed = hand.upgrade_level >= hand.max_upgrade
		local can_upgrade = upgrade_idx and not maxed
		local display_cost = hand:getUpgradeCost()
		if can_upgrade and shop.free_choice_used and cur_bulk ~= 1 then
			if cur_bulk == -1 then
				local _, total = shop:getBulkMaxCount(hand, player.currency)
				display_cost = total > 0 and total or display_cost
			else
				display_cost = shop:getBulkUpgradeCost(hand, cur_bulk)
			end
		end
		local can_afford = can_upgrade and (not shop.free_choice_used or player.currency >= display_cost)
		local hovered = UI.pointInRect(mx, my, card_x, card_y, card_w, card_h)
		love.graphics.setColor((hovered and UI.colors.panel_hover or UI.colors.panel_light)[1], (hovered and UI.colors.panel_hover or UI.colors.panel_light)[2], (hovered and UI.colors.panel_hover or UI.colors.panel_light)[3], can_afford and 1 or 0.45)
		UI.roundRect("fill", card_x, card_y, card_w, card_h, 5)

		love.graphics.setFont(Fonts.get(15))
		UI.setColor(can_afford and UI.colors.green_light or UI.colors.text_dim)
		local name = hand.name
		if hand.upgrade_level > 0 then
			name = name .. " Lv." .. hand.upgrade_level
		end
		love.graphics.print(name, card_x + 10, card_y + 8)
		love.graphics.setFont(Fonts.get(11))
		UI.setColor(UI.colors.text_dark)
		love.graphics.print(hand:getDisplayScore(), card_x + 10, card_y + 28)
		if can_upgrade then
			love.graphics.setFont(Fonts.get(13))
			if not shop.free_choice_used then
				UI.setColor(UI.colors.free_badge)
				love.graphics.printf("FREE", card_x, card_y + 10, card_w - 10, "right")
			else
				UI.setColor(can_afford and UI.colors.accent or UI.colors.red)
				local hcs = Fonts.get(13):getHeight() / CoinAnim.getHeight()
				CoinAnim.drawStaticWithAmount(UI.abbreviate(display_cost), card_x, card_y + 10, "right", card_w - 10, hcs)
			end
		end
		self._hand_ref_buttons[i] = { x = card_x, y = card_y, w = card_w, h = card_h, hovered = hovered, upgrade_idx = upgrade_idx, can_upgrade = can_upgrade }
		if shop_mode == "grid" and shop_col == 3 and shop_row == i and not replacing_die then
			UI.drawFocusRect(card_x, card_y, card_w, card_h, 5)
		end
	end
end

function ShopState:drawContinueButton(W, H)
	local btn_w, btn_h = 210, 50
	local x = (W - btn_w) / 2
	local y = H - 64
	self._continue_hovered = UI.drawButton("Next round", x, y, btn_w, btn_h, {
		font = Fonts.get(20),
		color = UI.colors.green,
		hover_color = UI.colors.green_light,
		radius = 5,
	})
	if shop_mode == "continue" and not replacing_die then
		UI.drawFocusRect(x, y, btn_w, btn_h, 5)
	end
end

function ShopState:drawStickerHoverPopup(W, H)
	local st = self._hovered_sticker
	if not st or st.kind ~= "sticker" then
		return
	end

	local mx, my = love.mouse.getPosition()
	local pw, ph = 300, 176
	local px = UI.clamp(mx + 18, 10, W - pw - 10)
	local py = UI.clamp(my + 12, 10, H - ph - 10)
	UI.drawModalPanel(px, py, pw, ph, { label = "sticker", title = st.name, border = UI.colors.item_scope_diemod, rule_y = 64 })

	local preview_size = 64
	local preview_x = px + 16
	local preview_y = py + 82
	UI.drawRow(preview_x, preview_y, preview_size, preview_size, { color = UI.colors.panel_deep, radius = 6, hover = false })
	if not StickerAssets.drawSticker({
		svg_path = st.data and st.data.svg_path or nil,
		angle = 0,
		offset_x = 0,
		offset_y = 0,
		scale = 1.0,
	}, preview_x, preview_y, preview_size, 1.0) then
		love.graphics.setFont(Fonts.get(12))
		UI.setColor(UI.colors.item_scope_diemod)
		love.graphics.printf("sticker", preview_x, preview_y + 24, preview_size, "center")
	end

	love.graphics.setFont(Fonts.get(11))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf((st.stack_label or "UNSTACKABLE") .. "  /  " .. (st.rarity or "unknown"), px + 96, py + 80, pw - 112, "left")
	love.graphics.setFont(Fonts.get(12))
	UI.setColor(UI.colors.text_dim)
	love.graphics.printf(st.description or "", px + 96, py + 100, pw - 112, "left")
end

function ShopState:drawStickerApplyOverlay(player, W, H)
	UI.drawScrim(0.72)
	local count = #player.dice_pool
	local bench_count = #(player.dice_bench or {})
	local has_bench = bench_count > 0
	local die_size = has_bench and (W < 1120 and 46 or 52) or (W < 1120 and 54 or 62)
	local gap = 12
	local total_w = count * die_size + math.max(0, count - 1) * gap
	local panel_w = math.min(math.max(520, total_w + 72), W - 56)
	local panel_h = has_bench and 322 or 238
	local px = (W - panel_w) / 2
	local py = (H - panel_h) / 2

	local sticker = shop and shop.items_inventory[applying_sticker]
	local title = sticker and ("Apply " .. sticker.name) or "Apply sticker"
	UI.drawModalPanel(px, py, panel_w, panel_h, {
		label = "choose a die",
		title = title,
		border = UI.colors.item_scope_diemod,
		border_width = 1,
	})

	love.graphics.setFont(Fonts.get(13))
	UI.setColor(UI.colors.text_dim)
	love.graphics.printf("Choose the die that should carry this sticker stack.", px + 22, py + 76, panel_w - 44, "left")

	local sx = px + (panel_w - total_w) / 2
	local sy = py + 120
	local mx, my = love.mouse.getPosition()
	self._apply_sticker_buttons = {}
	love.graphics.setFont(Fonts.get(11))
	UI.setColor(UI.colors.text_dark)
	love.graphics.printf("active dice", px + 22, sy - 18, panel_w - 44, "center")
	for i, die in ipairs(player.dice_pool) do
		local dx = sx + (i - 1) * (die_size + gap)
		local hovered = UI.pointInRect(mx, my, dx, sy, die_size, die_size)
		local dot_color = die_colors_map[die.color] or UI.colors.die_black
		UI.drawDie(dx, sy, die_size, die.value, dot_color, nil, false, hovered, die.glow_color, false, nil, nil, nil, nil, die.stickers)
		self._apply_sticker_buttons[#self._apply_sticker_buttons + 1] = {
			x = dx,
			y = sy,
			w = die_size,
			h = die_size,
			hovered = hovered,
			target = { zone = "active", index = i },
		}
		love.graphics.setFont(Fonts.get(9))
		UI.setColor(UI.colors.text_dim)
		love.graphics.printf(die.name, dx - 8, sy + die_size + 4, die_size + 16, "center")
	end

	if has_bench then
		local bench_size = math.max(34, die_size - 8)
		local bench_gap = 10
		local bench_total_w = bench_count * bench_size + math.max(0, bench_count - 1) * bench_gap
		local bx0 = px + (panel_w - bench_total_w) / 2
		local by = sy + die_size + 66
		love.graphics.setFont(Fonts.get(11))
		UI.setColor(UI.colors.text_dark)
		love.graphics.printf("bench", px + 22, by - 18, panel_w - 44, "center")
		for i, die in ipairs(player.dice_bench or {}) do
			local dx = bx0 + (i - 1) * (bench_size + bench_gap)
			local hovered = UI.pointInRect(mx, my, dx, by, bench_size, bench_size)
			local dot_color = die_colors_map[die.color] or UI.colors.die_black
			UI.drawDie(dx, by, bench_size, die.value, dot_color, nil, false, hovered, die.glow_color, false, nil, nil, nil, nil, die.stickers)
			self._apply_sticker_buttons[#self._apply_sticker_buttons + 1] = {
				x = dx,
				y = by,
				w = bench_size,
				h = bench_size,
				hovered = hovered,
				target = { zone = "bench", index = i },
			}
			love.graphics.setFont(Fonts.get(9))
			UI.setColor(UI.colors.text_dim)
			love.graphics.printf(die.name, dx - 8, by + bench_size + 4, bench_size + 16, "center")
		end
	end

	self._cancel_apply_hovered = UI.drawButton("Cancel", px + panel_w / 2 - 66, py + panel_h - 48, 132, 34, {
		font = Fonts.get(16),
		color = UI.colors.red,
		hover_color = { 0.95, 0.30, 0.30, 1 },
	})
end

function ShopState:drawDieReplaceOverlay(player, W, H)
	UI.drawScrim(0.72)
	local targets = buildOwnedDieTargets(player, true)
	local count = #targets
	local max_panel_w = W * 0.88
	local die_size = W < 1120 and 52 or 58
	local gap = 10
	local label_h = 16
	local cols = math.max(1, math.floor((max_panel_w - 70) / (die_size + gap)))
	cols = math.max(1, math.min(cols, count))
	local rows = math.max(1, math.ceil(count / cols))
	local row_h = die_size + label_h + gap
	local grid_w = cols * die_size + (cols - 1) * gap
	local panel_w = math.min(math.max(460, grid_w + 70), W - 56)
	local panel_h = 112 + rows * row_h + 58
	local px = (W - panel_w) / 2
	local py = math.max(24, (H - panel_h) / 2)

	local title = "Replace which die?"
	local label = "new die"
	if replace_mode == "item" and selected_shop_item then
		local item = shop and shop.items_inventory[selected_shop_item]
		title = item and ("Apply " .. item.name) or "Apply die mod"
		label = "choose a die"
	end
	UI.drawModalPanel(px, py, panel_w, panel_h, { label = label, title = title, border = UI.colors.accent_dim, border_width = 1 })

	love.graphics.setFont(Fonts.get(13))
	UI.setColor(UI.colors.text_dim)
	local helper = replace_mode == "item" and "Die mods attach to one die." or "The old die moves to your bench when there is room."
	love.graphics.printf(helper, px + 22, py + 76, panel_w - 44, "left")

	local grid_x = px + (panel_w - grid_w) / 2
	local grid_y = py + 112
	local mx, my = love.mouse.getPosition()
	self._replace_die_buttons = {}
	local hovered_die = nil
	local hovered_dx, hovered_dy = 0, 0

	for i, target in ipairs(targets) do
		local die = target.die
		local col = (i - 1) % cols
		local row = math.floor((i - 1) / cols)
		local dx = grid_x + col * (die_size + gap)
		local dy = grid_y + row * row_h
		local hovered = UI.pointInRect(mx, my, dx, dy, die_size, die_size)
		if hovered then
			hovered_die = die
			hovered_dx, hovered_dy = dx, dy
		end
		local dot_color = die_colors_map[die.color] or UI.colors.die_black
		UI.drawDie(dx, dy, die_size, die.value, dot_color, nil, false, hovered, die.glow_color, false, die.items, nil, nil, nil, die.stickers)
		self._replace_die_buttons[i] = { x = dx, y = dy, w = die_size, h = die_size, target = { zone = target.zone, index = target.index } }
		if replace_focus == i then
			UI.drawFocusRect(dx, dy, die_size, die_size, 5)
		end
		love.graphics.setFont(Fonts.get(9))
		UI.setColor(UI.colors.text_dim)
		local name = target.zone == "bench" and ("B " .. die.name) or die.name
		love.graphics.printf(name, dx - 6, dy + die_size + 4, die_size + 12, "center")
	end

	if hovered_die then
		self:drawDieModTooltip(hovered_die, hovered_dx + die_size * 0.5, hovered_dy, W, H)
	end

	local btn_y = py + panel_h - 46
	self._cancel_replace_hovered = UI.drawButton("Cancel", px + panel_w / 2 - 66, btn_y, 132, 34, {
		font = Fonts.get(16),
		color = UI.colors.red,
		hover_color = { 0.95, 0.30, 0.30, 1 },
	})
	if replace_focus == 0 then
		UI.drawFocusRect(px + panel_w / 2 - 66, btn_y, 132, 34, 5)
	end
end

function ShopState:drawDieModTooltip(die, anchor_x, anchor_y, W, H)
	local mods = {}
	for id, st in pairs(die.stickers or {}) do
		if (st.stacks or 0) > 0 then
			table.insert(mods, (st.name or id) .. " x" .. tostring(st.stacks))
		end
	end
	table.sort(mods)
	if #mods == 0 then
		return
	end

	local pad = 12
	local tip_w = 240
	local tip_h = pad + 24 + 20 + #mods * 15 + pad
	local tip_x = UI.clamp(anchor_x - tip_w / 2, 8, W - tip_w - 8)
	local tip_y = anchor_y - tip_h - 12
	if tip_y < 76 then
		tip_y = anchor_y + 62
	end
	tip_y = UI.clamp(tip_y, 8, H - tip_h - 8)

	UI.drawModalPanel(tip_x, tip_y, tip_w, tip_h, { border = UI.colors.item_scope_diemod, border_width = 1, rule = false })
	love.graphics.setFont(Fonts.get(14))
	UI.setColor(UI.colors.text)
	love.graphics.printf(die.name, tip_x + pad, tip_y + pad, tip_w - pad * 2, "left")
	love.graphics.setFont(Fonts.get(11))
	UI.setColor(UI.colors.item_scope_diemod)
	love.graphics.printf("stickers", tip_x + pad, tip_y + pad + 24, tip_w - pad * 2, "left")
	love.graphics.setFont(Fonts.get(11))
	UI.setColor(UI.colors.text_dim)
	local y = tip_y + pad + 44
	for _, item in ipairs(mods) do
		love.graphics.printf(item, tip_x + pad, y, tip_w - pad * 2, "left")
		y = y + 15
	end
end

function ShopState:mousepressed(x, y, button, player)
	if button ~= 1 then
		return nil
	end

	if applying_sticker then
		for i, btn in pairs(self._apply_sticker_buttons or {}) do
			if UI.pointInRect(x, y, btn.x, btn.y, btn.w, btn.h) then
				local ok, msg = shop:buySticker(player, applying_sticker, btn.target or i)
				if ok then
					Toast.success(msg)
					Particles.sparkle(x, y, UI.colors.accent, 18)
				else
					Toast.error(msg)
				end
				applying_sticker = nil
				return nil
			end
		end
		if self._cancel_apply_hovered then
			applying_sticker = nil
		end
		return nil
	end

	if replacing_die then
		for i, btn in pairs(self._replace_die_buttons or {}) do
			if UI.pointInRect(x, y, btn.x, btn.y, btn.w, btn.h) then
				local ok, msg
				if replace_mode == "item" and selected_shop_item then
					ok, msg = shop:buyItem(player, selected_shop_item, btn.target or i)
				else
					ok, msg = shop:buyDie(player, selected_shop_die, btn.target or i)
				end
				if ok then
					Toast.success(msg)
					Particles.sparkle(x, y, UI.colors.green_light, 15)
				else
					Toast.error(msg)
				end
				replacing_die = false
				selected_shop_die = nil
				selected_shop_item = nil
				replace_mode = "die"
				return nil
			end
		end
		if self._cancel_replace_hovered then
			replacing_die = false
			selected_shop_die = nil
			selected_shop_item = nil
			replace_mode = "die"
			return nil
		end
		return nil
	end

	if route_board_open then
		for i, btn in ipairs(self._route_card_buttons or {}) do
			if UI.pointInRect(x, y, btn.x, btn.y, btn.w, btn.h) then
				route_focus = i
				selectShopRoute(btn.route)
				return nil
			end
		end
		return nil
	end

	for _, btn in ipairs(self._route_buttons or {}) do
		if btn.hovered then
			setShopRoute(btn.route)
			return nil
		end
	end

	for i, btn in pairs(self._bench_die_buttons or {}) do
		if UI.pointInRect(x, y, btn.x, btn.y, btn.w, btn.h) then
			local ok, msg = player:unbenchDie(i)
			if ok then
				sortActiveDice(player)
				Toast.success(msg)
				Particles.sparkle(x, y, UI.colors.green_light, 12)
			else
				Toast.error(msg)
			end
			return nil
		end
	end

	for i, btn in pairs(self._player_die_buttons or {}) do
		if UI.pointInRect(x, y, btn.x, btn.y, btn.w, btn.h) then
			local ok, msg = player:benchDie(i)
			if ok then
				Toast.success(msg)
				Particles.sparkle(x, y, UI.colors.accent, 10)
			else
				Toast.error(msg)
			end
			return nil
		end
	end

	if self._ghost_die and self._ghost_die.hovered then
		local ok, msg = buyExtraVanillaDie(player)
		if ok then
			Toast.success(msg)
			Particles.sparkle(x, y, UI.colors.green_light, 20)
		else
			Toast.error(msg)
		end
		return nil
	end

	for i, btn in pairs(self._dice_buttons or {}) do
		if btn.hovered then
			local entry = shop.dice_inventory[i]
			if shop.free_choice_used and player.currency < entry.cost then
				Toast.error("Not enough currency")
				return nil
			end
			replacing_die = true
			selected_shop_die = i
			selected_shop_item = nil
			replace_mode = "die"
			replace_focus = 1
			return nil
		end
	end

		for i, btn in pairs(self._item_buttons or {}) do
			if btn.hovered then
			local entry_index = btn.entry_index or i
			local entry = shop.items_inventory[entry_index]
			if entry and entry.kind == "sticker" then
				applying_sticker = entry_index
				return nil
			end
			local ok, msg = shop:buyItem(player, entry_index)
			if ok then
				Toast.success(msg)
				Particles.sparkle(x, y, UI.colors.green_light, 15)
			else
				Toast.error(msg)
			end
			return nil
			end
		end

		for i, btn in pairs(self._relic_slot_buttons or {}) do
			if btn.hovered then
				local ok, msg = player:cycleRelicSlot(i)
				if ok then
					Toast.success(msg)
				else
					Toast.error(msg)
				end
				return nil
			end
		end

		for _, btn in pairs(self._hand_branch_buttons or {}) do
			if btn.hovered then
				local ok, msg = player:cycleHandBranch(btn.hand_name)
				if ok then
					Toast.success(msg)
				else
					Toast.error(msg)
				end
				return nil
			end
		end

		for i, btn in pairs(self._hand_slot_buttons or {}) do
			if btn.hovered then
				local ok, msg = player:cycleHandSlot(i)
				if ok then
					Toast.success(msg)
				else
					Toast.error(msg)
				end
				return nil
			end
		end

		for bi, btn in pairs(self._bulk_buttons or {}) do
		if btn.hovered then
			bulk_index = bi
			return nil
		end
	end

	local cur_bulk = (player.limit_break_count >= 1) and BULK_OPTIONS[bulk_index] or 1

	for i, btn in pairs(self._hand_ref_buttons or {}) do
		if btn.hovered and btn.upgrade_idx then
			local ok, msg = shop:buyHandUpgrade(player, btn.upgrade_idx, cur_bulk)
			if ok then
				Toast.success(msg)
				Particles.sparkle(x, y, UI.colors.accent, 12)
			else
				Toast.error(msg)
			end
			return nil
		end
	end

	if self._continue_hovered then
		return "next_round"
	end

	return nil
end

function ShopState:keypressed(key, player)
	if applying_sticker then
		if key == "escape" then
			applying_sticker = nil
		end
		return nil
	end

	if replacing_die then
		local replace_targets = player and buildOwnedDieTargets(player, true) or {}
		local count = #replace_targets
		local max_pw = love.graphics.getWidth() * 0.85
		local r_cols = math.floor((max_pw - 60) / (50 + 8))
		r_cols = math.min(r_cols, count)
		if r_cols < 1 then
			r_cols = 1
		end

		if key == "left" then
			if replace_focus > 0 then
				replace_focus = replace_focus - 1
				if replace_focus < 1 then
					replace_focus = count
				end
			else
				replace_focus = count
			end
		elseif key == "right" then
			if replace_focus > 0 then
				replace_focus = replace_focus + 1
				if replace_focus > count then
					replace_focus = 1
				end
			else
				replace_focus = 1
			end
		elseif key == "down" then
			if replace_focus == 0 then
				replace_focus = 1
			elseif replace_focus + r_cols <= count then
				replace_focus = replace_focus + r_cols
			else
				replace_focus = 0
			end
		elseif key == "up" then
			if replace_focus == 0 then
				replace_focus = count
			elseif replace_focus - r_cols >= 1 then
				replace_focus = replace_focus - r_cols
			else
				replace_focus = 0
			end
		elseif key == "return" or key == "space" then
			if replace_focus == 0 then
				replacing_die = false
				selected_shop_die = nil
				selected_shop_item = nil
				replace_mode = "die"
			elseif replace_focus >= 1 and replace_focus <= count then
				local target = replace_targets[replace_focus]
				local ok, msg
				if replace_mode == "item" and selected_shop_item then
					ok, msg = shop:buyItem(player, selected_shop_item, target or replace_focus)
				else
					ok, msg = shop:buyDie(player, selected_shop_die, target or replace_focus)
				end
				if ok then
					Toast.success(msg)
				else
					Toast.error(msg)
				end
				replacing_die = false
				selected_shop_die = nil
				selected_shop_item = nil
				replace_mode = "die"
			end
		elseif key == "escape" then
			replacing_die = false
			selected_shop_die = nil
			selected_shop_item = nil
			replace_mode = "die"
		end
		return nil
	end

	if route_board_open then
		local route_keys = {
			["1"] = 1,
			["2"] = 2,
			["3"] = 3,
			["4"] = 4,
			["5"] = 5,
		}
		if route_keys[key] and shop_routes[route_keys[key]] then
			selectShopRoute(shop_routes[route_keys[key]].id)
		elseif key == "left" then
			route_focus = route_focus - 1
			if route_focus < 1 then
				route_focus = #shop_routes
			end
		elseif key == "right" then
			route_focus = route_focus + 1
			if route_focus > #shop_routes then
				route_focus = 1
			end
		elseif key == "up" then
			route_focus = math.max(1, route_focus - 3)
		elseif key == "down" then
			route_focus = math.min(#shop_routes, route_focus + 3)
		elseif key == "return" or key == "space" then
			local route = shop_routes[route_focus]
			if route then
				selectShopRoute(route.id)
			end
		end
		return nil
	end

	local route_keys = {
		["1"] = "dice",
		["2"] = "stickers",
		["3"] = "boosts",
		["4"] = "relics",
		["5"] = "training",
	}
	if route_keys[key] then
		setShopRoute(route_keys[key])
		return nil
	end

	if shop_mode == "grid" then
		local col_count = getColItemCount(shop_col)
		if key == "left" then
			shop_col = shop_col - 1
			if shop_col < 1 then
				shop_col = 3
			end
			local new_count = getColItemCount(shop_col)
			shop_row = math.min(shop_row, new_count)
			if shop_row < 1 and new_count > 0 then
				shop_row = 1
			end
		elseif key == "right" then
			shop_col = shop_col + 1
			if shop_col > 3 then
				shop_col = 1
			end
			local new_count = getColItemCount(shop_col)
			shop_row = math.min(shop_row, new_count)
			if shop_row < 1 and new_count > 0 then
				shop_row = 1
			end
		elseif key == "up" then
			if shop_row > 1 then
				shop_row = shop_row - 1
			else
				shop_mode = "ghost"
			end
		elseif key == "down" then
			if shop_row < col_count then
				shop_row = shop_row + 1
			else
				shop_mode = "continue"
			end
		elseif key == "return" or key == "space" then
			if shop_col == 1 and shop_row >= 1 and shop_row <= #shop.dice_inventory then
				local entry = shop.dice_inventory[shop_row]
				if shop.free_choice_used and player.currency < entry.cost then
					Toast.error("Not enough currency")
				else
					replacing_die = true
					selected_shop_die = shop_row
					selected_shop_item = nil
					replace_mode = "die"
					replace_focus = 1
				end
			elseif shop_col == 2 and shop_row >= 1 and shop_row <= #getVisibleItemEntries() then
				local visible_items = getVisibleItemEntries()
				local item_ref = visible_items[shop_row]
				local entry = item_ref and item_ref.entry
				if entry and entry.kind == "sticker" then
					applying_sticker = item_ref.index
				else
					local ok, msg = shop:buyItem(player, item_ref.index)
					if ok then
						Toast.success(msg)
					else
						Toast.error(msg)
					end
				end
			elseif shop_col == 3 and shop_row >= 1 and shop_row <= #shop_visible_hands then
				local kb_bulk = (player.limit_break_count >= 1) and BULK_OPTIONS[bulk_index] or 1
				local hand = shop_visible_hands[shop_row]
				if hand then
					for idx, upgrade in ipairs(shop.hand_upgrades) do
						if upgrade.hand == hand then
							local ok, msg = shop:buyHandUpgrade(player, idx, kb_bulk)
							if ok then
								Toast.success(msg)
							else
								Toast.error(msg)
							end
							break
						end
					end
				end
			end
		elseif key == "b" then
			if player.limit_break_count >= 1 then
				bulk_index = bulk_index % #BULK_OPTIONS + 1
			end
		elseif key == "tab" then
			shop_mode = "continue"
		end
	elseif shop_mode == "ghost" then
		if key == "down" then
			shop_mode = "grid"
			local col_count = getColItemCount(shop_col)
			if col_count > 0 then
				shop_row = 1
			else
				shop_mode = "continue"
			end
		elseif key == "return" or key == "space" then
			if player then
				local ok, msg = buyExtraVanillaDie(player)
				if ok then
					Toast.success(msg)
				else
					Toast.error(msg)
				end
			end
		elseif key == "tab" then
			shop_mode = "continue"
		end
	elseif shop_mode == "continue" then
		if key == "up" then
			shop_mode = "grid"
			local col_count = getColItemCount(shop_col)
			shop_row = math.max(1, col_count)
			if col_count == 0 then
				shop_mode = "ghost"
			end
		elseif key == "return" or key == "space" then
			return "next_round"
		elseif key == "tab" then
			local shift_held = love.keyboard.isDown("lshift") or love.keyboard.isDown("rshift")
			if shift_held then
				shop_mode = "grid"
				local col_count = getColItemCount(shop_col)
				shop_row = math.max(1, col_count)
				if col_count == 0 then
					shop_mode = "ghost"
				end
			end
		end
	end

	return nil
end

return ShopState
