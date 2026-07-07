local Boost = require("objects/boost")
local ScoreContext = require("functions/score_context")

local function createBoosts()
	return {
		Boost:new({
			id = "momentum_boost",
			name = "Momentum Boost",
			description = "+35% final score per remaining reroll this round.",
			icon = "M",
			cost = 8,
			rarity = "uncommon",
			duration = "round",
			use_effect = function()
				return true
			end,
			score_effect = function(self, context)
				local player = context and context.player
				if not player then
					return
				end
				local factor = 1 + 0.35 * math.max(0, player.rerolls_remaining or 0)
				ScoreContext.addScoreMult(context, "Momentum", factor)
			end,
		}),
		Boost:new({
			id = "free_spin",
			name = "Free Spin",
			description = "Your next reroll this round costs no reroll.",
			icon = "F",
			cost = 5,
			rarity = "common",
			duration = "instant",
			use_effect = function(self, context)
				local player = context and context.player
				if not player then
					return false, "No player"
				end
				player.round_flags = player.round_flags or {}
				player.round_flags.free_spin = true
				return true
			end,
		}),
		Boost:new({
			id = "cash_out",
			name = "Cash Out",
			description = "Spend all remaining rerolls. Score +20 for each.",
			icon = "$",
			cost = 6,
			rarity = "common",
			duration = "round",
			use_effect = function(self, context)
				local player = context and context.player
				if not player then
					return false, "No player"
				end
				local rerolls = math.max(0, player.rerolls_remaining or 0)
				if rerolls <= 0 then
					return false, "No rerolls to cash out"
				end
				player.rerolls_remaining = 0
				self.state.cash_out_bonus = rerolls * 20
				return true
			end,
			score_effect = function(self, context)
				ScoreContext.addBonus(context, "Cash Out", self.state.cash_out_bonus or 0)
			end,
		}),
		Boost:new({
			id = "emergency_toss",
			name = "Emergency Toss",
			description = "Reroll unlocked dice even at 0 rerolls.",
			icon = "E",
			cost = 6,
			rarity = "common",
			duration = "instant",
			use_effect = function(self, context)
				if context then
					context.request_reroll = {
						free = true,
						allow_empty = true,
					}
				end
				return true
			end,
		}),
	}
end

return createBoosts
