local Class = require("objects/class")
local Hand = Class:extend()

local BRANCHES = {
	steady = {
		id = "steady",
		name = "Steady",
		description = "More base score, lower multiplier",
		base_factor = 1.28,
		mult_delta = -0.15,
	},
	greedy = {
		id = "greedy",
		name = "Greedy",
		description = "Lower base score, higher multiplier",
		base_factor = 0.88,
		mult_delta = 0.45,
	},
}

function Hand:init(opts)
	opts = opts or {}
	self.name = opts.name or "High Roll"
	self.base_score = opts.base_score or 5
	self.multiplier = opts.multiplier or 1
	self.upgrade_level = opts.upgrade_level or 0
	self.max_upgrade = opts.max_upgrade or 5
	self.priority = opts.priority or 0
	self.min_dice = opts.min_dice or 1
	self.detect = opts.detect or function()
		return false, {}
	end
	self.description = opts.description or ""
	self.is_x_of_a_kind = opts.is_x_of_a_kind or false
	self.branch_id = opts.branch_id or opts.branch
	self._original_base = self.base_score
	self._original_mult = self.multiplier
	self._upgrade_base_bonus = 0
	self._upgrade_mult_bonus = 0
end

function Hand:getBranch()
	if self.branch_id and BRANCHES[self.branch_id] then
		return BRANCHES[self.branch_id]
	end
	return nil
end

function Hand:getBranchLabel()
	local branch = self:getBranch()
	return branch and branch.name or "Core"
end

function Hand:getBranchDescription()
	local branch = self:getBranch()
	return branch and branch.description or "Original scoring shape"
end

function Hand:setBranch(branch_id)
	if branch_id == nil or branch_id == "" or branch_id == "core" then
		self.branch_id = nil
		return true
	end
	if BRANCHES[branch_id] then
		self.branch_id = branch_id
		return true
	end
	return false
end

function Hand:cycleBranch()
	local order = { "core", "steady", "greedy" }
	local current = self.branch_id or "core"
	local current_index = 1
	for i, id in ipairs(order) do
		if id == current then
			current_index = i
			break
		end
	end
	local next_id = order[current_index % #order + 1]
	self:setBranch(next_id)
	return self:getBranchLabel()
end

function Hand:getEffectiveBaseScore(base)
	base = base or self.base_score
	local branch = self:getBranch()
	if branch and branch.base_factor then
		return math.max(1, math.floor(base * branch.base_factor))
	end
	return base
end

function Hand:getEffectiveMultiplier(multiplier)
	multiplier = multiplier or self.multiplier
	local branch = self:getBranch()
	if branch and branch.mult_delta then
		return math.max(0.1, multiplier + branch.mult_delta)
	end
	return multiplier
end

function Hand:calculateScore(dice_values, matched_dice)
	local sum = 0
	for _, v in ipairs(matched_dice or dice_values) do
		sum = sum + v
	end
	local score = (self:getEffectiveBaseScore() + sum) * self:getEffectiveMultiplier()
	return math.floor(score)
end

function Hand:getRawXOfAKindBase(x)
	local count = math.max(3, x or 3)
	local extra = count - 3
	return math.floor(22 + extra * 16) + self._upgrade_base_bonus
end

function Hand:getRawXOfAKindMult(x)
	local count = math.max(3, x or 3)
	local extra = count - 3
	return (1.8 + extra * 0.22) + self._upgrade_mult_bonus
end

function Hand:getXOfAKindBase(x)
	return self:getEffectiveBaseScore(self:getRawXOfAKindBase(x))
end

function Hand:getXOfAKindMult(x)
	return self:getEffectiveMultiplier(self:getRawXOfAKindMult(x))
end

function Hand:calculateXOfAKindScore(x, matched_dice)
	local base = self:getXOfAKindBase(x)
	local mult = self:getXOfAKindMult(x)
	local sum = 0
	for _, v in ipairs(matched_dice) do
		sum = sum + v
	end
	return math.floor((base + sum) * mult), base, mult
end

function Hand:upgrade()
	if self.upgrade_level >= self.max_upgrade then
		return false
	end
	self.upgrade_level = self.upgrade_level + 1
	if self.is_x_of_a_kind then
		local current_base = self._original_base + self._upgrade_base_bonus
		local increment = math.max(1, math.floor(current_base * 0.2))
		self._upgrade_base_bonus = self._upgrade_base_bonus + increment
		self._upgrade_mult_bonus = self._upgrade_mult_bonus + 0.25
		self.base_score = self:getRawXOfAKindBase(3)
		self.multiplier = self:getRawXOfAKindMult(3)
	else
		self.base_score = self.base_score + math.floor(self.base_score * 0.3)
		self.multiplier = self.multiplier + 0.5
	end
	return true
end

function Hand:getUpgradeCost()
	local level = self.upgrade_level
	if level >= 5 then
		return 5 + level * level * 8
	end
	return 5 + level * level * 5
end

function Hand:getDisplayScore()
	local UI = require("functions/ui")
	if self.is_x_of_a_kind then
		local base3 = self:getXOfAKindBase(3)
		local mult3 = self:getXOfAKindMult(3)
		local mult_str = mult3 >= 1e3 and UI.abbreviate(mult3) or string.format("%.1f", mult3)
		return UI.abbreviate(base3) .. " x " .. mult_str .. "+"
	end
	local base = self:getEffectiveBaseScore()
	local mult = self:getEffectiveMultiplier()
	local mult_str = mult >= 1e3 and UI.abbreviate(mult) or string.format("%.1f", mult)
	return UI.abbreviate(base) .. " x " .. mult_str
end

function Hand:setUpgradeLevel(level)
	self.base_score = self._original_base
	self.multiplier = self._original_mult
	self.upgrade_level = 0
	self._upgrade_base_bonus = 0
	self._upgrade_mult_bonus = 0
	for _ = 1, level do
		self:upgrade()
	end
end

return Hand
