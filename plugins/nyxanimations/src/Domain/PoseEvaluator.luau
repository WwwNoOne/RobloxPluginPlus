--!strict
-- Evaluación matemática de curvas de easing e interpolación de poses (CFrame).
-- Compatible con Enum.PoseEasingStyle y Enum.PoseEasingDirection de KeyframeSequence.

local TweenService = game:GetService("TweenService")

export type KeyframeSample = {
	time: number,
	easingStyle: Enum.PoseEasingStyle,
	easingDirection: Enum.PoseEasingDirection,
	transform: CFrame,
}

local PoseEvaluator = {}

local function mapDirection(direction: Enum.PoseEasingDirection): Enum.EasingDirection
	if direction == Enum.PoseEasingDirection.In then
		return Enum.EasingDirection.In
	elseif direction == Enum.PoseEasingDirection.InOut then
		return Enum.EasingDirection.InOut
	end
	return Enum.EasingDirection.Out
end

local function invertDirection(direction: Enum.PoseEasingDirection): Enum.EasingDirection
	-- Comportamiento histórico de Enum.PoseEasingStyle.Cubic en Roblox.
	if direction == Enum.PoseEasingDirection.In then
		return Enum.EasingDirection.Out
	elseif direction == Enum.PoseEasingDirection.Out then
		return Enum.EasingDirection.In
	end
	return Enum.EasingDirection.InOut
end

function PoseEvaluator.evaluateEasing(
	alpha: number,
	style: Enum.PoseEasingStyle,
	direction: Enum.PoseEasingDirection
): number
	local clamped = math.clamp(alpha, 0, 1)

	if style == Enum.PoseEasingStyle.Constant then
		return if clamped >= 1 then 1 else 0
	elseif style == Enum.PoseEasingStyle.Linear then
		return clamped
	elseif style == Enum.PoseEasingStyle.CubicV2 then
		return TweenService:GetValue(clamped, Enum.EasingStyle.Cubic, mapDirection(direction))
	elseif style == Enum.PoseEasingStyle.Cubic then
		return TweenService:GetValue(clamped, Enum.EasingStyle.Cubic, invertDirection(direction))
	elseif style == Enum.PoseEasingStyle.Elastic then
		return TweenService:GetValue(clamped, Enum.EasingStyle.Elastic, mapDirection(direction))
	elseif style == Enum.PoseEasingStyle.Bounce then
		return TweenService:GetValue(clamped, Enum.EasingStyle.Bounce, mapDirection(direction))
	end

	return clamped
end

function PoseEvaluator.evaluateTrack(keyframes: { KeyframeSample }?, time: number): CFrame
	if keyframes == nil or #keyframes == 0 then
		return CFrame.identity
	end

	local count = #keyframes
	if count == 1 or time <= keyframes[1].time then
		return keyframes[1].transform
	end

	if time >= keyframes[count].time then
		return keyframes[count].transform
	end

	for i = 1, count - 1 do
		local a = keyframes[i]
		local b = keyframes[i + 1]
		if time >= a.time and time <= b.time then
			local span = b.time - a.time
			if span <= 0.00001 then
				return b.transform
			end
			local rawAlpha = (time - a.time) / span
			local easedAlpha = PoseEvaluator.evaluateEasing(rawAlpha, a.easingStyle, a.easingDirection)
			return a.transform:Lerp(b.transform, easedAlpha)
		end
	end

	return keyframes[count].transform
end

return PoseEvaluator
