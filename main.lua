local Player = require("objects/player")
local Die = require("objects/die")
local createHands = require("content/hands")
local createDiceTypes = require("content/dice_types")
local createItems = require("content/items")
local createBoosts = require("content/boosts")
local createStickers = require("content/stickers")
local createBosses = require("content/bosses")
local SaveLoad = require("functions/saveload")
local RNG = require("functions/rng")
local Settings = require("functions/settings")
local Verbose = require("functions/verbose")
local Tween = require("functions/tween")
local Particles = require("functions/particles")
local Transition = require("functions/transition")
local Toast = require("functions/toast")
local Fonts = require("functions/fonts")
local Updater = require("functions/updater")
local CoinAnim = require("functions/coin_anim")

local Splash = require("states/splash")
local SeedInput = require("states/seed_input")
local RoundState = require("states/round")
local ShopState = require("states/shop_state")
local GameOverState = require("states/game_over")
local PauseState = require("states/pause")
local SettingsState = require("states/settings")
local Tutorial = require("states/tutorial")
local DevMenu = require("states/devmenu")

local state = "splash"
local paused = false
local unfocused = false
local tutorial_active = false
local devmenu_open = false
local player = nil
local all_dice_types = nil
local all_items = nil
local all_boosts = nil
local all_stickers = nil
local all_bosses = nil
local current_boss = nil
local current_seed = ""
local music = nil
local updater_enabled = true
local dev_tools_enabled = false
local visual_capture_path = nil
local visual_capture_frame = 0
local visual_capture_done = false

local function hasArg(name)
	for _, v in ipairs(arg or {}) do
		if v == name then
			return true
		end
	end
	return false
end

local function getArgValue(prefix)
	for _, v in ipairs(arg or {}) do
		local value = tostring(v):match("^" .. prefix .. "=(.+)$")
		if value then
			return value
		end
	end
	return nil
end

local function shouldEnableUpdater()
	if os.getenv("LET_DIE_RIDE_DISABLE_UPDATER") == "1" then
		return false
	end
	for _, v in ipairs(arg or {}) do
		if v == "--steam" or v == "--no-updater" then
			return false
		end
	end
	return hasArg("--check-updates") or os.getenv("LET_DIE_RIDE_ENABLE_UPDATER") == "1"
end

local function shouldEnableDevTools()
	if hasArg("--steam") then
		return false
	end
	if os.getenv("LET_DIE_RIDE_DEVTOOLS") == "1" then
		return true
	end
	return hasArg("--dev")
end

local function hasVisualLaunchArg()
	for _, v in ipairs(arg or {}) do
		if tostring(v):match("^%-%-visual") then
			return true
		end
	end
	return false
end

local function getWindowSizeOverride()
	for _, v in ipairs(arg or {}) do
		local w, h = tostring(v):match("^%-%-window%-size=(%d+)x(%d+)$")
		if w and h then
			return tonumber(w), tonumber(h)
		end
	end
	return nil, nil
end

local function findByName(list, name)
	for _, entry in ipairs(list or {}) do
		if entry.name == name then
			return entry
		end
	end
	return nil
end

local function applyMusicVolume()
	if not music then
		return
	end
	local vol = Settings.get("music_volume") * Settings.get("master_volume")
	music:setVolume(vol)
end

local function applyMuffle()
	if not music then
		return
	end
	music:setFilter({ type = "lowpass", highgain = 0.03, volume = 0.45 })
end

local function clearMuffle()
	if not music then
		return
	end
	music:setFilter()
end

local function saveGame()
	if tutorial_active then
		return
	end
	if player and (state == "round" or state == "shop") then
		local saved_boss_name = nil
		local saved_boss_context = nil
		local saved_shop_state = nil
		local saved_round_state = nil
		if state == "round" and current_boss then
			saved_boss_name = current_boss.name
			saved_boss_context = RoundState:getBossContext()
		end
		if state == "round" then
			saved_round_state = RoundState:getSaveState(player)
		elseif state == "shop" then
			saved_shop_state = ShopState:getSaveState()
		end
		SaveLoad.save(state, player, RNG.getState(), saved_boss_name, saved_boss_context, saved_shop_state, saved_round_state)
	end
end

local function initNewGame(seed, opts)
	opts = opts or {}
	if not opts.preserve_save then
		SaveLoad.deleteSave()
	end

	current_seed = seed
	RNG.setSeed(seed)

	player = Player:new()
	player.seed = seed
	all_dice_types = createDiceTypes()
	all_items = createItems()
	all_boosts = createBoosts()
	all_stickers = createStickers()
	all_bosses = createBosses()

	player.hands = createHands()
	player:initializeHandPlaybook("starter")

	for i = 1, 5 do
		local die = Die:new({
			name = "Normal Die",
			color = "black",
			die_type = "Normal",
			ability_name = "None",
			ability_desc = "A standard die.",
		})
		die._sort_order = i
		table.insert(player.dice_pool, die)
	end

	current_boss = nil
	paused = false
	state = "round"
	RoundState:init(player, nil)
end

local function loadGame()
	local data = SaveLoad.load()
	if not data then
		return false
	end

	current_seed = data.seed or "UNKNOWN"
	RNG.setSeed(current_seed)
	if data.rng_state then
		RNG.setState(data.rng_state)
	end

	all_dice_types = createDiceTypes()
	all_items = createItems()
	all_boosts = createBoosts()
	all_stickers = createStickers()
	all_bosses = createBosses()

	player = SaveLoad.restorePlayer(data, Player, Die, createDiceTypes, createItems, createHands, createBoosts)
	player.seed = current_seed
	current_boss = nil
	paused = false

	if data.state == "shop" then
		state = "shop"
		ShopState:init(player, all_dice_types, all_items, all_stickers, all_boosts)
		ShopState:restoreSaveState(data.shop_state)
	else
		state = "round"
		if player:isBossRound() then
			if data.current_boss_name then
				for _, boss in ipairs(all_bosses) do
					if boss.name == data.current_boss_name then
						current_boss = boss
						break
					end
				end
			end
			if not current_boss then
				current_boss = all_bosses[RNG.random(1, #all_bosses)]
			end
		end
			RoundState:init(player, current_boss, {
				resume = true,
				boss_context = data.boss_context,
				round_state = data.round_state,
			})
		end

	return true
end

local function startRound()
	current_boss = nil
	if player:isBossRound() then
		current_boss = all_bosses[RNG.random(1, #all_bosses)]
	end
	RoundState:init(player, current_boss)
end

local function setupVisualBenchScenario(target_state, route, opts)
	opts = opts or {}
	current_seed = "VISUAL-BENCH"
	RNG.setSeed(current_seed)
	all_dice_types = createDiceTypes()
	all_items = createItems()
	all_boosts = createBoosts()
	all_stickers = createStickers()
	all_bosses = createBosses()

	player = Player:new()
	player.seed = current_seed
	player.currency = 120
	player.round = opts.boss_round and 4 or (target_state == "game_over" and 9 or 3)
	player.hands = createHands()
	player:initializeHandPlaybook("starter")
	if player.getHandByName then
		local pair = player:getHandByName("Pair")
		local straight = player:getHandByName("Small Straight")
		if pair and pair.setBranch then
			pair:setBranch("steady")
		end
		if straight and straight.setBranch then
			straight:setBranch("greedy")
		end
	end
	player.active_dice_slots = 5
	player.dice_bench_slots = 3
	player.max_dice = 5

	local sticker_defs = {
		findByName(all_stickers, "Odd Todd"),
		findByName(all_stickers, "Even Steven"),
		findByName(all_stickers, "Loaded Dice"),
	}
	local dice_templates = {
		findByName(all_dice_types, "Normal Die"),
		findByName(all_dice_types, "Glass Die"),
		findByName(all_dice_types, "Echo Die"),
		findByName(all_dice_types, "Heavy Die"),
		findByName(all_dice_types, "Light Die"),
		findByName(all_dice_types, "Wild Die"),
		findByName(all_dice_types, "Broken Dice"),
	}

	for i = 1, 5 do
		local template = dice_templates[i] or dice_templates[1]
		local die = template and template:clone() or Die:new({ name = "Normal Die", die_type = "Normal" })
		die.value = i
		die._sort_order = i
		if sticker_defs[((i - 1) % #sticker_defs) + 1] then
			die:addSticker(sticker_defs[((i - 1) % #sticker_defs) + 1], 1)
		end
		table.insert(player.dice_pool, die)
	end

	player.dice_bench = {}
	for i = 6, 7 do
		local template = dice_templates[i] or dice_templates[1]
		local die = template and template:clone() or Die:new({ name = "Bench Die", die_type = "Normal" })
		die.value = i == 6 and 6 or 1
		die._sort_order = i
		if sticker_defs[((i - 1) % #sticker_defs) + 1] then
			die:addSticker(sticker_defs[((i - 1) % #sticker_defs) + 1], 1)
		end
		table.insert(player.dice_bench, die)
	end

	for _, relic_name in ipairs({ "Calm Core", "Sticker Album", "Boost Rig" }) do
		local relic = findByName(all_items, relic_name)
		if relic then
			player:addItem(relic:clone())
		end
	end
	for _, boost_name in ipairs({ "Momentum Boost", "Cash Out" }) do
		local boost = findByName(all_boosts, boost_name)
		if boost then
			player:addBoost(boost:clone())
		end
	end

	paused = false
	tutorial_active = false
	devmenu_open = false
	current_boss = nil
	if target_state == "game_over" then
		state = "game_over"
		GameOverState:init()
	elseif target_state == "round" then
		state = "round"
		if opts.boss_round then
			current_boss = findByName(all_bosses, opts.boss_name or "The Collector") or all_bosses[1]
		end
		RoundState:init(player, current_boss)
	else
		state = "shop"
		ShopState:init(player, all_dice_types, all_items, all_stickers, all_boosts)
		if opts.overlay == "sticker" then
			ShopState:showStickerApplyOverlay()
		elseif opts.overlay == "replace" then
			ShopState:showDieReplaceOverlay()
		elseif route == "route_board" then
			ShopState:openRouteBoard()
		elseif route then
			ShopState:setRoute(route)
		end
	end
end

function love.load()
	Verbose.init(arg or {})
	love.graphics.setBackgroundColor(0.06, 0.06, 0.12)

	local default_font = love.graphics.newFont(16)
	love.graphics.setFont(default_font)

	Settings.load()

	love.window.setIcon(love.image.newImageData("content/icon/icon.png"))
	love.window.setTitle("Let Die Ride!")
	local override_w, override_h = getWindowSizeOverride()
	love.window.setMode(override_w or 1280, override_h or 720, {
		highdpi = true,
		resizable = true,
		minwidth = 960,
		minheight = 540,
		vsync = Settings.get("vsync") and 1 or 0,
	})

	if Settings.get("fullscreen") then
		love.window.setFullscreen(true)
	end

	CoinAnim.load()
	updater_enabled = shouldEnableUpdater()
	dev_tools_enabled = shouldEnableDevTools()
	if dev_tools_enabled then
		visual_capture_path = getArgValue("%-%-visual%-capture")
	elseif hasVisualLaunchArg() then
		print("[visual] Ignored visual launch flags outside dev mode")
	end

	music = love.audio.newSource("content/sfx/music.wav", "stream")
	music:setLooping(true)
	applyMusicVolume()
	music:play()

	_G.game_save_hook = saveGame
	require("functions/window")

	if updater_enabled then
		Updater.check()
	end
	Splash:init()
	if dev_tools_enabled then
		if hasArg("--visual-shop-bench") then
			setupVisualBenchScenario("shop", "dice")
		elseif hasArg("--visual-shop-route-board") then
			setupVisualBenchScenario("shop", "route_board")
		elseif hasArg("--visual-shop-training") then
			setupVisualBenchScenario("shop", "training")
		elseif hasArg("--visual-shop-sticker-overlay") then
			setupVisualBenchScenario("shop", "stickers", { overlay = "sticker" })
		elseif hasArg("--visual-shop-replace-overlay") then
			setupVisualBenchScenario("shop", "dice", { overlay = "replace" })
		elseif hasArg("--visual-round-bench") then
			setupVisualBenchScenario("round")
		elseif hasArg("--visual-round-boss") then
			setupVisualBenchScenario("round", nil, { boss_round = true, boss_name = "The Collector" })
		elseif hasArg("--visual-game-over-bench") then
			setupVisualBenchScenario("game_over")
		end
	end
end

function love.focus(f)
	if not f then
		unfocused = true
		if _G.game_save_hook then
			_G.game_save_hook()
		end
		if Settings.get("pause_on_unfocus") and music then
			music:pause()
		end
	else
		unfocused = false
		if music and not music:isPlaying() then
			music:play()
		end
	end
end

function love.quit()
	if _G.game_save_hook then
		_G.game_save_hook()
	end
	Settings.save()
	print("Thanks for playing! Come back soon!")
end

function love.update(dt)
	Transition.update(dt)
	Tween.update(dt)
	Particles.update(dt)
	Toast.update(dt)
	CoinAnim.update(dt)

	if updater_enabled and Updater.update() then
		Toast.info("New version available: v" .. Updater.getLatestVersion())
	end

	if unfocused and Settings.get("pause_on_unfocus") then
		return
	end
	if paused and state ~= "settings" then
		return
	end

	applyMusicVolume()

	if state == "splash" then
		Splash:update(dt)
	elseif state == "seed_input" then
		SeedInput:update(dt)
	elseif state == "settings" then
		SettingsState:update(dt)
	elseif state == "round" then
		RoundState:update(dt, player)
	elseif state == "shop" then
		ShopState:update(dt)
	elseif state == "game_over" then
		GameOverState:update(dt)
	end

	if tutorial_active then
		Tutorial:update(dt)
		if Tutorial:isCompleted() then
			tutorial_active = false
			Transition.fadeTo(function()
				state = "splash"
				Splash:init()
			end, 0.25)
		end
	end
end

function love.draw()
	if state == "splash" then
		Splash:draw()
	elseif state == "seed_input" then
		SeedInput:draw()
	elseif state == "settings" then
		if SettingsState._from_state == "pause" then
			if SettingsState._game_draw == "round" then
				RoundState:draw(player, current_boss)
			elseif SettingsState._game_draw == "shop" then
				ShopState:draw(player)
			end
		end
		SettingsState:draw()
	elseif state == "round" then
		RoundState:draw(player, current_boss)
	elseif state == "shop" then
		ShopState:draw(player)
	elseif state == "game_over" then
		GameOverState:draw(player)
	end

	if state == "splash" and dev_tools_enabled and not devmenu_open then
		local W, H = love.graphics.getDimensions()
		DevMenu:drawButton(W, H)
	end

	if paused and state ~= "settings" then
		PauseState:draw()
	end

	if dev_tools_enabled and devmenu_open and state == "splash" then
		DevMenu:draw()
	end

	if tutorial_active then
		Tutorial:draw()
	end

	Particles.draw()
	Toast.draw()
	Transition.draw()

	if Settings.get("show_fps") then
		love.graphics.setFont(Fonts.get(14))
		love.graphics.setColor(1, 1, 1, 0.6)
		love.graphics.print("FPS: " .. love.timer.getFPS(), 8, love.graphics.getHeight() - 22)
	end

	if unfocused and Settings.get("pause_on_unfocus") then
		love.graphics.setColor(0, 0, 0, 0.6)
		love.graphics.rectangle("fill", 0, 0, love.graphics.getDimensions())
	end

	if visual_capture_path and not visual_capture_done then
		visual_capture_frame = visual_capture_frame + 1
		if visual_capture_frame >= 3 then
			love.graphics.captureScreenshot(visual_capture_path)
			visual_capture_done = true
			print("[visual] screenshot saved to " .. love.filesystem.getSaveDirectory() .. "/" .. visual_capture_path)
			if hasArg("--visual-quit-after-capture") then
				love.event.quit()
			end
		end
	end
end

function love.mousepressed(x, y, button)
	if Transition.isActive() then
		return
	end
	if unfocused and Settings.get("pause_on_unfocus") then
		return
	end

	if tutorial_active then
		local consumed = Tutorial:mousepressed(x, y, button)
		if Tutorial:isCompleted() then
			return
		end
		if consumed then
			return
		end
		if Tutorial:shouldBlockInput() then
			return
		end
	end

	if state == "settings" then
		local result = SettingsState:mousepressed(x, y, button)
		handleResult(result)
		return
	end

	if dev_tools_enabled and devmenu_open and state == "splash" then
		local result = DevMenu:mousepressed(x, y, button)
		if result == "close" then
			devmenu_open = false
		elseif result == "start_debug" then
			devmenu_open = false
			handleResult("dev_start_game")
		end
		return
	end

	if state == "splash" and dev_tools_enabled and DevMenu:isButtonClicked(x, y) then
		devmenu_open = true
		DevMenu:open()
		return
	end

	if paused then
		local result = PauseState:mousepressed(x, y, button)
		handlePauseResult(result)
		return
	end

	local result = nil

	if state == "splash" then
		result = Splash:mousepressed(x, y, button)
	elseif state == "seed_input" then
		result = SeedInput:mousepressed(x, y, button)
	elseif state == "round" then
		result = RoundState:mousepressed(x, y, button, player)
	elseif state == "shop" then
		result = ShopState:mousepressed(x, y, button, player)
	elseif state == "game_over" then
		result = GameOverState:mousepressed(x, y, button)
	end

	handleResult(result)
end

function love.mousereleased(x, y, button)
	if state == "settings" then
		SettingsState:mousereleased(x, y, button)
	end
end

function love.keypressed(key)
	if Transition.isActive() then
		return
	end
	if unfocused and Settings.get("pause_on_unfocus") then
		return
	end

	if tutorial_active then
		local consumed = Tutorial:keypressed(key)
		if Tutorial:isCompleted() then
			return
		end
		if consumed then
			return
		end
		if Tutorial:shouldBlockInput() then
			return
		end
	end

	if state == "settings" then
		local result = SettingsState:keypressed(key)
		handleResult(result)
		return
	end

	if dev_tools_enabled and devmenu_open and state == "splash" then
		local result = DevMenu:keypressed(key)
		if result == "close" then
			devmenu_open = false
		elseif result == "start_debug" then
			devmenu_open = false
			handleResult("dev_start_game")
		end
		return
	end

	if paused then
		local result = PauseState:keypressed(key)
		handlePauseResult(result)
		return
	end

	local result = nil

	if state == "splash" then
		result = Splash:keypressed(key)
	elseif state == "seed_input" then
		result = SeedInput:keypressed(key)
	elseif state == "round" then
		result = RoundState:keypressed(key, player)
	elseif state == "shop" then
		result = ShopState:keypressed(key, player)
	elseif state == "game_over" then
		result = GameOverState:keypressed(key)
	end

	if result then
		handleResult(result)
		return
	end

	if key == "escape" and (state == "round" or state == "shop") and not tutorial_active then
		paused = true
		applyMuffle()
		return
	end
end

function love.textinput(text)
	if dev_tools_enabled and devmenu_open and state == "splash" then
		DevMenu:textinput(text)
		return
	end
	if state == "seed_input" then
		SeedInput:textinput(text)
	end
end

function handlePauseResult(result)
	if not result then
		return
	end

	if result == "resume" then
		paused = false
		clearMuffle()
	elseif result == "settings" then
		SettingsState._from_state = "pause"
		SettingsState._game_draw = state
		state = "settings"
		SettingsState:init({ from_pause = true })
	elseif result == "save_and_menu" then
		saveGame()
		paused = false
		clearMuffle()
		state = "splash"
		Splash:init()
	elseif result == "save_and_exit" then
		saveGame()
		love.event.quit()
	end
end

function handleResult(result)
	if not result then
		return
	end

	if result == "tutorial" then
		Transition.fadeTo(function()
			tutorial_active = true
			initNewGame("TUTORIAL", { preserve_save = true })
			Tutorial:init()
		end, 0.25)
	elseif result == "start_game" then
		Transition.fadeTo(function()
			state = "seed_input"
			SeedInput:init()
		end, 0.2)
	elseif result == "confirm_seed" then
		local seed = SeedInput:getSeed()
		Transition.fadeTo(function()
			initNewGame(seed)
		end, 0.25)
	elseif result == "back_to_menu" then
		Transition.fadeTo(function()
			state = "splash"
			Splash:init()
		end, 0.2)
	elseif result == "continue_game" then
		Transition.fadeTo(function()
			if not loadGame() then
				state = "seed_input"
				SeedInput:init()
			end
		end, 0.25)
	elseif result == "open_settings" then
		SettingsState._from_state = "splash"
		SettingsState._game_draw = nil
		state = "settings"
		SettingsState:init({ from_pause = false })
	elseif result == "settings_back" then
		applyMusicVolume()
		love.window.setVSync(Settings.get("vsync") and 1 or 0)
		love.window.setFullscreen(Settings.get("fullscreen") or false)
		if SettingsState._from_state == "pause" then
			state = SettingsState._game_draw or "round"
			paused = true
		else
			state = "splash"
			Splash:init()
		end
	elseif result == "dev_start_game" then
		Transition.fadeTo(function()
			SaveLoad.deleteSave()
			local seed = "DEBUG"
			current_seed = seed
			RNG.setSeed(seed)

			local draft = DevMenu:getDraft()
			player = draft
			player.seed = seed
			all_dice_types = createDiceTypes()
				all_items = createItems()
				all_boosts = createBoosts()
				all_stickers = createStickers()
			all_bosses = createBosses()

			current_boss = DevMenu:getSelectedBoss()
			paused = false
			state = "round"
			RoundState:init(player, current_boss)
		end, 0.25)
	elseif result == "exit" then
		love.event.quit()
	elseif result == "to_shop" then
		Transition.fadeTo(function()
			local boss_ctx = RoundState:getBossContext()
			if current_boss and boss_ctx then
				current_boss:revertModifier(boss_ctx)
			end
			state = "shop"
				ShopState:init(player, all_dice_types, all_items, all_stickers, all_boosts)
			saveGame()
			if tutorial_active then
				Tutorial:notifyStateChange("shop")
			end
		end, 0.25)
	elseif result == "next_round" then
		if tutorial_active then
			Tutorial:notifyAction("continue")
			return
		end
		Transition.fadeTo(function()
			player.round = player.round + 1
			state = "round"
			startRound()
			saveGame()
		end, 0.25)
	elseif result == "game_over" then
		Transition.fadeTo(function()
			local boss_ctx = RoundState:getBossContext()
			if current_boss and boss_ctx then
				current_boss:revertModifier(boss_ctx)
			end
			SaveLoad.deleteSave()
			state = "game_over"
			GameOverState:init()
		end, 0.35)
	elseif result == "restart" then
		Transition.fadeTo(function()
			state = "splash"
			Splash:init()
		end, 0.25)
	end
end
