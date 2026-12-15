--!strict
-- RoaderUI.luau
-- Floating draggable UI panel untuk plugin Roader di CoreGui.
-- Desain orisinal Dark Slate modern dengan 2 mode (Idle/Add & Endpoint Selected):
-- - Mode Add: Align to World, 4 tombol (Straight/Curve/T Junction/X Junction), 1 Preset dasar (Pebble Path), & Network Tools.
-- - Mode Endpoint Selected: Parameters (Direction/Grade/Bank — TANPA Have skirt & Detail Level),
--   Lane Markings (None/Parts/Textured), Sizing lengkap (Lanes, Lane Width, Road Thickness ke bawah,
--   Side Path Width, Side Path Height, Side Path Side), Roadside (Guardrail & Auto Props), dan Terrain/Bake actions.

local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")

local RoadMath = require(script.Parent.RoadMath)
local RoadNetwork = require(script.Parent.RoadNetwork)
local RoadPresets = require(script.Parent.RoadPresets)

export type UICallbacks = {
	OnAddRoad: (kind: string, presetId: string, alignToWorld: boolean) -> (),
	OnSetAngles: (yaw: number, grade: number, bank: number) -> (),
	OnSetAttribute: (key: string, value: any) -> (),
	OnSnapTerrain: () -> (),
	OnCarveFillSelected: () -> (),
	OnCarveFillAll: () -> (),
	OnBakeSelected: () -> (),
	OnBakeAll: () -> (),
	OnDeleteSelected: () -> (),
	OnDeselect: () -> (),
	OnClose: () -> (),
}

export type RoaderUI = {
	SetSelectedEndpoint: (self: RoaderUI, ep: RoadNetwork.EndpointRef?) -> (),
	SetStatusMessage: (self: RoaderUI, msg: string) -> (),
	SetVisible: (self: RoaderUI, visible: boolean) -> (),
	IsPointOverUI: (self: RoaderUI, x: number, y: number) -> boolean,
	Destroy: (self: RoaderUI) -> (),
}

local RoaderUI = {}
RoaderUI.__index = RoaderUI

-- Palet warna modern orisinal Roader (Dark Slate + Steel Blue + Emerald + Soft Crimson)
local THEME = {
	Bg = Color3.fromRGB(20, 24, 33),
	Header = Color3.fromRGB(27, 33, 46),
	Card = Color3.fromRGB(26, 31, 42),
	Input = Color3.fromRGB(16, 19, 27),
	Border = Color3.fromRGB(46, 55, 74),
	Text = Color3.fromRGB(235, 240, 248),
	Muted = Color3.fromRGB(148, 160, 182),
	Accent = Color3.fromRGB(59, 130, 246),
	AccentDark = Color3.fromRGB(37, 99, 235),
	Green = Color3.fromRGB(16, 185, 129),
	Danger = Color3.fromRGB(185, 48, 56),
	BtnIdle = Color3.fromRGB(35, 42, 58),
}

local function addCorner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function addStroke(parent: Instance, color: Color3?, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color or THEME.Border
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function makeSectionCard(parent: Instance, title: string, order: number): Frame
	local card = Instance.new("Frame")
	card.Name = "Section_" .. title
	card.LayoutOrder = order
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = THEME.Card
	card.BorderSizePixel = 0
	card.Parent = parent
	addCorner(card, 7)
	addStroke(card, THEME.Border, 1)

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 7)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = card

	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 6)
	list.Parent = card

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Title"
	lbl.LayoutOrder = 0
	lbl.Size = UDim2.new(1, 0, 0, 15)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	lbl.TextColor3 = THEME.Muted
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = string.upper(title)
	lbl.Parent = card

	return card
end

local function makeActionButton(parent: Instance, text: string, bg: Color3, height: number, order: number, onClick: () -> ()): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = "Btn_" .. text
	btn.LayoutOrder = order
	btn.Size = UDim2.new(1, 0, 0, height)
	btn.BackgroundColor3 = bg
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamSemibold
	btn.TextSize = 12
	btn.TextColor3 = THEME.Text
	btn.Text = text
	btn.AutoButtonColor = true
	btn.Parent = parent
	addCorner(btn, 6)
	btn.Activated:Connect(onClick)
	return btn
end

-- Membuat baris angka berlabel dengan tombol step - / TextBox / + agar cepat di-fine tune!
local function makeNumberRow(
	parent: Instance,
	label: string,
	suffix: string,
	step: number,
	minV: number,
	maxV: number,
	order: number,
	onCommit: (number) -> ()
): (TextBox, (number) -> ())
	local row = Instance.new("Frame")
	row.Name = "Row_" .. label
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 26)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.48, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 12
	lbl.TextColor3 = THEME.Text
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = label
	lbl.Parent = row

	local ctrl = Instance.new("Frame")
	ctrl.Size = UDim2.new(0.52, 0, 1, 0)
	ctrl.Position = UDim2.new(0.48, 0, 0, 0)
	ctrl.BackgroundColor3 = THEME.Input
	ctrl.BorderSizePixel = 0
	ctrl.Parent = row
	addCorner(ctrl, 5)
	addStroke(ctrl, THEME.Border, 1)

	local currentVal = 0

	local minusBtn = Instance.new("TextButton")
	minusBtn.Size = UDim2.new(0, 24, 1, 0)
	minusBtn.BackgroundTransparency = 1
	minusBtn.Font = Enum.Font.GothamBold
	minusBtn.TextSize = 14
	minusBtn.TextColor3 = THEME.Muted
	minusBtn.Text = "-"
	minusBtn.Parent = ctrl

	local plusBtn = Instance.new("TextButton")
	plusBtn.Size = UDim2.new(0, 24, 1, 0)
	plusBtn.Position = UDim2.new(1, -24, 0, 0)
	plusBtn.BackgroundTransparency = 1
	plusBtn.Font = Enum.Font.GothamBold
	plusBtn.TextSize = 14
	plusBtn.TextColor3 = THEME.Muted
	plusBtn.Text = "+"
	plusBtn.Parent = ctrl

	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, -48, 1, 0)
	box.Position = UDim2.new(0, 24, 0, 0)
	box.BackgroundTransparency = 1
	box.Font = Enum.Font.GothamSemibold
	box.TextSize = 12
	box.TextColor3 = THEME.Text
	box.ClearTextOnFocus = false
	box.Text = "0" .. suffix
	box.Parent = ctrl

	local function setDisplay(v: number)
		currentVal = math.clamp(v, minV, maxV)
		box.Text = tostring(RoadMath.Round(currentVal, 2)) .. suffix
	end

	local function commit(v: number)
		local clamped = RoadMath.Round(math.clamp(v, minV, maxV), 2)
		setDisplay(clamped)
		onCommit(clamped)
	end

	minusBtn.Activated:Connect(function()
		commit(currentVal - step)
	end)
	plusBtn.Activated:Connect(function()
		commit(currentVal + step)
	end)
	box.FocusLost:Connect(function()
		local cleaned = string.gsub(box.Text, "[^%d%.%-]", "")
		local parsed = tonumber(cleaned)
		if parsed then
			commit(parsed)
		else
			setDisplay(currentVal)
		end
	end)

	return box, setDisplay
end

-- Membuat bar tombol segmented (mis. None | Parts | Textured).
local function makeSegmentedRow(
	parent: Instance,
	label: string?,
	options: { { id: string, text: string } },
	order: number,
	onPick: (string) -> ()
): (string) -> ()
	local wrap = Instance.new("Frame")
	wrap.Name = "Seg_" .. (label or "Options")
	wrap.LayoutOrder = order
	wrap.Size = UDim2.new(1, 0, 0, if label then 44 else 26)
	wrap.BackgroundTransparency = 1
	wrap.Parent = parent

	if label then
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, 0, 0, 15)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamMedium
		lbl.TextSize = 11
		lbl.TextColor3 = THEME.Muted
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = label
		lbl.Parent = wrap
	end

	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(1, 0, 0, 26)
	bar.Position = UDim2.new(0, 0, 0, if label then 18 else 0)
	bar.BackgroundColor3 = THEME.Input
	bar.BorderSizePixel = 0
	bar.Parent = wrap
	addCorner(bar, 6)
	addStroke(bar, THEME.Border, 1)

	local hlist = Instance.new("UIListLayout")
	hlist.FillDirection = Enum.FillDirection.Horizontal
	hlist.SortOrder = Enum.SortOrder.LayoutOrder
	hlist.Padding = UDim.new(0, 2)
	hlist.Parent = bar

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 2)
	pad.PaddingBottom = UDim.new(0, 2)
	pad.PaddingLeft = UDim.new(0, 2)
	pad.PaddingRight = UDim.new(0, 2)
	pad.Parent = bar

	local buttons: { [string]: TextButton } = {}
	local n = #options
	for idx, opt in ipairs(options) do
		local b = Instance.new("TextButton")
		b.Name = "Opt_" .. opt.id
		b.LayoutOrder = idx
		b.Size = UDim2.new(1 / n, -2, 1, 0)
		b.BackgroundColor3 = THEME.BtnIdle
		b.BorderSizePixel = 0
		b.Font = Enum.Font.GothamSemibold
		b.TextSize = 11
		b.TextColor3 = THEME.Text
		b.Text = opt.text
		b.Parent = bar
		addCorner(b, 4)
		buttons[opt.id] = b

		b.Activated:Connect(function()
			onPick(opt.id)
		end)
	end

	local function setActive(activeId: string)
		for id, b in pairs(buttons) do
			if id == activeId then
				b.BackgroundColor3 = THEME.Accent
				b.TextColor3 = Color3.fromRGB(255, 255, 255)
			else
				b.BackgroundColor3 = THEME.Input
				b.TextColor3 = THEME.Muted
			end
		end
	end

	return setActive
end

function RoaderUI.new(callbacks: UICallbacks): RoaderUI
	local self = setmetatable({}, RoaderUI) :: any
	self._callbacks = callbacks
	self._selectedPreset = "PebblePath"
	self._alignToWorld = true
	self._showHelp = true
	self._currentEp = nil :: RoadNetwork.EndpointRef?
	self._connections = {} :: { RBXScriptConnection }

	local old = CoreGui:FindFirstChild("Roader_PluginGui")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "Roader_PluginGui"
	gui.Archivable = false
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 40
	gui.Parent = CoreGui
	self._gui = gui

	-- Frame utama mengambang & bisa digeser (draggable)
	local panel = Instance.new("Frame")
	panel.Name = "MainPanel"
	panel.Size = UDim2.new(0, 276, 0, 520)
	panel.Position = UDim2.new(0, 26, 0, 74)
	panel.BackgroundColor3 = THEME.Bg
	panel.BorderSizePixel = 0
	panel.Active = true
	panel.Parent = gui
	addCorner(panel, 10)
	addStroke(panel, THEME.Border, 1.5)
	self._panel = panel

	-- Header bar (area drag + judul + tombol Help)
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 38)
	header.BackgroundColor3 = THEME.Header
	header.BorderSizePixel = 0
	header.Active = true
	header.Parent = panel
	addCorner(header, 10)

	local headerMask = Instance.new("Frame")
	headerMask.Size = UDim2.new(1, 0, 0, 10)
	headerMask.Position = UDim2.new(0, 0, 1, -10)
	headerMask.BackgroundColor3 = THEME.Header
	headerMask.BorderSizePixel = 0
	headerMask.Parent = header

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, -90, 1, 0)
	titleLbl.Position = UDim2.new(0, 12, 0, 0)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.GothamBlack
	titleLbl.TextSize = 15
	titleLbl.TextColor3 = THEME.Text
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.Text = "ROADER  v1.1"
	titleLbl.Parent = header

	local helpBtn = Instance.new("TextButton")
	helpBtn.Size = UDim2.new(0, 72, 0, 22)
	helpBtn.Position = UDim2.new(1, -80, 0.5, -11)
	helpBtn.BackgroundColor3 = THEME.AccentDark
	helpBtn.BorderSizePixel = 0
	helpBtn.Font = Enum.Font.GothamSemibold
	helpBtn.TextSize = 11
	helpBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	helpBtn.Text = "Hide Help"
	helpBtn.Parent = header
	addCorner(helpBtn, 5)

	-- Drag panel via Header
	local dragging = false
	local dragStart = Vector2.zero
	local startPos = panel.Position
	table.insert(self._connections, header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			startPos = panel.Position
		end
	end))
	table.insert(self._connections, UserInputService.InputChanged:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStart
			panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end))
	table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
		end
	end))

	-- Area konten utama yang bisa di-scroll rapi
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "BodyScroll"
	scroll.Size = UDim2.new(1, -12, 1, -86)
	scroll.Position = UDim2.new(0, 6, 0, 44)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = THEME.Border
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = panel

	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingLeft = UDim.new(0, 4)
	scrollPad.PaddingRight = UDim.new(0, 6)
	scrollPad.PaddingBottom = UDim.new(0, 8)
	scrollPad.Parent = scroll

	local scrollList = Instance.new("UIListLayout")
	scrollList.SortOrder = Enum.SortOrder.LayoutOrder
	scrollList.Padding = UDim.new(0, 8)
	scrollList.Parent = scroll

	-- Status Card (selalu di paling atas)
	local statusCard = makeSectionCard(scroll, "Status", 1)
	local statusLbl = Instance.new("TextLabel")
	statusLbl.Name = "StatusText"
	statusLbl.LayoutOrder = 1
	statusLbl.Size = UDim2.new(1, 0, 0, 0)
	statusLbl.AutomaticSize = Enum.AutomaticSize.Y
	statusLbl.BackgroundTransparency = 1
	statusLbl.Font = Enum.Font.Gotham
	statusLbl.TextSize = 11
	statusLbl.TextWrapped = true
	statusLbl.TextXAlignment = Enum.TextXAlignment.Left
	statusLbl.TextYAlignment = Enum.TextYAlignment.Top
	statusLbl.LineHeight = 1.1
	statusLbl.TextColor3 = THEME.Text
	statusLbl.Text = "Click or drag any node ball freely like a Part, or add a new road segment below."
	statusLbl.Parent = statusCard
	self._statusLbl = statusLbl
	self._statusCard = statusCard

	helpBtn.Activated:Connect(function()
		self._showHelp = not self._showHelp
		statusCard.Visible = self._showHelp
		helpBtn.Text = if self._showHelp then "Hide Help" else "Show Help"
	end)

	-- =========================================================================
	-- MODE A: IDLE / ADD SEGMENT (Mirip alur Foto #1)
	-- =========================================================================
	local idleWrap = Instance.new("Frame")
	idleWrap.Name = "IdleContainer"
	idleWrap.LayoutOrder = 2
	idleWrap.Size = UDim2.new(1, 0, 0, 0)
	idleWrap.AutomaticSize = Enum.AutomaticSize.Y
	idleWrap.BackgroundTransparency = 1
	idleWrap.Parent = scroll
	self._idleWrap = idleWrap

	local idleList = Instance.new("UIListLayout")
	idleList.SortOrder = Enum.SortOrder.LayoutOrder
	idleList.Padding = UDim.new(0, 8)
	idleList.Parent = idleWrap

	-- Card Add Segment
	local addCard = makeSectionCard(idleWrap, "Add Segment", 1)

	-- Checkbox Align to World
	local alignRow = Instance.new("Frame")
	alignRow.LayoutOrder = 1
	alignRow.Size = UDim2.new(1, 0, 0, 22)
	alignRow.BackgroundTransparency = 1
	alignRow.Parent = addCard

	local alignLbl = Instance.new("TextLabel")
	alignLbl.Size = UDim2.new(1, -28, 1, 0)
	alignLbl.BackgroundTransparency = 1
	alignLbl.Font = Enum.Font.GothamMedium
	alignLbl.TextSize = 12
	alignLbl.TextColor3 = THEME.Text
	alignLbl.TextXAlignment = Enum.TextXAlignment.Left
	alignLbl.Text = "Align to World Grid"
	alignLbl.Parent = alignRow

	local alignCheck = Instance.new("TextButton")
	alignCheck.Size = UDim2.new(0, 22, 0, 22)
	alignCheck.Position = UDim2.new(1, -22, 0, 0)
	alignCheck.BackgroundColor3 = THEME.Accent
	alignCheck.BorderSizePixel = 0
	alignCheck.Font = Enum.Font.GothamBold
	alignCheck.TextSize = 13
	alignCheck.TextColor3 = Color3.fromRGB(255, 255, 255)
	alignCheck.Text = "✓"
	alignCheck.Parent = alignRow
	addCorner(alignCheck, 5)
	alignCheck.Activated:Connect(function()
		self._alignToWorld = not self._alignToWorld
		alignCheck.BackgroundColor3 = if self._alignToWorld then THEME.Accent else THEME.Input
		alignCheck.Text = if self._alignToWorld then "✓" else ""
	end)

	-- Grid 2x2: Straight, Curve, T Junction, X Junction
	local addGrid = Instance.new("Frame")
	addGrid.LayoutOrder = 2
	addGrid.Size = UDim2.new(1, 0, 0, 66)
	addGrid.BackgroundTransparency = 1
	addGrid.Parent = addCard

	local gridLay = Instance.new("UIGridLayout")
	gridLay.CellSize = UDim2.new(0.5, -3, 0, 30)
	gridLay.CellPadding = UDim2.new(0, 6, 0, 6)
	gridLay.SortOrder = Enum.SortOrder.LayoutOrder
	gridLay.Parent = addGrid

	local addDefs = {
		{ kind = "Straight", label = "Straight" },
		{ kind = "Curve", label = "Curve" },
		{ kind = "TJunction", label = "T Junction" },
		{ kind = "XJunction", label = "X Junction" },
	}
	for idx, def in ipairs(addDefs) do
		local b = Instance.new("TextButton")
		b.LayoutOrder = idx
		b.BackgroundColor3 = THEME.AccentDark
		b.BorderSizePixel = 0
		b.Font = Enum.Font.GothamSemibold
		b.TextSize = 12
		b.TextColor3 = Color3.fromRGB(255, 255, 255)
		b.Text = def.label
		b.Parent = addGrid
		addCorner(b, 6)
		b.Activated:Connect(function()
			callbacks.OnAddRoad(def.kind, self._selectedPreset, self._alignToWorld)
		end)
	end

	-- Card Preset Template (v1: 1 template dasar Pebble Path)
	local presetCard = makeSectionCard(idleWrap, "Template Preset", 2)
	local presetButtons: { [string]: Frame } = {}
	for idx, presetId in ipairs(RoadPresets.Order) do
		local p = RoadPresets.Get(presetId)
		local pBtn = Instance.new("TextButton")
		pBtn.LayoutOrder = idx
		pBtn.Size = UDim2.new(1, 0, 0, 48)
		pBtn.BackgroundColor3 = THEME.Input
		pBtn.BorderSizePixel = 0
		pBtn.Text = ""
		pBtn.Parent = presetCard
		addCorner(pBtn, 7)
		local st = addStroke(pBtn, if presetId == self._selectedPreset then THEME.Accent else THEME.Border, 1.5)

		local swatch = Instance.new("Frame")
		swatch.Size = UDim2.new(0, 38, 0, 34)
		swatch.Position = UDim2.new(0, 7, 0.5, -17)
		swatch.BackgroundColor3 = p.PreviewColor
		swatch.BorderSizePixel = 0
		swatch.Parent = pBtn
		addCorner(swatch, 5)
		addStroke(swatch, p.AccentColor, 1)

		local pName = Instance.new("TextLabel")
		pName.Size = UDim2.new(1, -56, 0, 18)
		pName.Position = UDim2.new(0, 52, 0, 7)
		pName.BackgroundTransparency = 1
		pName.Font = Enum.Font.GothamBold
		pName.TextSize = 12
		pName.TextColor3 = THEME.Text
		pName.TextXAlignment = Enum.TextXAlignment.Left
		pName.Text = p.DisplayName
		pName.Parent = pBtn

		local pDesc = Instance.new("TextLabel")
		pDesc.Size = UDim2.new(1, -56, 0, 16)
		pDesc.Position = UDim2.new(0, 52, 0, 25)
		pDesc.BackgroundTransparency = 1
		pDesc.Font = Enum.Font.Gotham
		pDesc.TextSize = 10
		pDesc.TextColor3 = THEME.Muted
		pDesc.TextXAlignment = Enum.TextXAlignment.Left
		pDesc.Text = "Base Stone • Solid Depth"
		pDesc.Parent = pBtn

		presetButtons[presetId] = pBtn
		pBtn.Activated:Connect(function()
			self._selectedPreset = presetId
			for id, frame in pairs(presetButtons) do
				local s = frame:FindFirstChildOfClass("UIStroke")
				if s then
					s.Color = if id == presetId then THEME.Accent else THEME.Border
				end
			end
		end)
		local _ = st
	end

	-- Card Network Tools (Carve/Fill All + Bake All)
	local netCard = makeSectionCard(idleWrap, "Network Tools", 3)
	makeActionButton(netCard, "Carve & Fill All Terrain", THEME.BtnIdle, 28, 1, callbacks.OnCarveFillAll)
	makeActionButton(netCard, "Bake All to Static Model", Color3.fromRGB(22, 128, 92), 28, 2, callbacks.OnBakeAll)

	-- =========================================================================
	-- MODE B: ENDPOINT SELECTED (Mirip alur Foto #2 + upgrade lengkap Mas Andri!)
	-- =========================================================================
	local editWrap = Instance.new("Frame")
	editWrap.Name = "EditContainer"
	editWrap.LayoutOrder = 3
	editWrap.Size = UDim2.new(1, 0, 0, 0)
	editWrap.AutomaticSize = Enum.AutomaticSize.Y
	editWrap.BackgroundTransparency = 1
	editWrap.Visible = false
	editWrap.Parent = scroll
	self._editWrap = editWrap

	local editList = Instance.new("UIListLayout")
	editList.SortOrder = Enum.SortOrder.LayoutOrder
	editList.Padding = UDim.new(0, 8)
	editList.Parent = editWrap

	-- 1. Parameters (Attributes): Direction, Grade, Bank (TANPA Have skirt & Detail Level!)
	local paramCard = makeSectionCard(editWrap, "Parameters (Attributes)", 1)
	local _, setYawUI = makeNumberRow(paramCard, "Direction", "°", 5, -180, 180, 1, function(v)
		local ep = self._currentEp
		if ep then
			callbacks.OnSetAngles(v, ep.Grade, ep.Bank)
		end
	end)
	local _, setGradeUI = makeNumberRow(paramCard, "Grade", "°", 2, -45, 45, 2, function(v)
		local ep = self._currentEp
		if ep then
			callbacks.OnSetAngles(ep.Yaw, v, ep.Bank)
		end
	end)
	local _, setBankUI = makeNumberRow(paramCard, "Bank", "°", 2, -40, 40, 3, function(v)
		local ep = self._currentEp
		if ep then
			callbacks.OnSetAngles(ep.Yaw, ep.Grade, v)
		end
	end)
	self._setYawUI = setYawUI
	self._setGradeUI = setGradeUI
	self._setBankUI = setBankUI

	-- 2. Lane Markings: None | Parts | Textured
	local markCard = makeSectionCard(editWrap, "Lane Markings", 2)
	self._setMarkingsUI = makeSegmentedRow(markCard, nil, {
		{ id = "None", text = "None" },
		{ id = "Parts", text = "Parts" },
		{ id = "Textured", text = "Textured" },
	}, 1, function(mode)
		self._setMarkingsUI(mode)
		callbacks.OnSetAttribute("LaneMarkings", mode)
	end)

	-- 3. Sizing (Lengkap dengan Road Thickness ke bawah & Side Path Width/Height/Side!)
	local sizeCard = makeSectionCard(editWrap, "Sizing", 3)
	local _, setLanesUI = makeNumberRow(sizeCard, "Lanes", "", 1, 1, 8, 1, function(v)
		callbacks.OnSetAttribute("Lanes", math.floor(v + 0.5))
	end)
	local _, setLaneWUI = makeNumberRow(sizeCard, "Lane Width", "", 2, 4, 48, 2, function(v)
		callbacks.OnSetAttribute("LaneWidth", v)
	end)
	local _, setThickUI = makeNumberRow(sizeCard, "Road Thickness", "", 1, 0.2, 120, 3, function(v)
		callbacks.OnSetAttribute("RoadThickness", v)
	end)
	local _, setSideWUI = makeNumberRow(sizeCard, "Side Path Width", "", 1, 0, 32, 4, function(v)
		callbacks.OnSetAttribute("SidePathWidth", v)
	end)
	local _, setSideHUI = makeNumberRow(sizeCard, "Side Path Height", "", 0.2, 0, 6, 5, function(v)
		callbacks.OnSetAttribute("SidePathHeight", v)
	end)
	self._setSideModeUI = makeSegmentedRow(sizeCard, "Side Path Sides", {
		{ id = "Both", text = "Both" },
		{ id = "Left", text = "Left" },
		{ id = "Right", text = "Right" },
	}, 6, function(sideMode)
		self._setSideModeUI(sideMode)
		callbacks.OnSetAttribute("SidePathSide", sideMode)
	end)
	self._setLanesUI = setLanesUI
	self._setLaneWUI = setLaneWUI
	self._setThickUI = setThickUI
	self._setSideWUI = setSideWUI
	self._setSideHUI = setSideHUI

	-- 4. Roadside & Auto Props
	local sideCard = makeSectionCard(editWrap, "Guardrail & Roadside Props", 4)
	self._setGuardUI = makeSegmentedRow(sideCard, "Guardrail", {
		{ id = "None", text = "None" },
		{ id = "Left", text = "Left" },
		{ id = "Right", text = "Right" },
		{ id = "Both", text = "Both" },
	}, 1, function(gMode)
		self._setGuardUI(gMode)
		callbacks.OnSetAttribute("Guardrail", gMode)
	end)
	self._setPropsUI = makeSegmentedRow(sideCard, "Auto Props", {
		{ id = "None", text = "None" },
		{ id = "StreetLamp", text = "Lamp" },
		{ id = "Bollard", text = "Bollard" },
	}, 2, function(pMode)
		self._setPropsUI(pMode)
		callbacks.OnSetAttribute("AutoProps", pMode)
	end)
	local _, setPropSpUI = makeNumberRow(sideCard, "Prop Spacing", "", 5, 12, 160, 3, function(v)
		callbacks.OnSetAttribute("PropSpacing", v)
	end)
	self._setPropSpUI = setPropSpUI

	-- 5. Terrain & Segment Actions
	local actCard = makeSectionCard(editWrap, "Terrain & Actions", 5)
	makeActionButton(actCard, "Snap Node to Terrain", THEME.AccentDark, 27, 1, callbacks.OnSnapTerrain)
	makeActionButton(actCard, "Carve & Fill Segment Terrain", THEME.BtnIdle, 27, 2, callbacks.OnCarveFillSelected)

	local bottomActions = Instance.new("Frame")
	bottomActions.LayoutOrder = 3
	bottomActions.Size = UDim2.new(1, 0, 0, 27)
	bottomActions.BackgroundTransparency = 1
	bottomActions.Parent = actCard

	local bakeBtn = makeActionButton(bottomActions, "Bake", Color3.fromRGB(22, 128, 92), 27, 1, callbacks.OnBakeSelected)
	bakeBtn.Size = UDim2.new(0.49, 0, 1, 0)
	local delBtn = makeActionButton(bottomActions, "Delete", THEME.Danger, 27, 2, callbacks.OnDeleteSelected)
	delBtn.Size = UDim2.new(0.49, 0, 1, 0)
	delBtn.Position = UDim2.new(0.51, 0, 0, 0)

	makeActionButton(actCard, "← Back to Add Menu", THEME.BtnIdle, 25, 4, callbacks.OnDeselect)

	-- Footer: Close Roader button (selalu menempel rapi di bawah panel)
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.new(1, -16, 0, 32)
	closeBtn.Position = UDim2.new(0, 8, 1, -38)
	closeBtn.BackgroundColor3 = THEME.Danger
	closeBtn.BorderSizePixel = 0
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 13
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.Text = "Close Roader"
	closeBtn.Parent = panel
	addCorner(closeBtn, 7)
	closeBtn.Activated:Connect(callbacks.OnClose)

	return self
end

function RoaderUI:SetSelectedEndpoint(ep: RoadNetwork.EndpointRef?)
	self._currentEp = ep
	if not ep then
		self._idleWrap.Visible = true
		self._editWrap.Visible = false
		self._statusLbl.Text = "Click or drag any node ball freely like a Part, or add a new road segment below."
		return
	end

	self._idleWrap.Visible = false
	self._editWrap.Visible = true
	local stateTag = if ep.IsConnected then "Connected node" else "Open endpoint"
	self._statusLbl.Text = string.format(
		"%s (%s • %s).\nDrag the center ball freely like a Part, arrows to move on axis, rings to rotate, or cones to extend.",
		stateTag,
		ep.Model.Name,
		ep.Slot
	)

	local pm = ep.Model
	self._setYawUI(ep.Yaw)
	self._setGradeUI(ep.Grade)
	self._setBankUI(ep.Bank)

	self._setMarkingsUI(tostring(pm:GetAttribute("LaneMarkings") or "None"))
	self._setLanesUI(tonumber(pm:GetAttribute("Lanes")) or 1)
	self._setLaneWUI(tonumber(pm:GetAttribute("LaneWidth")) or 16)
	self._setThickUI(tonumber(pm:GetAttribute("RoadThickness")) or 2)
	self._setSideWUI(tonumber(pm:GetAttribute("SidePathWidth")) or 0)
	self._setSideHUI(tonumber(pm:GetAttribute("SidePathHeight")) or 0.4)
	self._setSideModeUI(tostring(pm:GetAttribute("SidePathSide") or "Both"))
	self._setGuardUI(tostring(pm:GetAttribute("Guardrail") or "None"))
	self._setPropsUI(tostring(pm:GetAttribute("AutoProps") or "None"))
	self._setPropSpUI(tonumber(pm:GetAttribute("PropSpacing")) or 40)
end

function RoaderUI:SetStatusMessage(msg: string)
	self._statusLbl.Text = msg
end

function RoaderUI:SetVisible(visible: boolean)
	self._gui.Enabled = visible
end

function RoaderUI:IsPointOverUI(x: number, y: number): boolean
	if not self._gui.Enabled or not self._panel.Visible then
		return false
	end
	local pos = self._panel.AbsolutePosition
	local sz = self._panel.AbsoluteSize
	return x >= pos.X and x <= (pos.X + sz.X) and y >= pos.Y and y <= (pos.Y + sz.Y)
end

function RoaderUI:Destroy()
	for _, conn in ipairs(self._connections) do
		conn:Disconnect()
	end
	table.clear(self._connections)
	if self._gui then
		self._gui:Destroy()
	end
end

return RoaderUI
