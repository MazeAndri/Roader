--!strict
local Plugin = script.Parent.Parent.Parent
local Packages = Plugin.Packages

local React = require(Packages.React)
local e = React.createElement

local NumberInput = require("./NumberInput")

local AXIS_COLORS = {
	X = Color3.fromRGB(228, 86, 86),
	Y = Color3.fromRGB(78, 198, 118),
	Z = Color3.fromRGB(86, 152, 246),
}

export type AxisName = "X" | "Y" | "Z"

local function AxisColumn(props: {
	Axis: AxisName,
	Value: number,
	Unit: string?,
	LayoutOrder: number,
	OnValueEntered: (number) -> number?,
})
	local axisColor = AXIS_COLORS[props.Axis]
	return e("Frame", {
		Size = UDim2.new(0, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = props.LayoutOrder,
	}, {
		Flex = e("UIFlexItem", {
			FlexMode = Enum.UIFlexMode.Grow,
		}),
		Layout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirection = Enum.FillDirection.Vertical,
			Padding = UDim.new(0, 2),
		}),
		AxisTag = e("TextLabel", {
			Size = UDim2.new(1, 0, 0, 12),
			BackgroundTransparency = 1,
			Text = props.Axis,
			TextColor3 = axisColor,
			Font = Enum.Font.GothamBold,
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Center,
			LayoutOrder = 1,
		}),
		Input = e(NumberInput, {
			Unit = props.Unit,
			Value = props.Value,
			ChipColor = axisColor,
			ValueEntered = props.OnValueEntered,
			LayoutOrder = 2,
		}),
	})
end

local function Vector3Input(props: {
	Value: Vector3,
	ValueEntered: ((newValue: Vector3) -> Vector3?)?,
	AxisEntered: ((axis: AxisName, newValue: number) -> number?)?,
	LayoutOrder: number?,
	Unit: string?,
})
	local value = props.Value
	local unit = props.Unit

	local function handleAxis(axis: AxisName, newValue: number): number?
		if props.AxisEntered then
			return props.AxisEntered(axis, newValue)
		end
		if props.ValueEntered then
			local nextVec = if axis == "X"
				then Vector3.new(newValue, value.Y, value.Z)
				elseif axis == "Y" then Vector3.new(value.X, newValue, value.Z)
				else Vector3.new(value.X, value.Y, newValue)
			local result = props.ValueEntered(nextVec)
			if result then
				return if axis == "X" then result.X elseif axis == "Y" then result.Y else result.Z
			end
		end
		return newValue
	end

	return e("Frame", {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = props.LayoutOrder,
	}, {
		ListLayout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 5),
		}),
		XCoord = e(AxisColumn, {
			Axis = "X",
			Value = value.X,
			Unit = unit,
			LayoutOrder = 1,
			OnValueEntered = function(n: number)
				return handleAxis("X", n)
			end,
		}),
		YCoord = e(AxisColumn, {
			Axis = "Y",
			Value = value.Y,
			Unit = unit,
			LayoutOrder = 2,
			OnValueEntered = function(n: number)
				return handleAxis("Y", n)
			end,
		}),
		ZCoord = e(AxisColumn, {
			Axis = "Z",
			Value = value.Z,
			Unit = unit,
			LayoutOrder = 3,
			OnValueEntered = function(n: number)
				return handleAxis("Z", n)
			end,
		}),
	})
end

return Vector3Input