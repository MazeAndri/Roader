--!strict
local UserInputService = game:GetService("UserInputService")

local Plugin = script.Parent.Parent.Parent
local Packages = Plugin.Packages
local React = require(Packages.React)

local Colors = require("./Colors")
local HelpGui = require("./HelpGui")
local Types = require("./Types")

local e = React.createElement

local WINDOW_WIDTH = 288
local HEADER_HEIGHT = 36

local function createNextOrder()
	local order = 0
	return function()
		order += 1
		return order
	end
end

local function SessionTopInfoRow(props: {
	LayoutOrder: number?,
	ShowHelpToggle: boolean,
	Panelized: boolean,
	Config: Types.PluginGuiConfig,
	HandleAction: (string) -> (),
})
	local helpContext = HelpGui.use()
	local dockHovered, setDockHovered = React.useState(false)
	local helpHovered, setHelpHovered = React.useState(false)

	local helpActive = helpContext.HaveHelp
	local helpBg = if helpActive
		then (if helpHovered then Colors.ACCENT_BLUE_HOVER else Colors.ACCENT_BLUE)
		else (if helpHovered then Colors.SURFACE_BUTTON_HOVER else Colors.SURFACE_BUTTON)

	return e("Frame", {
		Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
		LayoutOrder = props.LayoutOrder,
		BackgroundColor3 = Colors.SURFACE_HEADER,
		BorderSizePixel = 0,
	}, {
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 10),
		}),
		-- Tutup sudut bawah header agar rata dengan garis divider
		BottomMask = e("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 10),
			BackgroundColor3 = Colors.SURFACE_HEADER,
			BorderSizePixel = 0,
			ZIndex = 1,
		}),
		BottomDivider = e("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = Colors.DIVIDER,
			BorderSizePixel = 0,
			ZIndex = 3,
		}),
		Row = e("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 2,
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, 8),
			}),
			ListLayout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
			}),
			PopoutPanelButton = e("ImageButton", {
				Size = UDim2.fromOffset(15, 15),
				BackgroundTransparency = 1,
				Image = if props.Panelized
					then "rbxassetid://138963813997953"
					else "rbxassetid://86290965429311",
				ImageColor3 = if dockHovered then Colors.TEXT_PRIMARY else Colors.TEXT_MUTED,
				LayoutOrder = 1,
				[React.Event.MouseButton1Click] = function()
					props.HandleAction("togglePanelized")
				end,
				[React.Event.MouseEnter] = function()
					setDockHovered(true)
				end,
				[React.Event.MouseLeave] = function()
					setDockHovered(false)
				end,
			}),
			DragGrip = not props.Panelized and e("TextLabel", {
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 20),
				BackgroundTransparency = 1,
				TextColor3 = Colors.BORDER_HOVER,
				Text = "::",
				Font = Enum.Font.GothamBold,
				TextSize = 14,
				LayoutOrder = 2,
			}),
			TitleGroup = e("Frame", {
				Size = UDim2.fromOffset(0, 24),
				BackgroundTransparency = 1,
				LayoutOrder = 3,
			}, {
				Flex = e("UIFlexItem", {
					FlexMode = Enum.UIFlexMode.Grow,
				}),
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 6),
				}),
				PluginNameLabel = e("TextLabel", {
					Size = UDim2.fromOffset(0, 22),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundTransparency = 1,
					TextColor3 = Colors.TEXT_PRIMARY,
					Text = props.Config.PluginName,
					Font = Enum.Font.GothamBold,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextSize = 15,
					LayoutOrder = 1,
				}),
				VersionPill = e("TextLabel", {
					Size = UDim2.fromOffset(0, 16),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundColor3 = Colors.SURFACE_WELL,
					BorderSizePixel = 0,
					TextColor3 = Colors.ACCENT_BLUE_HOVER,
					Text = "v1.2.0",
					Font = Enum.Font.GothamBold,
					TextSize = 10,
					LayoutOrder = 2,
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
						PaddingLeft = UDim.new(0, 5),
						PaddingRight = UDim.new(0, 5),
					}),
				}),
			}),
			HelpButton = props.ShowHelpToggle and e("TextButton", {
				Size = UDim2.fromOffset(44, 22),
				BackgroundColor3 = helpBg,
				BorderSizePixel = 0,
				TextColor3 = if helpActive then Colors.TEXT_PRIMARY else Colors.TEXT_SECONDARY,
				Text = "Help",
				Font = Enum.Font.GothamBold,
				TextSize = 11,
				AutoButtonColor = false,
				LayoutOrder = 4,
				[React.Event.MouseButton1Click] = function()
					helpContext.SetHaveHelp(not helpContext.HaveHelp)
				end,
				[React.Event.MouseEnter] = function()
					setHelpHovered(true)
				end,
				[React.Event.MouseLeave] = function()
					setHelpHovered(false)
				end,
			}, {
				Corner = e("UICorner", {
					CornerRadius = UDim.new(0, 5),
				}),
				Stroke = not helpActive and e("UIStroke", {
					Color = Colors.BORDER_INPUT,
					Thickness = 1,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}),
			}),
		}),
	})
end

local function getViewSize(): Vector2
	local camera = workspace.CurrentCamera
	if camera then
		return camera.ViewportSize
	else
		return Vector2.new(800, 600)
	end
end

-- Determines which edge to make the position relative to
local function updateWindowPosition(settings: Types.PluginGuiSettings, size: Vector2, newPositionScreenSpace: Vector2)
	local viewSize = getViewSize()
	local center = newPositionScreenSpace + size / 2
	local centerFraction = center / viewSize
	local computedAnchor = Vector2.new(math.round(centerFraction.X), math.round(centerFraction.Y))
	local cornerOfWindow = newPositionScreenSpace + size * computedAnchor
	local cornerOfScreen = viewSize * computedAnchor
	settings.WindowPosition = cornerOfWindow - cornerOfScreen
	settings.WindowAnchor = computedAnchor
end

local function getMainWindow(context: Instance): Instance?
	local check: Instance? = context
	while check do
		if check:HasTag("MainWindow") then
			return check
		end
		check = check.Parent
	end
	return nil
end

local function getMainWindowSize(context: Instance): Vector2
	local mainWindow = getMainWindow(context)
	if mainWindow and mainWindow:IsA("GuiObject") then
		return Vector2.new(mainWindow.AbsoluteSize.X, mainWindow.AbsoluteSize.Y)
	else
		warn("Something weird happened, missing main window")
		return Vector2.new(WINDOW_WIDTH, 400)
	end
end

local function createBeginDragFunction(settings: Types.PluginGuiSettings, updatedSettings: () -> ())
	return function(instance, inputObject: InputObject)
		if inputObject.UserInputState ~= Enum.UserInputState.Begin then
			return
		end

		local startMouseLocation = UserInputService:GetMouseLocation()
		local viewSize = getViewSize()
		local windowSize = getMainWindowSize(instance)

		local startWindowPositionScreenSpace =
			settings.WindowAnchor * viewSize
			+ settings.WindowPosition
			- windowSize * settings.WindowAnchor

		task.spawn(function()
			local previousDelta = Vector2.new()
			while UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
				local newMouseLocation = UserInputService:GetMouseLocation()
				local delta = newMouseLocation - startMouseLocation
				if delta ~= previousDelta then
					previousDelta = delta
					local newPositionScreenSpace = startWindowPositionScreenSpace + delta

					updateWindowPosition(settings, windowSize, newPositionScreenSpace)
					updatedSettings()
				end
				task.wait()
			end
		end)
	end
end

local function SessionView(props: {
	State: Types.PluginGuiState,
	Config: Types.PluginGuiConfig,
	ShowHeader: boolean?,
	ExtraRightPadding: number?,
	OnSizeChanged: (Vector2) -> ()?,
	children: { [string]: React.ReactNode }?,
}): React.ReactNode
	local state = props.State
	local nextOrder = createNextOrder()
	local showHeader = if props.ShowHeader ~= nil then props.ShowHeader else state.Panelized

	local childrenPlusListLayout: { [string]: React.ReactNode } = table.clone(assert(props.children))
	childrenPlusListLayout.ListLayout = e("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 7),
	})

	local rightPad = 10 + (props.ExtraRightPadding or 0)

	return e("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		[React.Change.AbsoluteSize] = function(rbx: Frame)
			if props.OnSizeChanged then
				props.OnSizeChanged(rbx.AbsoluteSize)
			end
		end,
	}, {
		ListLayout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		TopInfoRow = showHeader and e(SessionTopInfoRow, {
			LayoutOrder = nextOrder(),
			ShowHelpToggle = true,
			Panelized = true,
			Config = props.Config,
			HandleAction = state.HandleAction,
		}),
		ContentWrapper = e("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = nextOrder(),
		}, {
			Padding = e("UIPadding", {
				PaddingTop = UDim.new(0, 8),
				PaddingBottom = UDim.new(0, 10),
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, rightPad),
			}),
			Content = e("Frame", {
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
			}, childrenPlusListLayout),
		}),
	})
end

local function EmptySessionView(props: {
	State: Types.PluginGuiState,
	Config: Types.PluginGuiConfig,
})
	local state = props.State
	local beginDrag = if not state.Panelized
		then createBeginDragFunction(state.Settings, state.UpdatedSettings)
		else nil

	return e("ImageButton", {
		Image = "",
		AutoButtonColor = false,
		Size = if state.Panelized then UDim2.new(1, 0, 0, 0) else UDim2.new(0, WINDOW_WIDTH, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Colors.SURFACE_BG,
		BorderSizePixel = 0,
		[React.Event.InputBegan] = beginDrag,
	}, {
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 10),
		}),
		Stroke = e("UIStroke", {
			Color = Colors.BORDER_WINDOW,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		ListLayout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		TopInfoRow = e(SessionTopInfoRow, {
			LayoutOrder = 1,
			ShowHelpToggle = false,
			HandleAction = state.HandleAction,
			Panelized = state.Panelized,
			Config = props.Config,
		}),
		InfoLabel = e("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			TextColor3 = Colors.TEXT_SECONDARY,
			Text = props.Config.PendingText,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.Gotham,
			TextSize = 13,
			LineHeight = 1.25,
			LayoutOrder = 2,
		}, {
			Padding = e("UIPadding", {
				PaddingBottom = UDim.new(0, 14),
				PaddingTop = UDim.new(0, 12),
				PaddingLeft = UDim.new(0, 12),
				PaddingRight = UDim.new(0, 12),
			}),
		}),
	})
end

local function createBeginResizeFunction(settings: Types.PluginGuiSettings, updatedSettings: () -> ())
	return function(_instance, _x, _y)
		local startMouseLocation = UserInputService:GetMouseLocation()
		local startWindowSizeDelta = settings.WindowHeightDelta
		local startWindowPosition = settings.WindowPosition

		task.spawn(function()
			local previousDelta = Vector2.new()
			while UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
				local newMouseLocation = UserInputService:GetMouseLocation()
				local delta = newMouseLocation - startMouseLocation
				if delta ~= previousDelta then
					previousDelta = delta
					settings.WindowHeightDelta = math.min(0, startWindowSizeDelta + delta.Y)
					if settings.WindowAnchor.Y == 1 then
						settings.WindowPosition = startWindowPosition + Vector2.new(0, delta.Y)
					end
					updatedSettings()
				end
				task.wait()
			end
		end)
	end
end

local function ScrollableSessionView(props: {
	State: Types.PluginGuiState,
	Config: Types.PluginGuiConfig,
	StickyTop: React.ReactNode?,
	StickyBottom: React.ReactNode?,
	children: { [string]: React.ReactNode }?,
}): React.ReactNode
	local state = props.State
	local dragFunction = createBeginDragFunction(state.Settings, state.UpdatedSettings)
	local contentHeight, setContentHeight = React.useState(260)
	local stickyTopHeight, setStickyTopHeight = React.useState(0)
	local stickyBottomHeight, setStickyBottomHeight = React.useState(0)
	local viewportHeight, setViewportHeight = React.useState(getViewSize().Y)
	local gripHovered, setGripHovered = React.useState(false)

	React.useEffect(function()
		local camCn: RBXScriptConnection? = nil
		local function bindCamera()
			if camCn then
				camCn:Disconnect()
				camCn = nil
			end
			local cam = workspace.CurrentCamera
			if cam then
				setViewportHeight(cam.ViewportSize.Y)
				camCn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
					setViewportHeight(cam.ViewportSize.Y)
				end)
			end
		end
		bindCamera()
		local wsCn = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamera)
		return function()
			wsCn:Disconnect()
			if camCn then
				camCn:Disconnect()
			end
		end
	end, {})

	-- Batasi tinggi floating panel agar selalu masuk viewport laptop (768p+) tanpa memotong header/tab/footer
	local topMargin = math.max(28, math.abs(state.Settings.WindowPosition.Y) + 20)
	local maxAllowedHeight = math.max(240, viewportHeight - topMargin)
	local effTopH = if props.StickyTop then stickyTopHeight else 0
	local effBottomH = if props.StickyBottom then stickyBottomHeight else 0
	local currentDisplaySize = HEADER_HEIGHT + effTopH + contentHeight + effBottomH + 2
	local desiredHeight = math.max(220, currentDisplaySize + state.Settings.WindowHeightDelta)
	local finalHeight = math.min(desiredHeight, maxAllowedHeight)
	local needsScroll = currentDisplaySize > finalHeight + 2

	return e("ImageButton", {
		Size = UDim2.new(1, 0, 0, finalHeight),
		BackgroundTransparency = 0,
		BackgroundColor3 = Colors.SURFACE_BG,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Image = "",
		[React.Event.InputBegan] = dragFunction,
	}, {
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 10),
		}),
		Stroke = e("UIStroke", {
			Color = Colors.BORDER_WINDOW,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		OrderedLayer = e("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
		}, {
			ListLayout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Header = e(SessionTopInfoRow, {
				LayoutOrder = 1,
				ShowHelpToggle = not state.Panelized,
				HandleAction = state.HandleAction,
				Panelized = state.Panelized,
				Config = props.Config,
			}),
			StickyTopWrap = if props.StickyTop
				then e("Frame", {
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					LayoutOrder = 2,
					[React.Change.AbsoluteSize] = function(rbx: Frame)
						if math.abs(rbx.AbsoluteSize.Y - stickyTopHeight) > 0.5 then
							setStickyTopHeight(rbx.AbsoluteSize.Y)
						end
					end,
				}, {
					Inner = props.StickyTop,
				})
				else nil,
			Scroll = e("ScrollingFrame", {
				Size = UDim2.new(1, 0, 0, 0),
				CanvasSize = UDim2.fromScale(1, 0),
				BorderSizePixel = 0,
				BackgroundTransparency = 1,
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				ScrollBarThickness = if needsScroll then 4 else 0,
				ScrollBarImageColor3 = Colors.BORDER_HOVER,
				ScrollBarImageTransparency = 0.2,
				LayoutOrder = 3,
			}, {
				Flex = e("UIFlexItem", {
					FlexMode = Enum.UIFlexMode.Grow,
				}),
				Content = e(SessionView, {
					Config = props.Config,
					State = state,
					ShowHeader = false,
					ExtraRightPadding = if needsScroll then 5 else 0,
					OnSizeChanged = function(newSize: Vector2)
						if math.abs(newSize.Y - contentHeight) > 0.5 then
							setContentHeight(newSize.Y)
						end
					end,
				}, props.children),
			}),
			StickyBottomWrap = if props.StickyBottom
				then e("Frame", {
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					LayoutOrder = 4,
					[React.Change.AbsoluteSize] = function(rbx: Frame)
						if math.abs(rbx.AbsoluteSize.Y - stickyBottomHeight) > 0.5 then
							setStickyBottomHeight(rbx.AbsoluteSize.Y)
						end
					end,
				}, {
					Inner = props.StickyBottom,
				})
				else nil,
		}),
		ResizeWidget = e("TextButton", {
			Size = UDim2.fromOffset(42, 10),
			Position = UDim2.new(0.5, 0, 1, -2),
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			Text = "",
			BackgroundColor3 = if gripHovered then Colors.SURFACE_CARD_HOVER else Colors.SURFACE_HEADER,
			AutoButtonColor = false,
			ZIndex = 3,
			[React.Event.MouseButton1Down] = createBeginResizeFunction(
				state.Settings,
				state.UpdatedSettings
			),
			[React.Event.MouseEnter] = function()
				setGripHovered(true)
			end,
			[React.Event.MouseLeave] = function()
				setGripHovered(false)
			end,
		}, {
			Corner = e("UICorner", {
				CornerRadius = UDim.new(0, 5),
			}),
			Stroke = e("UIStroke", {
				Color = Colors.BORDER_WINDOW,
				Thickness = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Bar = e("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.new(0, 18, 0, 2),
				Position = UDim2.fromScale(0.5, 0.5),
				BackgroundColor3 = if gripHovered then Colors.TEXT_PRIMARY else Colors.TEXT_MUTED,
				BorderSizePixel = 0,
			}, {
				Corner = e("UICorner", {
					CornerRadius = UDim.new(1, 0),
				}),
			}),
		}),
	})
end

local function MainGuiViewport(props: {
	State: Types.PluginGuiState,
	Config: Types.PluginGuiConfig,
	StickyTop: React.ReactNode?,
	StickyBottom: React.ReactNode?,
	children: { [string]: React.ReactNode }?,
})
	local state = props.State
	local settings = state.Settings
	local showTutorial = not settings.DoneTutorial and settings.HaveHelp

	return e("Frame", {
		Size = UDim2.fromOffset(WINDOW_WIDTH, 0),
		Position = UDim2.new(
			settings.WindowAnchor.X, settings.WindowPosition.X,
			settings.WindowAnchor.Y, settings.WindowPosition.Y
		),
		AnchorPoint = settings.WindowAnchor,
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		[React.Tag] = "MainWindow",
	}, {
		Content = if state.Mode == "active"
			then e(ScrollableSessionView, {
				Config = props.Config,
				State = state,
				StickyTop = props.StickyTop,
				StickyBottom = props.StickyBottom,
			}, props.children)
			else e(EmptySessionView, {
				Config = props.Config,
				State = state,
			}),
		ActualTutorialGui = showTutorial and props.Config.TutorialElement and e(props.Config.TutorialElement, {
			ClickedDone = function()
				state.Settings.DoneTutorial = true
				state.UpdatedSettings()
			end,
		}),
		HelpDisplay = e(HelpGui.HelpDisplay, {
			Panelized = false,
		}),
	})
end

local function InactiveView(props: {
	OnActivate: () -> (),
	PluginName: string,
})
	local hovered, setHovered = React.useState(false)
	return e("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Colors.SURFACE_BG,
		BorderSizePixel = 0,
	}, {
		CenteredContent = e("Frame", {
			Size = UDim2.fromOffset(220, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			BackgroundTransparency = 1,
		}, {
			ListLayout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Vertical,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 10),
			}),
			Content = e("TextButton", {
				LayoutOrder = 1,
				AutomaticSize = Enum.AutomaticSize.XY,
				TextColor3 = Colors.TEXT_PRIMARY,
				BackgroundColor3 = if hovered then Colors.ACCENT_BLUE_HOVER else Colors.ACCENT_BLUE,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Text = "Activate " .. props.PluginName,
				Font = Enum.Font.GothamBold,
				TextSize = 15,
				[React.Event.MouseButton1Click] = props.OnActivate,
				[React.Event.MouseEnter] = function()
					setHovered(true)
				end,
				[React.Event.MouseLeave] = function()
					setHovered(false)
				end,
			}, {
				Corner = e("UICorner", {
					CornerRadius = UDim.new(0, 8),
				}),
				Padding = e("UIPadding", {
					PaddingBottom = UDim.new(0, 10),
					PaddingTop = UDim.new(0, 10),
					PaddingLeft = UDim.new(0, 18),
					PaddingRight = UDim.new(0, 18),
				}),
			}),
		}),
	})
end

local function MainGuiPanelized(props: {
	State: Types.PluginGuiState,
	Config: Types.PluginGuiConfig,
	StickyTop: React.ReactNode?,
	StickyBottom: React.ReactNode?,
	children: { [string]: React.ReactNode }?,
}): React.ReactNode
	local state = props.State
	if state.Mode == "inactive" then
		return e(InactiveView, {
			OnActivate = function()
				state.HandleAction("reset")
			end,
			PluginName = props.Config.PluginName,
		})
	elseif state.Mode ~= "active" then
		return e("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Colors.SURFACE_BG,
			BorderSizePixel = 0,
		}, {
			Content = e(EmptySessionView, {
				Config = props.Config,
				State = state,
			}),
			HelpDisplay = e(HelpGui.HelpDisplay, {
				Panelized = true,
			}),
		})
	else
		return e("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Colors.SURFACE_BG,
			BorderSizePixel = 0,
		}, {
			LayoutLayer = e("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
			}, {
				ListLayout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Header = e(SessionTopInfoRow, {
					LayoutOrder = 1,
					ShowHelpToggle = true,
					Panelized = true,
					Config = props.Config,
					HandleAction = state.HandleAction,
				}),
				StickyTopWrap = if props.StickyTop
					then e("Frame", {
						Size = UDim2.new(1, 0, 0, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundTransparency = 1,
						LayoutOrder = 2,
					}, {
						Inner = props.StickyTop,
					})
					else nil,
				Scroll = e("ScrollingFrame", {
					Size = UDim2.new(1, 0, 0, 0),
					CanvasSize = UDim2.fromScale(1, 0),
					BorderSizePixel = 0,
					BackgroundTransparency = 1,
					AutomaticCanvasSize = Enum.AutomaticSize.Y,
					ScrollingDirection = Enum.ScrollingDirection.Y,
					ScrollBarThickness = 4,
					ScrollBarImageColor3 = Colors.BORDER_HOVER,
					ScrollBarImageTransparency = 0.25,
					LayoutOrder = 3,
				}, {
					Flex = e("UIFlexItem", {
						FlexMode = Enum.UIFlexMode.Grow,
					}),
					Content = e(SessionView, {
						Config = props.Config,
						State = state,
						ShowHeader = false,
					}, props.children),
				}),
				StickyBottomWrap = if props.StickyBottom
					then e("Frame", {
						Size = UDim2.new(1, 0, 0, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundTransparency = 1,
						LayoutOrder = 4,
					}, {
						Inner = props.StickyBottom,
					})
					else nil,
			}),
			HelpDisplay = e(HelpGui.HelpDisplay, {
				Panelized = true,
			}),
		})
	end
end

local function PluginGui(props: {
	State: Types.PluginGuiState,
	Config: Types.PluginGuiConfig,
	StickyTop: React.ReactNode?,
	StickyBottom: React.ReactNode?,
	children: { [string]: React.ReactNode }?,
})
	local state = props.State
	return e(HelpGui.Provider, {
		CurrentSettings = state.Settings,
		UpdatedSettings = state.UpdatedSettings,
	}, {
		Viewport = e(state.Panelized and MainGuiPanelized or MainGuiViewport, {
			Config = props.Config,
			State = state,
			StickyTop = props.StickyTop,
			StickyBottom = props.StickyBottom,
		}, props.children),
	})
end

return PluginGui
