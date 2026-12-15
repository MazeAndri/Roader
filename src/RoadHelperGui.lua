--!strict
local Plugin = script.Parent.Parent
local Packages = Plugin.Packages
local React = require(Packages.React)
local e = React.createElement

local Colors = require("./PluginGui/Colors")
local SubPanel = require("./PluginGui/SubPanel")
local NumberInput = require("./PluginGui/NumberInput")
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

-- Sub-label kecil tenang untuk memberi nama jelas pada baris segmented control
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

-- Wadah track gelap untuk bar chip segmented (rapi & tidak mencolok)
local function SegmentedTrack(props: {
	Children: { [string]: any },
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
	elseif state.Kind == "open" then
		return "Open Endpoint", "Drag arrows to move, rings to angle, cones to extend.", Colors.ACCENT_BLUE_HOVER, segKind
	else
		return "Connected Joint", "Move or rotate this joint — both segments follow.", Colors.ACCENT_GREEN, segKind
	end
end

-- Status bar ringkas modern menggantikan kotak teks panjang sebelumnya
local function StatusPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	LayoutOrder: number?,
})
	local title, hint, dotColor, badge = getStatusMeta(props.SelectionState)
	return e("Frame", {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Colors.SURFACE_CARD,
		BorderSizePixel = 0,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 7),
		}),
		Stroke = e("UIStroke", {
			Color = Colors.BORDER_SUBTLE,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Padding = e("UIPadding", {
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 8),
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
		}),
		Layout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 4),
		}),
		TopRow = e("Frame", {
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
		}, {
			RowLayout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 7),
			}),
			Dot = e("Frame", {
				Size = UDim2.fromOffset(8, 8),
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
				Font = Enum.Font.GothamBold,
				TextSize = 12,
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
					BackgroundColor3 = Colors.SURFACE_WELL,
					BorderSizePixel = 0,
					TextColor3 = Colors.TEXT_MUTED,
					Text = badge,
					Font = Enum.Font.GothamBold,
					TextSize = 10,
					LayoutOrder = 3,
				}, {
					Corner = e("UICorner", {
						CornerRadius = UDim.new(0, 4),
					}),
					Padding = e("UIPadding", {
						PaddingLeft = UDim.new(0, 6),
						PaddingRight = UDim.new(0, 6),
					}),
				})
				else nil,
		}),
		Hint = e("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			TextColor3 = Colors.TEXT_MUTED,
			Text = hint,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.Gotham,
			TextSize = 11,
			LineHeight = 1.2,
			LayoutOrder = 2,
		}),
	})
end

local function ParametersPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	SetAdjustValue: (axis: RoadMath.AdjustAxis, value: number) -> (),
	SetBlend: (value: boolean) -> (),
	SetSegmentAttribute: (name: string, value: any) -> (),
	LayoutOrder: number?,
})
	local state = props.SelectionState
	if state.Kind == "none" then
		return nil :: any
	end
	if (state :: any).SegmentKind == "Intersection" then
		return e(SubPanel, {
			Title = "Transform",
			Padding = UDim.new(0, 6),
			LayoutOrder = props.LayoutOrder,
		}, {
			AngleInput = e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "The angle between the intersection's two roads. The angled road's exits swing to match, and joined roads follow.",
				}),
				LayoutOrder = 1,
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
	return e(SubPanel, {
		Title = "Transform",
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		DirectionInput = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Horizontal angle of the road face at this end, pivoting about the endpoint. A joined neighbor's end follows so the joint stays sealed.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(NumberInput, {
				Label = "Direction",
				Value = state.Dir,
				Unit = "°",
				ValueEntered = function(value: number): number?
					props.SetAdjustValue("Dir", value)
					return value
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
					props.SetAdjustValue("Grade", value)
					return value
				end,
			}),
		}),
		BankInput = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Roll of the road surface at this end, for banking corners. The surface twists smoothly between the two ends' bank angles.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(NumberInput, {
				Label = "Bank",
				Value = state.Bank,
				Unit = "°",
				ValueEntered = function(value: number): number?
					props.SetAdjustValue("Bank", value)
					return value
				end,
			}),
		}),
	})
end

local LANE_MARKING_MODES = { "None", "Parts", "Textured" }
local MARKING_STYLES = { "Solid", "Dashed" }

local function LaneMarkingsPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	SetLaneMarkings: (mode: string) -> (),
	SetSegmentAttribute: (name: string, value: any) -> (),
	LayoutOrder: number?,
})
	local state = props.SelectionState
	if state.Kind == "none" then
		return nil :: any
	end
	local current = if not (state :: any).HaveLaneMarkings
		then "None"
		elseif state.TextureLaneMarkings then "Textured"
		else "Parts"
	local markingStyle = (state :: any).MarkingStyle or "Solid"
	local isDashed = markingStyle == "Dashed"
	local showDashControls = current ~= "None" and (isDashed or state.LaneCount >= 3)

	local chips: { [string]: any } = {}
	for index, mode in LANE_MARKING_MODES do
		chips[mode] = e(ChipForToggle, {
			Text = mode,
			IsCurrent = current == mode,
			LayoutOrder = index,
			OnClick = function()
				props.SetLaneMarkings(mode)
			end,
		})
	end

	local styleChips: { [string]: any } = {}
	for index, style in MARKING_STYLES do
		styleChips[style] = e(ChipForToggle, {
			Text = style,
			IsCurrent = markingStyle == style,
			LayoutOrder = index,
			OnClick = function()
				props.SetSegmentAttribute("MarkingStyle", style)
			end,
		})
	end

	return e(SubPanel, {
		Title = "Road Markings",
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		Chips = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "\u{2022} <b>None</b> hides all road markings."
					.. "\n\u{2022} <b>Parts</b> draws clean colored paint strips."
					.. "\n\u{2022} <b>Textured</b> applies weathered road paint texture on top of every solid or dashed marking.",
			}),
			LayoutOrder = 1,
			Subject = e(SegmentedTrack, { Children = chips }),
		}),
		StyleLabel = if current ~= "None"
			then e(FieldSubLabel, { Text = "Pattern Style", LayoutOrder = 2 })
			else nil,
		StyleRow = if current ~= "None"
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "\u{2022} <b>Solid</b>: standard continuous center/edge markings."
						.. "\n\u{2022} <b>Dashed</b>: dashed center & lane divider markings (works on 1-lane, 2-lane, and multi-lane roads).",
				}),
				LayoutOrder = 3,
				Subject = e(SegmentedTrack, { Children = styleChips }),
			})
			else nil,
		DashLengthInput = if showDashControls
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Length of each painted dash segment in studs (panjang tiap garis putus).",
				}),
				LayoutOrder = 4,
				Subject = e(NumberInput, {
					Label = "Dash Length",
					Unit = "st",
					Value = (state :: any).DashLength,
					ValueEntered = function(value: number): number?
						local len = math.clamp(value, 1, 100)
						props.SetSegmentAttribute("DashLength", len)
						return len
					end,
				}),
			})
			else nil,
		DashGapInput = if showDashControls
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Empty distance between consecutive dashes in studs (jarak antar marka putus-putus).",
				}),
				LayoutOrder = 5,
				Subject = e(NumberInput, {
					Label = "Dash Gap",
					Unit = "st",
					Value = (state :: any).DashGap,
					ValueEntered = function(value: number): number?
						local gap = math.clamp(value, 1, 200)
						props.SetSegmentAttribute("DashGap", gap)
						return gap
					end,
				}),
			})
			else nil,
		DashEdgesToggle = if current ~= "None" and isDashed
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "When enabled, outer left/right edge lines also become dashed instead of solid.",
				}),
				LayoutOrder = 6,
				Subject = e(Checkbox, {
					Label = "Dash Edge Lines",
					Checked = (state :: any).DashEdgeLines == true,
					Changed = function(checked: boolean)
						props.SetSegmentAttribute("DashEdgeLines", checked)
					end,
				}),
			})
			else nil,
	})
end

local SIDE_MODES = { "Both", "Left", "Right" }
local GUARDRAIL_MODES = { "None", "Left", "Right", "Both" }
local PROP_MODES = {
	{ Id = "None", Label = "None" },
	{ Id = "StreetLamp", Label = "Lamp" },
	{ Id = "Bollard", Label = "Bollard" },
}

local function SizingPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	SetSizing: (name: string, value: number) -> (),
	SetSegmentAttribute: (name: string, value: any) -> (),
	LayoutOrder: number?,
})
	local state = props.SelectionState
	if state.Kind == "none" then
		return nil :: any
	end
	local isIntersection = (state :: any).SegmentKind == "Intersection"
	local sideChips: { [string]: any } = {}
	for idx, mode in SIDE_MODES do
		sideChips[mode] = e(ChipForToggle, {
			Text = mode,
			IsCurrent = (state :: any).SidewalkSide == mode,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("SidewalkSide", mode)
			end,
		})
	end

	return e(SubPanel, {
		Title = "Sizing",
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		LaneCountInput = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Number of traffic lanes on this road (1 = single-lane road, 2 = 2-lane two-way road, 4 = 4-lane highway). Endpoints stay in place.",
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
				HelpRichText = "Width of each traffic lane in studs (lebar tiap 1 jalur). Endpoints stay in place.",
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
				HelpRichText = "Downward solid thickness (-Y) of the road and side paths in studs, without shifting the top driving surface.",
			}),
			LayoutOrder = 3,
			Subject = e(NumberInput, {
				Label = "Road Thickness",
				Unit = "st",
				Value = (state :: any).RoadThickness,
				ValueEntered = function(value: number): number?
					local thick = math.clamp(value, 0.2, 120)
					props.SetSegmentAttribute("RoadThickness", thick)
					return thick
				end,
			}),
		}),
		SidewalkWidthInput = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Width of the raised side path / sidewalk on each side, in studs. Zero removes side paths entirely.",
			}),
			LayoutOrder = 4,
			Subject = e(NumberInput, {
				Label = "Side Path Width",
				Unit = "st",
				Value = state.SidewalkWidth,
				ValueEntered = function(value: number): number?
					local width = math.max(value, 0)
					props.SetSizing("SidewalkWidth", width)
					return width
				end,
			}),
		}),
		SidewalkHeightInput = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Raised curb height of the side path above the road surface (its bottom stays solid down to Road Thickness).",
			}),
			LayoutOrder = 5,
			Subject = e(NumberInput, {
				Label = "Side Path Height",
				Unit = "st",
				Value = (state :: any).SidewalkHeight,
				ValueEntered = function(value: number): number?
					local h = math.clamp(value, 0, 8)
					props.SetSegmentAttribute("SidewalkHeight", h)
					return h
				end,
			}),
		}),
		SidewalkSideLabel = if (not isIntersection and state.SidewalkWidth > 0)
			then e(FieldSubLabel, { Text = "Side Path Sides", LayoutOrder = 6 })
			else nil,
		SidewalkSideChips = if (not isIntersection and state.SidewalkWidth > 0)
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Choose which sides have raised side paths: Both, Left only, or Right only.",
				}),
				LayoutOrder = 7,
				Subject = e(SegmentedTrack, { Children = sideChips }),
			})
			else nil,
		CornerRadiusInput = if isIntersection
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "The corner curve radius, controlled through the bounding box size beyond what the roads' widths require.",
				}),
				LayoutOrder = 8,
				Subject = e(NumberInput, {
					Label = "Corner Radius",
					Unit = "st",
					Value = (state :: any).CornerRadius,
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
				LayoutOrder = 9,
				Subject = e(NumberInput, {
					Label = "Crosswalk Width",
					Unit = "st",
					Value = (state :: any).CrossingWidth,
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

local function RoadsidePanel(props: {
	SelectionState: createRoadSession.SelectionState,
	SetSegmentAttribute: (name: string, value: any) -> (),
	LayoutOrder: number?,
})
	local state = props.SelectionState
	if state.Kind == "none" or (state :: any).SegmentKind == "Intersection" then
		return nil :: any
	end
	local railChips: { [string]: any } = {}
	for idx, mode in GUARDRAIL_MODES do
		railChips[mode] = e(ChipForToggle, {
			Text = mode,
			IsCurrent = (state :: any).Guardrail == mode,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("Guardrail", mode)
			end,
		})
	end

	local propChips: { [string]: any } = {}
	for idx, item in PROP_MODES do
		propChips[item.Id] = e(ChipForToggle, {
			Text = item.Label,
			IsCurrent = (state :: any).AutoProps == item.Id,
			LayoutOrder = idx,
			OnClick = function()
				props.SetSegmentAttribute("AutoProps", item.Id)
			end,
		})
	end

	return e(SubPanel, {
		Title = "Guardrail & Props",
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		GuardrailLabel = e(FieldSubLabel, { Text = "Guardrail", LayoutOrder = 1 }),
		GuardrailRow = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Add metallic guardrails along the Left, Right, or Both outer edges of the road.",
			}),
			LayoutOrder = 2,
			Subject = e(SegmentedTrack, { Children = railChips }),
		}),
		PropsLabel = e(FieldSubLabel, { Text = "Roadside Props", LayoutOrder = 3 }),
		PropsRow = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Automatically place Street Lamps or Bollards along the outer edge of this segment.",
			}),
			LayoutOrder = 4,
			Subject = e(SegmentedTrack, { Children = propChips }),
		}),
		PropSpacingInput = if (state :: any).AutoProps ~= "None"
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Distance in studs between roadside props along the segment.",
				}),
				LayoutOrder = 5,
				Subject = e(NumberInput, {
					Label = "Prop Spacing",
					Unit = "st",
					Value = (state :: any).PropSpacing,
					ValueEntered = function(value: number): number?
						local sp = math.clamp(value, 12, 160)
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
	SnapToTerrain: () -> (),
	CarveFillTerrain: (allRoads: boolean) -> (),
	BakeRoads: (allRoads: boolean) -> (),
	LayoutOrder: number?,
})
	local hasSel = props.SelectionState.Kind ~= "none"
	return e(SubPanel, {
		Title = "Terrain & Bake",
		Padding = UDim.new(0, 6),
		LayoutOrder = props.LayoutOrder,
	}, {
		SnapBtn = if hasSel
			then e(OperationButton, {
				Text = "Snap Node to Terrain",
				Height = 28,
				Disabled = false,
				Color = Colors.ACCENT_BLUE,
				HoverColor = Colors.ACCENT_BLUE_HOVER,
				LayoutOrder = 1,
				OnClick = props.SnapToTerrain,
			})
			else nil,
		CarveBtn = e(OperationButton, {
			Text = if hasSel then "Carve & Fill Terrain" else "Carve & Fill All Terrain",
			Height = 28,
			Disabled = false,
			Color = Colors.SURFACE_BUTTON,
			HoverColor = Colors.SURFACE_BUTTON_HOVER,
			BorderColor = Colors.BORDER_INPUT,
			LayoutOrder = 2,
			OnClick = function()
				props.CarveFillTerrain(not hasSel)
			end,
		}),
		BakeBtn = e(OperationButton, {
			Text = if hasSel then "Bake Selected to Model" else "Bake All Roads",
			Height = 28,
			Disabled = false,
			Color = Colors.ACCENT_GREEN,
			HoverColor = Colors.ACCENT_GREEN_HOVER,
			LayoutOrder = 3,
			OnClick = function()
				props.BakeRoads(not hasSel)
			end,
		}),
	})
end

local function AddPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	CurrentSettings: Settings.RoadHelperSettings,
	UpdatedSettings: () -> (),
	AddSegment: (kind: RoadMath.SegmentKind) -> (),
	AddIntersection: (throughRoad: boolean) -> (),
	LayoutOrder: number?,
})
	if props.SelectionState.Kind ~= "none" then
		return nil :: any
	end
	local nextOrder = createNextOrder()
	return e(SubPanel, {
		Title = "Add Segment",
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
					BorderColor = Colors.BORDER_INPUT,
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
					BorderColor = Colors.BORDER_INPUT,
					OnClick = function()
						props.AddIntersection(true)
					end,
				}),
			}),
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
		Stroke = e("UIStroke", {
			Color = if props.Selected
				then Colors.ACCENT_BLUE
				elseif hovered then Colors.BORDER_HOVER
				else Colors.BORDER_SUBTLE,
			Thickness = if props.Selected then 2 else 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		-- Scrim gelap halus di bagian bawah agar nama preset terbaca tegas tanpa outline tebal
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
	if props.SelectionState.Kind ~= "none" then
		return nil :: any
	end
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
		Title = "Preset",
		LayoutOrder = props.LayoutOrder,
	}, {
		Grid = e("Frame", {
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, tiles),
	})
end

local function CloseButton(props: {
	HandleAction: (string) -> (),
	LayoutOrder: number?,
})
	return e("Frame", {
		Size = UDim2.fromScale(1, 0),
		BackgroundTransparency = 1,
		LayoutOrder = props.LayoutOrder,
		AutomaticSize = Enum.AutomaticSize.Y,
	}, {
		Padding = e("UIPadding", {
			PaddingTop = UDim.new(0, 2),
			PaddingBottom = UDim.new(0, 4),
		}),
		CancelButton = e(OperationButton, {
			Text = "Close Roader",
			Color = Colors.DANGER_BG,
			HoverColor = Colors.DANGER_BG_HOVER,
			TextColor = Colors.DANGER_TEXT,
			BorderColor = Colors.DANGER_BORDER,
			Disabled = false,
			Height = 30,
			OnClick = function()
				props.HandleAction("cancel")
			end,
		}),
	})
end

local function RoadHelperGui(props: {
	GuiState: PluginGuiTypes.PluginGuiMode,
	SelectionState: createRoadSession.SelectionState,
	SetAdjustValue: (axis: RoadMath.AdjustAxis, value: number) -> (),
	SetBlend: (value: boolean) -> (),
	SetSegmentAttribute: (name: string, value: any) -> (),
	SetLaneMarkings: (mode: string) -> (),
	SetSizing: (name: string, value: number) -> (),
	SnapToTerrain: () -> (),
	CarveFillTerrain: (allRoads: boolean) -> (),
	BakeRoads: (allRoads: boolean) -> (),
	AddSegment: (kind: RoadMath.SegmentKind) -> (),
	AddIntersection: (throughRoad: boolean) -> (),
	CurrentSettings: Settings.RoadHelperSettings,
	UpdatedSettings: () -> (),
	HandleAction: (string) -> (),
	Panelized: boolean,
})
	local nextOrder = createNextOrder()
	return e(PluginGui, {
		Config = ROADHELPER_CONFIG,
		State = {
			Mode = props.GuiState,
			Settings = props.CurrentSettings,
			UpdatedSettings = props.UpdatedSettings,
			HandleAction = props.HandleAction,
			Panelized = props.Panelized,
		},
	}, {
		StatusPanel = e(StatusPanel, {
			SelectionState = props.SelectionState,
			LayoutOrder = nextOrder(),
		}),
		ParametersPanel = e(ParametersPanel, {
			SelectionState = props.SelectionState,
			SetAdjustValue = props.SetAdjustValue,
			SetBlend = props.SetBlend,
			SetSegmentAttribute = props.SetSegmentAttribute,
			LayoutOrder = nextOrder(),
		}),
		LaneMarkingsPanel = e(LaneMarkingsPanel, {
			SelectionState = props.SelectionState,
			SetLaneMarkings = props.SetLaneMarkings,
			SetSegmentAttribute = props.SetSegmentAttribute,
			LayoutOrder = nextOrder(),
		}),
		SizingPanel = e(SizingPanel, {
			SelectionState = props.SelectionState,
			SetSizing = props.SetSizing,
			SetSegmentAttribute = props.SetSegmentAttribute,
			LayoutOrder = nextOrder(),
		}),
		RoadsidePanel = e(RoadsidePanel, {
			SelectionState = props.SelectionState,
			SetSegmentAttribute = props.SetSegmentAttribute,
			LayoutOrder = nextOrder(),
		}),
		AddPanel = e(AddPanel, {
			SelectionState = props.SelectionState,
			CurrentSettings = props.CurrentSettings,
			UpdatedSettings = props.UpdatedSettings,
			AddSegment = props.AddSegment,
			AddIntersection = props.AddIntersection,
			LayoutOrder = nextOrder(),
		}),
		PresetsPanel = e(PresetsPanel, {
			SelectionState = props.SelectionState,
			CurrentSettings = props.CurrentSettings,
			UpdatedSettings = props.UpdatedSettings,
			LayoutOrder = nextOrder(),
		}),
		ToolsPanel = e(ToolsPanel, {
			SelectionState = props.SelectionState,
			SnapToTerrain = props.SnapToTerrain,
			CarveFillTerrain = props.CarveFillTerrain,
			BakeRoads = props.BakeRoads,
			LayoutOrder = nextOrder(),
		}),
		CloseButton = e(CloseButton, {
			HandleAction = props.HandleAction,
			LayoutOrder = nextOrder(),
		}),
	})
end

return RoadHelperGui
