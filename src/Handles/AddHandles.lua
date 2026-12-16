--[[
	AddHandles: Five sculpted 3D Obsidian badge markers arrayed in a clean radial
	fan in front of an open selected endpoint:
	  Curve Left | Intersection | Straight | Bridge | Curve Right
	Clicking adds a default-size segment; click-dragging places the new
	segment's far endpoint following the cursor on the XZ plane.
	Hovering raises the badge, draws a subtle guide line, and displays a sleek
	Obsidian floating tooltip pill matching Roader's Studio UI.
]]

local Packages = script.Parent.Parent.Parent.Packages
local Roact = require(Packages.Roact)
local DraggerFramework = require(Packages.DraggerFramework)
local Math = require(DraggerFramework.Utility.Math)

local RoadMath = require(script.Parent.Parent.RoadMath)

local CULLING_MODE = Enum.AdornCullingMode.Never
local BADGE_RADIUS = 1.24
local HIT_RADIUS = 1.44
local FAN_RADIUS = 7.9
local FAN_RADIUS_COMPACT = 7.6
local DRAG_START_THRESHOLD = 3

-- Palet Obsidian Studio (selaras dengan PluginGui/Colors.lua)
local OBSIDIAN_BG = Color3.fromRGB(22, 24, 29)
local OBSIDIAN_BG_HOVER = Color3.fromRGB(34, 39, 50)
local TOOLTIP_TEXT = Color3.fromRGB(236, 239, 245)
local TOOLTIP_SUBTEXT = Color3.fromRGB(142, 152, 172)

local STRAIGHT_COLOR = Color3.fromRGB(240, 244, 250)
local STRAIGHT_HOVER = Color3.fromRGB(255, 255, 255)
local TURN_COLOR = Color3.fromRGB(245, 183, 59)
local TURN_HOVER = Color3.fromRGB(255, 209, 102)
local INTERSECTION_COLOR = Color3.fromRGB(86, 174, 255)
local INTERSECTION_HOVER = Color3.fromRGB(130, 198, 255)
local BRIDGE_COLOR = Color3.fromRGB(52, 211, 153)
local BRIDGE_HOVER = Color3.fromRGB(110, 231, 183)
local BRIDGE_PIER_COLOR = Color3.fromRGB(16, 165, 118)
local BRIDGE_DETAIL_COLOR = Color3.fromRGB(209, 250, 229)
local INTERSECTION_CENTER_COLOR = Color3.fromRGB(232, 244, 255)

type HandleDef = {
	Turn: RoadMath.TurnDirection,
	-- VisualDir: sisi belok aktual di ruang pandang ("Left" = -visualRight, "Right" = +visualRight)
	-- Catatan: RoadMath.placeNewSegment memakai Turn="Right" untuk belok kiri pandang dan Turn="Left" untuk kanan pandang.
	VisualDir: ("Left" | "Right")?,
	Label: string,
	Hint: string,
	AngleDeg: number,
	AngleDegCompact: number,
	Color: Color3,
	HoverColor: Color3,
}

-- Formasi kipas busur simetris: Straight tepat di tengah (0°),
-- dikelilingi Intersection (-28°), Bridge (+28°), serta Curve Left (-56°) & Curve Right (+56°).
local AddHandleDefinitions: { [string]: HandleDef } = {
	AddCurveLeft = {
		Turn = "Right",
		VisualDir = "Left",
		Label = "Curve Left",
		Hint = "Click / Drag",
		AngleDeg = -56,
		AngleDegCompact = -48,
		Color = TURN_COLOR,
		HoverColor = TURN_HOVER,
	},
	AddIntersection = {
		Turn = "Intersection",
		Label = "Intersection",
		Hint = "Click / Drag",
		AngleDeg = -28,
		AngleDegCompact = 0,
		Color = INTERSECTION_COLOR,
		HoverColor = INTERSECTION_HOVER,
	},
	AddStraight = {
		Turn = "Straight",
		Label = "Straight",
		Hint = "Click / Drag",
		AngleDeg = 0,
		AngleDegCompact = -16,
		Color = STRAIGHT_COLOR,
		HoverColor = STRAIGHT_HOVER,
	},
	AddBridge = {
		Turn = "Bridge",
		Label = "Bridge",
		Hint = "Click / Drag",
		AngleDeg = 28,
		AngleDegCompact = 16,
		Color = BRIDGE_COLOR,
		HoverColor = BRIDGE_HOVER,
	},
	AddCurveRight = {
		Turn = "Left",
		VisualDir = "Right",
		Label = "Curve Right",
		Hint = "Click / Drag",
		AngleDeg = 56,
		AngleDegCompact = 48,
		Color = TURN_COLOR,
		HoverColor = TURN_HOVER,
	},
}

local AddHandles = {}
AddHandles.__index = AddHandles

export type Props = {
	-- The selected endpoint if it is open, else nil
	GetOpenEndpoint: () -> RoadMath.Endpoint?,
	-- Create the new segment; returns the plane height for dragging, or nil on failure
	StartAdd: (turn: RoadMath.TurnDirection) -> number?,
	-- Move the new segment's far endpoint to a world position
	ApplyAddDrag: (worldPosition: Vector3) -> (),
	EndAdd: () -> (),
}

function AddHandles.new(draggerContext, props: Props)
	local self = {}
	self._draggerContext = draggerContext
	self._props = props
	self._handles = {}
	return setmetatable(self, AddHandles)
end

function AddHandles:update(draggerToolModel, selectionInfo)
	if self._draggingHandleId then
		return
	end
	local endpoint = self._props.GetOpenEndpoint()
	if not endpoint then
		self._handles = {}
		return
	end
	local frame = endpoint.WorldCFrame
	-- Ikuti arah wajah aktual (termasuk AdjustDir/Grade) agar busur selalu sejajar ujung jalan
	local outward = RoadMath.actualOutwardDirection(endpoint)
	if outward.Magnitude < 1e-4 then
		outward = Vector3.zAxis
	else
		outward = outward.Unit
	end
	local upRaw = frame.UpVector
	local visualRight = outward:Cross(upRaw)
	if visualRight.Magnitude < 1e-4 then
		visualRight = outward:Cross(Vector3.yAxis)
		if visualRight.Magnitude < 1e-4 then
			visualRight = Vector3.xAxis
		end
	end
	visualRight = visualRight.Unit
	-- Ortogonalisasi ulang up agar basis (visualRight, up, outward) selalu tegak lurus sempurna
	local up = visualRight:Cross(outward).Unit

	local scale = self._draggerContext:getHandleScale(frame.Position)
	local compact = endpoint.Segment.Kind == "Intersection"
	local fanR = (if compact then FAN_RADIUS_COMPACT else FAN_RADIUS) * scale

	local handles = {}
	for handleId, def in AddHandleDefinitions do
		if def.Turn == "Intersection" and compact then
			continue
		end
		local ang = math.rad(if compact then def.AngleDegCompact else def.AngleDeg)
		local dir = (outward * math.cos(ang) + visualRight * math.sin(ang)).Unit
		local position = frame.Position + dir * fanR
		handles[handleId] = {
			Turn = def.Turn,
			VisualDir = def.VisualDir,
			Label = def.Label,
			Hint = def.Hint,
			Origin = frame.Position,
			Position = position,
			RadialDir = dir,
			Color = def.Color,
			HoverColor = def.HoverColor,
			Scale = scale,
			Outward = outward,
			VisualRight = visualRight,
			Up = up,
		}
	end
	self._handles = handles
end

function AddHandles:shouldBiasTowardsObjects()
	return false
end

function AddHandles:hitTest(mouseRay, ignoreExtraThreshold)
	local closestHandleId, closestDistance = nil, math.huge
	for handleId, handle in self._handles do
		local hit, distance = Math.intersectRaySphere(
			mouseRay.Origin, mouseRay.Direction.Unit,
			handle.Position, HIT_RADIUS * handle.Scale)
		if hit and distance and distance < closestDistance then
			closestDistance = distance
			closestHandleId = handleId
		end
	end
	return closestHandleId, closestDistance, true
end

-- Helper bikin segmen balok 3D antara 2 titik untuk kurva panah & lengkung jembatan
local function makeSegmentAdornment(
	pA: Vector3,
	pB: Vector3,
	upVec: Vector3,
	width: number,
	thickness: number,
	overlap: number,
	color: Color3,
	transparency: number,
	zIndex: number
)
	local diff = pB - pA
	local len = diff.Magnitude
	if len < 1e-4 then
		return nil
	end
	local dir = diff / len
	local upHint = if math.abs(dir:Dot(upVec)) > 0.96 then Vector3.xAxis else upVec
	return Roact.createElement("BoxHandleAdornment", {
		Adornee = workspace.Terrain,
		CFrame = CFrame.lookAlong((pA + pB) * 0.5, dir, upHint),
		Size = Vector3.new(width, thickness, len + overlap),
		Color3 = color,
		Transparency = transparency,
		AlwaysOnTop = true,
		AdornCullingMode = CULLING_MODE,
		ZIndex = zIndex,
	})
end

function AddHandles:render(hoveredHandleId)
	local children = {}
	-- Sembunyikan seluruh tombol Add selama pengguna sedang menarik ujung segmen baru
	if self._draggingHandleId then
		return Roact.createElement("Folder", {}, children)
	end

	local hoveredHandle = nil
	for handleId, handle in self._handles do
		local hovered = handleId == hoveredHandleId
		if hovered then
			hoveredHandle = handle
		end

		local s = handle.Scale
		local hMul = if hovered then 1.15 else 1.0
		local r = BADGE_RADIUS * s * hMul
		local vOut: Vector3 = handle.Outward
		local vRight: Vector3 = handle.VisualRight
		local vUp: Vector3 = handle.Up
		local function badgePoint(basePos: Vector3, xR: number, yU: number, zF: number): Vector3
			return basePos + vRight * xR + vUp * yU + vOut * zF
		end
		local accent = if hovered then handle.HoverColor else handle.Color
		local iconTrans = if hovered then 0 else 0.06

		-- Saat di-hover, badge sedikit terangkat untuk memberi rasa klik yang responsif
		local lift = (if hovered then 0.36 else 0.08) * s
		local badgePos = handle.Position + vUp * lift
		local iconPos = badgePos + vUp * (0.14 * s)
		local discCF = CFrame.lookAlong(badgePos, vUp, vOut)

		-- 0. Garis pemandu 3D ramping dari node tengah ke badge yang sedang di-hover
		if hovered then
			local guideStart = handle.Origin + handle.RadialDir * (1.15 * s)
			local guideEnd = badgePos - handle.RadialDir * (r * 1.18)
			local gVec = guideEnd - guideStart
			local gLen = gVec.Magnitude
			if gLen > 0.2 * s then
				children[handleId .. "_Guide"] = Roact.createElement("CylinderHandleAdornment", {
					Adornee = workspace.Terrain,
					CFrame = CFrame.lookAlong((guideStart + guideEnd) * 0.5, gVec / gLen, vUp),
					Radius = 0.055 * s,
					Height = gLen,
					Color3 = accent,
					Transparency = 0.22,
					AlwaysOnTop = true,
					AdornCullingMode = CULLING_MODE,
					ZIndex = 0,
				})
			end
		end

		-- 1. Piringan alas Obsidian gelap (kontras tinggi di atas aspal gelap maupun beton terang)
		children[handleId .. "_Disc"] = Roact.createElement("CylinderHandleAdornment", {
			Adornee = workspace.Terrain,
			CFrame = discCF,
			Radius = r,
			InnerRadius = 0,
			Height = 0.16 * s,
			Color3 = if hovered then OBSIDIAN_BG_HOVER else OBSIDIAN_BG,
			Transparency = if hovered then 0.04 else 0.15,
			AlwaysOnTop = true,
			AdornCullingMode = CULLING_MODE,
			ZIndex = 1,
		})

		-- 2. Cincin pinggiran aksen berwarna (menebal halus saat hover)
		children[handleId .. "_Rim"] = Roact.createElement("CylinderHandleAdornment", {
			Adornee = workspace.Terrain,
			CFrame = discCF,
			Radius = r * (if hovered then 1.12 else 1.09),
			InnerRadius = r * 0.93,
			Height = 0.20 * s,
			Color3 = accent,
			Transparency = if hovered then 0 else 0.24,
			AlwaysOnTop = true,
			AdornCullingMode = CULLING_MODE,
			ZIndex = 2,
		})

		-- 3. Ikon 3D terpahat sesuai jenis segmen
		if handle.Turn == "Straight" then
			-- Panah lurus ramping: batang bersih + kepala kerucut tajam ke depan
			children[handleId .. "_Shaft"] = Roact.createElement("BoxHandleAdornment", {
				Adornee = workspace.Terrain,
				CFrame = CFrame.lookAlong(badgePoint(iconPos, 0, 0, -0.24 * r), vOut, vUp),
				Size = Vector3.new(0.24 * r, 0.13 * r, 0.68 * r),
				Color3 = accent,
				Transparency = iconTrans,
				AlwaysOnTop = true,
				AdornCullingMode = CULLING_MODE,
				ZIndex = 3,
			})
			children[handleId .. "_Head"] = Roact.createElement("ConeHandleAdornment", {
				Adornee = workspace.Terrain,
				CFrame = CFrame.lookAlong(badgePoint(iconPos, 0, 0, 0.02 * r), vOut, vUp),
				Height = 0.68 * r,
				Radius = 0.34 * r,
				Color3 = accent,
				Transparency = iconTrans,
				AlwaysOnTop = true,
				AdornCullingMode = CULLING_MODE,
				ZIndex = 3,
			})
		elseif handle.Turn == "Intersection" then
			-- Persimpangan '+' ramping berproporsi jalan + titik simpul terang di tengah
			local barLen = 1.28 * r
			local barW = 0.28 * r
			local barH = 0.13 * r
			local frameCF = CFrame.lookAlong(iconPos, vOut, vUp)
			children[handleId .. "_BarZ"] = Roact.createElement("BoxHandleAdornment", {
				Adornee = workspace.Terrain,
				CFrame = frameCF,
				Size = Vector3.new(barW, barH, barLen),
				Color3 = accent,
				Transparency = iconTrans,
				AlwaysOnTop = true,
				AdornCullingMode = CULLING_MODE,
				ZIndex = 3,
			})
			children[handleId .. "_BarX"] = Roact.createElement("BoxHandleAdornment", {
				Adornee = workspace.Terrain,
				CFrame = frameCF,
				Size = Vector3.new(barLen, barH, barW),
				Color3 = accent,
				Transparency = iconTrans,
				AlwaysOnTop = true,
				AdornCullingMode = CULLING_MODE,
				ZIndex = 3,
			})
			children[handleId .. "_Core"] = Roact.createElement("BoxHandleAdornment", {
				Adornee = workspace.Terrain,
				CFrame = frameCF * CFrame.Angles(0, math.pi * 0.25, 0),
				Size = Vector3.new(0.18 * r, 0.16 * r, 0.18 * r),
				Color3 = INTERSECTION_CENTER_COLOR,
				Transparency = iconTrans,
				AlwaysOnTop = true,
				AdornCullingMode = CULLING_MODE,
				ZIndex = 4,
			})
		elseif handle.Turn == "Bridge" then
			-- Jembatan lengkung 3D mini: 2 pilar (Z=3) -> dek (Z=4) -> marka tengah & rusuk lengkung ganda (Z=5)
			local deckY = 0.14 * r
			local deckCF = CFrame.lookAlong(badgePoint(iconPos, 0, deckY, 0), vOut, vUp)
			for pIdx, zOff in { -0.38 * r, 0.38 * r } do
				children[handleId .. "_Pier" .. pIdx] = Roact.createElement("BoxHandleAdornment", {
					Adornee = workspace.Terrain,
					CFrame = CFrame.lookAlong(badgePoint(iconPos, 0, 0.00, zOff), vOut, vUp),
					Size = Vector3.new(0.46 * r, 0.26 * r, 0.11 * r),
					Color3 = BRIDGE_PIER_COLOR,
					Transparency = iconTrans,
					AlwaysOnTop = true,
					AdornCullingMode = CULLING_MODE,
					ZIndex = 3,
				})
			end
			children[handleId .. "_Deck"] = Roact.createElement("BoxHandleAdornment", {
				Adornee = workspace.Terrain,
				CFrame = deckCF,
				Size = Vector3.new(0.56 * r, 0.10 * r, 1.24 * r),
				Color3 = accent,
				Transparency = iconTrans,
				AlwaysOnTop = true,
				AdornCullingMode = CULLING_MODE,
				ZIndex = 4,
			})
			children[handleId .. "_Stripe"] = Roact.createElement("BoxHandleAdornment", {
				Adornee = workspace.Terrain,
				CFrame = CFrame.lookAlong(badgePoint(iconPos, 0, deckY + 0.06 * r, 0), vOut, vUp),
				Size = Vector3.new(0.08 * r, 0.04 * r, 1.00 * r),
				Color3 = BRIDGE_DETAIL_COLOR,
				Transparency = iconTrans,
				AlwaysOnTop = true,
				AdornCullingMode = CULLING_MODE,
				ZIndex = 5,
			})
			-- Sepasang rusuk lengkung parabolik di sisi kiri & kanan dek
			local archSteps = 4
			local archHalfL = 0.54 * r
			for sIdx, xSide in { -0.25 * r, 0.25 * r } do
				for k = 1, archSteps do
					local t0 = (k - 1) / archSteps
					local t1 = k / archSteps
					local z0 = -archHalfL + t0 * (2 * archHalfL)
					local z1 = -archHalfL + t1 * (2 * archHalfL)
					local y0 = deckY + 0.02 * r + 0.34 * r * (1 - (2 * t0 - 1) ^ 2)
					local y1 = deckY + 0.02 * r + 0.34 * r * (1 - (2 * t1 - 1) ^ 2)
					local pA = badgePoint(iconPos, xSide, y0, z0)
					local pB = badgePoint(iconPos, xSide, y1, z1)
					children[handleId .. "_Arch" .. sIdx .. "_" .. k] = makeSegmentAdornment(
						pA, pB, vUp, 0.07 * r, 0.08 * r, 0.04 * r, BRIDGE_DETAIL_COLOR, iconTrans, 5
					)
				end
			end
		else
			-- Panah belok melengkung 90° (Curve Left = -1, Curve Right = +1)
			local sgn = if handle.VisualDir == "Right" then 1 else -1
			local stemX = -sgn * 0.24 * r
			local bendZ = -0.14 * r
			local arcR = 0.42 * r
			local cx = sgn * 0.18 * r
			local barW = 0.21 * r
			local barH = 0.13 * r

			-- Batang masuk lurus di bagian bawah
			local stemA = badgePoint(iconPos, stemX, 0, -0.58 * r)
			local stemB = badgePoint(iconPos, stemX, 0, bendZ)
			children[handleId .. "_Stem"] = makeSegmentAdornment(
				stemA, stemB, vUp, barW, barH, 0.05 * r, accent, iconTrans, 3
			)

			-- Lengkungan seperempat lingkaran mulus 4 segmen menuju kiri/kanan
			local arcSegs = 4
			for k = 1, arcSegs do
				local a0 = ((k - 1) / arcSegs) * (math.pi * 0.5)
				local a1 = (k / arcSegs) * (math.pi * 0.5)
				local pA = badgePoint(iconPos, cx - sgn * arcR * math.cos(a0), 0, bendZ + arcR * math.sin(a0))
				local pB = badgePoint(iconPos, cx - sgn * arcR * math.cos(a1), 0, bendZ + arcR * math.sin(a1))
				children[handleId .. "_Arc" .. k] = makeSegmentAdornment(
					pA, pB, vUp, barW, barH, 0.07 * r, accent, iconTrans, 3
				)
			end

			-- Kepala panah tajam mengarah persis ke arah belokan (kiri / kanan)
			local tipBase = badgePoint(iconPos, cx - sgn * 0.02 * r, 0, bendZ + arcR)
			local turnVec = vRight * sgn
			children[handleId .. "_Head"] = Roact.createElement("ConeHandleAdornment", {
				Adornee = workspace.Terrain,
				CFrame = CFrame.lookAlong(tipBase, turnVec, vUp),
				Height = 0.56 * r,
				Radius = 0.30 * r,
				Color3 = accent,
				Transparency = iconTrans,
				AlwaysOnTop = true,
				AdornCullingMode = CULLING_MODE,
				ZIndex = 3,
			})
		end
	end

	-- Pil Tooltip Obsidian melayang (hanya tampil saat 1 tombol Add di-hover)
	if hoveredHandle then
		local tipWorld = hoveredHandle.Position + hoveredHandle.Up * (0.85 * hoveredHandle.Scale)
		local vpPos, onScreen = self._draggerContext:worldToViewportPoint(tipWorld)
		if onScreen and vpPos.Z > 0 then
			local vpSize = self._draggerContext:getViewportSize()
			local px = math.clamp(vpPos.X, 92, math.max(92, vpSize.X - 92))
			local py = math.clamp(vpPos.Y - 34, 24, math.max(24, vpSize.Y - 40))
			children.HoverTooltipPortal = Roact.createElement(Roact.Portal, {
				target = self._draggerContext:getGuiParent(),
			}, {
				RoaderAddTooltipGui = Roact.createElement("ScreenGui", {
					IgnoreGuiInset = true,
					DisplayOrder = 60,
					ResetOnSpawn = false,
				}, {
					Pill = Roact.createElement("Frame", {
						AnchorPoint = Vector2.new(0.5, 1),
						Position = UDim2.fromOffset(px, py),
						AutomaticSize = Enum.AutomaticSize.XY,
						BackgroundColor3 = OBSIDIAN_BG,
						BackgroundTransparency = 0.06,
						BorderSizePixel = 0,
						Active = false,
					}, {
						Corner = Roact.createElement("UICorner", {
							CornerRadius = UDim.new(0, 6),
						}),
						Stroke = Roact.createElement("UIStroke", {
							Color = hoveredHandle.HoverColor,
							Thickness = 1,
							Transparency = 0.32,
						}),
						Padding = Roact.createElement("UIPadding", {
							PaddingLeft = UDim.new(0, 9),
							PaddingRight = UDim.new(0, 9),
							PaddingTop = UDim.new(0, 5),
							PaddingBottom = UDim.new(0, 5),
						}),
						Layout = Roact.createElement("UIListLayout", {
							FillDirection = Enum.FillDirection.Horizontal,
							VerticalAlignment = Enum.VerticalAlignment.Center,
							SortOrder = Enum.SortOrder.LayoutOrder,
							Padding = UDim.new(0, 6),
						}),
						Dot = Roact.createElement("Frame", {
							Size = UDim2.fromOffset(7, 7),
							BackgroundColor3 = hoveredHandle.HoverColor,
							BorderSizePixel = 0,
							LayoutOrder = 1,
							Active = false,
						}, {
							Corner = Roact.createElement("UICorner", {
								CornerRadius = UDim.new(1, 0),
							}),
						}),
						Title = Roact.createElement("TextLabel", {
							AutomaticSize = Enum.AutomaticSize.XY,
							BackgroundTransparency = 1,
							Font = Enum.Font.GothamBold,
							TextSize = 11,
							TextColor3 = TOOLTIP_TEXT,
							Text = hoveredHandle.Label,
							LayoutOrder = 2,
							Active = false,
						}),
						Sep = Roact.createElement("TextLabel", {
							AutomaticSize = Enum.AutomaticSize.XY,
							BackgroundTransparency = 1,
							Font = Enum.Font.Gotham,
							TextSize = 10,
							TextColor3 = TOOLTIP_SUBTEXT,
							Text = "\u{00B7}",
							LayoutOrder = 3,
							Active = false,
						}),
						Hint = Roact.createElement("TextLabel", {
							AutomaticSize = Enum.AutomaticSize.XY,
							BackgroundTransparency = 1,
							Font = Enum.Font.Gotham,
							TextSize = 10,
							TextColor3 = TOOLTIP_SUBTEXT,
							Text = hoveredHandle.Hint,
							LayoutOrder = 4,
							Active = false,
						}),
					}),
				}),
			})
		end
	end

	return Roact.createElement("Folder", {}, children)
end

function AddHandles:mouseDown(mouseRay, handleId)
	local handle = self._handles[handleId]
	if not handle then
		return
	end
	local planeHeight = self._props.StartAdd(handle.Turn)
	if planeHeight == nil then
		return
	end
	self._draggingHandleId = handleId
	self._planeHeight = planeHeight
	self._dragStartRay = mouseRay
	self._didDrag = false
end

function AddHandles:mouseDrag(mouseRay)
	if not self._draggingHandleId then
		return
	end
	-- Require a small movement before starting to drag-place, so a plain
	-- click keeps the default segment size.
	if not self._didDrag then
		local moved = (mouseRay.Direction.Unit - self._dragStartRay.Direction.Unit).Magnitude
			* (self._dragStartRay.Origin - workspace.CurrentCamera.CFrame.Position).Magnitude
		local screenMoved = (mouseRay.Direction.Unit - self._dragStartRay.Direction.Unit).Magnitude * 1000
		if screenMoved < DRAG_START_THRESHOLD and moved < DRAG_START_THRESHOLD then
			return
		end
		self._didDrag = true
	end
	-- Intersect the mouse ray with the horizontal plane at the join height
	local direction = mouseRay.Direction.Unit
	if math.abs(direction.Y) < 1e-4 then
		return
	end
	local t = (self._planeHeight - mouseRay.Origin.Y) / direction.Y
	if t <= 0 then
		return
	end
	local hit = mouseRay.Origin + direction * t
	self._props.ApplyAddDrag(hit)
end

function AddHandles:mouseUp(mouseRay)
	if not self._draggingHandleId then
		return
	end
	self._draggingHandleId = nil
	self._props.EndAdd()
end

return AddHandles
