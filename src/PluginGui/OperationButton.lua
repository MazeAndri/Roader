--!strict
local Plugin = script.Parent.Parent.Parent
local Packages = Plugin.Packages

local React = require(Packages.React)
local e = React.createElement

local Colors = require("./Colors")

local function OperationButton(props: {
	Text: string,
	SubText: string?,
	Height: number,
	Disabled: boolean,
	Color: Color3,
	TextColor: Color3?,
	BorderColor: Color3?,
	HoverColor: Color3?,
	LayoutOrder: number?,
	OnClick: () -> (),
})
	local hovered, setHovered = React.useState(false)

	local text = if props.SubText
		then string.format('%s\n<i><font size="11" color="#B8C1D1">%s</font></i>', props.Text, props.SubText)
		else props.Text

	local baseColor = if props.Disabled then props.Color:Lerp(Colors.DISABLED_GREY, 0.55) else props.Color
	local bgColor = if not props.Disabled and hovered
		then (props.HoverColor or baseColor:Lerp(Color3.new(1, 1, 1), 0.09))
		else baseColor

	local textColor = props.TextColor or Colors.TEXT_PRIMARY
	if props.Disabled then
		textColor = textColor:Lerp(Colors.DISABLED_GREY, 0.55)
	end

	return e("TextButton", {
		BackgroundColor3 = bgColor,
		TextColor3 = textColor,
		Text = text,
		RichText = true,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, props.Height),
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		AutoButtonColor = false,
		LayoutOrder = props.LayoutOrder,
		[React.Event.MouseButton1Click] = if props.Disabled then nil else props.OnClick,
		[React.Event.MouseEnter] = function()
			setHovered(true)
		end,
		[React.Event.MouseLeave] = function()
			setHovered(false)
		end,
	}, {
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 6),
		}),
		Stroke = if props.BorderColor
			then e("UIStroke", {
				Color = props.BorderColor,
				Thickness = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			})
			else nil,
	})
end

return OperationButton
