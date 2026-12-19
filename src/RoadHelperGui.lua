--!strict
local Plugin = script.Parent.Parent
local Packages = Plugin.Packages
local React = require(Packages.React)
local e = React.createElement

local Colors = require("./PluginGui/Colors")
local SubPanel = require("./PluginGui/SubPanel")
local NumberInput = require("./PluginGui/NumberInput")
local Vector3Input = require("./PluginGui/Vector3Input")
local ColorInput = require("./PluginGui/ColorInput")
local MaterialInput = require("./PluginGui/MaterialInput")
local Checkbox = require("./PluginGui/Checkbox")
local ChipForToggle = require("./PluginGui/ChipForToggle")
local HelpGui = require("./PluginGui/HelpGui")
local PluginGui = require("./PluginGui/PluginGui")
local OperationButton = require("./PluginGui/OperationButton")
local PluginGuiTypes = require("./PluginGui/Types")

local createRoadSession = require("./createRoadSession")
local Presets = require("./Presets")
local RoadMath = require("./RoadMath")
local Settings = require("./Settings")

local function createNextOrder(): () -> number
	local order = 0
	return function()
		order += 1
		return order
	end
end

local function TutorialStub(_props: PluginGuiTypes.TutorialElementProps)
	return nil :: any
end

local ROADHELPER_CONFIG: PluginGuiTypes.PluginGuiConfig = {
	PluginName = "Roader",
	PendingText = "Click the end of a road segment to select that endpoint.",
	TutorialElement = TutorialStub :: any,
}

-- Preset warna cepat untuk marka jalan & kanstin
local MARKING_SWATCHES: { Color3 } = {
	Color3.fromRGB(238, 238, 238), -- White
	Color3.fromRGB(244, 205, 47), -- Yellow
	Color3.fromRGB(238, 138, 44), -- Amber
	Color3.fromRGB(214, 62, 62), -- Red
	Color3.fromRGB(62, 138, 245), -- Blue
	Color3.fromRGB(54, 174, 112), -- Green
	Color3.fromRGB(165, 166, 172), -- Light Grey
	Color3.fromRGB(32, 34, 40), -- Black
}

-- Preset warna cepat untuk permukaan jalan & trotoar
local SURFACE_SWATCHES: { Color3 } = {
	Color3.fromRGB(36, 39, 46), -- Dark Asphalt
	Color3.fromRGB(58, 62, 70), -- Asphalt
	Color3.fromRGB(140, 140, 136), -- Pebble Grey
	Color3.fromRGB(168, 166, 162), -- Concrete
	Color3.fromRGB(124, 98, 74), -- Dirt Brown
	Color3.fromRGB(194, 176, 138), -- Sand
	Color3.fromRGB(92, 96, 106), -- Cobble Slate
	Color3.fromRGB(72, 108, 58), -- Moss / Grass
}

local function FieldSubLabel(props: { Text: string, LayoutOrder: number? })
	return e("TextLabel", {
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		TextColor3 = Colors.TEXT_MUTED,
		Text = props.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		LayoutOrder = props.LayoutOrder,
	})
end

local function SubtleDivider(props: { LayoutOrder: number? })
	return e("Frame", {
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Colors.DIVIDER,
		BorderSizePixel = 0,
		LayoutOrder = props.LayoutOrder,
	})
end

local function SegmentedTrack(props: {
	Children: { [string]: any },
	LayoutOrder: number?,
})
	local content: { [string]: any } = {
		ListLayout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 2),
		}),
		Padding = e("UIPadding", {
			PaddingTop = UDim.new(0, 2),
			PaddingBottom = UDim.new(0, 2),
			PaddingLeft = UDim.new(0, 2),
			PaddingRight = UDim.new(0, 2),
		}),
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 6),
		}),
		Stroke = e("UIStroke", {
			Color = Colors.BORDER_SUBTLE,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
	}
	for k, v in props.Children do
		content[k] = v
	end

	return e("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		BorderSizePixel = 0,
		BackgroundColor3 = Colors.SURFACE_WELL,
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = props.LayoutOrder,
	}, content)
end

local function getStatusMeta(state: createRoadSession.SelectionState): (string, string, Color3, string?)
	if state.Kind == "none" then
		return "Ready", "Click any road endpoint to edit, or add a new segment below.", Colors.TEXT_MUTED, nil
	end
	local segKind = (state :: any).SegmentKind :: string
	if segKind == "Intersection" then
		if state.Kind == "open" then
			return "Intersection Exit", "Drag a cone to extend, or move center handles.", Colors.ACCENT_AMBER, "Junction"
		else
			return "Connected Exit", "Linked to an adjoining road segment.", Colors.ACCENT_GREEN, "Junction"
		end
	elseif segKind == "Bridge" then
		if state.Kind == "open" then
			return "Bridge Endpoint", "Drag arrows for length/height, green ring for heading.", Color3.fromRGB(52, 211, 153), "Bridge"
		else
			return "Bridge Joint", "Bridge stays level — move Y to raise deck and ramps.", Colors.ACCENT_GREEN, "Bridge"
		end
	elseif state.Kind == "open" then
		return "Open Endpoint", "Drag arrows to move, rings to angle, cones to extend.", Colors.ACCENT_BLUE_HOVER, segKind
	else
		return "Connected Joint", "Move or rotate this joint — both segments follow.", Colors.ACCENT_GREEN, segKind
	end
end

-- Baris status padat 1 baris (dipasang Sticky di bawah header agar selalu terlihat saat ganti tab)
local function StatusStrip(props: {
	SelectionState: createRoadSession.SelectionState,
	LayoutOrder: number?,
})
	local title, _hint, dotColor, badge = getStatusMeta(props.SelectionState)
	return e("Frame", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundColor3 = Colors.SURFACE_WELL,
		BorderSizePixel = 0,
		LayoutOrder = props.LayoutOrder,
	}, {
		BottomDivider = e("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = Colors.DIVIDER,
			BorderSizePixel = 0,
			ZIndex = 2,
		}),
		Row = e("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, 10),
			}),
			RowLayout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 7),
			}),
			Dot = e("Frame", {
				Size = UDim2.fromOffset(7, 7),
				BackgroundColor3 = dotColor,
				BorderSizePixel = 0,
				LayoutOrder = 1,
			}, {
				Corner = e("UICorner", {
					CornerRadius = UDim.new(1, 0),
				}),
			}),
			Title = e("TextLabel", {
				Size = UDim2.new(0, 0, 1, 0),
				BackgroundTransparency = 1,
				TextColor3 = Colors.TEXT_PRIMARY,
				Text = title,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Font = Enum.Font.GothamMedium,
				TextSize = 11,
				LayoutOrder = 2,
			}, {
				Flex = e("UIFlexItem", {
					FlexMode = Enum.UIFlexMode.Grow,
				}),
			}),
			KindTag = if badge
				then e("TextLabel", {
					Size = UDim2.fromOffset(0, 16),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundColor3 = Colors.SURFACE_CARD,
					BorderSizePixel = 0,
					TextColor3 = Colors.TEXT_SECONDARY,
					Text = badge,
					Font = Enum.Font.GothamBold,
					TextSize = 10,
					LayoutOrder = 3,
				}, {
					Corner = e("UICorner", {
						CornerRadius = UDim.new(0, 4),
					}),
					Stroke = e("UIStroke", {
						Color = Colors.BORDER_SUBTLE,
						Thickness = 1,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
					Padding = e("UIPadding", {
						PaddingLeft = UDim.new(0, 6),
						PaddingRight = UDim.new(0, 6),
					}),
				})
				else nil,
		}),
	})
end

type MainTabId = "Road" | "Style" | "Edge" | "Build" | "Tools"
local MAIN_TABS: { { Id: MainTabId, Label: string, NeedsSelection: boolean } } = {
	{ Id = "Road", Label = "Road", NeedsSelection = true },
	{ Id = "Style", Label = "Style", NeedsSelection = true },
	{ Id = "Edge", Label = "Edge", NeedsSelection = true },
	{ Id = "Build", Label = "Build", NeedsSelection = false },
	{ Id = "Tools", Label = "Tools", NeedsSelection = false },
}

local function MainTabButton(props: {
	Label: string,
	Active: boolean,
	Disabled: boolean,
	LayoutOrder: number,
	OnClick: () -> (),
})
	local hovered, setHovered = React.useState(false)
	local textColor = if props.Disabled
		then Colors.DISABLED_GREY
		elseif props.Active then Colors.TEXT_PRIMARY
		elseif hovered then Colors.TEXT_SECONDARY
		else Colors.TEXT_MUTED
	local bgColor = if props.Active
		then Colors.SURFACE_BG
		elseif hovered and not props.Disabled then Colors.SURFACE_CARD
		else Colors.SURFACE_HEADER

	return e("TextButton", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = bgColor,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = props.LayoutOrder,
		[React.Event.MouseButton1Click] = function()
			if not props.Disabled then
				props.OnClick()
			end
		end,
		[React.Event.MouseEnter] = function()
			setHovered(true)
		end,
		[React.Event.MouseLeave] = function()
			setHovered(false)
		end,
	}, {
		Flex = e("UIFlexItem", {
			FlexMode = Enum.UIFlexMode.Fill,
		}),
		Label = e("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = props.Label,
			TextColor3 = textColor,
			Font = if props.Active then Enum.Font.GothamBold else Enum.Font.GothamMedium,
			TextSize = 11,
		}),
		Indicator = if props.Active
			then e("Frame", {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, 0),
				Size = UDim2.new(1, -8, 0, 2),
				BackgroundColor3 = Colors.ACCENT_BLUE,
				BorderSizePixel = 0,
				ZIndex = 3,
			}, {
				Corner = e("UICorner", {
					CornerRadius = UDim.new(1, 0),
				}),
			})
			else nil,
	})
end

local function MainTabBar(props: {
	ActiveTab: MainTabId,
	HasSelection: boolean,
	OnSelect: (MainTabId) -> (),
	LayoutOrder: number?,
})
	local buttons: { [string]: any } = {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for idx, tab in MAIN_TABS do
		buttons[tab.Id] = e(MainTabButton, {
			Label = tab.Label,
			Active = props.ActiveTab == tab.Id,
			Disabled = tab.NeedsSelection and not props.HasSelection,
			LayoutOrder = idx,
			OnClick = function()
				props.OnSelect(tab.Id)
			end,
		})
	end

	return e("Frame", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = Colors.SURFACE_HEADER,
		BorderSizePixel = 0,
		LayoutOrder = props.LayoutOrder,
	}, {
		Row = e("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
		}, buttons),
		BottomDivider = e("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = Colors.DIVIDER,
			BorderSizePixel = 0,
			ZIndex = 2,
		}),
	})
end

local function ParametersPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	CurrentSettings: Settings.RoadHelperSettings,
	UpdatedSettings: () -> (),
	SetAdjustValue: (axis: RoadMath.AdjustAxis, value: number) -> number?,
	SetNodePositionAxis: (axis: "X" | "Y" | "Z", value: number) -> number?,
	SetBridgeLength: (length: number) -> number?,
	SetBridgeHeading: (degrees: number) -> number?,
	SnapStraight: () -> (),
	LevelSegment: () -> (),
	SetBlend: (value: boolean) -> (),
	SetSegmentAttribute: (name: string, value: any) -> (),
	LayoutOrder: number?,
})
	local state = props.SelectionState
	if state.Kind == "none" then
		return nil :: any
	end
	local nodePos = (state :: any).Position :: Vector3
	local positionBlock = e("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
	}, {
		Layout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 3),
		}),
		Label = e(FieldSubLabel, {
			Text = "Node Position (studs)",
			LayoutOrder = 1,
		}),
		Coords = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Exact world coordinates (X, Y, Z) of the selected node. Supports math expressions like 100+25 for symmetrical builds.",
			}),
			LayoutOrder = 2,
			Subject = e(Vector3Input, {
				Value = nodePos,
				AxisEntered = function(axis: "X" | "Y" | "Z", value: number): number?
					return props.SetNodePositionAxis(axis, value)
				end,
			}),
		}),
	})

	if (state :: any).SegmentKind == "Bridge" then
		local s = state :: any
		return e(SubPanel, {
			Title = "",
			Flat = true,
			Padding = UDim.new(0, 6),
			LayoutOrder = props.LayoutOrder,
		}, {
			NodePosition = positionBlock,
			PosDivider = e(SubtleDivider, {
				LayoutOrder = 2,
			}),
			SpanLengthInput = e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Total straight span length of this bridge in studs (16 to 2000). Keeps the bridge strictly flat.",
				}),
				LayoutOrder = 3,
				Subject = e(NumberInput, {
					Label = "Span Length",
					Unit = "st",
					Value = s.BridgeLength,
					ValueEntered = function(value: number): number?
						return props.SetBridgeLength(value)
					end,
				}),
			}),
			HeadingInput = e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Horizontal compass direction (Yaw) of the whole bridge in degrees (-180° to 180°). Bridges stay level without tilt.",
				}),
				LayoutOrder = 4,
				Subject = e(NumberInput, {
					Label = "Heading",
					Unit = "°",
					Value = s.BridgeHeading,
					ValueEntered = function(value: number): number?
						return props.SetBridgeHeading(value)
					end,
				}),
			}),
		})
	end
	if (state :: any).SegmentKind == "Intersection" then
		return e(SubPanel, {
			Title = "",
			Flat = true,
			Padding = UDim.new(0, 6),
			LayoutOrder = props.LayoutOrder,
		}, {
			NodePosition = positionBlock,
			PosDivider = e(SubtleDivider, {
				LayoutOrder = 2,
			}),
			AngleInput = e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "The angle between the intersection's two roads. The angled road's exits swing to match, and joined roads follow.",
				}),
				LayoutOrder = 3,
				Subject = e(NumberInput, {
					Label = "Angle",
					Value = (state :: any).IntersectionAngle,
					Unit = "°",
					ValueEntered = function(value: number): number?
						local clamped = math.clamp(value, 25, 155)
						props.SetSegmentAttribute("IntersectionAngle", clamped)
						return clamped
					end,
				}),
			}),
		})
	end
	local nextOrder = createNextOrder()
	nextOrder() -- reservasi LayoutOrder = 1 untuk NodePosition
	return e(SubPanel, {
		Title = "",
		Flat = true,
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		NodePosition = positionBlock,
		PosDivider = e(SubtleDivider, {
			LayoutOrder = nextOrder(),
		}),
		DirectionInput = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Horizontal angle of the road face at this end, pivoting about the endpoint.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(NumberInput, {
				Label = "Direction",
				Value = state.Dir,
				Unit = "°",
				ValueEntered = function(value: number): number?
					return props.SetAdjustValue("Dir", value)
				end,
			}),
		}),
		GradeInput = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Vertical slope of the road at this end. Positive slopes upward heading out of the segment.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(NumberInput, {
				Label = "Grade",
				Value = state.Grade,
				Unit = "°",
				ValueEntered = function(value: number): number?
					return props.SetAdjustValue("Grade", value)
				end,
			}),
		}),
		BankInput = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Roll of the road surface at this end, for banking corners.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(NumberInput, {
				Label = "Bank",
				Value = state.Bank,
				Unit = "°",
				ValueEntered = function(value: number): number?
					return props.SetAdjustValue("Bank", value)
				end,
			}),
		}),
		SnapDivider = e(SubtleDivider, {
			LayoutOrder = nextOrder(),
		}),
		AutoSnapStraight = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Magnetically snaps dragged endpoints onto the exact straight centerline and flat elevation so straight roads stay clean box parts instead of wedge Fill triangles.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(Checkbox, {
				Label = "Auto Snap Straight",
				Checked = props.CurrentSettings.SnapStraight,
				Changed = function(checked: boolean)
					props.CurrentSettings.SnapStraight = checked
					props.UpdatedSettings()
				end,
			}),
		}),
		AlignActionsRow = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = if (state :: any).SegmentKind == "Curve"
					then "<b>Square 90°</b>: makes this curve a clean symmetric 90° arc and resets Direction to 0°.\n<b>Level</b>: flattens elevation and resets Grade &amp; Bank to 0°."
					else "<b>Snap Straight</b>: removes horizontal sway and resets Direction to 0° so the road uses clean box parts instead of Fill wedges.\n<b>Level</b>: flattens elevation and resets Grade &amp; Bank to 0°.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e("Frame", {
				Size = UDim2.new(1, 0, 0, 26),
				BackgroundTransparency = 1,
			}, {
				ListLayout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 6),
				}),
				SnapStraightWrap = e("Frame", {
					Size = UDim2.new(0.62, -3, 1, 0),
					BackgroundTransparency = 1,
					LayoutOrder = 1,
				}, {
					Button = e(OperationButton, {
						Text = if (state :: any).SegmentKind == "Curve" then "Square 90°" else "Snap Straight",
						Height = 26,
						Disabled = false,
						Color = Colors.ACCENT_BLUE,
						HoverColor = Colors.ACCENT_BLUE_HOVER,
						OnClick = props.SnapStraight,
					}),
				}),
				LevelWrap = e("Frame", {
					Size = UDim2.new(0.38, -3, 1, 0),
					BackgroundTransparency = 1,
					LayoutOrder = 2,
				}, {
					Button = e(OperationButton, {
						Text = "Level",
						Height = 26,
						Disabled = false,
						Color = Colors.SURFACE_BUTTON,
						HoverColor = Colors.SURFACE_BUTTON_HOVER,
						BorderColor = Colors.BORDER_INPUT,
						OnClick = props.LevelSegment,
					}),
				}),
			}),
		}),
	})
end

local BRIDGE_STYLES = {
	{ Id = "Girder", Label = "Girder" },
	{ Id = "Truss", Label = "Truss" },
	{ Id = "Arch", Label = "Arch" },
	{ Id = "CableStayed", Label = "Cable" },
}
local BRIDGE_RAILINGS = { "Barrier", "Metal", "None" }
local BRIDGE_PILLAR_STYLES = {
	{ Id = "Pier", Label = "Pier" },
	{ Id = "Cutwater", Label = "Cutwater" },
	{ Id = "Arch", Label = "Arch" },
	{ Id = "None", Label = "None" },
}
local BRIDGE_PILLAR_SHAPES = { "Round", "Square" }

-- Kartu konfigurasi struktur khusus BridgeRoad (4 gaya jembatan, railing, & pilar)
local function BridgePanel(props: {
	SelectionState: createRoadSession.SelectionState,
	SetSegmentAttribute: (name: string, value: any) -> (),
	LayoutOrder: number?,
})
	local state = props.SelectionState
	if state.Kind == "none" or (state :: any).SegmentKind ~= "Bridge" then
		return nil :: any
	end
	local s = state :: any
	local style: string = s.BridgeStyle or "Girder"
	local pillarStyle: string = s.BridgePillarStyle or "Pier"
	local pillarShape: string = s.BridgePillarShape or "Round"
	local hasSuperstructure = style ~= "Girder"
	local hasPillars = pillarStyle ~= "None"
	local isMultiColCapable = pillarStyle == "Pier"

	local styleChips: { [string]: any } = {}
	for idx, item in BRIDGE_STYLES do
		styleChips[item.Id] = e(ChipForToggle, {
			Text = item.Label,
			IsCurrent = style == item.Id,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("BridgeStyle", item.Id)
			end,
		})
	end

	local railChips: { [string]: any } = {}
	for idx, mode in BRIDGE_RAILINGS do
		railChips[mode] = e(ChipForToggle, {
			Text = mode,
			IsCurrent = (s.BridgeRailing or "Barrier") == mode,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("BridgeRailing", mode)
			end,
		})
	end

	local pillarChips: { [string]: any } = {}
	for idx, item in BRIDGE_PILLAR_STYLES do
		pillarChips[item.Id] = e(ChipForToggle, {
			Text = item.Label,
			IsCurrent = pillarStyle == item.Id,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("BridgePillarStyle", item.Id)
			end,
		})
	end

	local shapeChips: { [string]: any } = {}
	for idx, mode in BRIDGE_PILLAR_SHAPES do
		shapeChips[mode] = e(ChipForToggle, {
			Text = mode,
			IsCurrent = pillarShape == mode,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("BridgePillarShape", mode)
			end,
		})
	end

	local nextOrder = createNextOrder()
	return e(SubPanel, {
		Title = "",
		Flat = true,
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		StyleLabel = e(FieldSubLabel, { Text = "Bridge Style", LayoutOrder = nextOrder() }),
		StyleRow = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "<b>Girder</b>: highway flyover / viaduct.\n<b>Truss</b>: steel lattice frame.\n<b>Arch</b>: parabolic tied-arch.\n<b>Cable</b>: pylon cable-stayed bridge.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(SegmentedTrack, { Children = styleChips }),
		}),
		StructureHeight = if hasSuperstructure
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Height of the truss frame, arch crown, or cable pylons above the road deck in studs.",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(NumberInput, {
					Label = "Structure Height",
					Unit = "st",
					Value = s.BridgeStructureHeight,
					ValueEntered = function(value: number): number?
						local minH = if style == "CableStayed" then 24 else 10
						local h = math.clamp(value, minH, 180)
						props.SetSegmentAttribute("BridgeStructureHeight", h)
						return h
					end,
				}),
			})
			else nil,
		StructureColor = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Color of bridge girders, trusses, arches, or cable pylons.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(ColorInput, {
				Label = "Structure Color",
				Value = s.BridgeStructureColor,
				Swatches = SURFACE_SWATCHES,
				ValueChanged = function(c: Color3)
					props.SetSegmentAttribute("BridgeStructureColor", c)
				end,
			}),
		}),
		StructureMaterial = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Material of the bridge superstructure and under-deck girders.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(MaterialInput, {
				Label = "Structure Material",
				Value = s.BridgeStructureMaterial,
				ValueChanged = function(mat: Enum.Material)
					props.SetSegmentAttribute("BridgeStructureMaterial", mat)
				end,
			}),
		}),
		RailingLabel = e(FieldSubLabel, { Text = "Bridge Railing", LayoutOrder = nextOrder() }),
		RailingRow = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Safety parapet walls or steel bridge railings along both outer edges of the deck.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(SegmentedTrack, { Children = railChips }),
		}),
		PillarDivider = e(SubtleDivider, { LayoutOrder = nextOrder() }),
		PillarLabel = e(FieldSubLabel, { Text = "Support Pillars", LayoutOrder = nextOrder() }),
		PillarRow = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "<b>Pier</b>: tapered pier cap + bearings + 1 to 6 round/square columns.\n<b>Cutwater</b>: solid river wall pier with rounded cutwater noses + pile cap &amp; pile group.\n<b>Arch</b>: solid viaduct arch vaults &amp; curved haunches under the deck.\n<b>None</b>: floating span.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(SegmentedTrack, { Children = pillarChips }),
		}),
		PillarShapeLabel = if isMultiColCapable
			then e(FieldSubLabel, { Text = "Pillar Shape", LayoutOrder = nextOrder() })
			else nil,
		PillarShapeRow = if isMultiColCapable
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "<b>Round</b>: cylindrical concrete piers &amp; round footings.\n<b>Square</b>: rectangular columns &amp; square footings.",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(SegmentedTrack, { Children = shapeChips }),
			})
			else nil,
		PillarCount = if isMultiColCapable
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Number of support columns per row (1 = single central pier, 2–3 = multi-column pier, 4–6 = slab-on-pile).",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(NumberInput, {
					Label = "Pillars / Row",
					Value = s.BridgePillarCount or 2,
					ValueEntered = function(value: number): number?
						local cnt = math.clamp(math.round(value), 1, 6)
						props.SetSegmentAttribute("BridgePillarCount", cnt)
						return cnt
					end,
				}),
			})
			else nil,
		PillarWidth = if hasPillars
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = if isMultiColCapable and pillarShape == "Round"
						then "Diameter of each cylindrical pillar column in studs (1.5 to 30)."
						else "Thickness / width of the pillar shaft in studs (1.5 to 30).",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(NumberInput, {
					Label = if isMultiColCapable and pillarShape == "Round" then "Pillar Diameter" else "Pillar Width",
					Unit = "st",
					Value = s.BridgePillarWidth or 4.5,
					ValueEntered = function(value: number): number?
						local w = math.clamp(value, 1.5, 30)
						props.SetSegmentAttribute("BridgePillarWidth", w)
						return w
					end,
				}),
			})
			else nil,
		PillarSpacing = if hasPillars
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Distance in studs between support pillars along the bridge span.",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(NumberInput, {
					Label = "Pillar Spacing",
					Unit = "st",
					Value = s.BridgePillarSpacing,
					ValueEntered = function(value: number): number?
						local sp = math.clamp(value, 16, 200)
						props.SetSegmentAttribute("BridgePillarSpacing", sp)
						return sp
					end,
				}),
			})
			else nil,
		PillarHeight = if hasPillars
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Downward height of support pillars from the bottom of the bridge deck in studs (2 to 300).",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(NumberInput, {
					Label = "Pillar Height",
					Unit = "st",
					Value = s.BridgePillarHeight,
					ValueEntered = function(value: number): number?
						local h = math.clamp(value, 2, 300)
						props.SetSegmentAttribute("BridgePillarHeight", h)
						return h
					end,
				}),
			})
			else nil,
		PillarColor = if hasPillars
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Color of the support pillars, pier caps, and footings.",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(ColorInput, {
					Label = "Pillar Color",
					Value = s.BridgePillarColor,
					Swatches = SURFACE_SWATCHES,
					ValueChanged = function(c: Color3)
						props.SetSegmentAttribute("BridgePillarColor", c)
					end,
				}),
			})
			else nil,
		PillarMaterial = if hasPillars
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Material of the support pillars and footings.",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(MaterialInput, {
					Label = "Pillar Material",
					Value = s.BridgePillarMaterial,
					ValueChanged = function(mat: Enum.Material)
						props.SetSegmentAttribute("BridgePillarMaterial", mat)
					end,
				}),
			})
			else nil,
	})
end

-- Kartu konfigurasi warna & material badan jalan
local function RoadSurfacePanel(props: {
	SelectionState: createRoadSession.SelectionState,
	SetSegmentAttribute: (name: string, value: any) -> (),
	LayoutOrder: number?,
})
	local state = props.SelectionState
	if state.Kind == "none" then
		return nil :: any
	end
	local s = state :: any

	return e(SubPanel, {
		Title = "Road Surface",
		Flat = true,
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		RoadColor = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Color of the main driving road surface (Hex, RGB, or quick swatches).",
			}),
			LayoutOrder = 1,
			Subject = e(ColorInput, {
				Label = "Road Color",
				Value = s.RoadColor,
				Swatches = SURFACE_SWATCHES,
				ValueChanged = function(c: Color3)
					props.SetSegmentAttribute("RoadColor", c)
				end,
			}),
		}),
		RoadMaterial = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Surface material of the main driving road (Asphalt, Concrete, Pebble, Cobblestone, etc.).",
			}),
			LayoutOrder = 2,
			Subject = e(MaterialInput, {
				Label = "Road Material",
				Value = s.RoadMaterial,
				ValueChanged = function(mat: Enum.Material)
					props.SetSegmentAttribute("RoadMaterial", mat)
				end,
			}),
		}),
	})
end

local LANE_MARKING_MODES = { "None", "Parts", "Textured" }
local MARKING_ZONES = { "Center", "Side", "Edge", "Zebra" }
local ZONE_STYLES = { "Off", "Solid", "Dashed" }
local ZEBRA_MODES = {
	{ Id = "Off", Label = "Off" },
	{ Id = "Node", Label = "Node" },
	{ Id = "Center", Label = "Center" },
	{ Id = "BothEnds", Label = "Both" },
}
local ZEBRA_IX_MODES = { "Off", "On" }
local STOP_LINE_MODES = { "Off", "Full", "Left", "Right" }

-- Kartu konfigurasi 4 zona marka independen (Center / Side / Edge / Zebra Cross)
local function LaneMarkingsPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	SetLaneMarkings: (mode: string) -> (),
	SetSegmentAttribute: (name: string, value: any) -> (),
	SetSizing: (name: string, value: number) -> (),
	LayoutOrder: number?,
})
	local activeZone, setActiveZone = React.useState("Center")
	local state = props.SelectionState
	if state.Kind == "none" then
		return nil :: any
	end
	local s = state :: any
	local isIntersection = s.SegmentKind == "Intersection"
	local isZebra = activeZone == "Zebra"
	local current = if not s.HaveLaneMarkings
		then "None"
		elseif state.TextureLaneMarkings then "Textured"
		else "Parts"

	local modeChips: { [string]: any } = {}
	for index, mode in LANE_MARKING_MODES do
		modeChips[mode] = e(ChipForToggle, {
			Text = mode,
			IsCurrent = current == mode,
			LayoutOrder = index,
			OnClick = function()
				props.SetLaneMarkings(mode)
			end,
		})
	end

	local zoneChips: { [string]: any } = {}
	for index, zone in MARKING_ZONES do
		zoneChips[zone] = e(ChipForToggle, {
			Text = zone,
			IsCurrent = activeZone == zone,
			LayoutOrder = index,
			OnClick = function()
				setActiveZone(zone)
			end,
		})
	end

	local prefix = if isZebra then "Edge" else activeZone
	local zoneStyle = (s[prefix .. "MarkStyle"] :: string?) or "Solid"
	local zoneColor = (s[prefix .. "MarkColor"] :: Color3?) or Color3.fromRGB(220, 220, 218)
	local zoneMaterial = (s[prefix .. "MarkMaterial"] :: Enum.Material?) or Enum.Material.Sand
	local zoneLines = (s[prefix .. "MarkLines"] :: number?) or 1
	local zoneWidth = (s[prefix .. "MarkWidth"] :: number?) or 0.8
	local zoneLength = (s[prefix .. "MarkLength"] :: number?) or 8
	local zoneGap = (s[prefix .. "MarkGap"] :: number?) or 10

	local styleChips: { [string]: any } = {}
	for index, st in ZONE_STYLES do
		styleChips[st] = e(ChipForToggle, {
			Text = st,
			IsCurrent = zoneStyle == st,
			LayoutOrder = index,
			OnClick = function()
				props.SetSegmentAttribute(prefix .. "MarkStyle", st)
			end,
		})
	end

	-- State khusus tab Zebra Cross / Crosswalk
	local selectedEndId: string = if s.EndpointId == "Blue" then "Blue" else "Red"
	local otherEndId: string = if selectedEndId == "Blue" then "Red" else "Blue"
	local cwMode: string = (s.CrosswalkMode :: string?) or "Off"
	local ixCrossW: number = (s.CrossingWidth :: number?) or 0
	local cwEnabled = if isIntersection then (ixCrossW > 0) else (cwMode ~= "Off")
	local cwOnOppositeEnd = (not isIntersection) and (cwMode == otherEndId)
	local cwLength: number = if isIntersection then ixCrossW else ((s.CrosswalkLength :: number?) or 10)
	local cwStripeW: number = (s.CrosswalkStripeWidth :: number?) or 2
	local cwStripeGap: number = (s.CrosswalkStripeGap :: number?) or 2
	local cwOffset: number = (s.CrosswalkOffset :: number?) or 0
	local cwStopMode: string = (s.CrosswalkStopMode :: string?) or "Right"
	local cwStopGap: number = (s.CrosswalkStopGap :: number?) or 4.5
	local cwStopW: number = (s.CrosswalkStopWidth :: number?) or 1.4
	local cwColor: Color3 = (s.CrosswalkColor :: Color3?) or Color3.fromRGB(238, 238, 236)
	local cwMaterial: Enum.Material = (s.CrosswalkMaterial :: Enum.Material?) or Enum.Material.Sand

	local stopModeChips: { [string]: any } = {}
	for index, sm in STOP_LINE_MODES do
		stopModeChips[sm] = e(ChipForToggle, {
			Text = sm,
			IsCurrent = cwStopMode == sm,
			LayoutOrder = index,
			OnClick = function()
				props.SetSegmentAttribute("CrosswalkStopMode", sm)
			end,
		})
	end

	local zebraModeChips: { [string]: any } = {}
	if isIntersection then
		for index, zm in ZEBRA_IX_MODES do
			zebraModeChips[zm] = e(ChipForToggle, {
				Text = zm,
				IsCurrent = (zm == "On") == cwEnabled,
				LayoutOrder = index,
				OnClick = function()
					if zm == "On" then
						props.SetSizing("CrossingWidth", if ixCrossW > 0 then ixCrossW else 10)
					else
						props.SetSizing("CrossingWidth", 0)
					end
				end,
			})
		end
	else
		for index, item in ZEBRA_MODES do
			local isCur = if item.Id == "Node"
				then cwMode == selectedEndId
				else cwMode == item.Id
			zebraModeChips[item.Id] = e(ChipForToggle, {
				Text = item.Label,
				IsCurrent = isCur,
				LayoutOrder = index,
				OnClick = function()
					local target = if item.Id == "Node" then selectedEndId else item.Id
					props.SetSegmentAttribute("CrosswalkMode", target)
				end,
			})
		end
	end

	local showZone = current ~= "None"
	local showLineZone = showZone and not isZebra
	local showZebraZone = showZone and isZebra
	local zoneEnabled = showLineZone and zoneStyle ~= "Off"
	local isDashed = zoneEnabled and zoneStyle == "Dashed"
	local zebraDetails = showZebraZone and (cwEnabled or isIntersection)

	return e(SubPanel, {
		Title = "Road Markings",
		Flat = true,
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		ModeChips = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "\u{2022} <b>None</b> hides all road markings."
					.. "\n\u{2022} <b>Parts</b> renders colored strips with your chosen Material (e.g. SmoothPlastic, Neon, Sand)."
					.. "\n\u{2022} <b>Textured</b> applies weathered road paint texture on top.",
			}),
			LayoutOrder = 1,
			Subject = e(SegmentedTrack, { Children = modeChips }),
		}),
		ZoneLabel = if showZone
			then e(FieldSubLabel, { Text = "Marker Zone (Center / Side / Edge / Zebra)", LayoutOrder = 2 })
			else nil,
		ZoneTabs = if showZone
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "\u{2022} <b>Center</b>: center road line."
						.. "\n\u{2022} <b>Side</b>: lane dividers between traffic lanes (active when Traffic Lanes >= 3)."
						.. "\n\u{2022} <b>Edge</b>: outer shoulder lines near the side path / curb."
						.. "\n\u{2022} <b>Zebra</b>: pedestrian zebra crosswalk stripes & stop lines (automatically clips center/lane lines).",
				}),
				LayoutOrder = 3,
				Subject = e(SegmentedTrack, { Children = zoneChips }),
			})
			else nil,
		CenterOddHint = if showLineZone and activeZone == "Center" and state.LaneCount >= 3 and (state.LaneCount % 2 ~= 0)
			then e("TextLabel", {
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				TextColor3 = Colors.ACCENT_AMBER,
				Text = "Odd lane counts (3, 5...) keep the middle lane undivided — use Side for lane dividers.",
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				Font = Enum.Font.GothamMedium,
				TextSize = 11,
				LayoutOrder = 4,
			})
			else nil,
		SideHint = if showLineZone and activeZone == "Side" and state.LaneCount <= 2
			then e("TextLabel", {
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				TextColor3 = Colors.ACCENT_AMBER,
				Text = "Active when Traffic Lanes >= 3 (splits multiple lanes).",
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				Font = Enum.Font.GothamMedium,
				TextSize = 11,
				LayoutOrder = 4,
			})
			else nil,
		StyleLabel = if showLineZone
			then e(FieldSubLabel, { Text = activeZone .. " Style", LayoutOrder = 5 })
			else nil,
		StyleRow = if showLineZone
			then e(SegmentedTrack, { Children = styleChips, LayoutOrder = 6 })
			else nil,
		LinesInput = if zoneEnabled
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Number of parallel lines in this zone (1 = single, 2 = double, 3..10 = multi-line).",
				}),
				LayoutOrder = 7,
				Subject = e(NumberInput, {
					Label = "Lines",
					Value = zoneLines,
					ValueEntered = function(value: number): number?
						local cnt = math.clamp(math.round(value), 1, 10)
						props.SetSegmentAttribute(prefix .. "MarkLines", cnt)
						return cnt
					end,
				}),
			})
			else nil,
		WidthInput = if zoneEnabled
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Width of each painted line in studs.",
				}),
				LayoutOrder = 8,
				Subject = e(NumberInput, {
					Label = "Line Width",
					Unit = "st",
					Value = zoneWidth,
					ValueEntered = function(value: number): number?
						local w = math.clamp(value, 0.1, 8)
						props.SetSegmentAttribute(prefix .. "MarkWidth", w)
						return w
					end,
				}),
			})
			else nil,
		LengthInput = if isDashed
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Length of each dash segment in studs.",
				}),
				LayoutOrder = 9,
				Subject = e(NumberInput, {
					Label = "Dash Length",
					Unit = "st",
					Value = zoneLength,
					ValueEntered = function(value: number): number?
						local len = math.clamp(value, 0.5, 120)
						props.SetSegmentAttribute(prefix .. "MarkLength", len)
						return len
					end,
				}),
			})
			else nil,
		GapInput = if isDashed
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Empty gap between consecutive dashes in studs.",
				}),
				LayoutOrder = 10,
				Subject = e(NumberInput, {
					Label = "Dash Gap",
					Unit = "st",
					Value = zoneGap,
					ValueEntered = function(value: number): number?
						local g = math.clamp(value, 0.5, 240)
						props.SetSegmentAttribute(prefix .. "MarkGap", g)
						return g
					end,
				}),
			})
			else nil,
		EdgeOffsetInput = if zoneEnabled and activeZone == "Edge"
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Distance from the side path / curb face to the outer edge of this line (0 = flush against the curb).",
				}),
				LayoutOrder = 11,
				Subject = e(NumberInput, {
					Label = "Curb Gap",
					Unit = "st",
					Value = (s.EdgeMarkOffset :: number?) or 2.2,
					ValueEntered = function(value: number): number?
						local off = math.clamp(value, 0, 30)
						props.SetSegmentAttribute("EdgeMarkOffset", off)
						return off
					end,
				}),
			})
			else nil,
		ColorPicker = if zoneEnabled
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Color of the " .. activeZone .. " marking (Hex, RGB, or quick swatches).",
				}),
				LayoutOrder = 12,
				Subject = e(ColorInput, {
					Label = "Color",
					Value = zoneColor,
					Swatches = MARKING_SWATCHES,
					ValueChanged = function(c: Color3)
						props.SetSegmentAttribute(prefix .. "MarkColor", c)
					end,
				}),
			})
			else nil,
		MaterialPicker = if zoneEnabled
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Material of the " .. activeZone .. " marking (best visible in Parts mode, e.g. SmoothPlastic, Neon, Sand).",
				}),
				LayoutOrder = 13,
				Subject = e(MaterialInput, {
					Label = "Material",
					Value = zoneMaterial,
					ValueChanged = function(mat: Enum.Material)
						props.SetSegmentAttribute(prefix .. "MarkMaterial", mat)
					end,
				}),
			})
			else nil,

		-- TAB 4: ZEBRA CROSS / CROSSWALK
		ZebraPlacementLabel = if showZebraZone
			then e(FieldSubLabel, {
				Text = if isIntersection then "Intersection Crosswalk" else "Zebra Cross Placement",
				LayoutOrder = 14,
			})
			else nil,
		ZebraPlacementRow = if showZebraZone
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = if isIntersection
						then "Enables zebra crosswalks in front of each stop bar on this intersection."
						else "\u{2022} <b>Node</b>: places a zebra crosswalk at the currently selected end."
							.. "\n\u{2022} <b>Center</b>: mid-block crosswalk at the middle of this road."
							.. "\n\u{2022} <b>Both</b>: places crosswalks at both ends.",
				}),
				LayoutOrder = 15,
				Subject = e(SegmentedTrack, { Children = zebraModeChips }),
			})
			else nil,
		ZebraOppositeHint = if showZebraZone and cwOnOppositeEnd
			then e("TextLabel", {
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				TextColor3 = Colors.ACCENT_AMBER,
				Text = "Crosswalk is on the opposite node — click Node to move here, or Both.",
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				Font = Enum.Font.GothamMedium,
				TextSize = 11,
				LayoutOrder = 16,
			})
			else nil,
		ZebraLengthInput = if showZebraZone and cwEnabled
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Length of the zebra crosswalk along the road in studs.",
				}),
				LayoutOrder = 17,
				Subject = e(NumberInput, {
					Label = "Length",
					Unit = "st",
					Value = cwLength,
					ValueEntered = function(value: number): number?
						local len = math.clamp(value, 2, 40)
						if isIntersection then
							props.SetSizing("CrossingWidth", len)
						else
							props.SetSegmentAttribute("CrosswalkLength", len)
						end
						return len
					end,
				}),
			})
			else nil,
		ZebraOffsetInput = if showZebraZone and cwEnabled and not isIntersection
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Shifts the crosswalk position along the road in studs (positive moves inward from ends, or shifts Center along the road).",
				}),
				LayoutOrder = 18,
				Subject = e(NumberInput, {
					Label = "Offset",
					Unit = "st",
					Value = cwOffset,
					ValueEntered = function(value: number): number?
						local off = math.clamp(value, -250, 250)
						props.SetSegmentAttribute("CrosswalkOffset", off)
						return off
					end,
				}),
			})
			else nil,
		ZebraStripeWInput = if showZebraZone and cwEnabled
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Width of each zebra stripe in studs.",
				}),
				LayoutOrder = 19,
				Subject = e(NumberInput, {
					Label = "Stripe Width",
					Unit = "st",
					Value = cwStripeW,
					ValueEntered = function(value: number): number?
						local w = math.clamp(value, 0.4, 8)
						props.SetSegmentAttribute("CrosswalkStripeWidth", w)
						return w
					end,
				}),
			})
			else nil,
		ZebraStripeGapInput = if showZebraZone and cwEnabled
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Empty gap between consecutive zebra stripes in studs.",
				}),
				LayoutOrder = 20,
				Subject = e(NumberInput, {
					Label = "Stripe Gap",
					Unit = "st",
					Value = cwStripeGap,
					ValueEntered = function(value: number): number?
						local g = math.clamp(value, 0.4, 8)
						props.SetSegmentAttribute("CrosswalkStripeGap", g)
						return g
					end,
				}),
			})
			else nil,
		ZebraStopLineLabel = if zebraDetails
			then e(FieldSubLabel, { Text = "Stop Line (Off / Full / Left LHD / Right RHD)", LayoutOrder = 21 })
			else nil,
		ZebraStopLineRow = if zebraDetails
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "\u{2022} <b>Off</b>: no stop line."
						.. "\n\u{2022} <b>Full</b>: full-width bar (ideal for 1-way / single-lane roads)."
						.. "\n\u{2022} <b>Left</b>: left-hand drive (Indonesia / Japan / UK) approaching half only (staggered on Center)."
						.. "\n\u{2022} <b>Right</b>: right-hand drive (US / EU) approaching half only (staggered on Center).",
				}),
				LayoutOrder = 22,
				Subject = e(SegmentedTrack, { Children = stopModeChips }),
			})
			else nil,
		ZebraStopGapInput = if zebraDetails and cwStopMode ~= "Off"
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Distance between the crosswalk edge and the stop line in studs.",
				}),
				LayoutOrder = 23,
				Subject = e(NumberInput, {
					Label = "Stop Gap",
					Unit = "st",
					Value = cwStopGap,
					ValueEntered = function(value: number): number?
						local g = math.clamp(value, 0.5, 30)
						props.SetSegmentAttribute("CrosswalkStopGap", g)
						return g
					end,
				}),
			})
			else nil,
		ZebraStopWInput = if zebraDetails and cwStopMode ~= "Off"
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Thickness of the stop line in studs.",
				}),
				LayoutOrder = 24,
				Subject = e(NumberInput, {
					Label = "Stop Width",
					Unit = "st",
					Value = cwStopW,
					ValueEntered = function(value: number): number?
						local w = math.clamp(value, 0.4, 6)
						props.SetSegmentAttribute("CrosswalkStopWidth", w)
						return w
					end,
				}),
			})
			else nil,
		ZebraColorPicker = if zebraDetails
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Color of the zebra stripes & stop line (white standard, yellow school zone, etc.).",
				}),
				LayoutOrder = 25,
				Subject = e(ColorInput, {
					Label = "Color",
					Value = cwColor,
					Swatches = MARKING_SWATCHES,
					ValueChanged = function(c: Color3)
						props.SetSegmentAttribute("CrosswalkColor", c)
					end,
				}),
			})
			else nil,
		ZebraMaterialPicker = if zebraDetails
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Material of the zebra crosswalk & stop line.",
				}),
				LayoutOrder = 26,
				Subject = e(MaterialInput, {
					Label = "Material",
					Value = cwMaterial,
					ValueChanged = function(mat: Enum.Material)
						props.SetSegmentAttribute("CrosswalkMaterial", mat)
					end,
				}),
			})
			else nil,
	})
end

local SIDE_MODES = { "Both", "Left", "Right" }
local SIDEWALK_TABS = { "General", "Curb", "Marker" }
local SIDEWALK_ALIGNS = { "Inner", "Center", "Outer" }
local CURB_STYLES = { "Off", "Solid", "Striped" }
local TAPER_STYLES = { "Smooth", "Linear" }
local GUARDRAIL_MODES = { "None", "Left", "Right", "Both" }
local GUARDRAIL_STYLES = { "Metal", "Jersey" }
local MEDIAN_STYLES = { "Off", "Jersey", "Guardrail", "Island" }
local MEDIAN_PROP_MODES = {
	{ Id = "Off", Label = "Off" },
	{ Id = "DoubleLamp", Label = "Double Lamp" },
	{ Id = "Reflector", Label = "Reflector" },
}
local PROP_MODES = {
	{ Id = "None", Label = "None" },
	{ Id = "StreetLamp", Label = "Lamp" },
	{ Id = "Bollard", Label = "Bollard" },
}
local PROP_SIDE_MODES = { "Both", "Zigzag", "Left", "Right" }

local function SizingPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	SetSizing: (name: string, value: number) -> (),
	SetSegmentAttribute: (name: string, value: any) -> (),
	SetNodeThickness: (value: number) -> number?,
	SmoothTaperJoint: () -> (),
	SetNodeLayout: (field: "LaneCount" | "LaneWidth" | "SidewalkWidth", value: number) -> number?,
	SmoothWidthTaperJoint: () -> (),
	ResetWidthTaper: () -> (),
	LayoutOrder: number?,
})
	local state = props.SelectionState
	if state.Kind == "none" then
		return nil :: any
	end
	local s = state :: any
	local isIntersection = s.SegmentKind == "Intersection"
	local isFixedSegment = isIntersection or s.SegmentKind == "Bridge"
	local partnerIsFixed = s.OtherSegmentKind == "Intersection" or s.OtherSegmentKind == "Bridge"
	local canTaperJoint = (not isFixedSegment) or (not partnerIsFixed)

	local nodeThick: number = s.NodeThickness or s.RoadThickness or 2
	local partnerThick: number? = s.PartnerThickness
	local hasJointThicknessMismatch = state.Kind == "closed"
		and canTaperJoint
		and partnerThick ~= nil
		and math.abs(nodeThick - partnerThick) > 0.01

	local nodeLanes: number = s.NodeLaneCount or state.LaneCount
	local nodeLaneW: number = s.NodeLaneWidth or state.LaneWidth
	local nodeSwW: number = s.NodeSidewalkWidth or state.SidewalkWidth
	local nodeTotalW: number = s.NodeTotalWidth or (nodeLanes * nodeLaneW + 2 * nodeSwW)
	local partnerLanes: number? = s.PartnerLaneCount
	local partnerLaneW: number? = s.PartnerLaneWidth
	local partnerSwW: number? = s.PartnerSidewalkWidth
	local partnerTotalW: number? = s.PartnerTotalWidth
	local hasJointWidthMismatch = state.Kind == "closed"
		and canTaperJoint
		and partnerLanes ~= nil
		and partnerLaneW ~= nil
		and partnerSwW ~= nil
		and (
			nodeLanes ~= partnerLanes
			or math.abs(nodeLaneW - (partnerLaneW :: number)) > 0.01
			or math.abs(nodeSwW - (partnerSwW :: number)) > 0.01
		)
	local hasWidthTaper = s.HasWidthTaper == true
	local taperStyle: string = s.WidthTaperStyle or "Smooth"

	local function fmtNum(n: number): string
		local r = math.round(n * 100) / 100
		return tostring(r)
	end

	local widthButtonLabel = ""
	if hasJointWidthMismatch and partnerLanes ~= nil and partnerTotalW ~= nil then
		if nodeLanes ~= partnerLanes then
			widthButtonLabel = "Smooth Width ("
				.. tostring(nodeLanes) .. "L " .. fmtNum(nodeTotalW)
				.. " → "
				.. tostring(partnerLanes) .. "L " .. fmtNum(partnerTotalW) .. " st)"
		else
			widthButtonLabel = "Smooth Width (" .. fmtNum(nodeTotalW) .. " → " .. fmtNum(partnerTotalW) .. " st)"
		end
	end

	local taperStyleChips: { [string]: any } = {}
	for idx, mode in TAPER_STYLES do
		taperStyleChips[mode] = e(ChipForToggle, {
			Text = mode,
			IsCurrent = taperStyle == mode,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("WidthTaperStyle", mode)
			end,
		})
	end

	return e(SubPanel, {
		Title = "",
		Flat = true,
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		LaneCountInput = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Number of traffic lanes on this road (1 = single-lane, 2 = two-way, 3+ = multi-lane). Endpoints stay in place.",
			}),
			LayoutOrder = 1,
			Subject = e(NumberInput, {
				Label = "Traffic Lanes",
				Value = state.LaneCount,
				ValueEntered = function(value: number): number?
					local count = math.max(math.round(value), 1)
					props.SetSizing("LaneCount", count)
					return count
				end,
			}),
		}),
		LaneWidthInput = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Width of each traffic lane in studs.",
			}),
			LayoutOrder = 2,
			Subject = e(NumberInput, {
				Label = "Width / Lane",
				Unit = "st",
				Value = state.LaneWidth,
				ValueEntered = function(value: number): number?
					if value <= 0 then
						return nil
					end
					props.SetSizing("LaneWidth", value)
					return value
				end,
			}),
		}),
		RoadThicknessInput = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Upward solid thickness (+Y) of the road from the bottom node. Automatically tapers smoothly when joined to a segment with different thickness.",
			}),
			LayoutOrder = 3,
			Subject = e(NumberInput, {
				Label = "Road Thickness",
				Unit = "st",
				Value = s.RoadThickness,
				ValueEntered = function(value: number): number?
					local thick = math.clamp(value, 0.2, 120)
					props.SetSegmentAttribute("RoadThickness", thick)
					return thick
				end,
			}),
		}),
		SmoothWidthTaperButton = if hasJointWidthMismatch
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Creates a smooth lane & width transition at this joint so both roads meet seamlessly (including asphalt, edge lines, lane dividers, curbs, and sidewalks).",
				}),
				LayoutOrder = 4,
				Subject = e(OperationButton, {
					Text = widthButtonLabel,
					Color = Color3.fromRGB(16, 138, 106),
					HoverColor = Color3.fromRGB(22, 166, 128),
					TextColor = Colors.TEXT_PRIMARY,
					Disabled = false,
					Height = 26,
					OnClick = props.SmoothWidthTaperJoint,
				}),
			})
			else nil,
		SmoothTaperButton = if hasJointThicknessMismatch
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Eliminates the height step at this joint by smoothly tapering this segment's end from "
						.. fmtNum(partnerThick :: number)
						.. " st to "
						.. fmtNum(s.RoadThickness or nodeThick)
						.. " st while keeping the bottom anchored at the node.",
				}),
				LayoutOrder = 5,
				Subject = e(OperationButton, {
					Text = "Smooth Taper (" .. fmtNum(nodeThick) .. " → " .. fmtNum(partnerThick :: number) .. " st)",
					Color = Colors.ACCENT_BLUE,
					HoverColor = Colors.ACCENT_BLUE_HOVER,
					TextColor = Colors.TEXT_PRIMARY,
					Disabled = false,
					Height = 26,
					OnClick = props.SmoothTaperJoint,
				}),
			})
			else nil,
		NodeTransitionHeader = if not isFixedSegment
			then e(FieldSubLabel, { Text = "Node Transition (This End)", LayoutOrder = 6 })
			else nil,
		NodeLaneCountInput = if not isFixedSegment
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Traffic lane count right at this selected node. Setting a different count than the other end creates a smooth lane & width transition.",
				}),
				LayoutOrder = 7,
				Subject = e(NumberInput, {
					Label = "Node Lanes",
					Value = nodeLanes,
					ValueEntered = function(value: number): number?
						return props.SetNodeLayout("LaneCount", value)
					end,
				}),
			})
			else nil,
		NodeLaneWidthInput = if not isFixedSegment
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Lane width in studs right at this selected node. Setting a different width creates a smooth taper along this segment.",
				}),
				LayoutOrder = 8,
				Subject = e(NumberInput, {
					Label = "Node Width / L",
					Unit = "st",
					Value = nodeLaneW,
					ValueEntered = function(value: number): number?
						if value <= 0 then
							return nil
						end
						return props.SetNodeLayout("LaneWidth", value)
					end,
				}),
			})
			else nil,
		NodeThicknessInput = if not isFixedSegment
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Thickness (+Y) right at this selected node. Changing it creates a smooth ramp (taper) along this segment while keeping the bottom flat.",
				}),
				LayoutOrder = 9,
				Subject = e(NumberInput, {
					Label = "Node Thickness",
					Unit = "st",
					Value = nodeThick,
					ValueEntered = function(value: number): number?
						local thick = math.clamp(value, 0.2, 120)
						return props.SetNodeThickness(thick)
					end,
				}),
			})
			else nil,
		TaperStyleLabel = if not isFixedSegment and hasWidthTaper
			then e(FieldSubLabel, { Text = "Width Taper Curve", LayoutOrder = 10 })
			else nil,
		TaperStyleRow = if not isFixedSegment and hasWidthTaper
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "\u{2022} <b>Smooth</b>: S-curve (zero tangent at both ends) for seamless curb and edge junctions.\n\u{2022} <b>Linear</b>: crisp straight trapezoid with fewer parts.",
				}),
				LayoutOrder = 11,
				Subject = e(SegmentedTrack, { Children = taperStyleChips }),
			})
			else nil,
		ResetWidthTaperButton = if not isFixedSegment and hasWidthTaper
			then e(OperationButton, {
				Text = "Reset Width Taper",
				Color = Colors.SURFACE_BUTTON,
				HoverColor = Colors.SURFACE_BUTTON_HOVER,
				TextColor = Colors.TEXT_SECONDARY,
				Disabled = false,
				Height = 24,
				LayoutOrder = 12,
				OnClick = props.ResetWidthTaper,
			})
			else nil,
		CornerRadiusInput = if isIntersection
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "The corner curve radius of the intersection.",
				}),
				LayoutOrder = 13,
				Subject = e(NumberInput, {
					Label = "Corner Radius",
					Unit = "st",
					Value = s.CornerRadius,
					ValueEntered = function(value: number): number?
						local radius = math.max(value, 0)
						props.SetSizing("CornerRadius", radius)
						return radius
					end,
				}),
			})
			else nil,
		CrossingWidthInput = if isIntersection
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Width of the zebra crosswalks in front of the stop lines. Zero removes them.",
				}),
				LayoutOrder = 14,
				Subject = e(NumberInput, {
					Label = "Crosswalk Width",
					Unit = "st",
					Value = s.CrossingWidth,
					ValueEntered = function(value: number): number?
						local width = math.max(value, 0)
						props.SetSizing("CrossingWidth", width)
						return width
					end,
				}),
			})
			else nil,
	})
end

-- Kartu terpadu Trotoar (Sidewalk): Toggle ON/OFF + 3 sub-tab General / Curb (Kanstin) / Marker (Trotoar Marker)
local function SidewalkPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	SetSizing: (name: string, value: number) -> (),
	SetNodeLayout: (field: "LaneCount" | "LaneWidth" | "SidewalkWidth", value: number) -> number?,
	SetSegmentAttribute: (name: string, value: any) -> (),
	LayoutOrder: number?,
})
	local activeTab, setActiveTab = React.useState("General")
	local state = props.SelectionState
	if state.Kind == "none" then
		return nil :: any
	end
	local s = state :: any
	local isIntersection = s.SegmentKind == "Intersection"
	local isFixedSegment = isIntersection or s.SegmentKind == "Bridge"
	local nodeSwW: number = s.NodeSidewalkWidth or state.SidewalkWidth
	local enabled = state.SidewalkWidth > 0 or nodeSwW > 0

	local tabChips: { [string]: any } = {}
	for idx, tab in SIDEWALK_TABS do
		tabChips[tab] = e(ChipForToggle, {
			Text = tab,
			IsCurrent = activeTab == tab,
			LayoutOrder = idx,
			OnClick = function()
				setActiveTab(tab)
			end,
		})
	end

	local sideChips: { [string]: any } = {}
	for idx, mode in SIDE_MODES do
		sideChips[mode] = e(ChipForToggle, {
			Text = mode,
			IsCurrent = s.SidewalkSide == mode,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("SidewalkSide", mode)
			end,
		})
	end

	local curbStyle = (s.CurbStyle :: string?) or "Off"
	local curbActive = curbStyle ~= "Off"
	local curbStriped = curbStyle == "Striped"
	local curbChips: { [string]: any } = {}
	for idx, mode in CURB_STYLES do
		curbChips[mode] = e(ChipForToggle, {
			Text = mode,
			IsCurrent = curbStyle == mode,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("CurbStyle", mode)
			end,
		})
	end

	local markStyle = (s.SidewalkMarkStyle :: string?) or "Off"
	local markActive = markStyle ~= "Off"
	local markDashed = markStyle == "Dashed"
	local markStyleChips: { [string]: any } = {}
	for idx, mode in ZONE_STYLES do
		markStyleChips[mode] = e(ChipForToggle, {
			Text = mode,
			IsCurrent = markStyle == mode,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("SidewalkMarkStyle", mode)
			end,
		})
	end

	local markAlign = (s.SidewalkMarkAlign :: string?) or "Center"
	local alignChips: { [string]: any } = {}
	for idx, al in SIDEWALK_ALIGNS do
		alignChips[al] = e(ChipForToggle, {
			Text = al,
			IsCurrent = markAlign == al,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("SidewalkMarkAlign", al)
			end,
		})
	end

	local showGeneral = enabled and activeTab == "General"
	local showCurb = enabled and activeTab == "Curb"
	local showMarker = enabled and activeTab == "Marker"

	return e(SubPanel, {
		Title = "",
		Flat = true,
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		EnableToggle = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Toggle raised sidewalks (trotoar) on or off. Remembers your previous width automatically.",
			}),
			LayoutOrder = 1,
			Subject = e(Checkbox, {
				Label = "Enable Sidewalk",
				Checked = enabled,
				Changed = function(checked: boolean)
					if checked then
						local restoreW = math.max((s.LastSidewalkWidth :: number?) or 6, 1)
						props.SetSizing("SidewalkWidth", restoreW)
					else
						if state.SidewalkWidth == 0 and nodeSwW > 0 then
							props.SetNodeLayout("SidewalkWidth", 0)
						else
							props.SetSizing("SidewalkWidth", 0)
						end
					end
				end,
			}),
		}),
		TabsRow = if enabled
			then e(SegmentedTrack, { Children = tabChips, LayoutOrder = 2 })
			else nil,

		-- TAB 1: GENERAL (Ukuran, Sisi, Warna/Material, Nat Beton)
		SidesLabel = if showGeneral and not isIntersection
			then e(FieldSubLabel, { Text = "Sides", LayoutOrder = 3 })
			else nil,
		SidesRow = if showGeneral and not isIntersection
			then e(SegmentedTrack, { Children = sideChips, LayoutOrder = 4 })
			else nil,
		WidthInput = if showGeneral
			then e(NumberInput, {
				Label = "Width",
				Unit = "st",
				Value = state.SidewalkWidth,
				LayoutOrder = 5,
				ValueEntered = function(value: number): number?
					local w = math.max(value, 0)
					props.SetSizing("SidewalkWidth", w)
					return w
				end,
			})
			else nil,
		NodeWidthInput = if showGeneral and not isFixedSegment
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Sidewalk width right at this selected node (0 smoothly tapers sidewalk away at this end).",
				}),
				LayoutOrder = 6,
				Subject = e(NumberInput, {
					Label = "Node Width",
					Unit = "st",
					Value = nodeSwW,
					ValueEntered = function(value: number): number?
						return props.SetNodeLayout("SidewalkWidth", value)
					end,
				}),
			})
			else nil,
		HeightInput = if showGeneral
			then e(NumberInput, {
				Label = "Height",
				Unit = "st",
				Value = s.SidewalkHeight,
				LayoutOrder = 7,
				ValueEntered = function(value: number): number?
					local h = math.clamp(value, 0, 8)
					props.SetSegmentAttribute("SidewalkHeight", h)
					return h
				end,
			})
			else nil,
		WalkColor = if showGeneral
			then e(ColorInput, {
				Label = "Color",
				Value = s.SidewalkColor,
				Swatches = SURFACE_SWATCHES,
				LayoutOrder = 8,
				ValueChanged = function(c: Color3)
					props.SetSegmentAttribute("SidewalkColor", c)
				end,
			})
			else nil,
		WalkMat = if showGeneral
			then e(MaterialInput, {
				Label = "Material",
				Value = s.SidewalkMaterial,
				LayoutOrder = 9,
				ValueChanged = function(mat: Enum.Material)
					props.SetSegmentAttribute("SidewalkMaterial", mat)
				end,
			})
			else nil,
		JointsDivider = if showGeneral then e(SubtleDivider, { LayoutOrder = 10 }) else nil,
		JointsToggle = if showGeneral
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Adds subtle transverse concrete seam lines (nat beton) dividing the sidewalk into realistic tiles.",
				}),
				LayoutOrder = 11,
				Subject = e(Checkbox, {
					Label = "Tile Joints",
					Checked = s.SidewalkJoints == true,
					Changed = function(checked: boolean)
						props.SetSegmentAttribute("SidewalkJoints", checked)
					end,
				}),
			})
			else nil,
		JointsSpacing = if showGeneral and s.SidewalkJoints == true
			then e(NumberInput, {
				Label = "Joint Spacing",
				Unit = "st",
				Value = (s.SidewalkJointSpacing :: number?) or 8,
				LayoutOrder = 12,
				ValueEntered = function(value: number): number?
					local sp = math.clamp(value, 2, 40)
					props.SetSegmentAttribute("SidewalkJointSpacing", sp)
					return sp
				end,
			})
			else nil,

		-- TAB 2: CURB / KANSTIN (Solid / Belang 2 Warna)
		CurbLabel = if showCurb
			then e(FieldSubLabel, { Text = "Curb / Kanstin Style", LayoutOrder = 12 })
			else nil,
		CurbStyleRow = if showCurb
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "\u{2022} <b>Off</b>: plain sidewalk edge."
						.. "\n\u{2022} <b>Solid</b>: single-color curb border."
						.. "\n\u{2022} <b>Striped</b>: alternating 2-color curb blocks (Black & White / Yellow & Black).",
				}),
				LayoutOrder = 13,
				Subject = e(SegmentedTrack, { Children = curbChips }),
			})
			else nil,
		CurbWidth = if showCurb and curbActive
			then e(NumberInput, {
				Label = "Curb Width",
				Unit = "st",
				Value = (s.CurbWidth :: number?) or 0.9,
				LayoutOrder = 14,
				ValueEntered = function(value: number): number?
					local w = math.clamp(value, 0.2, 4)
					props.SetSegmentAttribute("CurbWidth", w)
					return w
				end,
			})
			else nil,
		CurbBlockLen = if showCurb and curbStriped
			then e(NumberInput, {
				Label = "Block Length",
				Unit = "st",
				Value = (s.CurbStripeLength :: number?) or 4,
				LayoutOrder = 15,
				ValueEntered = function(value: number): number?
					local len = math.clamp(value, 1, 40)
					props.SetSegmentAttribute("CurbStripeLength", len)
					return len
				end,
			})
			else nil,
		CurbCol1 = if showCurb and curbActive
			then e(ColorInput, {
				Label = if curbStriped then "Color 1" else "Curb Color",
				Value = s.CurbColor1,
				Swatches = MARKING_SWATCHES,
				LayoutOrder = 16,
				ValueChanged = function(c: Color3)
					props.SetSegmentAttribute("CurbColor1", c)
				end,
			})
			else nil,
		CurbCol2 = if showCurb and curbStriped
			then e(ColorInput, {
				Label = "Color 2",
				Value = s.CurbColor2,
				Swatches = MARKING_SWATCHES,
				LayoutOrder = 17,
				ValueChanged = function(c: Color3)
					props.SetSegmentAttribute("CurbColor2", c)
				end,
			})
			else nil,
		CurbMat = if showCurb and curbActive
			then e(MaterialInput, {
				Label = "Material",
				Value = s.CurbMaterial,
				LayoutOrder = 18,
				ValueChanged = function(mat: Enum.Material)
					props.SetSegmentAttribute("CurbMaterial", mat)
				end,
			})
			else nil,

		-- TAB 3: TROTOAR MARKER (Guiding Block / Bike Lane / Neon Accent)
		MarkStyleLabel = if showMarker
			then e(FieldSubLabel, { Text = "Sidewalk Marker Style", LayoutOrder = 19 })
			else nil,
		MarkStyleRow = if showMarker
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Add markings on top of the sidewalk — e.g. yellow tactile guiding blocks (DiamondPlate), bike lane stripes, or glowing 2030 Neon edge strips.",
				}),
				LayoutOrder = 20,
				Subject = e(SegmentedTrack, { Children = markStyleChips }),
			})
			else nil,
		MarkAlignLabel = if showMarker and markActive
			then e(FieldSubLabel, { Text = "Position (Inner / Center / Outer)", LayoutOrder = 21 })
			else nil,
		MarkAlignRow = if showMarker and markActive
			then e(SegmentedTrack, { Children = alignChips, LayoutOrder = 22 })
			else nil,
		MarkOffset = if showMarker and markActive
			then e(NumberInput, {
				Label = "Offset",
				Unit = "st",
				Value = (s.SidewalkMarkOffset :: number?) or 0,
				LayoutOrder = 23,
				ValueEntered = function(value: number): number?
					local off = math.clamp(value, -10, 10)
					props.SetSegmentAttribute("SidewalkMarkOffset", off)
					return off
				end,
			})
			else nil,
		MarkLines = if showMarker and markActive
			then e(NumberInput, {
				Label = "Lines",
				Value = (s.SidewalkMarkLines :: number?) or 1,
				LayoutOrder = 24,
				ValueEntered = function(value: number): number?
					local cnt = math.clamp(math.round(value), 1, 5)
					props.SetSegmentAttribute("SidewalkMarkLines", cnt)
					return cnt
				end,
			})
			else nil,
		MarkWidth = if showMarker and markActive
			then e(NumberInput, {
				Label = "Line Width",
				Unit = "st",
				Value = (s.SidewalkMarkWidth :: number?) or 1.0,
				LayoutOrder = 25,
				ValueEntered = function(value: number): number?
					local w = math.clamp(value, 0.1, 4)
					props.SetSegmentAttribute("SidewalkMarkWidth", w)
					return w
				end,
			})
			else nil,
		MarkLen = if showMarker and markDashed
			then e(NumberInput, {
				Label = "Dash Length",
				Unit = "st",
				Value = (s.SidewalkMarkLength :: number?) or 6,
				LayoutOrder = 26,
				ValueEntered = function(value: number): number?
					local len = math.clamp(value, 0.5, 120)
					props.SetSegmentAttribute("SidewalkMarkLength", len)
					return len
				end,
			})
			else nil,
		MarkGap = if showMarker and markDashed
			then e(NumberInput, {
				Label = "Dash Gap",
				Unit = "st",
				Value = (s.SidewalkMarkGap :: number?) or 4,
				LayoutOrder = 27,
				ValueEntered = function(value: number): number?
					local g = math.clamp(value, 0.5, 240)
					props.SetSegmentAttribute("SidewalkMarkGap", g)
					return g
				end,
			})
			else nil,
		MarkColor = if showMarker and markActive
			then e(ColorInput, {
				Label = "Color",
				Value = s.SidewalkMarkColor,
				Swatches = MARKING_SWATCHES,
				LayoutOrder = 28,
				ValueChanged = function(c: Color3)
					props.SetSegmentAttribute("SidewalkMarkColor", c)
				end,
			})
			else nil,
		MarkMat = if showMarker and markActive
			then e(MaterialInput, {
				Label = "Material",
				Value = s.SidewalkMarkMaterial,
				LayoutOrder = 29,
				ValueChanged = function(mat: Enum.Material)
					props.SetSegmentAttribute("SidewalkMarkMaterial", mat)
				end,
			})
			else nil,
	})
end

-- Kartu Highway & Center Median: pembatas tengah (Jersey / Guardrail / Island), Lampu Median 2-lengan, & Hard Shoulder
local function HighwayPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	SetSegmentAttribute: (name: string, value: any) -> (),
	ApplyHighwayPreset: () -> (),
	LayoutOrder: number?,
})
	local state = props.SelectionState
	if state.Kind == "none" or (state :: any).SegmentKind == "Intersection" then
		return nil :: any
	end
	local s = state :: any
	local medianStyle: string = s.MedianStyle or "Off"
	local medianActive = medianStyle ~= "Off"
	local medianProps: string = s.MedianProps or "Off"
	local shoulderW: number = s.ShoulderWidth or 0

	local medianChips: { [string]: any } = {}
	for idx, mode in MEDIAN_STYLES do
		medianChips[mode] = e(ChipForToggle, {
			Text = mode,
			IsCurrent = medianStyle == mode,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("MedianStyle", mode)
			end,
		})
	end

	local medPropChips: { [string]: any } = {}
	for idx, item in MEDIAN_PROP_MODES do
		medPropChips[item.Id] = e(ChipForToggle, {
			Text = item.Label,
			IsCurrent = medianProps == item.Id,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("MedianProps", item.Id)
			end,
		})
	end

	return e(SubPanel, {
		Title = "",
		Flat = true,
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		QuickApplyBtn = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Convert this road segment into a full divided highway (charcoal Asphalt, Concrete Jersey Median, Double-Arm Lamps, 8 st Hard Shoulders, and Guardrails) while keeping both endpoints locked in place.",
			}),
			LayoutOrder = 1,
			Subject = e(OperationButton, {
				Text = "Apply Highway Style",
				Color = Colors.ACCENT_BLUE,
				HoverColor = Colors.ACCENT_BLUE_HOVER,
				Disabled = false,
				Height = 26,
				OnClick = props.ApplyHighwayPreset,
			}),
		}),
		MedianLabel = e(FieldSubLabel, { Text = "Center Median", LayoutOrder = 2 }),
		MedianRow = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "\u{2022} <b>Off</b>: undivided road.\n\u{2022} <b>Jersey</b>: stepped concrete highway barrier + cat-eye reflectors.\n\u{2022} <b>Guardrail</b>: double-sided steel W-beam median.\n\u{2022} <b>Island</b>: raised curbed median island (Grass / Concrete).\nAdds width automatically without squeezing lanes.",
			}),
			LayoutOrder = 3,
			Subject = e(SegmentedTrack, { Children = medianChips }),
		}),
		MedianWidthInput = if medianActive
			then e(NumberInput, {
				Label = "Median Width",
				Unit = "st",
				Value = (s.MedianWidth :: number?) or 6,
				LayoutOrder = 4,
				ValueEntered = function(value: number): number?
					local w = math.clamp(value, 2, 24)
					props.SetSegmentAttribute("MedianWidth", w)
					return w
				end,
			})
			else nil,
		MedianPropsLabel = if medianActive
			then e(FieldSubLabel, { Text = "Median Props", LayoutOrder = 5 })
			else nil,
		MedianPropsRow = if medianActive
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "\u{2022} <b>Double Lamp</b>: tall 20-stud dual-arm highway street lights along the median.\n\u{2022} <b>Reflector</b>: amber highway delineator posts.",
				}),
				LayoutOrder = 6,
				Subject = e(SegmentedTrack, { Children = medPropChips }),
			})
			else nil,
		MedianSpacingInput = if medianActive and medianProps ~= "Off"
			then e(NumberInput, {
				Label = "Prop Spacing",
				Unit = "st",
				Value = (s.MedianPropSpacing :: number?) or 72,
				LayoutOrder = 7,
				ValueEntered = function(value: number): number?
					local sp = math.clamp(value, 20, 200)
					props.SetSegmentAttribute("MedianPropSpacing", sp)
					return sp
				end,
			})
			else nil,
		MedianColorInput = if medianActive and (medianStyle == "Jersey" or medianStyle == "Island")
			then e(ColorInput, {
				Label = if medianStyle == "Island" then "Island Color" else "Barrier Color",
				Value = s.MedianColor,
				Swatches = SURFACE_SWATCHES,
				LayoutOrder = 8,
				ValueChanged = function(c: Color3)
					props.SetSegmentAttribute("MedianColor", c)
				end,
			})
			else nil,
		MedianMaterialInput = if medianActive and (medianStyle == "Jersey" or medianStyle == "Island")
			then e(MaterialInput, {
				Label = if medianStyle == "Island" then "Island Mat." else "Barrier Mat.",
				Value = s.MedianMaterial,
				LayoutOrder = 9,
				ValueChanged = function(mat: Enum.Material)
					props.SetSegmentAttribute("MedianMaterial", mat)
				end,
			})
			else nil,
		ShoulderInput = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Paved Hard Shoulder (emergency lane) width in studs added outside the outer Edge line on both sides. Zero disables shoulders.",
			}),
			LayoutOrder = 10,
			Subject = e(NumberInput, {
				Label = "Hard Shoulder",
				Unit = "st",
				Value = shoulderW,
				ValueEntered = function(value: number): number?
					local w = math.clamp(value, 0, 24)
					props.SetSegmentAttribute("ShoulderWidth", w)
					return w
				end,
			}),
		}),
		ShoulderColorInput = if shoulderW > 0.01
			then e(ColorInput, {
				Label = "Shoulder Color",
				Value = s.ShoulderColor,
				Swatches = SURFACE_SWATCHES,
				LayoutOrder = 11,
				ValueChanged = function(c: Color3)
					props.SetSegmentAttribute("ShoulderColor", c)
				end,
			})
			else nil,
	})
end

local function RoadsidePanel(props: {
	SelectionState: createRoadSession.SelectionState,
	SetSegmentAttribute: (name: string, value: any) -> (),
	LayoutOrder: number?,
})
	local state = props.SelectionState
	if state.Kind == "none" or (state :: any).SegmentKind == "Intersection" then
		return nil :: any
	end
	local s = state :: any
	local isBridge = s.SegmentKind == "Bridge"
	local guardrailMode: string = s.Guardrail or "None"
	local guardrailStyle: string = s.GuardrailStyle or "Metal"
	local railChips: { [string]: any } = {}
	for idx, mode in GUARDRAIL_MODES do
		railChips[mode] = e(ChipForToggle, {
			Text = mode,
			IsCurrent = guardrailMode == mode,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("Guardrail", mode)
			end,
		})
	end

	local railStyleChips: { [string]: any } = {}
	for idx, st in GUARDRAIL_STYLES do
		railStyleChips[st] = e(ChipForToggle, {
			Text = st,
			IsCurrent = guardrailStyle == st,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("GuardrailStyle", st)
			end,
		})
	end

	local propChips: { [string]: any } = {}
	for idx, item in PROP_MODES do
		propChips[item.Id] = e(ChipForToggle, {
			Text = item.Label,
			IsCurrent = s.AutoProps == item.Id,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("AutoProps", item.Id)
			end,
		})
	end

	local propSide: string = s.PropSide or "Both"
	local propSideChips: { [string]: any } = {}
	for idx, side in PROP_SIDE_MODES do
		propSideChips[side] = e(ChipForToggle, {
			Text = side,
			IsCurrent = propSide == side,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("PropSide", side)
			end,
		})
	end

	return e(SubPanel, {
		Title = "",
		Flat = true,
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		GuardrailLabel = e(FieldSubLabel, { Text = "Guardrail / Barrier", LayoutOrder = 1 }),
		GuardrailRow = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Add outer Guardrails or Concrete Jersey Barriers along the Left, Right, or Both outer edges of the road.",
			}),
			LayoutOrder = 2,
			Subject = e(SegmentedTrack, { Children = railChips }),
		}),
		GuardrailStyleLabel = if not isBridge and guardrailMode ~= "None"
			then e(FieldSubLabel, { Text = "Outer Barrier Style", LayoutOrder = 3 })
			else nil,
		GuardrailStyleRow = if not isBridge and guardrailMode ~= "None"
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "\u{2022} <b>Metal</b>: steel W-beam guardrail with posts & reflectors.\n\u{2022} <b>Jersey</b>: stepped concrete highway side barrier.",
				}),
				LayoutOrder = 4,
				Subject = e(SegmentedTrack, { Children = railStyleChips }),
			})
			else nil,
		PropsLabel = e(FieldSubLabel, { Text = "Roadside Props", LayoutOrder = 5 }),
		PropsRow = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Automatically place cylindrical cobra-head Street Lamps or Bollards symmetrically along the outer edges of this segment.",
			}),
			LayoutOrder = 6,
			Subject = e(SegmentedTrack, { Children = propChips }),
		}),
		PropSideLabel = if s.AutoProps ~= "None"
			then e(FieldSubLabel, { Text = "Prop Side", LayoutOrder = 7 })
			else nil,
		PropSideRow = if s.AutoProps ~= "None"
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "\u{2022} <b>Both</b>: symmetrical pairs on both sides (matches Median Props).\n\u{2022} <b>Zigzag</b>: alternating Left/Right.\n\u{2022} <b>Left / Right</b>: single side only.",
				}),
				LayoutOrder = 8,
				Subject = e(SegmentedTrack, { Children = propSideChips }),
			})
			else nil,
		PropSpacingInput = if s.AutoProps ~= "None"
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Symmetric spacing in studs between roadside props (uses the same centered spacing math as Median Props so lamps align 1:1).",
				}),
				LayoutOrder = 9,
				Subject = e(NumberInput, {
					Label = "Prop Spacing",
					Unit = "st",
					Value = s.PropSpacing,
					ValueEntered = function(value: number): number?
						local sp = math.clamp(value, 12, 200)
						props.SetSegmentAttribute("PropSpacing", sp)
						return sp
					end,
				}),
			})
			else nil,
	})
end

local function ToolsPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	ActiveSubTab: string,
	SetSubTab: (string) -> (),
	CurrentSettings: Settings.RoadHelperSettings,
	UpdatedSettings: () -> (),
	SnapToTerrain: () -> (),
	CarveTerrain: (allRoads: boolean, opts: createRoadSession.CarveOptions?) -> (),
	FillSupportTerrain: (allRoads: boolean, opts: createRoadSession.FillSupportOptions?) -> (),
	BakeRoads: (allRoads: boolean) -> (),
	LayoutOrder: number?,
})
	local hasSel = props.SelectionState.Kind ~= "none"
	local cfg = props.CurrentSettings
	local subTab = props.ActiveSubTab
	local isTunnel = cfg.CarveMode == "Tunnel"
	local nextOrder = createNextOrder()

	local subChips: { [string]: any } = {
		Carve = e(ChipForToggle, {
			Text = "Carve",
			IsCurrent = subTab == "Carve",
			LayoutOrder = 1,
			OnClick = function()
				props.SetSubTab("Carve")
			end,
		}),
		Fill = e(ChipForToggle, {
			Text = "Fill",
			IsCurrent = subTab == "Fill",
			LayoutOrder = 2,
			OnClick = function()
				props.SetSubTab("Fill")
			end,
		}),
		Bake = e(ChipForToggle, {
			Text = "Bake",
			IsCurrent = subTab == "Bake",
			LayoutOrder = 3,
			OnClick = function()
				props.SetSubTab("Bake")
			end,
		}),
	}

	local children: { [string]: any } = {}
	if hasSel then
		children.SnapBtn = e(OperationButton, {
			Text = "Snap Node to Terrain",
			Height = 26,
			Disabled = false,
			Color = Colors.SURFACE_BUTTON,
			HoverColor = Colors.SURFACE_BUTTON_HOVER,
			LayoutOrder = nextOrder(),
			OnClick = props.SnapToTerrain,
		})
	end

	children.ToolsSubBar = e(SegmentedTrack, {
		Children = subChips,
		LayoutOrder = nextOrder(),
	})

	if subTab == "Carve" then
		local modeChips: { [string]: any } = {
			Open = e(ChipForToggle, {
				Text = "Open Cut",
				IsCurrent = not isTunnel,
				LayoutOrder = 1,
				OnClick = function()
					cfg.CarveMode = "Open"
					props.UpdatedSettings()
				end,
			}),
			Tunnel = e(ChipForToggle, {
				Text = "Tunnel",
				IsCurrent = isTunnel,
				LayoutOrder = 2,
				OnClick = function()
					cfg.CarveMode = "Tunnel"
					props.UpdatedSettings()
				end,
			}),
		}

		children.ModeLabel = e(FieldSubLabel, {
			Text = "Carve Mode",
			LayoutOrder = nextOrder(),
		})
		children.ModeRow = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "<b>Open Cut</b>: shaves hills above roads to Air with smooth side slopes.\n<b>Tunnel</b>: bores through mountains while keeping the roof intact above (thin crusts &lt; 6 st at portals auto-open cleanly).",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(SegmentedTrack, { Children = modeChips }),
		})

		if isTunnel then
			children.TunnelHeight = e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Clear headroom inside the tunnel above asphalt in studs (8–80 st; 24 st clears highway lamps).",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(NumberInput, {
					Label = "Tunnel Height",
					Unit = "st",
					Value = cfg.TunnelHeight,
					ValueEntered = function(value: number): number?
						local v = math.clamp(math.floor(value * 10 + 0.5) / 10, 8, 80)
						cfg.TunnelHeight = v
						props.UpdatedSettings()
						return v
					end,
				}),
			})
			children.TunnelMargin = e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Extra horizontal wall clearance beyond road edges inside the tunnel bore (0–24 st).",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(NumberInput, {
					Label = "Side Margin",
					Unit = "st",
					Value = cfg.TunnelSideMargin,
					ValueEntered = function(value: number): number?
						local v = math.clamp(math.floor(value * 10 + 0.5) / 10, 0, 24)
						cfg.TunnelSideMargin = v
						props.UpdatedSettings()
						return v
					end,
				}),
			})
			children.ArchRoof = e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Rounds the upper tunnel walls into a natural vaulted arch ceiling instead of a flat box roof.",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(Checkbox, {
					Label = "Arch Roof",
					Checked = cfg.TunnelArch,
					Changed = function(checked: boolean)
						cfg.TunnelArch = checked
						props.UpdatedSettings()
					end,
				}),
			})
		else
			children.CutSlope = e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Side slope angle of the cut hill in degrees (15° = gentle slope, 45° = standard, 85° = steep cut).",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(NumberInput, {
					Label = "Cut Slope",
					Unit = "°",
					Value = cfg.CarveSlope,
					ValueEntered = function(value: number): number?
						local v = math.clamp(math.floor(value * 10 + 0.5) / 10, 15, 85)
						cfg.CarveSlope = v
						props.UpdatedSettings()
						return v
					end,
				}),
			})
			children.CutMargin = e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Extra flat shoulder clearance carved beside road edges before the cut slope rises (0–24 st).",
				}),
				LayoutOrder = nextOrder(),
				Subject = e(NumberInput, {
					Label = "Side Margin",
					Unit = "st",
					Value = cfg.CarveSideMargin,
					ValueEntered = function(value: number): number?
						local v = math.clamp(math.floor(value * 10 + 0.5) / 10, 0, 24)
						cfg.CarveSideMargin = v
						props.UpdatedSettings()
						return v
					end,
				}),
			})
		end

		local actionLabel = if isTunnel
			then (if hasSel then "Carve Tunnel" else "Carve All Tunnels")
			else (if hasSel then "Carve Terrain (Above)" else "Carve All Terrain (Above)")
		children.CarveBtn = e(OperationButton, {
			Text = actionLabel,
			Height = 28,
			Disabled = false,
			Color = Colors.ACCENT_BLUE,
			HoverColor = Colors.ACCENT_BLUE_HOVER,
			LayoutOrder = nextOrder(),
			OnClick = function()
				props.CarveTerrain(not hasSel, {
					Mode = cfg.CarveMode,
					SlopeDeg = cfg.CarveSlope,
					SideMargin = if isTunnel then cfg.TunnelSideMargin else cfg.CarveSideMargin,
					TunnelHeight = cfg.TunnelHeight,
					TunnelArch = cfg.TunnelArch,
				})
			end,
		})
	elseif subTab == "Fill" then
		children.FillDepth = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Maximum thickness/depth of the support embankment below the road in studs (4–160 st, default 20 st).",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(NumberInput, {
				Label = "Fill Depth",
				Unit = "st",
				Value = cfg.FillDepth,
				ValueEntered = function(value: number): number?
					local v = math.clamp(math.floor(value * 10 + 0.5) / 10, 4, 160)
					cfg.FillDepth = v
					props.UpdatedSettings()
					return v
				end,
			}),
		})
		children.FillSlope = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Embankment side slope angle in degrees (15° = wide gentle mound, 45° = standard, 85° = steep wall).",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(NumberInput, {
				Label = "Fill Slope",
				Unit = "°",
				Value = cfg.FillSlope,
				ValueEntered = function(value: number): number?
					local v = math.clamp(math.floor(value * 10 + 0.5) / 10, 15, 85)
					cfg.FillSlope = v
					props.UpdatedSettings()
					return v
				end,
			}),
		})
		children.FillOnVoid = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "<b>OFF (Smart Ground)</b>: stops cleanly at Terrain or Baseplate below and skips roads over empty void.\n<b>ON (Generate)</b>: builds a new sloped embankment even over empty void / terrain-less maps.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(Checkbox, {
				Label = "Fill on Void",
				Checked = cfg.FillOnVoid,
				Changed = function(checked: boolean)
					cfg.FillOnVoid = checked
					props.UpdatedSettings()
				end,
			}),
		})
		children.FillSupportBtn = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Builds a sloped terrain embankment beneath elevated roads (automatically skips BridgeRoad segments).",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(OperationButton, {
				Text = if hasSel then "Fill Support Below" else "Fill All Support Below",
				Height = 28,
				Disabled = false,
				Color = Colors.ACCENT_BLUE,
				HoverColor = Colors.ACCENT_BLUE_HOVER,
				OnClick = function()
					props.FillSupportTerrain(not hasSel, {
						Depth = cfg.FillDepth,
						SlopeDeg = cfg.FillSlope,
						FillOnVoid = cfg.FillOnVoid,
					})
				end,
			}),
		})
	else
		children.BakeNote = e("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Text = "Convert procedural road segments into static Models for production.",
			TextColor3 = Colors.TEXT_MUTED,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.GothamMedium,
			TextSize = 11,
			LayoutOrder = nextOrder(),
		})
		children.BakeBtn = e(OperationButton, {
			Text = if hasSel then "Bake Selected to Model" else "Bake All Roads",
			Height = 28,
			Disabled = false,
			Color = Colors.ACCENT_GREEN,
			HoverColor = Colors.ACCENT_GREEN_HOVER,
			LayoutOrder = nextOrder(),
			OnClick = function()
				props.BakeRoads(not hasSel)
			end,
		})
	end

	return e(SubPanel, {
		Title = "",
		Flat = true,
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, children)
end

local function AddPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	CurrentSettings: Settings.RoadHelperSettings,
	UpdatedSettings: () -> (),
	AddSegment: (kind: RoadMath.SegmentKind) -> (),
	AddIntersection: (throughRoad: boolean) -> (),
	LayoutOrder: number?,
})
	local nextOrder = createNextOrder()
	return e(SubPanel, {
		Title = "Add Segment",
		Flat = true,
		Padding = UDim.new(0, 7),
		LayoutOrder = props.LayoutOrder,
	}, {
		AlignToWorld = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Snap added segments to the nearest world axis instead of following the camera's heading.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(Checkbox, {
				Label = "Align to World",
				Checked = props.CurrentSettings.AlignToWorld,
				Changed = function(checked: boolean)
					props.CurrentSettings.AlignToWorld = checked
					props.UpdatedSettings()
				end,
			}),
		}),
		Buttons = e("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = nextOrder(),
		}, {
			ListLayout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 6),
			}),
			StraightButton = e("Frame", {
				Size = UDim2.new(0.5, -3, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = 1,
			}, {
				Button = e(OperationButton, {
					Text = "Straight",
					Height = 30,
					Disabled = false,
					Color = Colors.ACCENT_BLUE,
					HoverColor = Colors.ACCENT_BLUE_HOVER,
					OnClick = function()
						props.AddSegment("Straight")
					end,
				}),
			}),
			CurveButton = e("Frame", {
				Size = UDim2.new(0.5, -3, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = 2,
			}, {
				Button = e(OperationButton, {
					Text = "Curve",
					Height = 30,
					Disabled = false,
					Color = Colors.ACCENT_BLUE,
					HoverColor = Colors.ACCENT_BLUE_HOVER,
					OnClick = function()
						props.AddSegment("Curve")
					end,
				}),
			}),
		}),
		IntersectionButtons = e("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = nextOrder(),
		}, {
			ListLayout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 6),
			}),
			TButton = e("Frame", {
				Size = UDim2.new(0.5, -3, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = 1,
			}, {
				Button = e(OperationButton, {
					Text = "T Junction",
					Height = 28,
					Disabled = false,
					Color = Colors.SURFACE_BUTTON,
					HoverColor = Colors.SURFACE_BUTTON_HOVER,
					OnClick = function()
						props.AddIntersection(false)
					end,
				}),
			}),
			XButton = e("Frame", {
				Size = UDim2.new(0.5, -3, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = 2,
			}, {
				Button = e(OperationButton, {
					Text = "X Junction",
					Height = 28,
					Disabled = false,
					Color = Colors.SURFACE_BUTTON,
					HoverColor = Colors.SURFACE_BUTTON_HOVER,
					OnClick = function()
						props.AddIntersection(true)
					end,
				}),
			}),
		}),
		BridgeButton = e(OperationButton, {
			Text = "Bridge",
			Height = 30,
			Disabled = false,
			Color = Color3.fromRGB(16, 138, 106),
			HoverColor = Color3.fromRGB(22, 166, 128),
			LayoutOrder = nextOrder(),
			OnClick = function()
				props.AddSegment("Bridge")
			end,
		}),
	})
end

local function PresetTile(props: {
	Preset: Presets.Preset,
	Selected: boolean,
	LayoutOrder: number?,
	OnClick: () -> (),
})
	local preset = props.Preset
	local hovered, setHovered = React.useState(false)
	return e("ImageButton", {
		BackgroundColor3 = preset.PlaceholderColor,
		BorderSizePixel = 0,
		Image = preset.Image,
		ImageColor3 = preset.ImageTint or Color3.new(1, 1, 1),
		ScaleType = Enum.ScaleType.Crop,
		AutoButtonColor = false,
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
			CornerRadius = UDim.new(0, 6),
		}),
		HighwayGraphic = if preset.Image == "" and preset.Key == "Highway"
			then e("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ClipsDescendants = true,
			}, {
				OuterJerseyL = e("Frame", {
					Size = UDim2.new(0, 3, 1, 0),
					Position = UDim2.fromScale(0, 0),
					BackgroundColor3 = Color3.fromRGB(184, 188, 194),
					BorderSizePixel = 0,
				}),
				OuterJerseyR = e("Frame", {
					AnchorPoint = Vector2.new(1, 0),
					Size = UDim2.new(0, 3, 1, 0),
					Position = UDim2.fromScale(1, 0),
					BackgroundColor3 = Color3.fromRGB(184, 188, 194),
					BorderSizePixel = 0,
				}),
				ShoulderL = e("Frame", {
					Size = UDim2.new(0.11, 0, 1, 0),
					Position = UDim2.new(0, 3, 0, 0),
					BackgroundColor3 = Color3.fromRGB(72, 76, 82),
					BorderSizePixel = 0,
				}),
				ShoulderR = e("Frame", {
					AnchorPoint = Vector2.new(1, 0),
					Size = UDim2.new(0.11, 0, 1, 0),
					Position = UDim2.new(1, -3, 0, 0),
					BackgroundColor3 = Color3.fromRGB(72, 76, 82),
					BorderSizePixel = 0,
				}),
				EdgeL = e("Frame", {
					Size = UDim2.new(0, 2, 1, 0),
					Position = UDim2.new(0.11, 3, 0, 0),
					BackgroundColor3 = Color3.fromRGB(238, 238, 238),
					BorderSizePixel = 0,
				}),
				EdgeR = e("Frame", {
					Size = UDim2.new(0, 2, 1, 0),
					Position = UDim2.new(0.89, -5, 0, 0),
					BackgroundColor3 = Color3.fromRGB(238, 238, 238),
					BorderSizePixel = 0,
				}),
				MedianLineL = e("Frame", {
					Size = UDim2.new(0, 2, 1, 0),
					Position = UDim2.new(0.5, -9, 0, 0),
					BackgroundColor3 = Color3.fromRGB(238, 238, 238),
					BorderSizePixel = 0,
				}),
				MedianJersey = e("Frame", {
					AnchorPoint = Vector2.new(0.5, 0),
					Size = UDim2.new(0, 5, 1, 0),
					Position = UDim2.fromScale(0.5, 0),
					BackgroundColor3 = Color3.fromRGB(184, 188, 194),
					BorderSizePixel = 0,
				}),
				MedianLineR = e("Frame", {
					Size = UDim2.new(0, 2, 1, 0),
					Position = UDim2.new(0.5, 7, 0, 0),
					BackgroundColor3 = Color3.fromRGB(238, 238, 238),
					BorderSizePixel = 0,
				}),
			})
			else nil,
		Stroke = e("UIStroke", {
			Color = if props.Selected
				then Colors.ACCENT_BLUE
				elseif hovered then Colors.BORDER_HOVER
				else Colors.BORDER_SUBTLE,
			Thickness = if props.Selected then 2 else 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Scrim = e("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromScale(1, 0.58),
			BackgroundColor3 = Color3.fromRGB(10, 12, 16),
			BorderSizePixel = 0,
		}, {
			Corner = e("UICorner", {
				CornerRadius = UDim.new(0, 6),
			}),
			Gradient = e("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.45, 0.4),
					NumberSequenceKeypoint.new(1, 0.12),
				}),
			}),
		}),
		NameLabel = e("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -5),
			Size = UDim2.new(1, -10, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Text = preset.Name,
			TextColor3 = Colors.TEXT_PRIMARY,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			ZIndex = 2,
		}),
	})
end

local function PresetsPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	CurrentSettings: Settings.RoadHelperSettings,
	UpdatedSettings: () -> (),
	LayoutOrder: number?,
})
	local tiles: { [string]: any } = {
		Layout = e("UIGridLayout", {
			CellSize = UDim2.new(0.5, -3, 0, 56),
			CellPadding = UDim2.fromOffset(6, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for index, preset in Presets.List do
		local selected = props.CurrentSettings.SelectedPreset == preset.Key
		tiles[preset.Key] = e(PresetTile, {
			Preset = preset,
			Selected = selected,
			LayoutOrder = index,
			OnClick = function()
				props.CurrentSettings.SelectedPreset = if selected then "" else preset.Key
				props.UpdatedSettings()
			end,
		})
	end
	return e(SubPanel, {
		Title = "Preset (For New Segments)",
		Flat = true,
		LayoutOrder = props.LayoutOrder,
	}, {
		Grid = e("Frame", {
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, tiles),
	})
end

-- Footer sticky di bawah panel (tombol Close selalu mudah dijangkau tanpa perlu scroll)
local function StickyCloseFooter(props: {
	HandleAction: (string) -> (),
})
	return e("Frame", {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Colors.SURFACE_HEADER,
		BorderSizePixel = 0,
	}, {
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 10),
		}),
		TopMask = e("Frame", {
			Size = UDim2.new(1, 0, 0, 10),
			BackgroundColor3 = Colors.SURFACE_HEADER,
			BorderSizePixel = 0,
			ZIndex = 1,
		}),
		TopDivider = e("Frame", {
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = Colors.DIVIDER,
			BorderSizePixel = 0,
			ZIndex = 3,
		}),
		Inner = e("Frame", {
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			ZIndex = 2,
		}, {
			Padding = e("UIPadding", {
				PaddingTop = UDim.new(0, 7),
				PaddingBottom = UDim.new(0, 8),
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, 10),
			}),
			CancelButton = e(OperationButton, {
				Text = "Close Roader",
				Color = Colors.DANGER_BG,
				HoverColor = Colors.DANGER_BG_HOVER,
				TextColor = Colors.DANGER_TEXT,
				Disabled = false,
				Height = 28,
				OnClick = function()
					props.HandleAction("cancel")
				end,
			}),
		}),
	})
end

local function RoadHelperGui(props: {
	GuiState: PluginGuiTypes.PluginGuiMode,
	SelectionState: createRoadSession.SelectionState,
	SetAdjustValue: (axis: RoadMath.AdjustAxis, value: number) -> number?,
	SetNodePositionAxis: (axis: "X" | "Y" | "Z", value: number) -> number?,
	SetBridgeLength: (length: number) -> number?,
	SetBridgeHeading: (degrees: number) -> number?,
	SnapStraight: () -> (),
	LevelSegment: () -> (),
	SetBlend: (value: boolean) -> (),
	SetSegmentAttribute: (name: string, value: any) -> (),
	SetNodeThickness: (value: number) -> number?,
	SmoothTaperJoint: () -> (),
	SetNodeLayout: (field: "LaneCount" | "LaneWidth" | "SidewalkWidth", value: number) -> number?,
	SmoothWidthTaperJoint: () -> (),
	ResetWidthTaper: () -> (),
	ApplyHighwayPreset: () -> (),
	SetLaneMarkings: (mode: string) -> (),
	SetSizing: (name: string, value: number) -> (),
	SnapToTerrain: () -> (),
	CarveTerrain: (allRoads: boolean, opts: createRoadSession.CarveOptions?) -> (),
	FillSupportTerrain: (allRoads: boolean, opts: createRoadSession.FillSupportOptions?) -> (),
	BakeRoads: (allRoads: boolean) -> (),
	AddSegment: (kind: RoadMath.SegmentKind) -> (),
	AddIntersection: (throughRoad: boolean) -> (),
	CurrentSettings: Settings.RoadHelperSettings,
	UpdatedSettings: () -> (),
	HandleAction: (string) -> (),
	Panelized: boolean,
})
	local hasSelection = props.SelectionState.Kind ~= "none"
	local segKind: string? = if hasSelection then (props.SelectionState :: any).SegmentKind else nil
	local isBridge = segKind == "Bridge"
	local isIntersection = segKind == "Intersection"

	local activeTab, setActiveTab = React.useState((if hasSelection then "Road" else "Build") :: MainTabId)
	local roadSubTab, setRoadSubTab = React.useState("Shape")
	local edgeSubTab, setEdgeSubTab = React.useState("Highway")
	local toolsSubTab, setToolsSubTab = React.useState("Carve")
	local lastEditTabRef = React.useRef("Road" :: MainTabId)
	local prevHasSelRef = React.useRef(hasSelection)

	-- Auto-switch tab pintar saat memilih / melepas node jalan agar tidak pernah menatap tab kosong
	React.useEffect(function()
		if hasSelection and not prevHasSelRef.current then
			if activeTab == "Build" or activeTab == "Tools" then
				setActiveTab(lastEditTabRef.current)
			end
		elseif not hasSelection and prevHasSelRef.current then
			if activeTab == "Road" or activeTab == "Style" or activeTab == "Edge" then
				lastEditTabRef.current = activeTab
				setActiveTab("Build")
			end
		end
		prevHasSelRef.current = hasSelection
	end, { hasSelection, activeTab })

	local effectiveTab: MainTabId = if not hasSelection and (activeTab == "Road" or activeTab == "Style" or activeTab == "Edge")
		then "Build"
		else activeTab
	local effectiveRoadSub = if roadSubTab == "Bridge" and not isBridge then "Shape" else roadSubTab
	local effectiveEdgeSub = if isIntersection then "Sidewalk" else edgeSubTab

	local function handleTabSelect(tab: MainTabId)
		if tab == "Road" or tab == "Style" or tab == "Edge" then
			lastEditTabRef.current = tab
		end
		setActiveTab(tab)
	end

	-- Sub-pill khusus di dalam tab Road (Shape | Size [| Bridge]) & tab Edge (Highway | Sidewalk | Barrier)
	local roadSubChips: { [string]: any } = {
		Shape = e(ChipForToggle, {
			Text = "Shape",
			IsCurrent = effectiveRoadSub == "Shape",
			LayoutOrder = 1,
			OnClick = function()
				setRoadSubTab("Shape")
			end,
		}),
		Size = e(ChipForToggle, {
			Text = "Size",
			IsCurrent = effectiveRoadSub == "Size",
			LayoutOrder = 2,
			OnClick = function()
				setRoadSubTab("Size")
			end,
		}),
		Bridge = if isBridge
			then e(ChipForToggle, {
				Text = "Bridge",
				IsCurrent = effectiveRoadSub == "Bridge",
				LayoutOrder = 3,
				OnClick = function()
					setRoadSubTab("Bridge")
				end,
			})
			else nil,
	}

	local edgeSubChips: { [string]: any } = {
		Highway = e(ChipForToggle, {
			Text = "Highway",
			IsCurrent = effectiveEdgeSub == "Highway",
			LayoutOrder = 1,
			OnClick = function()
				setEdgeSubTab("Highway")
			end,
		}),
		Sidewalk = e(ChipForToggle, {
			Text = "Sidewalk",
			IsCurrent = effectiveEdgeSub == "Sidewalk",
			LayoutOrder = 2,
			OnClick = function()
				setEdgeSubTab("Sidewalk")
			end,
		}),
		Barrier = e(ChipForToggle, {
			Text = "Barrier",
			IsCurrent = effectiveEdgeSub == "Barrier",
			LayoutOrder = 3,
			OnClick = function()
				setEdgeSubTab("Barrier")
			end,
		}),
	}

	local nextOrder = createNextOrder()
	local tabBody: { [string]: any } = {}
	if effectiveTab == "Road" then
		tabBody.RoadSubBar = e(SegmentedTrack, {
			Children = roadSubChips,
			LayoutOrder = nextOrder(),
		})
		if effectiveRoadSub == "Shape" then
			tabBody.ParametersPanel = e(ParametersPanel, {
				SelectionState = props.SelectionState,
				CurrentSettings = props.CurrentSettings,
				UpdatedSettings = props.UpdatedSettings,
				SetAdjustValue = props.SetAdjustValue,
				SetNodePositionAxis = props.SetNodePositionAxis,
				SetBridgeLength = props.SetBridgeLength,
				SetBridgeHeading = props.SetBridgeHeading,
				SnapStraight = props.SnapStraight,
				LevelSegment = props.LevelSegment,
				SetBlend = props.SetBlend,
				SetSegmentAttribute = props.SetSegmentAttribute,
				LayoutOrder = nextOrder(),
			})
		elseif effectiveRoadSub == "Size" then
			tabBody.SizingPanel = e(SizingPanel, {
				SelectionState = props.SelectionState,
				SetSizing = props.SetSizing,
				SetSegmentAttribute = props.SetSegmentAttribute,
				SetNodeThickness = props.SetNodeThickness,
				SmoothTaperJoint = props.SmoothTaperJoint,
				SetNodeLayout = props.SetNodeLayout,
				SmoothWidthTaperJoint = props.SmoothWidthTaperJoint,
				ResetWidthTaper = props.ResetWidthTaper,
				LayoutOrder = nextOrder(),
			})
		elseif effectiveRoadSub == "Bridge" then
			tabBody.BridgePanel = e(BridgePanel, {
				SelectionState = props.SelectionState,
				SetSegmentAttribute = props.SetSegmentAttribute,
				LayoutOrder = nextOrder(),
			})
		end
	elseif effectiveTab == "Style" then
		tabBody.RoadSurfacePanel = e(RoadSurfacePanel, {
			SelectionState = props.SelectionState,
			SetSegmentAttribute = props.SetSegmentAttribute,
			LayoutOrder = nextOrder(),
		})
		tabBody.StyleDiv = e(SubtleDivider, {
			LayoutOrder = nextOrder(),
		})
		tabBody.LaneMarkingsPanel = e(LaneMarkingsPanel, {
			SelectionState = props.SelectionState,
			SetLaneMarkings = props.SetLaneMarkings,
			SetSegmentAttribute = props.SetSegmentAttribute,
			SetSizing = props.SetSizing,
			LayoutOrder = nextOrder(),
		})
	elseif effectiveTab == "Edge" then
		if not isIntersection then
			tabBody.EdgeSubBar = e(SegmentedTrack, {
				Children = edgeSubChips,
				LayoutOrder = nextOrder(),
			})
		end
		if effectiveEdgeSub == "Highway" and not isIntersection then
			tabBody.HighwayPanel = e(HighwayPanel, {
				SelectionState = props.SelectionState,
				SetSegmentAttribute = props.SetSegmentAttribute,
				ApplyHighwayPreset = props.ApplyHighwayPreset,
				LayoutOrder = nextOrder(),
			})
		elseif effectiveEdgeSub == "Barrier" and not isIntersection then
			tabBody.RoadsidePanel = e(RoadsidePanel, {
				SelectionState = props.SelectionState,
				SetSegmentAttribute = props.SetSegmentAttribute,
				LayoutOrder = nextOrder(),
			})
		else
			tabBody.SidewalkPanel = e(SidewalkPanel, {
				SelectionState = props.SelectionState,
				SetSizing = props.SetSizing,
				SetNodeLayout = props.SetNodeLayout,
				SetSegmentAttribute = props.SetSegmentAttribute,
				LayoutOrder = nextOrder(),
			})
		end
	elseif effectiveTab == "Build" then
		tabBody.AddPanel = e(AddPanel, {
			SelectionState = props.SelectionState,
			CurrentSettings = props.CurrentSettings,
			UpdatedSettings = props.UpdatedSettings,
			AddSegment = props.AddSegment,
			AddIntersection = props.AddIntersection,
			LayoutOrder = nextOrder(),
		})
		tabBody.BuildDiv = e(SubtleDivider, {
			LayoutOrder = nextOrder(),
		})
		tabBody.PresetsPanel = e(PresetsPanel, {
			SelectionState = props.SelectionState,
			CurrentSettings = props.CurrentSettings,
			UpdatedSettings = props.UpdatedSettings,
			LayoutOrder = nextOrder(),
		})
	elseif effectiveTab == "Tools" then
		tabBody.ToolsPanel = e(ToolsPanel, {
			SelectionState = props.SelectionState,
			ActiveSubTab = toolsSubTab,
			SetSubTab = setToolsSubTab,
			CurrentSettings = props.CurrentSettings,
			UpdatedSettings = props.UpdatedSettings,
			SnapToTerrain = props.SnapToTerrain,
			CarveTerrain = props.CarveTerrain,
			FillSupportTerrain = props.FillSupportTerrain,
			BakeRoads = props.BakeRoads,
			LayoutOrder = nextOrder(),
		})
	end

	local stickyTop = e("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, {
		Layout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Status = e(StatusStrip, {
			SelectionState = props.SelectionState,
			LayoutOrder = 1,
		}),
		Tabs = e(MainTabBar, {
			ActiveTab = effectiveTab,
			HasSelection = hasSelection,
			OnSelect = handleTabSelect,
			LayoutOrder = 2,
		}),
	})

	local stickyBottom = e(StickyCloseFooter, {
		HandleAction = props.HandleAction,
	})

	return e(PluginGui, {
		Config = ROADHELPER_CONFIG,
		State = {
			Mode = props.GuiState,
			Settings = props.CurrentSettings,
			UpdatedSettings = props.UpdatedSettings,
			HandleAction = props.HandleAction,
			Panelized = props.Panelized,
		},
		StickyTop = stickyTop,
		StickyBottom = stickyBottom,
	}, tabBody)
end

return RoadHelperGui
