--!strict
local Plugin = script.Parent.Parent.Parent
local Packages = Plugin.Packages

local React = require(Packages.React)

local Colors = require("./Colors")
local Types = require("./Types")

local e = React.createElement

export type HelpContext = {
	HelpMessage: {
		Source: Instance,
		Help: React.ReactElement<any, any>,
	}?,
	SetHelpMessage: (source: Instance?, help: React.ReactElement<any, any>?) -> (),
	HaveHelp: boolean,
	SetHaveHelp: (boolean) -> (),
}

local HelpContext = React.createContext((nil :: any) :: HelpContext)

local HelpGui = {}

function HelpGui.use(): HelpContext
	return React.useContext(HelpContext)
end

function HelpGui.Provider(props: {
	CurrentSettings: Types.PluginGuiSettings,
	UpdatedSettings: () -> (),
	children: React.ReactElement<any, any>?,
})
	local helpMessage, setHelpMessage = React.useState(nil)

	local contextValue = React.useMemo(function()
		return {
			HelpMessage = helpMessage,
			SetHelpMessage = function(source, element)
				if source == nil and element == nil then
					setHelpMessage(nil)
				else
					assert(source and element, "Should not have any one of source / element")
					setHelpMessage({
						Source = source,
						Help = element,
					} :: any)
				end
			end,
			HaveHelp = props.CurrentSettings.HaveHelp,
			SetHaveHelp = function(value)
				props.CurrentSettings.HaveHelp = value
				props.UpdatedSettings()
			end,
		}
	end, {
		helpMessage,
		setHelpMessage,
		props.CurrentSettings.HaveHelp,
		props.UpdatedSettings,
	} :: { any })

	return e(HelpContext.Provider, {
		value = contextValue,
	}, props.children)
end

function HelpGui.WithHelpIcon(props: {
	Subject: React.ReactElement<any, any>,
	Help: React.ReactElement<any, any>,
	LayoutOrder: number?,
})
	local helpContext = HelpGui.use()
	local hovered, setHovered = React.useState(false)

	return e("Frame", {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = props.LayoutOrder,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 5),
		}),
		Subject = e("Frame", {
			Size = UDim2.fromScale(0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
		}, {
			Subject = props.Subject,
			Flex = e("UIFlexItem", {
				FlexMode = Enum.UIFlexMode.Grow,
			}),
		}),
		Help = helpContext.HaveHelp and e("ImageLabel", {
			Size = UDim2.fromOffset(14, 14),
			Image = "rbxassetid://10717855468",
			ImageColor3 = if hovered then Colors.ACCENT_BLUE_HOVER else Colors.TEXT_MUTED,
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			[React.Event.MouseEnter] = function(instance)
				helpContext.SetHelpMessage(instance, props.Help)
				setHovered(true)
			end,
			[React.Event.MouseLeave] = function()
				helpContext.SetHelpMessage(nil)
				setHovered(false)
			end,
		}),
	})
end

HelpGui.BasicTooltip = React.memo(function(props: {
	HelpRichText: string?,
	HelpImage: string?,
	HelpImageAspectRatio: number?,
	LayoutOrder: number?,
}): React.ReactNode
	local hasText = props.HelpRichText ~= nil
	local hasImage = props.HelpImage ~= nil

	-- Tooltip dokumentasi tenang dengan permukaan gelap & border biru-slate halus (bukan merah error)
	if hasText and not hasImage then
		return e("TextLabel", {
			Size = UDim2.fromOffset(216, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Colors.SURFACE_HEADER,
			TextColor3 = Colors.TEXT_PRIMARY,
			RichText = true,
			Text = props.HelpRichText,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.Gotham,
			TextSize = 12,
			LineHeight = 1.2,
			LayoutOrder = props.LayoutOrder,
		}, {
			Padding = e("UIPadding", {
				PaddingBottom = UDim.new(0, 9),
				PaddingTop = UDim.new(0, 9),
				PaddingLeft = UDim.new(0, 11),
				PaddingRight = UDim.new(0, 11),
			}),
			Corner = e("UICorner", {
				CornerRadius = UDim.new(0, 7),
			}),
			Stroke = e("UIStroke", {
				Color = Colors.ACCENT_BLUE,
				Thickness = 1,
				ZIndex = 2,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
		})
	end

	return e("Frame", {
		Size = UDim2.fromOffset(216, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Colors.SURFACE_HEADER,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", {
			CornerRadius = UDim.new(0, 7),
		}),
		Stroke = e("UIStroke", {
			Color = Colors.ACCENT_BLUE,
			Thickness = 1,
			ZIndex = 2,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Padding = e("UIPadding", {
			PaddingBottom = UDim.new(0, 9),
			PaddingTop = UDim.new(0, 9),
			PaddingLeft = UDim.new(0, 11),
			PaddingRight = UDim.new(0, 11),
		}),
		Layout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
		Label = hasText and e("TextLabel", {
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			TextColor3 = Colors.TEXT_PRIMARY,
			RichText = true,
			Text = props.HelpRichText,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.Gotham,
			TextSize = 12,
			LineHeight = 1.2,
			LayoutOrder = 1,
		}),
		Image = hasImage and e("ImageLabel", {
			Size = UDim2.new(1, 0, 1 / (props.HelpImageAspectRatio or 2), 0),
			SizeConstraint = Enum.SizeConstraint.RelativeXX,
			BackgroundTransparency = 1,
			Image = props.HelpImage,
			ScaleType = Enum.ScaleType.Stretch,
			LayoutOrder = 2,
		}),
	})
end)

function HelpGui.HelpDisplay(props: {
	Panelized: boolean,
})
	local helpContext = HelpGui.use()
	local frameRef = React.useRef(nil)

	local xOffset = if props.Panelized then 0.12 else 1.04
	local offset = UDim2.new(xOffset, 0, 0, 0)
	if frameRef.current and helpContext.HelpMessage then
		assert(helpContext.HelpMessage.Source:IsA("GuiObject"))
		local offsetY = helpContext.HelpMessage.Source.AbsolutePosition.Y - frameRef.current.AbsolutePosition.Y
		offset = UDim2.new(xOffset, 0, 0, offsetY)
	end

	return e("Frame", {
		Size = UDim2.fromScale(1, 0),
		BackgroundTransparency = 1,
		ZIndex = 4,
		ref = frameRef,
	}, {
		HelpContent = helpContext.HelpMessage and e("Frame", {
			Position = offset,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundTransparency = 1,
		}, {
			Content = helpContext.HelpMessage.Help,
		}),
	})
end

return HelpGui
