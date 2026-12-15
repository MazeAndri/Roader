--!strict
local Plugin = script.Parent.Parent.Parent
local Packages = Plugin.Packages

local React = require(Packages.React)
local e = React.createElement

local Colors = require("./Colors")

local ROW_HEIGHT = 24
local TRACK_W = 34
local TRACK_H = 18
local KNOB_SIZE = 14

-- Toggle switch modern (pill track + knob rata kanan) menggantikan kotak centang kasar.
local function Checkbox(props: {
	Label: string,
	Checked: boolean,
	Changed: (boolean) -> (),
	LayoutOrder: number?,
})
	local hovered, setHovered = React.useState(false)

	local trackColor = if props.Checked
		then (if hovered then Colors.ACCENT_BLUE_HOVER else Colors.ACCENT_BLUE)
		else (if hovered then Colors.SURFACE_CARD_HOVER else Colors.SURFACE_WELL)

	local knobPos = if props.Checked
		then UDim2.new(1, -(KNOB_SIZE + 2), 0.5, 0)
		else UDim2.new(0, 2, 0.5, 0)

	return e("TextButton", {
		Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = props.LayoutOrder,
		[React.Event.MouseButton1Click] = function()
			props.Changed(not props.Checked)
		end,
		[React.Event.MouseEnter] = function()
			setHovered(true)
		end,
		[React.Event.MouseLeave] = function()
			setHovered(false)
		end,
	}, {
		Label = e("TextLabel", {
			Size = UDim2.new(1, -(TRACK_W + 8), 1, 0),
			BackgroundTransparency = 1,
			Text = props.Label,
			TextColor3 = if hovered or props.Checked then Colors.TEXT_PRIMARY else Colors.TEXT_SECONDARY,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Font = Enum.Font.GothamMedium,
			TextSize = 12,
		}),
		Track = e("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(TRACK_W, TRACK_H),
			BackgroundColor3 = trackColor,
			BorderSizePixel = 0,
		}, {
			Corner = e("UICorner", {
				CornerRadius = UDim.new(1, 0),
			}),
			Stroke = not props.Checked and e("UIStroke", {
				Color = if hovered then Colors.BORDER_HOVER else Colors.BORDER_INPUT,
				Thickness = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Knob = e("Frame", {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = knobPos,
				Size = UDim2.fromOffset(KNOB_SIZE, KNOB_SIZE),
				BackgroundColor3 = if props.Checked then Colors.TEXT_PRIMARY else Colors.TEXT_MUTED,
				BorderSizePixel = 0,
			}, {
				Corner = e("UICorner", {
					CornerRadius = UDim.new(1, 0),
				}),
			}),
		}),
	})
end

return Checkbox
