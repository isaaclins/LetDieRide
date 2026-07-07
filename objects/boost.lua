local Class = require("objects/class")

local Boost = Class:extend()

function Boost:init(opts)
	opts = opts or {}
	self.id = opts.id or opts.name or "unknown_boost"
	self.name = opts.name or "Unknown Boost"
	self.description = opts.description or ""
	self.icon = opts.icon or "B"
	self.cost = opts.cost or 10
	self.rarity = opts.rarity or "common"
	self.duration = opts.duration or "instant"
	self.use_effect = opts.use_effect or function()
		return true
	end
	self.score_effect = opts.score_effect
	self.condition = opts.condition
	self.state = opts.state or {}
end

local function copyTable(t)
	local copy = {}
	for k, v in pairs(t or {}) do
		if type(v) == "table" then
			copy[k] = copyTable(v)
		else
			copy[k] = v
		end
	end
	return copy
end

function Boost:use(context)
	return self.use_effect(self, context)
end

function Boost:applyScore(context)
	if self.score_effect then
		self.score_effect(self, context)
	end
end

function Boost:clone()
	return Boost:new({
		id = self.id,
		name = self.name,
		description = self.description,
		icon = self.icon,
		cost = self.cost,
		rarity = self.rarity,
		duration = self.duration,
		use_effect = self.use_effect,
		score_effect = self.score_effect,
		condition = self.condition,
		state = copyTable(self.state),
	})
end

return Boost
