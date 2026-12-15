--!strict
local TextService = game:GetService("TextService")

local Plugin = script.Parent.Parent.Parent
local Packages = Plugin.Packages

local React = require(Packages.React)
local e = React.createElement

local Colors = require("./Colors")

-- Parser ekspresi aritmatika murni Luau (+, -, *, /, %, ^, tanda kurung) sebagai pengganti
-- aman tanpa eksekusi string dinamis agar lolos scanner keamanan Roblox Creator Store.
local function evaluateMathExpression(expr: string): number?
	local len = #expr
	local pos = 1

	local function skipSpaces()
		while pos <= len do
			local b = string.byte(expr, pos)
			if b == 32 or b == 9 or b == 10 or b == 13 then
				pos += 1
			else
				break
			end
		end
	end

	local parseAddSub: () -> number?

	local function parsePrimary(): number?
		skipSpaces()
		if pos > len then
			return nil
		end
		local ch = string.sub(expr, pos, pos)
		if ch == "(" then
			pos += 1
			local val = parseAddSub()
			skipSpaces()
			if not val or pos > len or string.sub(expr, pos, pos) ~= ")" then
				return nil
			end
			pos += 1
			return val
		end
		local tail = string.sub(expr, pos)
		local numStr = string.match(tail, "^%d+%.%d*[eE][%+%-]?%d+")
			or string.match(tail, "^%d*%.?%d+[eE][%+%-]?%d+")
			or string.match(tail, "^%d+%.%d*")
			or string.match(tail, "^%.%d+")
			or string.match(tail, "^%d+")
		if not numStr then
			return nil
		end
		pos += #numStr
		return tonumber(numStr)
	end

	local parseUnary: () -> number?

	local function parsePower(): number?
		local base = parsePrimary()
		if not base then
			return nil
		end
		skipSpaces()
		if pos <= len and string.sub(expr, pos, pos) == "^" then
			pos += 1
			local exp = parseUnary()
			if not exp then
				return nil
			end
			return base ^ exp
		end
		return base
	end

	parseUnary = function(): number?
		skipSpaces()
		if pos > len then
			return nil
		end
		local ch = string.sub(expr, pos, pos)
		if ch == "+" then
			pos += 1
			return parseUnary()
		elseif ch == "-" then
			pos += 1
			local val = parseUnary()
			return if val then -val else nil
		end
		return parsePower()
	end

	local function parseMulDiv(): number?
		local left = parseUnary()
		if not left then
			return nil
		end
		while true do
			skipSpaces()
			if pos > len then
				break
			end
			local ch = string.sub(expr, pos, pos)
			if ch == "*" or ch == "/" or ch == "%" then
				pos += 1
				local right = parseUnary()
				if not right then
					return nil
				end
				if ch == "*" then
					left = left * right
				elseif ch == "/" then
					left = left / right
				else
					left = left % right
				end
			else
				break
			end
		end
		return left
	end

	parseAddSub = function(): number?
		local left = parseMulDiv()
		if not left then
			return nil
		end
		while true do
			skipSpaces()
			if pos > len then
				break
			end
			local ch = string.sub(expr, pos, pos)
			if ch == "+" or ch == "-" then
				pos += 1
				local right = parseMulDiv()
				if not right then
					return nil
				end
				if ch == "+" then
					left = left + right
				else
					left = left - right
				end
			else
				break
			end
		end
		return left
	end

	local result = parseAddSub()
	skipSpaces()
	if not result or pos <= len then
		return nil
	end
	return result
end

local function InterpretValue(input: string): number?
	local trimmed = string.match(input, "^%s*(.-)%s*$") or ""
	if trimmed == "" then
		return nil
	end
	-- Implicit divide by 360 (mis. "/4" -> 90)
	if string.sub(trimmed, 1, 1) == "/" then
		trimmed = "360" .. trimmed
	end
	local result = tonumber(trimmed) or evaluateMathExpression(trimmed)
	-- Tolak NaN dan tak hingga (mis. 0/0 atau 1/0) agar atribut geometri tidak korup
	if result and result == result and math.abs(result) < math.huge then
		return result
	end
	return nil
end

local LABEL_COLUMN_WIDTH = 110

local function NumberInput(props: {
	Label: string?,
	Value: number,
	Unit: string?,
	ValueEntered: (number) -> number?,
	LayoutOrder: number?,
	ChipColor: Color3?,
	Grow: boolean?,
})
	local hasFocus, setHasFocus = React.useState(false)
	local hovered, setHovered = React.useState(false)

	local unitText = if props.Unit then props.Unit else ""
	local displayText = if unitText ~= ""
		then string.format('<b>%g</b><font size="11" color="#7E899E"> %s</font>', props.Value, unitText)
		else string.format("<b>%g</b>", props.Value)

	local textBoxRef = React.useRef(nil)
	local numberPartLength = TextService:GetTextSize(
		string.format("%g", props.Value),
		14,
		Enum.Font.RobotoMono,
		Vector2.new(1000, 1000)
	).X
	local unitPartLength = TextService:GetTextSize(
		if unitText ~= "" then " " .. unitText else "",
		11,
		Enum.Font.RobotoMono,
		Vector2.new(1000, 1000)
	).X
	local displayTextSize = numberPartLength + unitPartLength
	local textFitsAtNormalSize = not textBoxRef.current
		or textBoxRef.current.AbsoluteSize.X >= displayTextSize + 10

	local onFocusLost = React.useCallback(function(object: TextBox, _enterPressed: boolean)
		local newValue = InterpretValue(object.Text)
		if newValue then
			newValue = props.ValueEntered(newValue)
			if newValue == props.Value then
				object.Text = displayText
			end
		else
			object.Text = displayText
		end
		setHasFocus(false)
	end, { props.ValueEntered, displayText } :: { any })

	local onFocused = React.useCallback(function(object: TextBox)
		-- Saat fokus, tampilkan angka polos agar langsung mudah diketik/diedit
		object.Text = string.format("%g", props.Value)
		setHasFocus(true)
	end, { props.Value } :: { any })

	local borderColor = if hasFocus
		then Colors.ACCENT_BLUE
		elseif hovered then Colors.BORDER_HOVER
		else Colors.BORDER_INPUT

	local shownText = if hasFocus
		then string.format("%g", props.Value)
		elseif textFitsAtNormalSize then displayText
		else " " .. displayText

	return e("Frame", {
		Size = if props.Grow then UDim2.new() else UDim2.new(1, 0, 0, 26),
		AutomaticSize = if props.Grow then Enum.AutomaticSize.Y else Enum.AutomaticSize.None,
		BackgroundTransparency = 1,
		LayoutOrder = props.LayoutOrder,
	}, {
		ListLayout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
		Flex = props.Grow and e("UIFlexItem", {
			FlexMode = Enum.UIFlexMode.Grow,
		}),
		Label = props.Label and e("TextLabel", {
			Text = props.Label,
			TextColor3 = if hasFocus then Colors.TEXT_PRIMARY else Colors.TEXT_SECONDARY,
			BackgroundTransparency = 1,
			-- Lebar kolom label seragam agar seluruh kotak input sejajar lurus seperti inspector pro
			Size = if props.Grow then UDim2.new(0, 0, 0, 26) else UDim2.new(0, LABEL_COLUMN_WIDTH, 0, 26),
			AutomaticSize = if props.Grow then Enum.AutomaticSize.X else Enum.AutomaticSize.None,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Font = Enum.Font.GothamMedium,
			TextSize = 12,
			LayoutOrder = 1,
		}),
		TextBox = e("TextBox", {
			Text = shownText,
			TextColor3 = Colors.TEXT_PRIMARY,
			RichText = not hasFocus,
			ClearTextOnFocus = false,
			BackgroundColor3 = Colors.SURFACE_WELL,
			BorderSizePixel = 0,
			Size = UDim2.new(0, 0, 0, 26),
			Font = Enum.Font.RobotoMono,
			TextScaled = not textFitsAtNormalSize,
			TextSize = 14,
			LayoutOrder = 2,
			[React.Event.Focused] = onFocused,
			[React.Event.FocusLost] = onFocusLost :: any,
			[React.Event.MouseEnter] = function()
				setHovered(true)
			end,
			[React.Event.MouseLeave] = function()
				setHovered(false)
			end,
			ref = textBoxRef,
		}, {
			Corner = e("UICorner", {
				CornerRadius = UDim.new(0, 5),
			}),
			Flex = e("UIFlexItem", {
				FlexMode = Enum.UIFlexMode.Grow,
			}),
			Border = e("UIStroke", {
				Color = borderColor,
				Thickness = if hasFocus then 1.5 else 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			ChipColor = props.ChipColor and not hasFocus and e("CanvasGroup", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
			}, {
				ChipFrame = e("Frame", {
					Size = UDim2.new(0, 2, 1, 0),
					BackgroundColor3 = props.ChipColor,
					BorderSizePixel = 0,
				}),
				Corner = e("UICorner", {
					CornerRadius = UDim.new(0, 5),
				}),
			}),
		}),
	})
end

return NumberInput
