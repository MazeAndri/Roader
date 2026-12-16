--!strict
local Plugin = script.Parent.Parent.Parent
local Packages = Plugin.Packages

local React = require(Packages.React)
local e = React.createElement

local Colors = require("./Colors")

-- Kartu seksi modern (atau section datar tanpa kotak saat Flat = true untuk tampilan Tab).
local function SubPanel(props: {
	Title: string,
	Padding: UDim?,
	LayoutOrder: number?,
	Collapsible: boolean?,
	DefaultCollapsed: boolean?,
	Flat: boolean?,
	children: React.ReactElement<any>?,
})
	local canCollapse = if props.Collapsible == nil then true else props.Collapsible
	local collapsed, setCollapsed = React.useState(props.DefaultCollapsed == true)
	local headerHovered, setHeaderHovered = React.useState(false)

	local content = table.clone((props.children or {}) :: { [string]: any })
	content.ListLayout = e("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = props.Padding or UDim.new(0, 6),
	})

	if props.Flat then
		local showTitle = props.Title ~= nil and props.Title ~= ""
		return e("Frame", {
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = props.LayoutOrder,
			BackgroundTransparency = 1,
		}, {
			ListLayout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
			SectionTitle = if showTitle
				then e("TextLabel", {
					Size = UDim2.new(1, 0, 0, 14),
					BackgroundTransparency = 1,
					TextColor3 = Colors.TEXT_MUTED,
					Text = string.upper(props.Title),
					TextXAlignment = Enum.TextXAlignment.Left,
					Font = Enum.Font.GothamBold,
					TextSize = 10,
					LayoutOrder = 1,
				})
				else nil,
			Body = e("Frame", {
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = 2,
			}, content),
		})
	end

	return e("Frame", {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = props.LayoutOrder,
		BackgroundColor3 = Colors.SURFACE_CARD,
		BorderSizePixel = 0,
	}, {
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 7),
		}),
		Stroke = e("UIStroke", {
			Color = Colors.BORDER_SUBTLE,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		ListLayout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Header = e("TextButton", {
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundColor3 = if headerHovered and canCollapse then Colors.SURFACE_CARD_HOVER else Colors.SURFACE_CARD,
			BackgroundTransparency = if headerHovered and canCollapse then 0 else 1,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = 1,
			[React.Event.MouseButton1Click] = if canCollapse
				then function()
					setCollapsed(not collapsed)
				end
				else nil,
			[React.Event.MouseEnter] = function()
				setHeaderHovered(true)
			end,
			[React.Event.MouseLeave] = function()
				setHeaderHovered(false)
			end,
		}, {
			Corner = e("UICorner", {
				CornerRadius = UDim.new(0, 7),
			}),
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, 10),
			}),
			TitleLabel = e("TextLabel", {
				Size = UDim2.new(1, -18, 1, 0),
				BackgroundTransparency = 1,
				TextColor3 = if headerHovered and canCollapse then Colors.TEXT_PRIMARY else Colors.TEXT_MUTED,
				Text = string.upper(props.Title),
				TextXAlignment = Enum.TextXAlignment.Left,
				Font = Enum.Font.GothamBold,
				TextSize = 11,
			}),
			Chevron = if canCollapse
				then e("TextLabel", {
					Size = UDim2.new(0, 14, 0, 14),
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, 0, 0.5, 0),
					Rotation = if collapsed then 0 else 90,
					BackgroundTransparency = 1,
					TextColor3 = if headerHovered then Colors.TEXT_PRIMARY else Colors.TEXT_MUTED,
					Text = ">",
					TextXAlignment = Enum.TextXAlignment.Center,
					TextYAlignment = Enum.TextYAlignment.Center,
					Font = Enum.Font.GothamBold,
					TextSize = 12,
				})
				else nil,
		}),
		Divider = if not collapsed
			then e("Frame", {
				Size = UDim2.new(1, 0, 0, 1),
				BackgroundColor3 = Colors.DIVIDER,
				BorderSizePixel = 0,
				LayoutOrder = 2,
			})
			else nil,
		Body = if not collapsed
			then e("Frame", {
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = 3,
			}, {
				Padding = e("UIPadding", {
					PaddingTop = UDim.new(0, 8),
					PaddingBottom = UDim.new(0, 9),
					PaddingLeft = UDim.new(0, 9),
					PaddingRight = UDim.new(0, 9),
				}),
				Content = e("Frame", {
					Size = UDim2.fromScale(1, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
				}, content),
			})
			else nil,
	})
end

return SubPanel
