local ScoreContext = {}

function ScoreContext.new(player, dice_pool)
	return {
		player = player,
		dice_pool = dice_pool or (player and player.dice_pool) or {},
		scoring = true,
		bonus = 0,
		bonus_sources = {},
		mult_bonus = 0,
		score_mult = 1,
		score_mult_sources = {},
	}
end

function ScoreContext.addBonus(context, label, amount)
	if not context then
		return
	end
	amount = tonumber(amount) or 0
	if amount == 0 then
		return
	end
	context.bonus = (context.bonus or 0) + amount
	context.bonus_sources = context.bonus_sources or {}
	label = label or "Bonus"

	for _, source in ipairs(context.bonus_sources) do
		if source.label == label then
			source.amount = (source.amount or 0) + amount
			source.count = (source.count or 1) + 1
			return
		end
	end

	table.insert(context.bonus_sources, {
		label = label,
		amount = amount,
		count = 1,
	})
end

function ScoreContext.addScoreMult(context, label, factor)
	if not context then
		return
	end
	factor = tonumber(factor) or 1
	if factor <= 1 then
		return
	end
	context.score_mult = (context.score_mult or 1) * factor
	context.score_mult_sources = context.score_mult_sources or {}
	label = label or "Score mult"

	for _, source in ipairs(context.score_mult_sources) do
		if source.label == label then
			source.factor = (source.factor or 1) * factor
			source.count = (source.count or 1) + 1
			return
		end
	end

	table.insert(context.score_mult_sources, {
		label = label,
		factor = factor,
		count = 1,
	})
end

local function sourceProduct(sources)
	local product = 1
	for _, source in ipairs(sources or {}) do
		product = product * (source.factor or 1)
	end
	return product
end

function ScoreContext.normalizeSources(context, fallback_label)
	if not context then
		return
	end
	context.score_mult_sources = context.score_mult_sources or {}
	local total = context.score_mult or 1
	local tracked = sourceProduct(context.score_mult_sources)
	local untracked = tracked > 0 and (total / tracked) or total
	if untracked > 1.001 then
		table.insert(context.score_mult_sources, {
			label = fallback_label or "Score mult",
			factor = untracked,
			count = 1,
		})
	end
end

function ScoreContext.copyBonusSources(context)
	local copy = {}
	for _, source in ipairs((context and context.bonus_sources) or {}) do
		copy[#copy + 1] = {
			label = source.label,
			amount = source.amount,
			count = source.count,
		}
	end
	return copy
end

function ScoreContext.copySources(context)
	local copy = {}
	for _, source in ipairs((context and context.score_mult_sources) or {}) do
		copy[#copy + 1] = {
			label = source.label,
			factor = source.factor,
			count = source.count,
		}
	end
	return copy
end

function ScoreContext.formatFactor(factor)
	factor = tonumber(factor) or 1
	if factor >= 10 then
		return string.format("%.0f", factor)
	elseif factor >= 2 then
		return string.format("%.1f", factor)
	end
	return string.format("%.2g", factor)
end

function ScoreContext.formatBonusSource(source)
	if not source then
		return ""
	end
	local amount = tonumber(source.amount) or 0
	local sign = amount >= 0 and "+" or "-"
	return tostring(source.label or "Bonus") .. " " .. sign .. ScoreContext.formatFactor(math.abs(amount))
end

function ScoreContext.formatSource(source)
	if not source then
		return ""
	end
	return tostring(source.label or "Score mult") .. " x" .. ScoreContext.formatFactor(source.factor or 1)
end

return ScoreContext
