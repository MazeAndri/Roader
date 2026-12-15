--!strict
local Plugin = script.Parent.Parent.Parent
local Packages = Plugin.Packages

local React = require(Packages.React)
local e = React.createElement

local Colors = require("./Colors")

local LABEL_COLUMN_WIDTH = 110

-- Daftar lengkap material permukaan Roblox standar untuk jalan, trotoar, dan marka
local MATERIAL_OPTIONS: { Enum.Material } = {
	Enum.Material.Asphalt,
	Enum.Material.Concrete,
	Enum.Material.Pavement,
	Enum.Material.Pebble,
	Enum.Material.Cobblestone,
	Enum.Material.Slate,
	Enum.Material.Sand,
	Enum.Material.SmoothPlastic,
	Enum.Material.Plastic,
	Enum.Material.Neon,
	Enum.Material.Metal,
	Enum.Material.DiamondPlate,
	Enum.Material.CorrodedMetal,
	Enum.Material.Foil,
	Enum.Material.Wood,
	Enum.Material.WoodPlanks,
	Enum.Material.Brick,
	Enum.Material.Granite,
	Enum.Material.Marble,
	Enum.Material.Basalt,
	Enum.Material.Limestone,
	Enum.Material.Sandstone,
	Enum.Material.Rock,
	Enum.Material.Mud,
	Enum.Material.Ground,
	Enum.Material.Grass,
	Enum.Material.LeafyGrass,
	Enum.Material.Snow,
	Enum.Material.Ice,
	Enum.Material.Glacier,
	Enum.Material.Salt,
	Enum.Material.Fabric,
	Enum.Material.Leather,
	Enum.Material.Glass,
	Enum.Material.CrackedLava,
	Enum.Material.ForceField,
}

local function MaterialItem(props: {
	Material: Enum.Material,
	Selected: boolean,
	LayoutOrder: number,
	OnSelect: (Enum.Material) -> (),
})
	local hovered, setHovered = React.useState(false)
	local bg = if props.Selected
		then Colors.ACCENT_BLUE
		elseif hovered then Colors.SURFACE_CARD_HOVER
		else Colors.SURFACE_WELL

	return e("TextButton", {
		BackgroundColor3 = bg,
		BorderSizePixel = 0,
		Text = props.Material.Name,
		TextColor3 = if props.Selected or hovered then Colors.TEXT_PRIMARY else Colors.TEXT_SECONDARY,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = if props.Selected then Enum.Font.GothamBold else Enum.Font.GothamMedium,
		TextSize = 11,
		AutoButtonColor = false,
		LayoutOrder = props.LayoutOrder,
		[React.Event.MouseButton1Click] = function()
			props.OnSelect(props.Material)
		end,
		[React.Event.MouseEnter] = function()
			setHovered(true)
		end,
		[React.Event.MouseLeave] = function()
			setHovered(false)
		end,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 4) }),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 4),
		}),
	})
end

-- Picker material inline bergaya dropdown compact 2 kolom (aman di mode floating maupun docked)
local function MaterialInput(props: {
	Label: string,
	Value: Enum.Material,
	ValueChanged: (Enum.Material) -> (),
	LayoutOrder: number?,
})
	local open, setOpen = React.useState(false)
	local hovered, setHovered = React.useState(false)

	local currentMat = if typeof(props.Value) == "EnumItem" then props.Value else Enum.Material.Concrete

	local gridChildren: { [string]: any } = {
		GridLayout = e("UIGridLayout", {
			CellSize = UDim2.new(0.5, -2, 0, 22),
			CellPadding = UDim2.fromOffset(4, 3),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	if open then
		for idx, mat in MATERIAL_OPTIONS do
			gridChildren[mat.Name] = e(MaterialItem, {
				Material = mat,
				Selected = currentMat == mat,
				LayoutOrder = idx,
				OnSelect = function(chosen)
					props.ValueChanged(chosen)
					setOpen(false)
				end,
			})
		end
	end

	return e("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = props.LayoutOrder,
	}, {
		VLayout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 5),
		}),
		MainRow = e("Frame", {
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
		}, {
			HLayout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
			Label = e("TextLabel", {
				Text = props.Label,
				TextColor3 = if open then Colors.TEXT_PRIMARY else Colors.TEXT_SECONDARY,
				BackgroundTransparency = 1,
				Size = UDim2.new(0, LABEL_COLUMN_WIDTH, 0, 26),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Font = Enum.Font.GothamMedium,
				TextSize = 12,
				LayoutOrder = 1,
			}),
			SelectBtn = e("TextButton", {
				Size = UDim2.new(0, 0, 0, 26),
				BackgroundColor3 = Colors.SURFACE_WELL,
				BorderSizePixel = 0,
				Text = "",
				AutoButtonColor = false,
				LayoutOrder = 2,
				[React.Event.MouseButton1Click] = function()
					setOpen(not open)
				end,
				[React.Event.MouseEnter] = function()
					setHovered(true)
				end,
				[React.Event.MouseLeave] = function()
					setHovered(false)
				end,
			}, {
				Flex = e("UIFlexItem", { FlexMode = Enum.UIFlexMode.Grow }),
				Corner = e("UICorner", { CornerRadius = UDim.new(0, 5) }),
				Stroke = e("UIStroke", {
					Color = if open
						then Colors.ACCENT_BLUE
						elseif hovered then Colors.BORDER_HOVER
						else Colors.BORDER_INPUT,
					Thickness = if open then 1.5 else 1,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}),
				Padding = e("UIPadding", {
					PaddingLeft = UDim.new(0, 7),
					PaddingRight = UDim.new(0, 6),
				}),
				ValueLabel = e("TextLabel", {
					Size = UDim2.new(1, -16, 1, 0),
					BackgroundTransparency = 1,
					Text = currentMat.Name,
					TextColor3 = Colors.TEXT_PRIMARY,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Font = Enum.Font.GothamMedium,
					TextSize = 12,
				}),
				Chevron = e("TextLabel", {
					Size = UDim2.fromOffset(12, 12),
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, 0, 0.5, 0),
					Rotation = if open then 90 else 0,
					BackgroundTransparency = 1,
					Text = ">",
					TextColor3 = Colors.TEXT_MUTED,
					Font = Enum.Font.GothamBold,
					TextSize = 11,
				}),
			}),
		}),
		Dropdown = if open
			then e("Frame", {
				Size = UDim2.new(1, 0, 0, 134),
				BackgroundColor3 = Colors.SURFACE_HEADER,
				BorderSizePixel = 0,
				LayoutOrder = 2,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, 6) }),
				Stroke = e("UIStroke", {
					Color = Colors.BORDER_SUBTLE,
					Thickness = 1,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}),
				Padding = e("UIPadding", {
					PaddingTop = UDim.new(0, 5),
					PaddingBottom = UDim.new(0, 5),
					PaddingLeft = UDim.new(0, 5),
					PaddingRight = UDim.new(0, 5),
				}),
				Scroll = e("ScrollingFrame", {
					Size = UDim2.fromScale(1, 1),
					CanvasSize = UDim2.fromScale(1, 0),
					AutomaticCanvasSize = Enum.AutomaticSize.Y,
					ScrollingDirection = Enum.ScrollingDirection.Y,
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					ScrollBarThickness = 4,
					ScrollBarImageColor3 = Colors.BORDER_HOVER,
				}, {
					Inner = e("Frame", {
						Size = UDim2.new(1, -6, 0, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundTransparency = 1,
					}, gridChildren),
				}),
			})
			else nil,
	})
end

return MaterialInput
