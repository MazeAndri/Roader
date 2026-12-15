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

local function TutorialStub(props: PluginGuiTypes.TutorialElementProps)
	return nil :: any
end

local ROADHELPER_CONFIG: PluginGuiTypes.PluginGuiConfig = {
	PluginName = "Roader",
	PendingText = "Click the end of a road segment to select that endpoint.",
	TutorialElement = TutorialStub :: any,
}

local function describeStatus(state: createRoadSession.SelectionState): string
	if state.Kind == "none" then
		return "Click the end of a road segment to select that endpoint."
	elseif (state :: any).SegmentKind == "Intersection" then
		if state.Kind == "open" then
			return "<b>Intersection exit selected.</b>"
				.. "\nDrag a cone to extend this exit; the central handles move the whole intersection."
		else
			return "<b>Connected intersection exit selected.</b>"
		end
	elseif state.Kind == "open" then
		return "<b>Open endpoint selected.</b>"
			.. "\nDrag the handles to move it, the rings to adjust its angles, or drag one of the cones to extend the road with a new segment."
	else
		return "<b>Joint selected.</b>"
			.. "\nDrag the handles to move the joint, or the rings to adjust its angles. Both segments follow."
	end
end

local function StatusPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	LayoutOrder: number?,
})
	return e(SubPanel, {
		Title = "Status",
		LayoutOrder = props.LayoutOrder,
	}, {
		Status = e("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			TextColor3 = Colors.WHITE,
			RichText = true,
			Text = describeStatus(props.SelectionState),
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.SourceSans,
			TextSize = 18,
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
			Title = "Parameters (Attributes)",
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
		Title = "Parameters (Attributes)",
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

	local chips: { [string]: any } = {
		ListLayout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 4),
		}),
	}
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

	local styleChips: { [string]: any } = {
		ListLayout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 4),
		}),
	}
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
			Subject = e("Frame", {
				Size = UDim2.new(1, 0, 0, 0),
				BorderSizePixel = 0,
				BackgroundColor3 = Colors.ACTION_BLUE,
				AutomaticSize = Enum.AutomaticSize.Y,
			}, chips),
		}),
		StyleRow = if current ~= "None"
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "\u{2022} <b>Solid</b>: standard continuous center/edge markings."
						.. "\n\u{2022} <b>Dashed</b>: dashed center & lane divider markings (works on 1-lane, 2-lane, and multi-lane roads).",
				}),
				LayoutOrder = 2,
				Subject = e("Frame", {
					Size = UDim2.new(1, 0, 0, 0),
					BorderSizePixel = 0,
					BackgroundColor3 = Colors.ACTION_BLUE,
					AutomaticSize = Enum.AutomaticSize.Y,
				}, styleChips),
			})
			else nil,
		DashLengthInput = if showDashControls
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Length of each painted dash segment in studs (panjang tiap garis putus).",
				}),
				LayoutOrder = 3,
				Subject = e(NumberInput, {
					Label = "Dash Length",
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
				LayoutOrder = 4,
				Subject = e(NumberInput, {
					Label = "Dash Gap",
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
					HelpRichText = "When checked, outer left/right edge lines also become dashed instead of solid.",
				}),
				LayoutOrder = 5,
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
	local sideChips: { [string]: any } = {
		ListLayout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 4) }),
	}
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
				Value = (state :: any).SidewalkHeight,
				ValueEntered = function(value: number): number?
					local h = math.clamp(value, 0, 8)
					props.SetSegmentAttribute("SidewalkHeight", h)
					return h
				end,
			}),
		}),
		SidewalkSideChips = if (not isIntersection and state.SidewalkWidth > 0)
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Choose which sides have raised side paths: Both, Left only, or Right only.",
				}),
				LayoutOrder = 6,
				Subject = e("Frame", {
					Size = UDim2.new(1, 0, 0, 0),
					BorderSizePixel = 0,
					BackgroundColor3 = Colors.ACTION_BLUE,
					AutomaticSize = Enum.AutomaticSize.Y,
				}, sideChips),
			})
			else nil,
		CornerRadiusInput = if isIntersection
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "The corner curve radius, controlled through the bounding box size beyond what the roads' widths require.",
				}),
				LayoutOrder = 7,
				Subject = e(NumberInput, {
					Label = "Corner Radius",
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
				LayoutOrder = 8,
				Subject = e(NumberInput, {
					Label = "Crosswalk Width",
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
	local railChips: { [string]: any } = {
		ListLayout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 4) }),
	}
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

	local propChips: { [string]: any } = {
		ListLayout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 4) }),
	}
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
		GuardrailRow = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Add metallic guardrails along the Left, Right, or Both outer edges of the road.",
			}),
			LayoutOrder = 1,
			Subject = e("Frame", {
				Size = UDim2.new(1, 0, 0, 0),
				BorderSizePixel = 0,
				BackgroundColor3 = Colors.ACTION_BLUE,
				AutomaticSize = Enum.AutomaticSize.Y,
			}, railChips),
		}),
		PropsRow = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Automatically place Street Lamps or Bollards along the outer edge of this segment.",
			}),
			LayoutOrder = 2,
			Subject = e("Frame", {
				Size = UDim2.new(1, 0, 0, 0),
				BorderSizePixel = 0,
				BackgroundColor3 = Colors.ACTION_BLUE,
				AutomaticSize = Enum.AutomaticSize.Y,
			}, propChips),
		}),
		PropSpacingInput = if (state :: any).AutoProps ~= "None"
			then e(HelpGui.WithHelpIcon, {
				Help = e(HelpGui.BasicTooltip, {
					HelpRichText = "Distance in studs between roadside props along the segment.",
				}),
				LayoutOrder = 3,
				Subject = e(NumberInput, {
					Label = "Prop Spacing",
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
				Height = 26,
				Disabled = false,
				Color = Colors.ACTION_BLUE,
				LayoutOrder = 1,
				OnClick = props.SnapToTerrain,
			})
			else nil,
		CarveBtn = e(OperationButton, {
			Text = if hasSel then "Carve & Fill Terrain" else "Carve & Fill All Terrain",
			Height = 26,
			Disabled = false,
			Color = Color3.fromRGB(48, 86, 128),
			LayoutOrder = 2,
			OnClick = function()
				props.CarveFillTerrain(not hasSel)
			end,
		}),
		BakeBtn = e(OperationButton, {
			Text = if hasSel then "Bake Selected to Model" else "Bake All Roads",
			Height = 26,
			Disabled = false,
			Color = Color3.fromRGB(28, 128, 86),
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
	-- With an endpoint selected the add handles in the viewport are the way to
	-- extend the road; the camera-add section only applies when nothing is.
	if props.SelectionState.Kind ~= "none" then
		return nil :: any
	end
	local nextOrder = createNextOrder()
	return e(SubPanel, {
		Title = "Add",
		Padding = UDim.new(0, 8),
		LayoutOrder = props.LayoutOrder,
	}, {
		Hint = e("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			TextColor3 = Colors.OFFWHITE,
			Text = "Add a segment in front of the camera:",
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.SourceSans,
			TextSize = 16,
			LayoutOrder = nextOrder(),
		}),
		AlignToWorld = e(HelpGui.WithHelpIcon, {
			Help = e(HelpGui.BasicTooltip, {
				HelpRichText = "Snap added segments to the nearest world axis instead of following the camera's heading.",
			}),
			LayoutOrder = nextOrder(),
			Subject = e(Checkbox, {
				Label = "Align to world",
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
				Padding = UDim.new(0, 4),
			}),
			StraightButton = e("Frame", {
				Size = UDim2.new(0.5, -2, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = 1,
			}, {
				Button = e(OperationButton, {
					Text = "Straight",
					Height = 28,
					Disabled = false,
					Color = Colors.ACTION_BLUE,
					OnClick = function()
						props.AddSegment("Straight")
					end,
				}),
			}),
			CurveButton = e("Frame", {
				Size = UDim2.new(0.5, -2, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = 2,
			}, {
				Button = e(OperationButton, {
					Text = "Curve",
					Height = 28,
					Disabled = false,
					Color = Colors.ACTION_BLUE,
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
				Padding = UDim.new(0, 4),
			}),
			TButton = e("Frame", {
				Size = UDim2.new(0.5, -2, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = 1,
			}, {
				Button = e(OperationButton, {
					Text = "T Junction",
					Height = 28,
					Disabled = false,
					Color = Colors.ACTION_BLUE,
					OnClick = function()
						props.AddIntersection(false)
					end,
				}),
			}),
			XButton = e("Frame", {
				Size = UDim2.new(0.5, -2, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = 2,
			}, {
				Button = e(OperationButton, {
					Text = "X Junction",
					Height = 28,
					Disabled = false,
					Color = Colors.ACTION_BLUE,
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
	return e("ImageButton", {
		BackgroundColor3 = preset.PlaceholderColor,
		BorderSizePixel = 0,
		Image = preset.Image,
		ImageColor3 = preset.ImageTint or Color3.new(1, 1, 1),
		ScaleType = Enum.ScaleType.Crop,
		AutoButtonColor = true,
		LayoutOrder = props.LayoutOrder,
		[React.Event.MouseButton1Click] = props.OnClick,
	}, {
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 6),
		}),
		Stroke = if props.Selected
			then e("UIStroke", {
				Color = Colors.ACTION_BLUE,
				Thickness = 2,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			})
			else nil,
		NameLabel = e("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -4),
			Size = UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Text = preset.Name,
			TextColor3 = Colors.WHITE,
			TextWrapped = true,
			Font = Enum.Font.SourceSansBold,
			TextSize = 14,
		}, {
			-- A UIStroke outlines the glyphs thicker and more opaque than
			-- the built-in TextStroke can
			Outline = e("UIStroke", {
				Color = Colors.BLACK,
				Thickness = 2,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
			}),
		}),
	})
end

local function PresetsPanel(props: {
	SelectionState: createRoadSession.SelectionState,
	CurrentSettings: Settings.RoadHelperSettings,
	UpdatedSettings: () -> (),
	LayoutOrder: number?,
})
	-- Shown alongside the Add section: presets only affect the add buttons
	if props.SelectionState.Kind ~= "none" then
		return nil :: any
	end
	local tiles: { [string]: any } = {
		Layout = e("UIGridLayout", {
			CellSize = UDim2.new(0.5, -3, 0, 54),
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
				-- Clicking the selected tile deselects it, going back to
				-- inheriting appearance from nearby roads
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
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 12),
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 12),
		}),
		CancelButton = e(OperationButton, {
			Text = "Close <i>Roader</i>",
			Color = Colors.DARK_RED,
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
