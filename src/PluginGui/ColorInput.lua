--!strict
local Plugin = script.Parent.Parent.Parent
local Packages = Plugin.Packages

local React = require(Packages.React)
local e = React.createElement

local Colors = require("./Colors")

local LABEL_COLUMN_WIDTH = 110

local DEFAULT_SWATCHES: { Color3 } = {
	Color3.fromRGB(240, 240, 240), -- White
	Color3.fromRGB(244, 205, 47), -- Yellow
	Color3.fromRGB(235, 134, 48), -- Orange
	Color3.fromRGB(214, 66, 66), -- Red
	Color3.fromRGB(64, 140, 245), -- Blue
	Color3.fromRGB(58, 178, 114), -- Green
	Color3.fromRGB(140, 142, 148), -- Grey
	Color3.fromRGB(40, 44, 52), -- Charcoal
}

local function toHex(c: Color3): string
	return string.format(
		"#%02X%02X%02X",
		math.clamp(math.round(c.R * 255), 0, 255),
		math.clamp(math.round(c.G * 255), 0, 255),
		math.clamp(math.round(c.B * 255), 0, 255)
	)
end

local function parseColorText(text: string): Color3?
	local trimmed = string.gsub(text, "^%s*(.-)%s*$", "%1")
	-- Format Hex: #RRGGBB atau RRGGBB
	local hex = string.match(trimmed, "^#?(%x%x%x%x%x%x)$")
	if hex then
		local r = tonumber(string.sub(hex, 1, 2), 16)
		local g = tonumber(string.sub(hex, 3, 4), 16)
		local b = tonumber(string.sub(hex, 5, 6), 16)
		if r and g and b then
			return Color3.fromRGB(r, g, b)
		end
	end
	-- Format RGB: "255, 200, 40" atau "255 200 40"
	local rs, gs, bs = string.match(trimmed, "^(%d+)[,%s]+(%d+)[,%s]+(%d+)$")
	if rs and gs and bs then
		local r = tonumber(rs)
		local g = tonumber(gs)
		local b = tonumber(bs)
		if r and g and b then
			return Color3.fromRGB(math.clamp(r, 0, 255), math.clamp(g, 0, 255), math.clamp(b, 0, 255))
		end
	end
	return nil
end

local function RgbChannelBox(props: {
	Channel: string,
	AccentColor: Color3,
	Value: number,
	LayoutOrder: number,
	OnChanged: (number) -> (),
})
	local focused, setFocused = React.useState(false)
	return e("Frame", {
		Size = UDim2.new(0, 0, 0, 24),
		BackgroundColor3 = Colors.SURFACE_WELL,
		BorderSizePixel = 0,
		LayoutOrder = props.LayoutOrder,
	}, {
		Flex = e("UIFlexItem", { FlexMode = Enum.UIFlexMode.Grow }),
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 4) }),
		Stroke = e("UIStroke", {
			Color = if focused then Colors.ACCENT_BLUE else Colors.BORDER_INPUT,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		ListLayout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 2),
		}),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 5),
			PaddingRight = UDim.new(0, 4),
		}),
		Tag = e("TextLabel", {
			Size = UDim2.fromOffset(10, 24),
			BackgroundTransparency = 1,
			Text = props.Channel,
			TextColor3 = props.AccentColor,
			Font = Enum.Font.GothamBold,
			TextSize = 10,
			LayoutOrder = 1,
		}),
		Input = e("TextBox", {
			Size = UDim2.new(0, 0, 1, 0),
			BackgroundTransparency = 1,
			Text = tostring(props.Value),
			TextColor3 = Colors.TEXT_PRIMARY,
			Font = Enum.Font.RobotoMono,
			TextSize = 12,
			ClearTextOnFocus = false,
			LayoutOrder = 2,
			[React.Event.Focused] = function()
				setFocused(true)
			end,
			[React.Event.FocusLost] = function(box: TextBox)
				setFocused(false)
				local n = tonumber(box.Text)
				if n then
					local clamped = math.clamp(math.round(n), 0, 255)
					props.OnChanged(clamped)
					box.Text = tostring(clamped)
				else
					box.Text = tostring(props.Value)
				end
			end,
		}, {
			Flex = e("UIFlexItem", { FlexMode = Enum.UIFlexMode.Grow }),
		}),
	})
end

-- Field warna bebas (preview swatch + input Hex + panel ekspansi quick swatches & RGB 0-255)
local function ColorInput(props: {
	Label: string,
	Value: Color3,
	Swatches: { Color3 }?,
	ValueChanged: (Color3) -> (),
	LayoutOrder: number?,
})
	local expanded, setExpanded = React.useState(false)
	local focused, setFocused = React.useState(false)
	local hovered, setHovered = React.useState(false)

	local color = props.Value or Color3.fromRGB(220, 220, 218)
	local hexText = toHex(color)
	local rVal = math.clamp(math.round(color.R * 255), 0, 255)
	local gVal = math.clamp(math.round(color.G * 255), 0, 255)
	local bVal = math.clamp(math.round(color.B * 255), 0, 255)

	local swatches = props.Swatches or DEFAULT_SWATCHES
	local swatchItems: { [string]: any } = {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 4),
		}),
	}
	for idx, sw in swatches do
		local isSame = math.abs(sw.R - color.R) < 0.02
			and math.abs(sw.G - color.G) < 0.02
			and math.abs(sw.B - color.B) < 0.02
		swatchItems["S" .. tostring(idx)] = e("TextButton", {
			Size = UDim2.new(0, 0, 0, 20),
			BackgroundColor3 = sw,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = idx,
			[React.Event.MouseButton1Click] = function()
				props.ValueChanged(sw)
			end,
		}, {
			Flex = e("UIFlexItem", { FlexMode = Enum.UIFlexMode.Grow }),
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 4) }),
			Stroke = e("UIStroke", {
				Color = if isSame then Colors.ACCENT_BLUE else Colors.BORDER_SUBTLE,
				Thickness = if isSame then 2 else 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
		})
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
				TextColor3 = if focused or expanded then Colors.TEXT_PRIMARY else Colors.TEXT_SECONDARY,
				BackgroundTransparency = 1,
				Size = UDim2.new(0, LABEL_COLUMN_WIDTH, 0, 26),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Font = Enum.Font.GothamMedium,
				TextSize = 12,
				LayoutOrder = 1,
			}),
			Control = e("Frame", {
				Size = UDim2.new(0, 0, 0, 26),
				BackgroundColor3 = Colors.SURFACE_WELL,
				BorderSizePixel = 0,
				LayoutOrder = 2,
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
					Color = if focused or expanded
						then Colors.ACCENT_BLUE
						elseif hovered then Colors.BORDER_HOVER
						else Colors.BORDER_INPUT,
					Thickness = if focused or expanded then 1.5 else 1,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}),
				Padding = e("UIPadding", {
					PaddingLeft = UDim.new(0, 4),
					PaddingRight = UDim.new(0, 4),
				}),
				RowLayout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 5),
				}),
				SwatchBtn = e("TextButton", {
					Size = UDim2.fromOffset(18, 18),
					BackgroundColor3 = color,
					BorderSizePixel = 0,
					Text = "",
					AutoButtonColor = false,
					LayoutOrder = 1,
					[React.Event.MouseButton1Click] = function()
						setExpanded(not expanded)
					end,
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(0, 4) }),
					Stroke = e("UIStroke", {
						Color = Colors.BORDER_HOVER,
						Thickness = 1,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
				}),
				HexBox = e("TextBox", {
					Size = UDim2.new(0, 0, 1, 0),
					BackgroundTransparency = 1,
					Text = hexText,
					TextColor3 = Colors.TEXT_PRIMARY,
					TextXAlignment = Enum.TextXAlignment.Left,
					Font = Enum.Font.RobotoMono,
					TextSize = 12,
					ClearTextOnFocus = false,
					LayoutOrder = 2,
					[React.Event.Focused] = function()
						setFocused(true)
					end,
					[React.Event.FocusLost] = function(box: TextBox)
						setFocused(false)
						local parsed = parseColorText(box.Text)
						if parsed then
							props.ValueChanged(parsed)
							box.Text = toHex(parsed)
						else
							box.Text = hexText
						end
					end,
				}, {
					Flex = e("UIFlexItem", { FlexMode = Enum.UIFlexMode.Grow }),
				}),
				DropBtn = e("TextButton", {
					Size = UDim2.fromOffset(16, 16),
					BackgroundTransparency = 1,
					Text = ">",
					Rotation = if expanded then 90 else 0,
					TextColor3 = Colors.TEXT_MUTED,
					Font = Enum.Font.GothamBold,
					TextSize = 11,
					AutoButtonColor = false,
					LayoutOrder = 3,
					[React.Event.MouseButton1Click] = function()
						setExpanded(not expanded)
					end,
				}),
			}),
		}),
		PickerTray = if expanded
			then e("Frame", {
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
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
					PaddingTop = UDim.new(0, 6),
					PaddingBottom = UDim.new(0, 6),
					PaddingLeft = UDim.new(0, 6),
					PaddingRight = UDim.new(0, 6),
				}),
				TrayLayout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 6),
				}),
				SwatchesRow = e("Frame", {
					Size = UDim2.new(1, 0, 0, 20),
					BackgroundTransparency = 1,
					LayoutOrder = 1,
				}, swatchItems),
				RgbRow = e("Frame", {
					Size = UDim2.new(1, 0, 0, 24),
					BackgroundTransparency = 1,
					LayoutOrder = 2,
				}, {
					Layout = e("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						SortOrder = Enum.SortOrder.LayoutOrder,
						Padding = UDim.new(0, 4),
					}),
					R = e(RgbChannelBox, {
						Channel = "R",
						AccentColor = Color3.fromRGB(235, 95, 95),
						Value = rVal,
						LayoutOrder = 1,
						OnChanged = function(nr)
							props.ValueChanged(Color3.fromRGB(nr, gVal, bVal))
						end,
					}),
					G = e(RgbChannelBox, {
						Channel = "G",
						AccentColor = Color3.fromRGB(88, 202, 132),
						Value = gVal,
						LayoutOrder = 2,
						OnChanged = function(ng)
							props.ValueChanged(Color3.fromRGB(rVal, ng, bVal))
						end,
					}),
					B = e(RgbChannelBox, {
						Channel = "B",
						AccentColor = Color3.fromRGB(96, 158, 250),
						Value = bVal,
						LayoutOrder = 3,
						OnChanged = function(nb)
							props.ValueChanged(Color3.fromRGB(rVal, gVal, nb))
						end,
					}),
				}),
			})
			else nil,
	})
end

return ColorInput
