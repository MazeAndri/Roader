--!strict
local Plugin = script.Parent.Parent.Parent
local Packages = Plugin.Packages

local React = require(Packages.React)
local e = React.createElement

local Colors = require("./Colors")

-- Segmented pill chip tenang: non-aktif menyatu dengan track gelap, aktif tampil tegas dengan aksen biru studio.
local function ChipForToggle(props: {
	Text: string,
	LayoutOrder: number?,
	IsCurrent: boolean,
	OnClick: () -> (),
})
	local hovered, setHovered = React.useState(false)
	local isCurrent = props.IsCurrent

	local bgColor = if isCurrent
		then Colors.ACCENT_BLUE
		elseif hovered then Colors.SURFACE_CARD_HOVER
		else Colors.SURFACE_WELL

	local bgTrans = if isCurrent then 0 elseif hovered then 0 else 1

	local textColor = if isCurrent
		then Colors.TEXT_PRIMARY
		elseif hovered then Colors.TEXT_PRIMARY
		else Colors.TEXT_SECONDARY

	return e("TextButton", {
		Size = UDim2.new(0, 0, 0, 24),
		BackgroundColor3 = bgColor,
		BackgroundTransparency = bgTrans,
		TextColor3 = textColor,
		RichText = true,
		ZIndex = if isCurrent then 2 else 1,
		Text = props.Text,
		Font = if isCurrent then Enum.Font.GothamBold else Enum.Font.GothamMedium,
		TextSize = 12,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		LayoutOrder = props.LayoutOrder,
		[React.Event.MouseButton1Click] = props.OnClick,
		[React.Event.MouseEnter] = function()
			setHovered(true)
		end,
		[React.Event.MouseLeave] = function()
			setHovered(false)
		end,
	}, {
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 4),
		}),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 6),
		}),
		Flex = e("UIFlexItem", {
			FlexMode = Enum.UIFlexMode.Grow,
		}),
	})
end

return ChipForToggle
