--!optimize 2
--!native
-- Packaged copy of the ProceduralCarts StraightRoad generator, used by
-- RoadHelper as a fallback template when a place has no road segments yet.

type GenerationFunctionParams<Attributes> = {
	Attributes: Attributes,
	Size: Vector3,
	Pause: (self: GenerationFunctionParams<Attributes>) -> (),
}
type GeneratorModuleDefinition<Attributes> = {
	Attributes: Attributes,
	OnGenerate: (parameters: GenerationFunctionParams<Attributes>, targetContainer: GeneratedFolder) -> (),
}

local defaultAttributes = {
	LaneWidth = 16,
	LaneCount = 1,
	LaneCountBlue = 0,
	LaneCountRed = 0,
	LaneWidthBlue = 0,
	LaneWidthRed = 0,
	SidewalkWidth = 0,
	SidewalkWidthBlue = -1,
	SidewalkWidthRed = -1,
	WidthTaperStyle = "Smooth",
	RoadThickness = 2,
	RoadThicknessBlue = 0,
	RoadThicknessRed = 0,
	SidewalkHeight = 0.6,
	SidewalkSide = "Both",
	Guardrail = "None",
	GuardrailStyle = "Metal",
	AutoProps = "None",
	PropSide = "Both",
	PropSpacing = 40,
	-- Konfigurasi Highway: Center Median (Jersey / Guardrail / Island), Lampu Median, & Bahu Jalan
	MedianStyle = "Off",
	MedianWidth = 6,
	MedianColor = Color3.fromRGB(168, 172, 178),
	MedianMaterial = Enum.Material.Concrete,
	MedianProps = "Off",
	MedianPropSpacing = 72,
	ShoulderWidth = 0,
	ShoulderColor = Color3.fromRGB(72, 76, 82),
	MaxAngle = 10,
	AdjustBlueGrade = 0,
	AdjustBlueDir = 0,
	AdjustBlueBank = 0,
	AdjustRedGrade = 0,
	AdjustRedDir = 0,
	AdjustRedBank = 0,
	Flip = false,
	Blend = false,
	BlendColor = Color3.fromRGB(66, 102, 12),
	BlendMaterial = Enum.Material.Grass,
	BlendAngle = 30,
	AdjustShowSnappingHelper = false,
	TextureLaneMarkings = false,
	HaveLaneMarkings = true,
	MarkingStyle = "Dashed",
	DashLength = 8,
	DashGap = 10,
	DashEdgeLines = false,
	-- Konfigurasi 3 zona marka independen (Center, Side, Edge)
	CenterMarkStyle = "Dashed",
	CenterMarkColor = Color3.fromRGB(244, 205, 47),
	CenterMarkMaterial = Enum.Material.Sand,
	CenterMarkLines = 1,
	CenterMarkWidth = 0.8,
	CenterMarkLength = 8,
	CenterMarkGap = 10,
	SideMarkStyle = "Dashed",
	SideMarkColor = Color3.fromRGB(220, 220, 218),
	SideMarkMaterial = Enum.Material.Sand,
	SideMarkLines = 1,
	SideMarkWidth = 0.8,
	SideMarkLength = 8,
	SideMarkGap = 10,
	EdgeMarkStyle = "Solid",
	EdgeMarkColor = Color3.fromRGB(220, 220, 218),
	EdgeMarkMaterial = Enum.Material.Sand,
	EdgeMarkLines = 1,
	EdgeMarkWidth = 0.8,
	EdgeMarkLength = 8,
	EdgeMarkGap = 10,
	EdgeMarkOffset = 2.2,
	-- Konfigurasi Zebra Cross / Crosswalk (di ujung Blue/Red, tengah ruas, atau kedua ujung)
	CrosswalkMode = "Off",
	CrosswalkLength = 10,
	CrosswalkStripeWidth = 2,
	CrosswalkStripeGap = 2,
	CrosswalkOffset = 0,
	CrosswalkStopMode = "Right",
	CrosswalkStopGap = 4.5,
	CrosswalkStopWidth = 1.4,
	CrosswalkStopLine = true,
	CrosswalkColor = Color3.fromRGB(238, 238, 236),
	CrosswalkMaterial = Enum.Material.Sand,
	-- Konfigurasi Kanstin / Curb trotoar (1 warna atau belang 2 warna)
	CurbStyle = "Off",
	CurbColor1 = Color3.fromRGB(236, 236, 236),
	CurbColor2 = Color3.fromRGB(34, 36, 42),
	CurbMaterial = Enum.Material.Concrete,
	CurbWidth = 0.9,
	CurbStripeLength = 4,
	-- Konfigurasi Trotoar Marker (Guiding Block / Bike Line / Neon Accent) & Nat Beton
	SidewalkMarkStyle = "Off",
	SidewalkMarkColor = Color3.fromRGB(234, 185, 38),
	SidewalkMarkMaterial = Enum.Material.DiamondPlate,
	SidewalkMarkLines = 1,
	SidewalkMarkWidth = 1.0,
	SidewalkMarkLength = 6,
	SidewalkMarkGap = 4,
	SidewalkMarkAlign = "Center",
	SidewalkMarkOffset = 0,
	SidewalkJoints = false,
	SidewalkJointSpacing = 8,
	LastSidewalkWidth = 6,
	RoadMaterial = Enum.Material.Concrete,
	SidewalkMaterial = Enum.Material.Concrete,
	CenterlineColor = Color3.fromRGB(244, 205, 47),
	LaneMarkingColor = Color3.fromRGB(163, 161, 165),
	RoadColor = Color3.fromRGB(26, 42, 52),
	SidewalkColor = Color3.fromRGB(163, 162, 165),
}

local ROAD_MATERIAL = Enum.Material.Concrete
local ROAD_MATERIAL_VARIANT = ""

local SIDEWALK_MATERIAL = Enum.Material.Concrete
local SIDEWALK_MATERIAL_VARIANT = ""

local SAND = Enum.Material.Sand
local SMOOTH = Enum.SurfaceType.Smooth
local MIN_SEGMENTS = 8
local LUT_N = 128

local DOTTED_MARK_TILE_LENGTH = 80

local ROAD_THICKNESS = 0.2
local CURB_HEIGHT = 1
local MARK_WIDTH = 0.8
local MARK_THICKNESS = 0.05
-- Pusat marka tepat di setengah tebal (+0.025) agar sisi bawah persis 0.000 di atas aspal (0 melayang, 0 overlap)
local MARK_Y_OFFSET = MARK_THICKNESS * 0.5
local JOINT_THICKNESS = 0.02
local JOINT_Y_OFFSET = JOINT_THICKNESS * 0.5
local CENTER_OFFSET = 1
local EDGE_INSET = 2.6

local BLEND_LENGTH = 12
local BLEND_THICKNESS = 1

-- Maximum out-of-plane corner deviation allowed for a twisted asphalt strip
-- quad before the surface falls back to narrower strips, at the default
-- MaxAngle of 10. Scales proportionally with MaxAngle so that lowering
-- MaxAngle for more fidelity also tightens the surface tessellation.
local MAX_TWIST_DEVIATION = 0.3

local function createPart(name, color, material, size, cframe)
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = SMOOTH
	part.BottomSurface = SMOOTH
	part.Name = name
	part.Color = color
	part.Material = material
	part.Size = size
	part.CFrame = cframe
	return part
end

local Generator: GeneratorModuleDefinition<typeof(defaultAttributes)> = {
	Attributes = defaultAttributes,
	OnGenerate = function(parameters, targetContainer)
		local attributes = parameters.Attributes
		local size = parameters.Size
		local bottom = -size.Y / 2

		-- Layout jalan per-ujung (Blue u=0, Red u=1): mendukung transisi mulus beda jumlah lajur,
		-- beda lebar lajur, dan beda lebar trotoar dalam satu segmen!
		local laneWidth = math.max(if type(attributes.LaneWidth) == "number" then attributes.LaneWidth else 16, 0.1)
		local numLanes = math.max(math.round(if type(attributes.LaneCount) == "number" then attributes.LaneCount else 1), 1)
		local sidewalkWidth = math.max(if type(attributes.SidewalkWidth) == "number" then attributes.SidewalkWidth else 0, 0)

		local rawLanesBlue = attributes.LaneCountBlue
		local rawLanesRed = attributes.LaneCountRed
		local rawLaneWBlue = attributes.LaneWidthBlue
		local rawLaneWRed = attributes.LaneWidthRed
		local rawSwBlue = attributes.SidewalkWidthBlue
		local rawSwRed = attributes.SidewalkWidthRed

		local lanesStart = if type(rawLanesBlue) == "number" and rawLanesBlue >= 1 then math.round(rawLanesBlue) else numLanes
		local lanesEnd = if type(rawLanesRed) == "number" and rawLanesRed >= 1 then math.round(rawLanesRed) else numLanes
		local laneWStart = if type(rawLaneWBlue) == "number" and rawLaneWBlue > 0 then rawLaneWBlue else laneWidth
		local laneWEnd = if type(rawLaneWRed) == "number" and rawLaneWRed > 0 then rawLaneWRed else laneWidth
		local swStart = if type(rawSwBlue) == "number" and rawSwBlue >= 0 then rawSwBlue else sidewalkWidth
		local swEnd = if type(rawSwRed) == "number" and rawSwRed >= 0 then rawSwRed else sidewalkWidth

		-- Konfigurasi Highway (Center Median & Hard Shoulder): wajib sinkron dengan RoadMath.getHighwayExtraWidth
		local medianStyle = if type(attributes.MedianStyle) == "string" then attributes.MedianStyle else "Off"
		local rawMedianW = math.clamp(if type(attributes.MedianWidth) == "number" then attributes.MedianWidth else 6, 2, 24)
		local effMedianW = if medianStyle ~= "Off" and math.min(lanesStart, lanesEnd) >= 2 then rawMedianW else 0
		local medHalf = effMedianW * 0.5
		local medianProps = if type(attributes.MedianProps) == "string" then attributes.MedianProps else "Off"
		local medianPropSpacing = math.clamp(if type(attributes.MedianPropSpacing) == "number" then attributes.MedianPropSpacing else 72, 20, 200)
		local effShoulderW = math.clamp(if type(attributes.ShoulderWidth) == "number" then attributes.ShoulderWidth else 0, 0, 24)
		local guardrailStyle = if type(attributes.GuardrailStyle) == "string" then attributes.GuardrailStyle else "Metal"

		local roadHalfStart = (lanesStart * laneWStart + effMedianW) * 0.5 + effShoulderW
		local roadHalfEnd = (lanesEnd * laneWEnd + effMedianW) * 0.5 + effShoulderW
		local halfWidthStart = roadHalfStart + swStart
		local halfWidthEnd = roadHalfEnd + swEnd
		local widthStart = halfWidthStart * 2
		local widthEnd = halfWidthEnd * 2

		local widthTaperStyle = if type(attributes.WidthTaperStyle) == "string" then attributes.WidthTaperStyle else "Smooth"
		local hasRoadWidthTaper = math.abs(roadHalfEnd - roadHalfStart) > 1e-4
		local hasSidewalkTaper = math.abs(swEnd - swStart) > 1e-4
		local hasWidthTaper = hasRoadWidthTaper or hasSidewalkTaper

		local roadThickness = math.clamp(if type(attributes.RoadThickness) == "number" then attributes.RoadThickness else 2, 0.2, 120)
		local rawThickBlue = attributes.RoadThicknessBlue
		local rawThickRed = attributes.RoadThicknessRed
		local thickStart = math.clamp(if type(rawThickBlue) == "number" and rawThickBlue > 0 then rawThickBlue else roadThickness, 0.2, 120)
		local thickEnd = math.clamp(if type(rawThickRed) == "number" and rawThickRed > 0 then rawThickRed else roadThickness, 0.2, 120)
		local hasThicknessTaper = math.abs(thickEnd - thickStart) > 1e-4
		local curbHeight = math.clamp(if type(attributes.SidewalkHeight) == "number" then attributes.SidewalkHeight else 0.6, 0, 8)
		local sidewalkSide = if type(attributes.SidewalkSide) == "string" then attributes.SidewalkSide else "Both"
		local guardrail = if type(attributes.Guardrail) == "string" then attributes.Guardrail else "None"
		local autoProps = if type(attributes.AutoProps) == "string" then attributes.AutoProps else "None"
		local propSide = if type(attributes.PropSide) == "string" then attributes.PropSide else "Both"
		local propSpacing = math.clamp(if type(attributes.PropSpacing) == "number" then attributes.PropSpacing else 40, 12, 200)

		-- Lebar acuan kotak batas = lebar terbesar dari kedua ujung agar sinkron dengan RoadMath
		local width = math.max(widthStart, widthEnd)
		local halfWidth = width / 2
		local maxRoadHalfWidth = math.max(roadHalfStart, roadHalfEnd)
		local maxSidewalkWidth = math.max(swStart, swEnd)

		-- sliceCFrames ditempatkan tepat pada permukaan atas aspal (climbY(u) + thickAt(u)),
		-- sehingga dasar bawah tetap sejajar Node (y = 0) dan transisi ketebalan Blue->Red
		-- melandai mulus ke ATAS (+Y) secara otomatis bagi marka, kanstin, trotoar, & props.
		local hRoadTop = 0
		local hSideTop = curbHeight
		-- Blue adjustments apply to the start end of the road (u = 0), red to the end
		-- end (u = 1) — matching the colors of the snapping helper cubes.
		local gradeStartSlope = math.tan(math.rad(math.clamp(attributes.AdjustBlueGrade or 0, -80, 80)))
		local gradeEndSlope = math.tan(math.rad(math.clamp(attributes.AdjustRedGrade or 0, -80, 80)))
		local bankStart = math.rad(math.clamp(attributes.AdjustBlueBank or 0, -85, 85))
		local bankEnd = math.rad(math.clamp(attributes.AdjustRedBank or 0, -85, 85))
		local hasVerticality = size.Y / 2 >= 0.01
			or gradeStartSlope ~= 0 or gradeEndSlope ~= 0
			or bankStart ~= 0 or bankEnd ~= 0

		local function resolveMaterial(val: any, fallback: Enum.Material): Enum.Material
			if typeof(val) == "EnumItem" and val.EnumType == Enum.Material then
				return val :: Enum.Material
			elseif type(val) == "string" then
				local ok, mat = pcall(function()
					return (Enum.Material :: any)[val]
				end)
				if ok and typeof(mat) == "EnumItem" then
					return mat :: Enum.Material
				end
			end
			return fallback
		end

		local function readZoneConfig(
			prefix: string,
			defaultStyle: string,
			defaultColor: Color3,
			defaultLines: number
		)
			local style = attributes[prefix .. "MarkStyle"]
			if type(style) ~= "string" then
				style = defaultStyle
			end
			local col = attributes[prefix .. "MarkColor"]
			if typeof(col) ~= "Color3" then
				col = defaultColor
			end
			local mat = resolveMaterial(attributes[prefix .. "MarkMaterial"], SAND)
			local lines = math.clamp(
				math.round(if type(attributes[prefix .. "MarkLines"]) == "number" then attributes[prefix .. "MarkLines"] else defaultLines),
				1,
				10
			)
			local lineW = math.clamp(
				if type(attributes[prefix .. "MarkWidth"]) == "number" then attributes[prefix .. "MarkWidth"] else MARK_WIDTH,
				0.1,
				8
			)
			local dashLen = math.clamp(
				if type(attributes[prefix .. "MarkLength"]) == "number" then attributes[prefix .. "MarkLength"] else 8,
				0.5,
				120
			)
			local dashGap = math.clamp(
				if type(attributes[prefix .. "MarkGap"]) == "number" then attributes[prefix .. "MarkGap"] else 10,
				0.5,
				240
			)
			return {
				style = style,
				color = col,
				material = mat,
				lines = lines,
				width = lineW,
				length = dashLen,
				gap = dashGap,
			}
		end

		local roadColor = attributes.RoadColor
		local sidewalkColor = attributes.SidewalkColor
		local shoulderColor = if typeof(attributes.ShoulderColor) == "Color3"
			then attributes.ShoulderColor
			else roadColor:Lerp(Color3.fromRGB(115, 120, 128), 0.22)
		local medianColor = if typeof(attributes.MedianColor) == "Color3"
			then attributes.MedianColor
			else (if medianStyle == "Island" then Color3.fromRGB(76, 110, 56) else Color3.fromRGB(168, 172, 178))
		local medianMaterial = resolveMaterial(
			attributes.MedianMaterial,
			if medianStyle == "Island" then Enum.Material.Grass else Enum.Material.Concrete
		)
		local centerlineColor = attributes.CenterlineColor
		local laneMarkingColor = attributes.LaneMarkingColor
		local textureLaneMarkings = attributes.TextureLaneMarkings
		local haveLaneMarkings = if attributes.HaveLaneMarkings ~= nil then attributes.HaveLaneMarkings else true
		local centerCfg = readZoneConfig("Center", "Dashed", centerlineColor, 1)
		local sideCfg = readZoneConfig("Side", "Dashed", laneMarkingColor, 1)
		local edgeCfg = readZoneConfig("Edge", "Solid", laneMarkingColor, 1)

		local cwMode = if type(attributes.CrosswalkMode) == "string" then attributes.CrosswalkMode else "Off"
		local cwLength = math.clamp(if type(attributes.CrosswalkLength) == "number" then attributes.CrosswalkLength else 10, 2, 40)
		local cwStripeW = math.clamp(if type(attributes.CrosswalkStripeWidth) == "number" then attributes.CrosswalkStripeWidth else 2, 0.4, 8)
		local cwStripeGap = math.clamp(if type(attributes.CrosswalkStripeGap) == "number" then attributes.CrosswalkStripeGap else 2, 0.4, 8)
		local cwOffset = math.clamp(if type(attributes.CrosswalkOffset) == "number" then attributes.CrosswalkOffset else 0, -250, 250)
		local cwStopMode = if type(attributes.CrosswalkStopMode) == "string"
			then attributes.CrosswalkStopMode
			else (if attributes.CrosswalkStopLine == false then "Off" else "Right")
		local cwStopGap = math.clamp(if type(attributes.CrosswalkStopGap) == "number" then attributes.CrosswalkStopGap else 4.5, 0.5, 30)
		local cwStopW = math.clamp(if type(attributes.CrosswalkStopWidth) == "number" then attributes.CrosswalkStopWidth else 1.4, 0.4, 6)
		local cwColor = if typeof(attributes.CrosswalkColor) == "Color3" then attributes.CrosswalkColor else Color3.fromRGB(238, 238, 236)
		local cwMaterial = resolveMaterial(attributes.CrosswalkMaterial, SAND)

		local curbStyle = if type(attributes.CurbStyle) == "string" then attributes.CurbStyle else "Off"
		local curbColor1 = if typeof(attributes.CurbColor1) == "Color3" then attributes.CurbColor1 else Color3.fromRGB(236, 236, 236)
		local curbColor2 = if typeof(attributes.CurbColor2) == "Color3" then attributes.CurbColor2 else Color3.fromRGB(34, 36, 42)
		local curbMaterial = resolveMaterial(attributes.CurbMaterial, SIDEWALK_MATERIAL)
		local curbWidth = math.clamp(if type(attributes.CurbWidth) == "number" then attributes.CurbWidth else 0.9, 0.2, 4)
		local curbStripeLength = math.clamp(if type(attributes.CurbStripeLength) == "number" then attributes.CurbStripeLength else 4, 1, 40)

		-- Trotoar Marker & Nat Beton (Tile Joints)
		local swMarkCfg = readZoneConfig("Sidewalk", "Off", Color3.fromRGB(234, 185, 38), 1)
		swMarkCfg.lines = math.clamp(swMarkCfg.lines, 1, 5)
		swMarkCfg.material = resolveMaterial(attributes.SidewalkMarkMaterial, Enum.Material.DiamondPlate)
		swMarkCfg.width = math.clamp(if type(attributes.SidewalkMarkWidth) == "number" then attributes.SidewalkMarkWidth else 1.0, 0.1, 4)
		local swMarkAlign = if type(attributes.SidewalkMarkAlign) == "string" then attributes.SidewalkMarkAlign else "Center"
		local swMarkOffset = math.clamp(if type(attributes.SidewalkMarkOffset) == "number" then attributes.SidewalkMarkOffset else 0, -10, 10)
		local swJointsEnabled = attributes.SidewalkJoints == true
		local swJointSpacing = math.clamp(if type(attributes.SidewalkJointSpacing) == "number" then attributes.SidewalkJointSpacing else 8, 2, 40)

		local roadMaterial = resolveMaterial(attributes.RoadMaterial, ROAD_MATERIAL)
		local sidewalkMaterial = resolveMaterial(attributes.SidewalkMaterial, SIDEWALK_MATERIAL)
		local roadMaterialVariant = if roadMaterial == ROAD_MATERIAL then ROAD_MATERIAL_VARIANT else ""
		local sidewalkMaterialVariant = if sidewalkMaterial == SIDEWALK_MATERIAL then SIDEWALK_MATERIAL_VARIANT else ""

		-- Path: a biarc — two circular arcs sharing a common tangent at their
		-- junction — connecting the two end poses. With zero turns this reduces to
		-- the classic S-bend (or a straight line). AdjustBlueDir/AdjustRedDir yaw each end
		-- pose about the vertical axis through its end-edge centre point (the
		-- snapping helpers mark the nominal box-aligned corners). Flip mirrors
		-- everything horizontally.
		local length = size.Z
		local sway = math.max((size.X - width) / 2, 0)
		local flipSign = if attributes.Flip then -1 else 1
		local dirStart = math.rad(attributes.AdjustBlueDir or 0)
		local dirEnd = math.rad(attributes.AdjustRedDir or 0)

		-- 2D plan-view rotation on (x, z), clockwise-positive: heading (0, 1) = +Z
		-- rotated by a positive angle tips toward +X.
		local function rot2(x, z, angle)
			local c, s = math.cos(angle), math.sin(angle)
			return x * c + z * s, -x * s + z * c
		end

		local halfX = sway + halfWidth
		local halfZ = length / 2
		local p0x, p0z = -sway, -halfZ
		local t0x, t0z = rot2(0, 1, dirStart)
		local p1x, p1z = sway, halfZ
		local t1x, t1z = rot2(0, 1, dirEnd)

		-- Biarc junction: with equal tangent parameters d the junction is
		-- J = (P0 + P1 + d*(T0 - T1)) / 2, where d solves
		-- 2(1 - T0.T1)*d^2 + 2*V.(T0 + T1)*d - |V|^2 = 0, V = P1 - P0.
		local vx, vz = p1x - p0x, p1z - p0z
		local qa = 2 * (1 - (t0x * t1x + t0z * t1z))
		local qb = 2 * (vx * (t0x + t1x) + vz * (t0z + t1z))
		local qc = -(vx * vx + vz * vz)
		local jx, jz, jtx, jtz
		if qa >= 1e-9 then
			-- Gunakan Citardauq saat qb >= 0 agar tidak terjadi pembatalan numerik pada qa kecil
			local disc = math.sqrt(math.max(qb * qb - 4 * qa * qc, 0))
			local d = if qb >= 0
				then (-2 * qc) / math.max(qb + disc, 1e-9)
				else (-qb + disc) / (2 * qa)
			jx = (p0x + p1x + d * (t0x - t1x)) / 2
			jz = (p0z + p1z + d * (t0z - t1z)) / 2
			jtx = (vx - d * (t0x + t1x)) / (2 * d)
			jtz = (vz - d * (t0z + t1z)) / (2 * d)
			local jtLen = math.sqrt(jtx * jtx + jtz * jtz)
			if jtLen > 1e-9 then
				jtx /= jtLen
				jtz /= jtLen
			else
				jtx, jtz = t0x, t0z
			end
		else
			-- Saat T0 == T1 (tangen sejajar), titik sambung biarc selalu di tengah chord dan
			-- tangennya adalah refleksi T0 terhadap chord V — bebas singularitas meski V.T0 <= 0
			-- (mis. kedua ujung diputar 90° pada jalan lurus tanpa sway).
			jx = (p0x + p1x) / 2
			jz = (p0z + p1z) / 2
			local vLen2 = vx * vx + vz * vz
			local dotVT = vx * t0x + vz * t0z
			local k = if vLen2 > 1e-12 then (2 * dotVT) / vLen2 else 0
			jtx = k * vx - t0x
			jtz = k * vz - t0z
			local jtLen = math.sqrt(jtx * jtx + jtz * jtz)
			if jtLen > 1e-9 then
				jtx /= jtLen
				jtz /= jtLen
			else
				jtx, jtz = t0x, t0z
			end
		end

		-- One half of the biarc: a circular arc (or a straight run when the tangent
		-- already points down the chord) from P leaving along T, ending at Q.
		local function makeArc(px, pz, tx, tz, qx, qz)
			local cx, cz = qx - px, qz - pz
			local chord2 = cx * cx + cz * cz
			local crossTC = tx * cz - tz * cx
			if chord2 < 1e-12 or math.abs(crossTC) < 1e-9 * chord2 then
				return { straight = true, len = math.sqrt(chord2), px = px, pz = pz, tx = tx, tz = tz }
			end
			-- centre sits along the right-hand perpendicular of T at signed distance tc
			local nx, nz = tz, -tx
			local tc = chord2 / (2 * (nx * cx + nz * cz))
			local ox, oz = px + nx * tc, pz + nz * tc
			local radius = math.abs(tc)
			local sweep = math.atan2(qx - ox, qz - oz) - math.atan2(px - ox, pz - oz)
			if tc > 0 then
				sweep %= (2 * math.pi) -- centre on the right: clockwise arc
			else
				sweep = -((-sweep) % (2 * math.pi)) -- centre on the left: counterclockwise
			end
			return { len = radius * math.abs(sweep), px = px, pz = pz, tx = tx, tz = tz, ox = ox, oz = oz, sweep = sweep }
		end
		local function arcAt(arc, s)
			if arc.straight then
				return arc.px + arc.tx * s, arc.pz + arc.tz * s, arc.tx, arc.tz
			end
			local phi = arc.sweep * (s / arc.len)
			local rx, rz = rot2(arc.px - arc.ox, arc.pz - arc.oz, phi)
			local fx, fz = rot2(arc.tx, arc.tz, phi)
			return arc.ox + rx, arc.oz + rz, fx, fz
		end

		local arc1 = makeArc(p0x, p0z, t0x, t0z, jx, jz)
		local arc2 = makeArc(jx, jz, jtx, jtz, p1x, p1z)
		local totalLen = math.max(arc1.len + arc2.len, 1e-4)

		-- Cubic Hermite vertical profile: anchored exactly to the bounding box bottom at
		-- the start and top at the end, with end slopes set by AdjustBlueGrade/AdjustRedGrade (the
		-- grade basis functions u(u-1)^2 and u^2(u-1) vanish at both ends, so the anchors
		-- hold for any grade). Zero grades reduce this to the old smoothstep, flat at both
		-- ends.
		local gradeStartM = gradeStartSlope * totalLen
		local gradeEndM = gradeEndSlope * totalLen
		local function climbY(u)
			return bottom
				+ size.Y * (u * u * (3 - 2 * u))
				+ gradeStartM * (u * (u - 1) * (u - 1))
				+ gradeEndM * (u * u * (u - 1))
		end
		local function climbDeriv(u)
			return (size.Y * (6 * u * (1 - u))
				+ gradeStartM * (3 * u * u - 4 * u + 1)
				+ gradeEndM * (3 * u * u - 2 * u)) / totalLen
		end
		-- Profil ketebalan smoothstep C1 (turunan 0 di kedua ujung) agar sambungan antar
		-- segmen beda RoadThickness melandai mulus tanpa patahan/undakan.
		local function thickAt(u)
			return thickStart + (thickEnd - thickStart) * (u * u * (3 - 2 * u))
		end
		local function thickDeriv(u)
			return ((thickEnd - thickStart) * (6 * u * (1 - u))) / totalLen
		end

		-- centre-line (x, z) and horizontal forward (fx, fz) at arc length s
		local function pathAt(s)
			local x, z, fx, fz
			if s <= arc1.len then
				x, z, fx, fz = arcAt(arc1, s)
			else
				x, z, fx, fz = arcAt(arc2, math.min(s - arc1.len, arc2.len))
			end
			return flipSign * x, z, flipSign * fx, fz
		end

		-- Bank rolls the cross-section about the (pitched) tangent — i.e. it applies
		-- after dir and grade — blending from AdjustBlueBank (start) to AdjustRedBank (end) with a
		-- smoothstep so each end hits its configured bank exactly, with zero roll rate.
		local function bankAt(u)
			return bankStart + (bankEnd - bankStart) * (u * u * (3 - 2 * u))
		end
		local function pathSliceCFrameAt(s)
			local x, z, fx, fz = pathAt(s)
			local u       = s / totalLen
			local lateral = Vector3.new(fz, 0, -fx)
			local tangent = Vector3.new(fx, climbDeriv(u) + thickDeriv(u), fz).Unit
			local up      = tangent:Cross(lateral)
			local bank = bankAt(u)
			if bank ~= 0 then
				local roll = CFrame.fromAxisAngle(tangent, bank)
				lateral = roll * lateral
				up = roll * up
			end
			return CFrame.fromMatrix(Vector3.new(x, climbY(u) + thickAt(u), z), lateral, up)
		end

		-- cost LUT over arc length: segmentation driven by direction change (the
		-- horizontal turn plus any climb/taper pitch, via the 3D tangent) plus twist (bank
		-- changing along the road), both measured vs MaxAngle.
		local maxAngle = math.rad(attributes.MaxAngle or 5)
		local costLut = {}
		costLut[1] = 0
		local _, _, p0fx, p0fz = pathAt(0)
		local prevTan = Vector3.new(p0fx, climbDeriv(0) + thickDeriv(0), p0fz).Unit
		for i = 2, LUT_N + 1 do
			local s = (i - 1) / LUT_N * totalLen
			local u = s / totalLen
			local _, _, fx, fz = pathAt(s)
			local tan = Vector3.new(fx, climbDeriv(u) + thickDeriv(u), fz).Unit
			local twist = math.abs(bankAt((i - 1) / LUT_N) - bankAt((i - 2) / LUT_N))
			costLut[i] = costLut[i - 1]
				+ math.acos(math.clamp(tan:Dot(prevTan), -1, 1)) / maxAngle
				+ twist / maxAngle
			prevTan = tan
		end
		local totalCost = costLut[LUT_N + 1]
		-- queries arrive in increasing cost order, so resume the scan where the last
		-- one left off instead of rescanning the LUT from the start each time
		local lutCursor = 2
		local function sForCost(c)
			for i = lutCursor, LUT_N + 1 do
				if costLut[i] >= c then
					lutCursor = i
					local seg = costLut[i] - costLut[i - 1]
					return ((i - 2) + (if seg > 0 then (c - costLut[i - 1]) / seg else 0)) / LUT_N * totalLen
				end
			end
			return totalLen
		end

		-- Profil transisi lebar & tinggi trotoar (Smooth S-curve C1 agar sudut sambungan tepi 0°, atau Linear trapesium).
		-- Bila salah satu ujung tanpa trotoar (SW <= 0.01), tinggi trotoar ikut melandai mulus dari curbHeight -> 0
		-- agar tidak terbentuk lis/dinding tipis yang menonjol di atas permukaan aspal (drop-curb halus).
		local function widthTaperT(u: number): number
			if widthTaperStyle == "Linear" then
				return u
			end
			return u * u * (3 - 2 * u)
		end
		local function roadHalfAt(u: number): number
			return roadHalfStart + (roadHalfEnd - roadHalfStart) * widthTaperT(u)
		end
		local function swWidthAt(u: number): number
			return swStart + (swEnd - swStart) * widthTaperT(u)
		end
		local sideHStart = if swStart > 0.01 then hSideTop else 0
		local sideHEnd = if swEnd > 0.01 then hSideTop else 0
		local function sideHeightAt(u: number): number
			return sideHStart + (sideHEnd - sideHStart) * widthTaperT(u)
		end

		-- A path with no meaningful direction change (dead straight and flat) has
		-- nothing to subdivide for; skip the segment floor and emit minimal slices.
		local needsSmoothWidthSlices = hasWidthTaper and widthTaperStyle ~= "Linear"
		local innerSliceCount = if totalCost < 0.01 and not hasThicknessTaper and not needsSmoothWidthSlices
			then 1
			else math.max(1, MIN_SEGMENTS - 2, math.ceil(totalCost) - 1)
		if hasThicknessTaper then
			local minT = math.max(math.min(thickStart, thickEnd) * 0.4, 0.12)
			local taperSlices = math.min(48, math.ceil(math.abs(thickEnd - thickStart) / minT))
			innerSliceCount = math.max(innerSliceCount, MIN_SEGMENTS - 2, taperSlices)
		end
		if needsSmoothWidthSlices then
			local maxDeltaHalf = math.max(math.abs(halfWidthEnd - halfWidthStart), math.abs(roadHalfEnd - roadHalfStart))
			local widthSlices = math.clamp(math.ceil(maxDeltaHalf * 1.15), 10, 32)
			innerSliceCount = math.max(innerSliceCount, MIN_SEGMENTS - 2, widthSlices)
		end
		local totalNumSegments = innerSliceCount + 2
		local fullCost = totalCost / (innerSliceCount + 1)
		local sliceCFrames = {}
		local sliceThicks = {}
		local sliceUs = {}
		local sliceRoadHalfs = {}
		local sliceSwWidths = {}
		local sliceHalfWidths = {}
		local sliceSideHeights = {}
		local function recordSlice(idx: number, sVal: number)
			local u = math.clamp(sVal / totalLen, 0, 1)
			local rH = roadHalfAt(u)
			local swW = swWidthAt(u)
			sliceCFrames[idx] = pathSliceCFrameAt(sVal)
			sliceThicks[idx] = thickAt(u)
			sliceUs[idx] = u
			sliceRoadHalfs[idx] = rH
			sliceSwWidths[idx] = swW
			sliceHalfWidths[idx] = rH + swW
			sliceSideHeights[idx] = sideHeightAt(u)
		end
		recordSlice(1, 0)
		for i = 0, innerSliceCount do
			local s = if fullCost > 0.01 and not ((hasThicknessTaper or needsSmoothWidthSlices) and totalCost < 0.05)
				then sForCost(fullCost * (0.5 + i))
				else (i + 0.5) / (innerSliceCount + 1) * totalLen
			recordSlice(i + 2, s)
		end
		recordSlice(totalNumSegments + 1, totalLen)
		-- ends need no squaring: the end slices use the exact turned end headings, and
		-- the climb profile's end pitch is exactly the configured grade (zero by default).

		-- Penjaga aman saat generasi sebelumnya dibatalkan engine di tengah drag/edit cepat:
		-- begitu targetContainer dikunci oleh Roblox, hentikan generasi usang tanpa spam error Output.
		local aborted = false
		local function safeParent(inst: Instance)
			if aborted then
				inst:Destroy()
				return
			end
			local ok = pcall(function()
				inst.Parent = targetContainer
			end)
			if not ok then
				aborted = true
				inst:Destroy()
			end
		end

		-- two WedgeParts forming triangle pa-pb-pc, extruded `thickness` to the underside
		local function tri(pa, pb, pc, color, material, mVariant, thickness)
			if aborted then
				return
			end
			parameters:Pause()
			if aborted then
				return
			end
			local a2, b2, c2 = pa, pb, pc
			local ab, ac, bc = b2 - a2, c2 - a2, c2 - b2
			local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
			if abd > acd and abd > bcd then
				c2, a2 = a2, c2
			elseif acd > bcd and acd > abd then
				a2, b2 = b2, a2
			end
			ab, ac, bc = b2 - a2, c2 - a2, c2 - b2
			local crossV = ac:Cross(ab)
			if crossV.Magnitude < 1e-3 * ab.Magnitude * ac.Magnitude
				or crossV.Magnitude < 1e-6 then
				return
			end
			local right = crossV.Unit
			local up = bc:Cross(right).Unit
			local back = bc.Unit
			local height = math.abs(ab:Dot(up))
			local upN = if right.Y >= 0 then right else -right
			local shift = -upN * (thickness / 2)
			local function wedge(pos, rx, vz, depth)
				if aborted or depth < 0.01 or height < 0.01 then
					return
				end
				local w = Instance.new("WedgePart")
				w.Anchored = true
				w.TopSurface = SMOOTH
				w.BottomSurface = SMOOTH
				w.Name = "Fill"
				w.Color = color
				w.Material = material
				w.MaterialVariant = mVariant
				w.Size = Vector3.new(thickness, height, depth)
				w.CFrame = CFrame.fromMatrix(pos + shift, rx, up, vz)
				safeParent(w)
			end
			wedge((a2 + b2) / 2, right, back, math.abs(ab:Dot(back)))
			wedge((a2 + c2) / 2, -right, -back, math.abs(ac:Dot(back)))
		end
		-- Planar rectangle fast path: one box Part covers what would otherwise take
		-- four WedgeParts. Every asphalt/curb quad on a straight flat run hits this.
		local function quad(p1, p2, p3, p4, color, material, mVariant, thickness)
			if aborted then
				return
			end
			local e1, e2 = p2 - p1, p3 - p2
			local e1len, e2len = e1.Magnitude, e2.Magnitude
			if e1len > 1e-4 and e2len > 1e-4
				and (e1 + (p4 - p3)).Magnitude < 1e-4
				and (e2 + (p1 - p4)).Magnitude < 1e-4
				and math.abs(e1:Dot(e2)) < 1e-4 * e1len * e2len then
				local upN = e2:Cross(e1).Unit
				if upN.Y < 0 then
					upN = -upN
				end
				local center = (p1 + p2 + p3 + p4) / 4 - upN * (thickness / 2)
				local w = createPart(
					"Fill",
					color,
					material,
					Vector3.new(e1len, thickness, e2len),
					CFrame.fromMatrix(center, e1 / e1len, upN)
				)
				w.MaterialVariant = mVariant
				safeParent(w)
				return
			end
			tri(p1, p2, p3, color, material, mVariant, thickness)
			tri(p1, p3, p4, color, material, mVariant, thickness)
		end
		-- Quad dengan dukungan transisi ketebalan mulus (thickA di tepi p1-p2, thickB di tepi p3-p4):
		-- dasar bawah tetap 100% datar sejajar lantai/Node (0% tembus lantai), atas melandai mulus!
		local function taperQuad(p1, p2, p3, p4, thickA, thickB, color, material, mVariant)
			if aborted then
				return
			end
			if math.abs(thickB - thickA) < 1e-4 then
				quad(p1, p2, p3, p4, color, material, mVariant, thickA)
				return
			end
			-- Fast path lurus datar (baik aspal maupun trotoar/kanstin): pakai tinggi aktual dari lantai `bottom`
			if not hasVerticality
				and math.abs(p1.Y - p2.Y) < 1e-3
				and math.abs(p3.Y - p4.Y) < 1e-3 then
				local actA = p1.Y - bottom
				local actB = p3.Y - bottom
				if actA > 0.05 and actB > 0.05 then
					local eW = Vector3.new(p2.X - p1.X, 0, p2.Z - p1.Z)
					local eW2 = Vector3.new(p3.X - p4.X, 0, p3.Z - p4.Z)
					local eL = Vector3.new(p3.X - p2.X, 0, p3.Z - p2.Z)
					local wLen = eW.Magnitude
					local lLen = eL.Magnitude
					if wLen > 1e-4 and lLen > 1e-4
						and (eW - eW2).Magnitude < 1e-3
						and math.abs(eW:Dot(eL)) < 1e-3 * wLen * lLen then
						local hMin = math.min(actA, actB)
						local hMax = math.max(actA, actB)
						local dh = hMax - hMin
						local cx = (p1.X + p2.X + p3.X + p4.X) * 0.25
						local cz = (p1.Z + p2.Z + p3.Z + p4.Z) * 0.25
						if dh >= 0.05 then
							-- 1 Part kotak alas (0..hMin) + 1 WedgePart ramp (hMin..hMax): collider & visual akurat 100%
							local baseP = createPart(
								"Fill",
								color,
								material,
								Vector3.new(wLen, hMin, lLen),
								CFrame.fromMatrix(Vector3.new(cx, bottom + hMin * 0.5, cz), eW / wLen, Vector3.yAxis)
							)
							baseP.MaterialVariant = mVariant
							safeParent(baseP)
							-- LookVector (-Z) menunjuk ke ujung RENDAH; BackVector (+Z) ke dinding tinggi
							local lookDir = if actB > actA then -(eL / lLen) else (eL / lLen)
							local rightDir = lookDir:Cross(Vector3.yAxis).Unit
							local w = Instance.new("WedgePart")
							w.Anchored = true
							w.TopSurface = SMOOTH
							w.BottomSurface = SMOOTH
							w.Name = "Fill"
							w.Color = color
							w.Material = material
							w.MaterialVariant = mVariant
							w.Size = Vector3.new(wLen, dh, lLen)
							w.CFrame = CFrame.fromMatrix(
								Vector3.new(cx, bottom + hMin + dh * 0.5, cz),
								rightDir,
								Vector3.yAxis,
								-lookDir
							)
							safeParent(w)
							return
						elseif dh > 1e-4 then
							-- WedgePart < 0.05 stud terkena inflasi collider 0.05 di Roblox Physics;
							-- pakai alas inset 0.002 + top slab miring setebal penuh hMin agar dinding samping 1 bidang mulus!
							local topThick = math.max(hMin, 0.055)
							quad(p1, p2, p3, p4, color, material, mVariant, topThick)
							local baseThick = math.min(hMin, math.max(dh + 0.08, 0.1))
							local baseW = math.max(wLen - 0.004, wLen * 0.99)
							local baseP = createPart(
								"Fill",
								color,
								material,
								Vector3.new(baseW, baseThick, lLen),
								CFrame.fromMatrix(Vector3.new(cx, bottom + baseThick * 0.5, cz), eW / wLen, Vector3.yAxis)
							)
							baseP.MaterialVariant = mVariant
							safeParent(baseP)
							return
						else
							quad(p1, p2, p3, p4, color, material, mVariant, actA)
							return
						end
					end
				end
			end
			-- Jalur umum 3D (melengkung/menanjak/width-taper): ekstrusi permukaan atas miring setebal
			-- penuh hMin agar dinding samping luar menyatu 1 bidang mulus (P.Y - hMin*cos(a) >= bottom),
			-- ditambah alas dasar tipis ter-inset 0.002 stud di lantai bawah agar 0% celah & 0% Z-fighting!
			local hMin = math.min(thickA, thickB)
			local hMax = math.max(thickA, thickB)
			local dh = hMax - hMin
			local topThick = math.max(hMin, 0.055)
			quad(p1, p2, p3, p4, color, material, mVariant, topThick)
			local baseThick = math.min(hMin, math.max(dh + 0.08, 0.1))
			local liftA = thickA - baseThick
			local liftB = thickB - baseThick
			if liftA >= -1e-4 and liftB >= -1e-4 then
				local wVecA = p2 - p1
				local wLenA = wVecA.Magnitude
				local inA = if wLenA > 0.06 then (wVecA / wLenA) * 0.002 else Vector3.zero
				local wVecB = p3 - p4
				local wLenB = wVecB.Magnitude
				local inB = if wLenB > 0.06 then (wVecB / wLenB) * 0.002 else Vector3.zero
				quad(
					p1 + inA - Vector3.new(0, liftA, 0),
					p2 - inA - Vector3.new(0, liftA, 0),
					p3 - inB - Vector3.new(0, liftB, 0),
					p4 + inB - Vector3.new(0, liftB, 0),
					color, material, mVariant, baseThick
				)
			end
		end

		--[[
			Draw the actual road
		--]]
		-- Bangun daftar marka dinamis per-slice dari 3 zona independen: Center, Side, dan Edge.
		-- Setiap marka menggunakan fungsi latAt(sliceIdx) + rentang aktif [uMin, uMax] agar
		-- marka tepi selalu mengikuti kontur penyempitan/pelebaran dan marka pembagi lajur
		-- yang berkurang berhenti rapi di zona transisi tanpa menabrak tepi jalan.
		local laneMarkings = {}
		local function addDynamicBundle(
			baseLatFn: (number) -> number,
			cfg,
			uMin: number,
			uMax: number,
			skipBoundary: boolean?,
			zoneKind: string?
		)
			if cfg.style == "Off" or uMax - uMin <= 1e-4 then
				return
			end
			local n = cfg.lines
			local w = cfg.width
			local lineSpacing = math.max(w * 0.75, 0.35)
			local pitch = w + lineSpacing
			local isDotted = cfg.style == "Dashed"
			for k = 1, n do
				local offset = (k - (n + 1) * 0.5) * pitch
				table.insert(laneMarkings, {
					latAt = function(sliceIdx: number): number
						return baseLatFn(sliceIdx) + offset
					end,
					uMin = uMin,
					uMax = uMax,
					color = cfg.color,
					material = cfg.material,
					width = w,
					isDotted = isDotted,
					dashLength = cfg.length,
					dashGap = cfg.gap,
					skipAsphaltBoundary = skipBoundary,
					zoneKind = zoneKind or "Side",
				})
			end
		end

		local edgeN = edgeCfg.lines
		local edgeW = edgeCfg.width
		local edgePitch = edgeW + math.max(edgeW * 0.75, 0.35)
		local edgeBundleHalf = ((edgeN - 1) * edgePitch + edgeW) * 0.5
		local rawEdgeOffset = if type(attributes.EdgeMarkOffset) == "number" then attributes.EdgeMarkOffset else 2.2
		local function edgeBaseLatForHalf(rHalf: number): number
			if effShoulderW > 0.01 then
				-- Saat bahu jalan (Hard Shoulder) aktif, garis Edge duduk tepat di batas lajur & bahu jalan
				return math.max(0.1, rHalf - effShoulderW - edgeBundleHalf)
			end
			local eo = math.clamp(rawEdgeOffset, 0, math.max(0, rHalf - edgeBundleHalf - 0.1))
			return math.max(0.1, rHalf - eo - edgeBundleHalf)
		end

		local centerBundleHalf = if centerCfg.style ~= "Off"
			then (((centerCfg.lines - 1) * (centerCfg.width + math.max(centerCfg.width * 0.75, 0.35)) + centerCfg.width) * 0.5)
			else 0

		-- 1. Edge Marker (kiri & kanan dekat trotoar/bahu — selalu menerus mengikuti lebar aspal per-slice)
		addDynamicBundle(function(idx: number)
			return -edgeBaseLatForHalf(sliceRoadHalfs[idx])
		end, edgeCfg, 0, 1, true, "Edge")
		addDynamicBundle(function(idx: number)
			return edgeBaseLatForHalf(sliceRoadHalfs[idx])
		end, edgeCfg, 0, 1, true, "Edge")

		-- 2. Center Marker: bila Center Median aktif, garis tengah otomatis terbelah menjadi
		-- sepasang garis tepi dalam di kiri & kanan median (bukan terkubur di bawah barrier!).
		local function zeroLat(_idx: number): number
			return 0
		end
		if effMedianW > 0.01 then
			local innerLat = math.max(0.2, medHalf - centerBundleHalf)
			addDynamicBundle(function(_idx: number)
				return -innerLat
			end, centerCfg, 0, 1, true, "Center")
			addDynamicBundle(function(_idx: number)
				return innerLat
			end, centerCfg, 0, 1, true, "Center")
		else
			local startHasCenter = (lanesStart % 2 == 0) or (lanesStart == 1)
			local endHasCenter = (lanesEnd % 2 == 0) or (lanesEnd == 1)
			if startHasCenter and endHasCenter then
				addDynamicBundle(zeroLat, centerCfg, 0, 1, true, "Center")
			elseif startHasCenter then
				addDynamicBundle(zeroLat, centerCfg, 0, 0.5, true, "Center")
			elseif endHasCenter then
				addDynamicBundle(zeroLat, centerCfg, 0.5, 1, true, "Center")
			end
		end

		-- 3. Side Marker (pembagi antar lajur untuk Traffic Lanes >= 3 di salah satu atau kedua ujung)
		local function sideOffsetsFor(nLanes: number, lW: number): { number }
			local list: { number } = {}
			if nLanes < 3 then
				return list
			end
			if effMedianW > 0.01 then
				local lanesEach = math.floor(nLanes / 2)
				local eachSpan = (nLanes * lW) * 0.5
				local stepLW = eachSpan / math.max(lanesEach, 1)
				for i = 1, lanesEach - 1 do
					table.insert(list, medHalf + i * stepLW)
				end
			elseif nLanes % 2 == 0 then
				local half = nLanes / 2
				for i = 1, half - 1 do
					table.insert(list, i * lW)
				end
			else
				local perSide = (nLanes - 1) / 2
				local halfLW = lW * 0.5
				for i = 1, perSide do
					table.insert(list, halfLW + (i - 1) * lW)
				end
			end
			return list
		end
		local startSides = sideOffsetsFor(lanesStart, laneWStart)
		local endSides = sideOffsetsFor(lanesEnd, laneWEnd)
		local commonSides = math.min(#startSides, #endSides)
		local minSafeSideLat = if effMedianW > 0.01 then (medHalf + 1.0) else 1.1
		-- Garis pembagi yang ada di kedua ujung: interpolasi lateral mulus mengikuti kurva taper
		for k = 1, commonSides do
			local lat0 = startSides[k]
			local lat1 = endSides[k]
			for _, sgn in { -1, 1 } do
				addDynamicBundle(function(idx: number)
					local t = widthTaperT(sliceUs[idx])
					local raw = lat0 + (lat1 - lat0) * t
					local maxSafe = math.max(minSafeSideLat, edgeBaseLatForHalf(sliceRoadHalfs[idx]) - 1.0)
					return sgn * math.clamp(raw, minSafeSideLat, maxSafe)
				end, sideCfg, 0, 1, true)
			end
		end
		-- Garis pembagi ekstra yang hanya ada di ujung Blue (berkurang menuju Red): berhenti rapi di zona transisi
		local usableStart = math.max(roadHalfStart - effShoulderW - medHalf, 0.1)
		local usableEnd = math.max(roadHalfEnd - effShoulderW - medHalf, 0.1)
		for k = commonSides + 1, #startSides do
			local lat0 = startSides[k]
			local ratio0 = (lat0 - medHalf) / usableStart
			local uStop = 0.55
			for idx = 1, totalNumSegments + 1 do
				local rH = sliceRoadHalfs[idx]
				local curLat = medHalf + ratio0 * math.max(rH - effShoulderW - medHalf, 0)
				if curLat > edgeBaseLatForHalf(rH) - 1.1 or curLat < minSafeSideLat then
					uStop = math.min(uStop, sliceUs[math.max(1, idx - 1)])
					break
				end
			end
			if uStop > 0.05 then
				for _, sgn in { -1, 1 } do
					addDynamicBundle(function(idx: number)
						local rH = sliceRoadHalfs[idx]
						local curLat = medHalf + ratio0 * math.max(rH - effShoulderW - medHalf, 0)
						local maxSafe = math.max(minSafeSideLat, edgeBaseLatForHalf(rH) - 1.0)
						return sgn * math.clamp(curLat, minSafeSideLat, maxSafe)
					end, sideCfg, 0, uStop, true)
				end
			end
		end
		-- Garis pembagi ekstra yang hanya ada di ujung Red (bertambah dari Blue): muncul rapi di zona transisi
		for k = commonSides + 1, #endSides do
			local lat1 = endSides[k]
			local ratio1 = (lat1 - medHalf) / usableEnd
			local uStart = 0.45
			for idx = totalNumSegments + 1, 1, -1 do
				local rH = sliceRoadHalfs[idx]
				local curLat = medHalf + ratio1 * math.max(rH - effShoulderW - medHalf, 0)
				if curLat > edgeBaseLatForHalf(rH) - 1.1 or curLat < minSafeSideLat then
					uStart = math.max(uStart, sliceUs[math.min(totalNumSegments + 1, idx + 1)])
					break
				end
			end
			if uStart < 0.95 then
				for _, sgn in { -1, 1 } do
					addDynamicBundle(function(idx: number)
						local rH = sliceRoadHalfs[idx]
						local curLat = medHalf + ratio1 * math.max(rH - effShoulderW - medHalf, 0)
						local maxSafe = math.max(minSafeSideLat, edgeBaseLatForHalf(rH) - 1.0)
						return sgn * math.clamp(curLat, minSafeSideLat, maxSafe)
					end, sideCfg, uStart, 1, true)
				end
			end
		end

		-- Permukaan aspal: batas fraksi ternormalisasi [-1, +1] sehingga selalu mengikuti
		-- lebar aspal per-slice `sliceRoadHalfs[i]` pada jalan konstan maupun width taper.
		local asphaltFracs: { number }
		if hasVerticality then
			asphaltFracs = { -1, 0, 1 }
		else
			asphaltFracs = { -1, 1 }
		end

		-- Twist makes strip quads non-planar, and their triangles crease visibly
		-- when a strip is wide (e.g. one wide lane). Twist comes from the ends
		-- having different bank, but also geometrically from changing heading
		-- while climbing (roll about the chord ~ heading change * sin(pitch)), so
		-- measure it directly from the slice frames: the angle between adjacent
		-- slices' lateral axes in the plane perpendicular to the segment chord.
		-- When the worst per-segment twist would push a strip's corners too far
		-- out of plane, fall back to subdividing the surface into multiple
		-- narrower strips, like extra lanes' worth of tessellation.
		local maxSegmentTwist = 0
		for i = 1, totalNumSegments do
			local a, b = sliceCFrames[i], sliceCFrames[i + 1]
			local chord = b.Position - a.Position
			if chord.Magnitude > 1e-4 then
				local axis = chord.Unit
				local la = a.RightVector - axis * a.RightVector:Dot(axis)
				local lb = b.RightVector - axis * b.RightVector:Dot(axis)
				if la.Magnitude > 1e-4 and lb.Magnitude > 1e-4 then
					local twist = math.acos(math.clamp(la.Unit:Dot(lb.Unit), -1, 1))
					maxSegmentTwist = math.max(maxSegmentTwist, twist)
				end
			end
		end
		if maxSegmentTwist > 0.001 then
			-- Corner deviation of a strip of width w twisted by t is ~(w/2)*sin(t/2)
			local twistDeviation = MAX_TWIST_DEVIATION * maxAngle / math.rad(10)
			local maxStripWidth = (2 * twistDeviation) / math.sin(math.min(maxSegmentTwist, math.pi) / 2)
			local subdivided = { asphaltFracs[1] }
			for i = 2, #asphaltFracs do
				local a, b = asphaltFracs[i - 1], asphaltFracs[i]
				local spanW = (b - a) * maxRoadHalfWidth
				local pieces = math.max(math.ceil(spanW / maxStripWidth - 0.01), 1)
				for piece = 1, pieces - 1 do
					table.insert(subdivided, a + (b - a) * piece / pieces)
				end
				table.insert(subdivided, b)
			end
			asphaltFracs = subdivided
		end

		for segIndex = 1, totalNumSegments do
			local thisSlice = sliceCFrames[segIndex]
			local nextSlice = sliceCFrames[segIndex + 1]
			local thickA = sliceThicks[segIndex]
			local thickB = sliceThicks[segIndex + 1]
			local rHalfA = sliceRoadHalfs[segIndex]
			local rHalfB = sliceRoadHalfs[segIndex + 1]

			if effShoulderW > 0.01 then
				-- Pisahkan badan jalan utama & 2 bahu jalan luar tanpa tumpang tindih (0% Z-fighting)
				local mainHalfA = math.max(0.1, rHalfA - effShoulderW)
				local mainHalfB = math.max(0.1, rHalfB - effShoulderW)
				for boundIndex = 1, #asphaltFracs - 1 do
					local f0 = asphaltFracs[boundIndex]
					local f1 = asphaltFracs[boundIndex + 1]
					local leftA, rightA = f0 * mainHalfA, f1 * mainHalfA
					local leftB, rightB = f0 * mainHalfB, f1 * mainHalfB
					if math.max(rightA - leftA, rightB - leftB) > 0.01 then
						taperQuad(
							thisSlice * Vector3.new(leftA, hRoadTop, 0),
							thisSlice * Vector3.new(rightA, hRoadTop, 0),
							nextSlice * Vector3.new(rightB, hRoadTop, 0),
							nextSlice * Vector3.new(leftB, hRoadTop, 0),
							thickA,
							thickB,
							roadColor,
							roadMaterial,
							roadMaterialVariant
						)
					end
				end
				-- Bahu jalan kiri [-rHalf, -mainHalf] & kanan [+mainHalf, +rHalf]
				taperQuad(
					thisSlice * Vector3.new(-rHalfA, hRoadTop, 0),
					thisSlice * Vector3.new(-mainHalfA, hRoadTop, 0),
					nextSlice * Vector3.new(-mainHalfB, hRoadTop, 0),
					nextSlice * Vector3.new(-rHalfB, hRoadTop, 0),
					thickA, thickB, shoulderColor, roadMaterial, roadMaterialVariant
				)
				taperQuad(
					thisSlice * Vector3.new(mainHalfA, hRoadTop, 0),
					thisSlice * Vector3.new(rHalfA, hRoadTop, 0),
					nextSlice * Vector3.new(rHalfB, hRoadTop, 0),
					nextSlice * Vector3.new(mainHalfB, hRoadTop, 0),
					thickA, thickB, shoulderColor, roadMaterial, roadMaterialVariant
				)
			else
				for boundIndex = 1, #asphaltFracs - 1 do
					local f0 = asphaltFracs[boundIndex]
					local f1 = asphaltFracs[boundIndex + 1]
					local leftA, rightA = f0 * rHalfA, f1 * rHalfA
					local leftB, rightB = f0 * rHalfB, f1 * rHalfB
					if math.max(rightA - leftA, rightB - leftB) > 0.01 then
						taperQuad(
							thisSlice * Vector3.new(leftA, hRoadTop, 0),
							thisSlice * Vector3.new(rightA, hRoadTop, 0),
							nextSlice * Vector3.new(rightB, hRoadTop, 0),
							nextSlice * Vector3.new(leftB, hRoadTop, 0),
							thickA,
							thickB,
							roadColor,
							roadMaterial,
							roadMaterialVariant
						)
					end
				end
			end
		end

		-- Helper panjang busur kumulatif pada fungsi offset lateral & tinggi per-slice
		local function buildArcLengthsFn(latFn: (number) -> number, yOffset: number | ((number) -> number)): { number }
			local arc = { [1] = 0 }
			local isFn = type(yOffset) == "function"
			for i = 1, totalNumSegments do
				local yA = if isFn then (yOffset :: (number) -> number)(i) else (yOffset :: number)
				local yB = if isFn then (yOffset :: (number) -> number)(i + 1) else (yOffset :: number)
				local a = sliceCFrames[i] * Vector3.new(latFn(i), yA, 0)
				local b = sliceCFrames[i + 1] * Vector3.new(latFn(i + 1), yB, 0)
				arc[i + 1] = arc[i] + (b - a).Magnitude
			end
			return arc
		end

		local centerlineArcLength = buildArcLengthsFn(zeroLat, hRoadTop + MARK_Y_OFFSET)

		-- Side Path / Trotoar + Kanstin (Curb) kiri & kanan: tebal padat penuh sejajar dasar `roadThickness` (-Y),
		-- dan mengikuti penyempitan/pelebaran lebar jalan maupun lebar trotoar per-slice!
		local hasLeftSide = maxSidewalkWidth > 0.01 and (sidewalkSide == "Both" or sidewalkSide == "Left")
		local hasRightSide = maxSidewalkWidth > 0.01 and (sidewalkSide == "Both" or sidewalkSide == "Right")
		local hasCurb = curbStyle ~= "Off" and maxSidewalkWidth > 0.2
		local function effCurbAt(idx: number): number
			if not hasCurb then
				return 0
			end
			local sw = sliceSwWidths[idx]
			if sw <= 0.2 then
				return 0
			end
			return math.min(curbWidth, sw * 0.6)
		end
		local function walkBoundsAt(idx: number): (number, number)
			local rH = sliceRoadHalfs[idx]
			local sw = sliceSwWidths[idx]
			local cW = effCurbAt(idx)
			return rH + cW, rH + sw
		end

		if maxSidewalkWidth > 0.01 then
			-- Subdivisi fraksi lebar trotoar [0, 1] saat jalan menanjak/melengkung agar marka trotoar tidak tenggelam
			local swFracs: { number } = { 0, 1 }
			if hasVerticality or totalCost >= 0.01 then
				if swMarkCfg.style ~= "Off" then
					if swMarkAlign == "Inner" then
						table.insert(swFracs, 0.25)
					elseif swMarkAlign == "Outer" then
						table.insert(swFracs, 0.75)
					else
						table.insert(swFracs, 0.5)
					end
					table.sort(swFracs)
				end
				if maxSegmentTwist > 0.001 then
					local swTwistDev = 0.06 * maxAngle / math.rad(10)
					local maxSWStrip = math.max(0.8, (2 * swTwistDev) / math.sin(math.min(maxSegmentTwist, math.pi) / 2))
					local subSW = { swFracs[1] }
					for idx = 2, #swFracs do
						local a, b = swFracs[idx - 1], swFracs[idx]
						local spanW = (b - a) * maxSidewalkWidth
						local pieces = math.max(math.ceil(spanW / maxSWStrip - 0.01), 1)
						for piece = 1, pieces - 1 do
							table.insert(subSW, a + (b - a) * piece / pieces)
						end
						table.insert(subSW, b)
					end
					swFracs = subSW
				end
			end

			for _, sgn in { -1, 1 } do
				local drawSide = (sgn < 0 and hasLeftSide) or (sgn > 0 and hasRightSide)
				if not drawSide then
					-- Jika salah satu sisi dimatikan, isi bahu setinggi jalan agar bounding width tetap pas
					for i = 1, totalNumSegments do
						if math.max(sliceSwWidths[i], sliceSwWidths[i + 1]) <= 0.01 then
							continue
						end
						local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
						local inA, outA = sgn * sliceRoadHalfs[i], sgn * sliceHalfWidths[i]
						local inB, outB = sgn * sliceRoadHalfs[i + 1], sgn * sliceHalfWidths[i + 1]
						taperQuad(
							fa * Vector3.new(inA, hRoadTop, 0),
							fa * Vector3.new(outA, hRoadTop, 0),
							fb * Vector3.new(outB, hRoadTop, 0),
							fb * Vector3.new(inB, hRoadTop, 0),
							sliceThicks[i], sliceThicks[i + 1],
							roadColor, roadMaterial, roadMaterialVariant
						)
					end
					continue
				end
				-- Badan trotoar mundur selebar effCurbAt agar 0% overlap / 0% Z-fighting dengan kanstin;
				-- tinggi permukaan atas memakai sliceSideHeights[i] agar saat SW->0 trotoar melandai rata ke aspal!
				for i = 1, totalNumSegments do
					if aborted then
						break
					end
					local wInA, wOutA = walkBoundsAt(i)
					local wInB, wOutB = walkBoundsAt(i + 1)
					local spanA = wOutA - wInA
					local spanB = wOutB - wInB
					if math.max(spanA, spanB) <= 0.02 then
						continue
					end
					local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
					local hSideA = sliceSideHeights[i]
					local hSideB = sliceSideHeights[i + 1]
					local sideTA = sliceThicks[i] + hSideA
					local sideTB = sliceThicks[i + 1] + hSideB
					for bIdx = 1, #swFracs - 1 do
						local f0 = swFracs[bIdx]
						local f1 = swFracs[bIdx + 1]
						local b0A = sgn * (wInA + f0 * spanA)
						local b1A = sgn * (wInA + f1 * spanA)
						local b0B = sgn * (wInB + f0 * spanB)
						local b1B = sgn * (wInB + f1 * spanB)
						taperQuad(
							fa * Vector3.new(b0A, hSideA, 0),
							fa * Vector3.new(b1A, hSideA, 0),
							fb * Vector3.new(b1B, hSideB, 0),
							fb * Vector3.new(b0B, hSideB, 0),
							sideTA,
							sideTB,
							sidewalkColor,
							sidewalkMaterial,
							sidewalkMaterialVariant
						)
					end
				end
				-- Bibir Kanstin / Curb (1 warna Solid atau belang 2 warna Striped)
				if hasCurb and not aborted then
					if curbStyle == "Striped" then
						-- Pakai panjang busur sisi kanstin sendiri agar di tikungan maupun taper panjang belang seragam
						local curbArc = buildArcLengthsFn(function(idx: number)
							return sgn * (sliceRoadHalfs[idx] + effCurbAt(idx) * 0.5)
						end, function(idx: number)
							return sliceSideHeights[idx]
						end)
						local emittedCurb = 0
						for i = 1, totalNumSegments do
							if aborted then
								break
							end
							parameters:Pause()
							local cWA, cWB = effCurbAt(i), effCurbAt(i + 1)
							if math.max(cWA, cWB) <= 0.02 then
								continue
							end
							local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
							local s0 = curbArc[i]
							local s1 = curbArc[i + 1]
							local ds = s1 - s0
							if ds < 1e-4 then
								continue
							end
							local hSideA, hSideB = sliceSideHeights[i], sliceSideHeights[i + 1]
							local inA, outA = sgn * sliceRoadHalfs[i], sgn * (sliceRoadHalfs[i] + cWA)
							local inB, outB = sgn * sliceRoadHalfs[i + 1], sgn * (sliceRoadHalfs[i + 1] + cWB)
							local kStart = math.floor(s0 / curbStripeLength)
							local kEnd = math.floor(s1 / curbStripeLength)
							for k = kStart, kEnd do
								if aborted then
									break
								end
								local blkA = math.max(s0, k * curbStripeLength)
								local blkB = math.min(s1, (k + 1) * curbStripeLength)
								if blkB - blkA > 0.03 then
									local u0 = (blkA - s0) / ds
									local u1 = (blkB - s0) / ds
									local cfA = fa:Lerp(fb, u0)
									local cfB = fa:Lerp(fb, u1)
									local col = if (k % 2 == 0) then curbColor1 else curbColor2
									local h0 = hSideA + (hSideB - hSideA) * u0
									local h1 = hSideA + (hSideB - hSideA) * u1
									local curbTA = sliceThicks[i] + (sliceThicks[i + 1] - sliceThicks[i]) * u0 + h0
									local curbTB = sliceThicks[i] + (sliceThicks[i + 1] - sliceThicks[i]) * u1 + h1
									local in0 = inA + (inB - inA) * u0
									local out0 = outA + (outB - outA) * u0
									local in1 = inA + (inB - inA) * u1
									local out1 = outA + (outB - outA) * u1
									taperQuad(
										cfA * Vector3.new(in0, h0, 0),
										cfA * Vector3.new(out0, h0, 0),
										cfB * Vector3.new(out1, h1, 0),
										cfB * Vector3.new(in1, h1, 0),
										curbTA,
										curbTB,
										col,
										curbMaterial,
										""
									)
									emittedCurb += 1
									if emittedCurb >= 450 then
										break
									end
									if emittedCurb % 25 == 0 then
										parameters:Pause()
									end
								end
							end
							if emittedCurb >= 450 then
								break
							end
						end
					else
						for i = 1, totalNumSegments do
							if aborted then
								break
							end
							local cWA, cWB = effCurbAt(i), effCurbAt(i + 1)
							if math.max(cWA, cWB) <= 0.02 then
								continue
							end
							local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
							local hSideA, hSideB = sliceSideHeights[i], sliceSideHeights[i + 1]
							local inA, outA = sgn * sliceRoadHalfs[i], sgn * (sliceRoadHalfs[i] + cWA)
							local inB, outB = sgn * sliceRoadHalfs[i + 1], sgn * (sliceRoadHalfs[i + 1] + cWB)
							taperQuad(
								fa * Vector3.new(inA, hSideA, 0),
								fa * Vector3.new(outA, hSideA, 0),
								fb * Vector3.new(outB, hSideB, 0),
								fb * Vector3.new(inB, hSideB, 0),
								sliceThicks[i] + hSideA,
								sliceThicks[i + 1] + hSideB,
								curbColor1,
								curbMaterial,
								""
							)
						end
					end
				end
			end

			-- Nat Beton Melintang (Tile Joints) pakai panjang busur masing-masing sisi trotoar
			if swJointsEnabled and not aborted then
				local jointColor = sidewalkColor:Lerp(Color3.fromRGB(22, 24, 28), 0.42)
				for _, sgn in { -1, 1 } do
					local drawSide = (sgn < 0 and hasLeftSide) or (sgn > 0 and hasRightSide)
					if not drawSide or aborted then
						continue
					end
					local walkArc = buildArcLengthsFn(function(idx: number)
						local wIn, wOut = walkBoundsAt(idx)
						return sgn * ((wIn + wOut) * 0.5)
					end, function(idx: number)
						return sliceSideHeights[idx] + JOINT_Y_OFFSET
					end)
					local totalSideArc = walkArc[totalNumSegments + 1] or 0
					if totalSideArc <= swJointSpacing then
						continue
					end
					local segCursor = 1
					local emittedJoints = 0
					local kMax = math.floor((totalSideArc - 0.5) / swJointSpacing)
					for k = 1, kMax do
						if aborted then
							break
						end
						local sTarget = k * swJointSpacing
						while segCursor < totalNumSegments and walkArc[segCursor + 1] < sTarget do
							segCursor += 1
						end
						local s0 = walkArc[segCursor]
						local s1 = walkArc[segCursor + 1]
						local ds = s1 - s0
						if ds > 1e-4 then
							local u = math.clamp((sTarget - s0) / ds, 0, 1)
							local wInA, wOutA = walkBoundsAt(segCursor)
							local wInB, wOutB = walkBoundsAt(segCursor + 1)
							local wIn = wInA + (wInB - wInA) * u
							local wOut = wOutA + (wOutB - wOutA) * u
							if wOut - wIn > 0.2 then
								local hSide = sliceSideHeights[segCursor] + (sliceSideHeights[segCursor + 1] - sliceSideHeights[segCursor]) * u
								local cf = sliceCFrames[segCursor]:Lerp(sliceCFrames[segCursor + 1], u)
								local pIn = cf * Vector3.new(sgn * wIn, hSide + JOINT_Y_OFFSET, 0)
								local pOut = cf * Vector3.new(sgn * wOut, hSide + JOINT_Y_OFFSET, 0)
								local spanLen = (pOut - pIn).Magnitude
								if spanLen > 0.1 then
									local jp = createPart(
										"SidewalkJoint",
										jointColor,
										Enum.Material.SmoothPlastic,
										Vector3.new(spanLen, JOINT_THICKNESS, 0.14),
										CFrame.lookAt((pIn + pOut) * 0.5, pOut, cf.UpVector) * CFrame.Angles(0, -math.pi / 2, 0)
									)
									jp.CanCollide = false
									safeParent(jp)
								end
								emittedJoints += 1
								if emittedJoints >= 300 then
									break
								end
								if emittedJoints % 25 == 0 then
									parameters:Pause()
								end
							end
						end
					end
				end
			end

			-- Trotoar Marker (Guiding Block / Bike Lane / Neon Accent) mengikuti tinggi & lebar trotoar per-slice
			if swMarkCfg.style ~= "Off" and not aborted then
				local n = swMarkCfg.lines
				local maxWalkSpan = math.max(maxSidewalkWidth - (if hasCurb then math.min(curbWidth, maxSidewalkWidth * 0.6) else 0), 0)
				if maxWalkSpan > 0.25 then
					local mw = math.min(swMarkCfg.width, maxWalkSpan * 0.8)
					local pitch = mw + math.max(mw * 0.75, 0.3)
					local bundleHalf = ((n - 1) * pitch + mw) * 0.5
					local function swBaseDistAt(idx: number): (number, number)
						local wIn, wOut = walkBoundsAt(idx)
						local span = wOut - wIn
						if span <= 0.25 then
							return (wIn + wOut) * 0.5, span
						end
						local baseDist: number
						if swMarkAlign == "Inner" then
							baseDist = wIn + bundleHalf + 0.35 + swMarkOffset
						elseif swMarkAlign == "Outer" then
							baseDist = wOut - bundleHalf - 0.35 - swMarkOffset
						else
							baseDist = (wIn + wOut) * 0.5 + swMarkOffset
						end
						local minDist = wIn + bundleHalf
						local maxDist = math.max(minDist, wOut - bundleHalf)
						return math.clamp(baseDist, minDist, maxDist), span
					end

					local isDottedSW = swMarkCfg.style == "Dashed"
					local mDashLen = swMarkCfg.length
					local mDashGap = swMarkCfg.gap
					local mPeriod = mDashLen + mDashGap
					local function yMarkAt(idx: number): number
						return sliceSideHeights[idx] + MARK_Y_OFFSET
					end

					local function emitSWMark(pStart: Vector3, pEnd: Vector3, upVec: Vector3)
						if aborted then
							return
						end
						local segLen = (pEnd - pStart).Magnitude
						if segLen < 0.05 then
							return
						end
						local part = createPart(
							"SidewalkMarking",
							swMarkCfg.color,
							swMarkCfg.material,
							Vector3.new(segLen, MARK_THICKNESS, mw),
							CFrame.lookAt((pStart + pEnd) * 0.5, pEnd, upVec) * CFrame.Angles(0, -math.pi / 2, 0)
						) :: BasePart
						part.CanCollide = false
						safeParent(part)
					end

					for _, sgn in { -1, 1 } do
						local drawSide = (sgn < 0 and hasLeftSide) or (sgn > 0 and hasRightSide)
						if not drawSide or aborted then
							continue
						end
						for kLine = 1, n do
							if aborted then
								break
							end
							local lineOff = (kLine - (n + 1) * 0.5) * pitch
							local function latAtSW(idx: number): number
								local bDist = swBaseDistAt(idx)
								return sgn * (bDist + lineOff)
							end
							if isDottedSW then
								local swMarkArc = buildArcLengthsFn(latAtSW, yMarkAt)
								local phaseShift = -mDashGap * 0.5
								local emittedSW = 0
								for i = 1, totalNumSegments do
									if aborted then
										break
									end
									parameters:Pause()
									local _, spanA = swBaseDistAt(i)
									local _, spanB = swBaseDistAt(i + 1)
									if math.min(spanA, spanB) < mw + 0.1 then
										continue
									end
									local pa = sliceCFrames[i] * Vector3.new(latAtSW(i), yMarkAt(i), 0)
									local pb = sliceCFrames[i + 1] * Vector3.new(latAtSW(i + 1), yMarkAt(i + 1), 0)
									local s0 = swMarkArc[i]
									local s1 = swMarkArc[i + 1]
									local ds = s1 - s0
									if (pb - pa).Magnitude < 1e-4 or ds < 1e-4 then
										continue
									end
									local a = s0 + phaseShift
									local b = s1 + phaseShift
									for k = math.floor(a / mPeriod), math.floor(b / mPeriod) do
										if aborted then
											break
										end
										local dashStart = k * mPeriod
										local dashEnd = dashStart + mDashLen
										local clipA = math.max(a, dashStart)
										local clipB = math.min(b, dashEnd)
										if clipB - clipA > 0.05 then
											local u0 = (clipA - a) / ds
											local u1 = (clipB - a) / ds
											local dA = pa:Lerp(pb, u0)
											local dB = pa:Lerp(pb, u1)
											local dLen = (dB - dA).Magnitude
											if dLen > 0.05 then
												local dirUnit = (dB - dA) / dLen
												local padStart = if clipA == a and a > dashStart + 1e-4 then 0.03 else 0
												local padEnd = if clipB == b and b < dashEnd - 1e-4 then 0.03 else 0
												local upRaw = sliceCFrames[i].UpVector:Lerp(sliceCFrames[i + 1].UpVector, (u0 + u1) * 0.5)
												local upVec = if upRaw.Magnitude > 1e-4 then upRaw.Unit else sliceCFrames[i].UpVector
												emitSWMark(dA - dirUnit * padStart, dB + dirUnit * padEnd, upVec)
												emittedSW += 1
												if emittedSW >= 450 then
													break
												end
												if emittedSW % 25 == 0 then
													parameters:Pause()
												end
											end
										end
									end
									if emittedSW >= 450 then
										break
									end
								end
							else
								for i = 1, totalNumSegments do
									if aborted then
										break
									end
									parameters:Pause()
									local _, spanA = swBaseDistAt(i)
									local _, spanB = swBaseDistAt(i + 1)
									if math.min(spanA, spanB) < mw + 0.1 then
										continue
									end
									local pa = sliceCFrames[i] * Vector3.new(latAtSW(i), yMarkAt(i), 0)
									local pb = sliceCFrames[i + 1] * Vector3.new(latAtSW(i + 1), yMarkAt(i + 1), 0)
									local segDist = (pb - pa).Magnitude
									if segDist < 1e-4 then
										continue
									end
									local dirUnit = (pb - pa) / segDist
									local padA = if i > 1 then 0.025 else 0
									local padB = if i < totalNumSegments then 0.025 else 0
									local upRaw = sliceCFrames[i].UpVector + sliceCFrames[i + 1].UpVector
									local upVec = if upRaw.Magnitude > 1e-4 then upRaw.Unit else sliceCFrames[i].UpVector
									emitSWMark(pa - dirUnit * padA, pb + dirUnit * padB, upVec)
								end
							end
						end
					end
				end
			end
		end

		-- Helper Jersey Barrier bertingkat (profil beton tol realistis) untuk Center Median maupun Outer Barrier
		local function emitJerseySegment(
			fa: CFrame,
			fb: CFrame,
			latA: number,
			latB: number,
			yA: number,
			yB: number,
			baseW: number,
			totalH: number,
			col: Color3,
			mat: Enum.Material
		)
			if aborted then
				return
			end
			local p0Base = fa * Vector3.new(latA, yA, 0)
			local p1Base = fb * Vector3.new(latB, yB, 0)
			local segLen = (p1Base - p0Base).Magnitude
			if segLen < 0.05 then
				return
			end
			local upRaw = fa.UpVector + fb.UpVector
			local upVec = if upRaw.Magnitude > 1e-4 then upRaw.Unit else fa.UpVector
			local spanLen = segLen + 0.08
			local tiers = {
				{ w = baseW, h = totalH * 0.20, yMid = totalH * 0.10, c = col:Lerp(Color3.fromRGB(96, 100, 108), 0.20) },
				{ w = baseW * 0.68, h = totalH * 0.26, yMid = totalH * 0.33, c = col },
				{ w = baseW * 0.42, h = totalH * 0.48, yMid = totalH * 0.70, c = col:Lerp(Color3.new(1, 1, 1), 0.05) },
				{ w = baseW * 0.46, h = totalH * 0.06, yMid = totalH * 0.97, c = col:Lerp(Color3.new(1, 1, 1), 0.12) },
			}
			for _, tDef in tiers do
				local aPt = fa * Vector3.new(latA, yA + tDef.yMid, 0)
				local bPt = fb * Vector3.new(latB, yB + tDef.yMid, 0)
				local p = createPart(
					"JerseyBarrier",
					tDef.c,
					mat,
					Vector3.new(tDef.w, tDef.h, spanLen),
					CFrame.lookAt((aPt + bPt) * 0.5, bPt, upVec)
				)
				safeParent(p)
			end
		end

		-- Helper bersama: distribusi jarak props simetris dari kedua ujung (identik untuk Median & Side Props)
		-- + sampling CFrame/lebar berdasarkan jarak busur agar lampu tengah & lampu samping selalu seirama!
		local totalRoadArcLen = centerlineArcLength[totalNumSegments + 1] or 0
		local function computeSymmetricPropDists(totalLen: number, spacing: number, maxCount: number): { number }
			local dists: { number } = {}
			if totalLen < math.max(spacing * 0.45, 6) then
				return dists
			end
			local count = math.clamp(math.round(totalLen / spacing), 1, maxCount)
			local step = totalLen / count
			for k = 1, count do
				table.insert(dists, (k - 0.5) * step)
			end
			return dists
		end

		local function sampleRoadAtArc(sTarget: number): (CFrame, number, number, number)
			local clampedS = math.clamp(sTarget, 0, totalRoadArcLen)
			local lo, hi = 1, totalNumSegments
			while lo < hi do
				local mid = math.floor((lo + hi) * 0.5)
				if centerlineArcLength[mid + 1] < clampedS then
					lo = mid + 1
				else
					hi = mid
				end
			end
			local s0, s1 = centerlineArcLength[lo], centerlineArcLength[lo + 1]
			local t = if s1 - s0 > 1e-5 then math.clamp((clampedS - s0) / (s1 - s0), 0, 1) else 0
			local cf = sliceCFrames[lo]:Lerp(sliceCFrames[lo + 1], t)
			local hw = sliceHalfWidths[lo] + (sliceHalfWidths[lo + 1] - sliceHalfWidths[lo]) * t
			local sw = sliceSwWidths[lo] + (sliceSwWidths[lo + 1] - sliceSwWidths[lo]) * t
			local hSide = sliceSideHeights[lo] + (sliceSideHeights[lo + 1] - sliceSideHeights[lo]) * t
			return cf, hw, sw, hSide
		end

		-- Helper lampu jalan arsitektural (tiang silinder meruncing + lengan cobra-head + flens + LED)
		-- Menggunakan CFrame.fromMatrix(pos, flatX, Vector3.yAxis) yang selalu right-handed (det = +1, 0 normal terbalik!)
		local function emitArchitecturalLamp(
			anchorPos: Vector3,
			armDirX: Vector3,
			poleH: number,
			armReach: number,
			isDouble: boolean,
			pedestalW: number,
			pedestalH: number
		)
			if aborted then
				return
			end
			local flatX = Vector3.new(armDirX.X, 0, armDirX.Z)
			flatX = if flatX.Magnitude > 1e-3 then flatX.Unit else Vector3.xAxis
			local baseCF = CFrame.fromMatrix(anchorPos, flatX, Vector3.yAxis)
			local poleCol = Color3.fromRGB(64, 70, 80)
			local poleTopCol = Color3.fromRGB(76, 82, 92)
			local darkMetal = Color3.fromRGB(46, 50, 58)

			local function makeCyl(name: string, col: Color3, mat: Enum.Material, len: number, dia: number, cf: CFrame, collide: boolean)
				local p = createPart(name, col, mat, Vector3.new(len, dia, dia), cf)
				p.Shape = Enum.PartType.Cylinder
				p.CanCollide = collide
				safeParent(p)
			end

			-- Pedestal beton + pelat flens baja (ditanam sedikit ke bawah agar tidak melayang di tanjakan/tikungan miring)
			if pedestalH > 0.05 then
				local sink = math.min(0.18, pedestalH * 0.4)
				safeParent(createPart("LampBase", Color3.fromRGB(122, 126, 134), Enum.Material.Concrete, Vector3.new(pedestalW, pedestalH + sink, pedestalW), baseCF * CFrame.new(0, (pedestalH - sink) * 0.5, 0)))
			end
			local flangeW = math.max(0.68, pedestalW * 0.86)
			safeParent(createPart("LampFlange", darkMetal, Enum.Material.Metal, Vector3.new(flangeW, 0.14, flangeW), baseCF * CFrame.new(0, pedestalH + 0.07, 0)))

			-- Tiang silinder 2 tingkat meruncing (sumbu panjang Cylinder Roblox = lokal X, putar +90 deg terhadap Z -> +Y)
			local shaftBaseY = pedestalH + 0.14
			local shaftH = math.max(4, poleH - shaftBaseY)
			local lowH = shaftH * 0.46
			local highH = shaftH - lowH + 0.2
			local rotVert = CFrame.Angles(0, 0, math.pi * 0.5)
			makeCyl("LampPoleLower", poleCol, Enum.Material.Metal, lowH, 0.58, baseCF * CFrame.new(0, shaftBaseY + lowH * 0.5, 0) * rotVert, true)
			makeCyl("LampPoleUpper", poleTopCol, Enum.Material.Metal, highH, 0.40, baseCF * CFrame.new(0, shaftBaseY + lowH + highH * 0.5 - 0.1, 0) * rotVert, true)
			makeCyl("LampCap", darkMetal, Enum.Material.Metal, 0.24, 0.48, baseCF * CFrame.new(0, poleH + 0.08, 0) * rotVert, false)

			-- Lengan miring ke atas (cobra-head +10 deg) + housing luminaire gelap + LED + PointLight
			local armBaseY = poleH - 0.55
			local tilt = math.rad(10)
			local cosT, sinT = math.cos(tilt), math.sin(tilt)
			local sides = if isDouble then { -1, 1 } else { 1 }
			makeCyl("LampCollar", darkMetal, Enum.Material.Metal, 0.48, 0.54, baseCF * CFrame.new(0, armBaseY, 0) * rotVert, false)
			for _, sgn in sides do
				local midX = sgn * (armReach * 0.5 * cosT)
				local midY = armBaseY + (armReach * 0.5 * sinT)
				makeCyl("LampArm", poleTopCol, Enum.Material.Metal, armReach, 0.26, baseCF * CFrame.new(midX, midY, 0) * CFrame.Angles(0, 0, sgn * tilt), false)
				local tipX = sgn * (armReach * cosT)
				local tipY = armBaseY + (armReach * sinT)
				local head = createPart("LampHead", darkMetal, Enum.Material.Metal, Vector3.new(2.2, 0.26, 1.12), baseCF * CFrame.new(tipX, tipY + 0.04, 0))
				head.CanCollide = false
				safeParent(head)
				local glow = createPart("LampGlow", Color3.fromRGB(255, 232, 186), Enum.Material.Neon, Vector3.new(1.75, 0.14, 0.84), baseCF * CFrame.new(tipX, tipY - 0.12, 0))
				glow.CanCollide = false
				local pl = Instance.new("PointLight")
				pl.Color = Color3.fromRGB(255, 226, 174)
				pl.Brightness = 1.6
				pl.Range = 44
				pl.Parent = glow
				safeParent(glow)
			end
		end

		-- Guardrail (Metal W-Beam / Outer Jersey) & Auto Roadside Props (StreetLamp / Bollard)
		local hasLeftRail = guardrail == "Both" or guardrail == "Left"
		local hasRightRail = guardrail == "Both" or guardrail == "Right"
		if (hasLeftRail or hasRightRail) and not aborted then
			local distAcc = 0
			local nextPost = 0
			local postIndex = 0
			for i = 1, totalNumSegments do
				if aborted then
					break
				end
				parameters:Pause()
				local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
				local segLen = (fb.Position - fa.Position).Magnitude
				if segLen < 1e-3 then
					continue
				end
				local hwA, hwB = sliceHalfWidths[i], sliceHalfWidths[i + 1]
				local swA, swB = sliceSwWidths[i], sliceSwWidths[i + 1]
				local hSideA, hSideB = sliceSideHeights[i], sliceSideHeights[i + 1]
				for _, sgn in { -1, 1 } do
					local railOn = (sgn < 0 and hasLeftRail) or (sgn > 0 and hasRightRail)
					if railOn then
						local sideEnabled = (sgn < 0 and hasLeftSide) or (sgn > 0 and hasRightSide)
						local baseHA = if sideEnabled and swA > 0.05 then hSideA else hRoadTop
						local baseHB = if sideEnabled and swB > 0.05 then hSideB else hRoadTop
						if guardrailStyle == "Jersey" then
							local outerJerseyW = 1.9
							local latA = sgn * math.max(0.2, hwA - outerJerseyW * 0.5)
							local latB = sgn * math.max(0.2, hwB - outerJerseyW * 0.5)
							emitJerseySegment(fa, fb, latA, latB, baseHA, baseHB, outerJerseyW, 3.1, medianColor, Enum.Material.Concrete)
						else
							local edgeLatA = sgn * math.max(0.2, hwA - 0.4)
							local edgeLatB = sgn * math.max(0.2, hwB - 0.4)
							local a0 = fa * Vector3.new(edgeLatA, baseHA + 2.2, 0)
							local a1 = fb * Vector3.new(edgeLatB, baseHB + 2.2, 0)
							local rLen = (a1 - a0).Magnitude
							if rLen > 0.05 then
								local upRaw = fa.UpVector + fb.UpVector
								local upVec = if upRaw.Magnitude > 1e-4 then upRaw.Unit else fa.UpVector
								local rail = createPart("Guardrail", Color3.fromRGB(174, 180, 188), Enum.Material.DiamondPlate, Vector3.new(0.32, 0.92, rLen + 0.08), CFrame.lookAt((a0 + a1) * 0.5, a1, upVec))
								safeParent(rail)
							end
						end
					end
				end
				-- Tiang Guardrail & reflektor (pakai while agar ruas lurus panjang ratusan stud tetap terisi merata!)
				if guardrailStyle ~= "Jersey" then
					local guardCount = 0
					while nextPost <= distAcc + segLen + 1e-3 and guardCount < 250 do
						local tP = math.clamp((nextPost - distAcc) / segLen, 0, 1)
						local cfP = fa:Lerp(fb, tP)
						local hwP = hwA + (hwB - hwA) * tP
						local swP = swA + (swB - swA) * tP
						local hSideP = hSideA + (hSideB - hSideA) * tP
						for _, sgn in { -1, 1 } do
							local railOn = (sgn < 0 and hasLeftRail) or (sgn > 0 and hasRightRail)
							if railOn then
								local sideEnabled = (sgn < 0 and hasLeftSide) or (sgn > 0 and hasRightSide)
								local edgeLatP = sgn * math.max(0.2, hwP - 0.4)
								local baseHP = if sideEnabled and swP > 0.05 then hSideP else hRoadTop
								safeParent(createPart("GuardPost", Color3.fromRGB(108, 114, 122), Enum.Material.Metal, Vector3.new(0.36, 2.7, 0.36), cfP * CFrame.new(edgeLatP, baseHP + 1.35, 0)))
								if postIndex % 2 == 0 then
									local ref = createPart("GuardReflector", Color3.fromRGB(255, 196, 52), Enum.Material.Neon, Vector3.new(0.42, 0.24, 0.16), cfP * CFrame.new(edgeLatP, baseHP + 2.32, 0))
									ref.CanCollide = false
									safeParent(ref)
								end
							end
						end
						nextPost += 12
						postIndex += 1
						guardCount += 1
						if guardCount % 25 == 0 then
							parameters:Pause()
						end
					end
				end
				distAcc += segLen
			end
		end

		-- Roadside Props (StreetLamp / Bollard): memakai distribusi jarak simetris identik dengan Median Props!
		if autoProps ~= "None" and not aborted then
			local sideDists = computeSymmetricPropDists(totalRoadArcLen, propSpacing, 160)
			local function emitSideProp(anchorPos: Vector3, inwardDir: Vector3)
				if aborted then
					return
				end
				if autoProps == "StreetLamp" then
					emitArchitecturalLamp(anchorPos, inwardDir, 16, 4.6, false, 1.05, 0.65)
				elseif autoProps == "Bollard" then
					local flatIn = Vector3.new(inwardDir.X, 0, inwardDir.Z)
					flatIn = if flatIn.Magnitude > 1e-3 then flatIn.Unit else Vector3.xAxis
					local baseCF = CFrame.fromMatrix(anchorPos, flatIn, Vector3.yAxis)
					local body = createPart("BollardBody", Color3.fromRGB(58, 62, 70), Enum.Material.Metal, Vector3.new(3.1, 0.62, 0.62), baseCF * CFrame.new(0, 1.55, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
					body.Shape = Enum.PartType.Cylinder
					safeParent(body)
					local strip = createPart("BollardStrip", Color3.fromRGB(245, 190, 72), Enum.Material.Neon, Vector3.new(0.36, 0.66, 0.66), baseCF * CFrame.new(0, 2.65, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
					strip.Shape = Enum.PartType.Cylinder
					strip.CanCollide = false
					safeParent(strip)
				end
			end

			for idx, sDist in sideDists do
				if aborted then
					break
				end
				if idx % 10 == 0 then
					parameters:Pause()
				end
				local cfP, hwP, swP, hSideP = sampleRoadAtArc(sDist)
				local insetL = if hasLeftRail and guardrailStyle == "Jersey" then 2.55 else 1.05
				local insetR = if hasRightRail and guardrailStyle == "Jersey" then 2.55 else 1.05
				local edgeL = -math.max(0.2, hwP - insetL)
				local edgeR = math.max(0.2, hwP - insetR)
				local yL = if hasLeftSide and swP > 0.05 then hSideP else hRoadTop
				local yR = if hasRightSide and swP > 0.05 then hSideP else hRoadTop
				if propSide == "Left" then
					emitSideProp(cfP * Vector3.new(edgeL, yL, 0), cfP.RightVector)
				elseif propSide == "Right" then
					emitSideProp(cfP * Vector3.new(edgeR, yR, 0), -cfP.RightVector)
				elseif propSide == "Zigzag" then
					if idx % 2 == 1 then
						emitSideProp(cfP * Vector3.new(edgeR, yR, 0), -cfP.RightVector)
					else
						emitSideProp(cfP * Vector3.new(edgeL, yL, 0), cfP.RightVector)
					end
				else
					emitSideProp(cfP * Vector3.new(edgeL, yL, 0), cfP.RightVector)
					emitSideProp(cfP * Vector3.new(edgeR, yR, 0), -cfP.RightVector)
				end
			end
		end

		-- Center Median Highway (Jersey / Guardrail / Island) + Median Props (DoubleLamp / Reflector)
		if effMedianW > 0.01 and not aborted then
			local medDist = 0
			local nextMedPost = 0
			local nextDelin = 14
			local jerseyBaseW = math.clamp(effMedianW * 0.42, 1.6, 2.5)
			local jerseyH = 3.45
			local islandHalf = math.max(0.75, medHalf - math.min(0.9, medHalf * 0.25))
			local islandCurbW = math.min(0.75, islandHalf * 0.38)
			local islandH = 0.80
			local medPropBaseY = if medianStyle == "Jersey"
				then jerseyH
				elseif medianStyle == "Island" then islandH
				else 0

			for i = 1, totalNumSegments do
				if aborted then
					break
				end
				parameters:Pause()
				local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
				local segLen = (fb.Position - fa.Position).Magnitude
				if segLen < 1e-3 then
					continue
				end
				local upRaw = fa.UpVector + fb.UpVector
				local upVec = if upRaw.Magnitude > 1e-4 then upRaw.Unit else fa.UpVector
				local spanLen = segLen + 0.08

				if medianStyle == "Jersey" then
					emitJerseySegment(fa, fb, 0, 0, hRoadTop, hRoadTop, jerseyBaseW, jerseyH, medianColor, medianMaterial)
					-- Reflektor mata kucing amber kecil di puncak Jersey barrier tiap 28 stud
					local dCnt = 0
					while nextDelin <= medDist + segLen and dCnt < 120 do
						local tD = math.clamp((nextDelin - medDist) / segLen, 0, 1)
						local cfD = fa:Lerp(fb, tD)
						local ref = createPart("MedianCatEye", Color3.fromRGB(255, 180, 38), Enum.Material.Neon, Vector3.new(0.55, 0.16, 0.65), cfD * CFrame.new(0, hRoadTop + jerseyH + 0.06, 0))
						ref.CanCollide = false
						safeParent(ref)
						nextDelin += 28
						dCnt += 1
					end
				elseif medianStyle == "Guardrail" then
					local railOff = math.min(0.60, medHalf * 0.45)
					for _, sgn in { -1, 1 } do
						local aTop = fa * Vector3.new(sgn * railOff, hRoadTop + 2.1, 0)
						local bTop = fb * Vector3.new(sgn * railOff, hRoadTop + 2.1, 0)
						safeParent(createPart("MedianGuardrail", Color3.fromRGB(174, 180, 188), Enum.Material.DiamondPlate, Vector3.new(0.28, 0.92, spanLen), CFrame.lookAt((aTop + bTop) * 0.5, bTop, upVec)))
						local aLow = fa * Vector3.new(sgn * railOff, hRoadTop + 1.05, 0)
						local bLow = fb * Vector3.new(sgn * railOff, hRoadTop + 1.05, 0)
						safeParent(createPart("MedianRubRail", Color3.fromRGB(122, 128, 136), Enum.Material.Metal, Vector3.new(0.20, 0.34, spanLen), CFrame.lookAt((aLow + bLow) * 0.5, bLow, upVec)))
					end
					local pCnt = 0
					while nextMedPost <= medDist + segLen + 1e-3 and pCnt < 250 do
						local tP = math.clamp((nextMedPost - medDist) / segLen, 0, 1)
						local cfP = fa:Lerp(fb, tP)
						safeParent(createPart("MedianPost", Color3.fromRGB(98, 104, 112), Enum.Material.Metal, Vector3.new(0.42, 2.7, 0.42), cfP * CFrame.new(0, hRoadTop + 1.35, 0)))
						nextMedPost += 12
						pCnt += 1
					end
				elseif medianStyle == "Island" then
					local curbCol = Color3.fromRGB(194, 198, 204)
					for _, sgn in { -1, 1 } do
						local cLat = sgn * (islandHalf - islandCurbW * 0.5)
						local aC = fa * Vector3.new(cLat, hRoadTop + islandH * 0.5, 0)
						local bC = fb * Vector3.new(cLat, hRoadTop + islandH * 0.5, 0)
						safeParent(createPart("MedianCurb", curbCol, Enum.Material.Concrete, Vector3.new(islandCurbW, islandH, spanLen), CFrame.lookAt((aC + bC) * 0.5, bC, upVec)))
					end
					local innerSpan = math.max(0.1, (islandHalf - islandCurbW) * 2)
					local aIn = fa * Vector3.new(0, hRoadTop + (islandH - 0.06) * 0.5, 0)
					local bIn = fb * Vector3.new(0, hRoadTop + (islandH - 0.06) * 0.5, 0)
					safeParent(createPart("MedianFill", medianColor, medianMaterial, Vector3.new(innerSpan, islandH - 0.06, spanLen), CFrame.lookAt((aIn + bIn) * 0.5, bIn, upVec)))
				end
				medDist += segLen
			end

			-- Median Props (DoubleLamp / Reflector): memakai distribusi jarak simetris yang sama persis dengan Side Props!
			if medianProps ~= "Off" and not aborted then
				local medDists = computeSymmetricPropDists(totalRoadArcLen, medianPropSpacing, 120)
				local armReach = math.clamp(medHalf + 4.8, 5.2, 11.5)
				local medPedW = if medianStyle == "Jersey" then math.min(0.92, jerseyBaseW * 0.44) else 1.15
				local medPedH = if medianStyle == "Jersey" then 0.38 else 0.72
				for idx, sDist in medDists do
					if aborted then
						break
					end
					if idx % 10 == 0 then
						parameters:Pause()
					end
					local cfM = sampleRoadAtArc(sDist)
					local anchor = cfM * Vector3.new(0, hRoadTop + medPropBaseY, 0)
					if medianProps == "DoubleLamp" then
						emitArchitecturalLamp(anchor, cfM.RightVector, 20, armReach, true, medPedW, medPedH)
					elseif medianProps == "Reflector" then
						local flatR = Vector3.new(cfM.RightVector.X, 0, cfM.RightVector.Z)
						flatR = if flatR.Magnitude > 1e-3 then flatR.Unit else Vector3.xAxis
						local baseCF = CFrame.fromMatrix(anchor, flatR, Vector3.yAxis)
						local postH = if medianStyle == "Jersey" then 1.35 else 2.8
						local body = createPart("MedianReflectorPost", Color3.fromRGB(52, 56, 64), Enum.Material.Metal, Vector3.new(postH, 0.30, 0.30), baseCF * CFrame.new(0, postH * 0.5, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
						body.Shape = Enum.PartType.Cylinder
						body.CanCollide = false
						safeParent(body)
						local band = createPart("MedianReflectorBand", Color3.fromRGB(255, 182, 42), Enum.Material.Neon, Vector3.new(0.42, 0.36, 0.36), baseCF * CFrame.new(0, postH - 0.38, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
						band.Shape = Enum.PartType.Cylinder
						band.CanCollide = false
						safeParent(band)
					end
				end
			end
		end

		--[[
			Markings:

			Pre-compute cumulative arc lengths along the road centreline.
			All dotted markings share this reference so their dot phases stay in sync
			around curves, where outer lanes would otherwise accumulate more length than inner ones.
		--]]
		local function emitMarkingPart(
			pStart: Vector3,
			pEnd: Vector3,
			upVec: Vector3,
			color: Color3,
			mat: Enum.Material,
			markWidth: number,
			texOffsetU: number
		)
			if aborted then
				return
			end
			local segLen = (pEnd - pStart).Magnitude
			if segLen < 0.05 then
				return
			end
			local part = createPart(
				"RoadMarking",
				color,
				mat,
				Vector3.new(segLen, MARK_THICKNESS, markWidth),
				CFrame.lookAt((pStart + pEnd) * 0.5, pEnd, upVec) * CFrame.Angles(0, -math.pi / 2, 0)
			) :: BasePart
			part.CanCollide = false
			if textureLaneMarkings then
				local texture = Instance.new("Texture")
				texture.Face = Enum.NormalId.Top
				texture.Color3 = color
				texture.ColorMap = "rbxassetid://127451784449848"
				texture.StudsPerTileU = 21.4
				texture.StudsPerTileV = markWidth
				texture.OffsetStudsU = texOffsetU % 21.4
				texture.Parent = part
				part.Transparency = 1
			end
			safeParent(part)
		end

		-- Hitung zona Zebra Cross (Crosswalk) & Stop Line (Off / Full / Left LHD / Right RHD).
		-- Pada mode Left/Right: Stop Line hanya menutup separuh lajur yang mendekat (di mode Center
		-- otomatis selang-seling/staggered di kedua arah), dan garis Center tetap nyambung sampai
		-- mendekati zebra cross tanpa terpotong terlalu jauh!
		type StopBarInfo = {
			s: number,
			-- latSign = 0 untuk Full (penuh kiri-kanan), +1 untuk +lateral, -1 untuk -lateral
			latSign: number,
		}
		local cwZones: { { sA: number, sB: number, stops: { StopBarInfo } } } = {}
		local centerClips: { { number } } = {}
		local sideClipsPos: { { number } } = {}
		local sideClipsNeg: { { number } } = {}
		local totalCenterArc = centerlineArcLength[totalNumSegments + 1] or 0
		if haveLaneMarkings and cwMode ~= "Off" and totalCenterArc >= 3 then
			local END_MARGIN = 2.0
			local CLIP_PAD = 1.4
			local effLen = math.min(cwLength, math.max(2, totalCenterArc * (if cwMode == "BothEnds" then 0.4 else 0.85)))
			local function pushZone(sA: number, sB: number, candidates: { { s: number, approachDir: number } })
				if sB - sA < 0.8 then
					return
				end
				-- Zebra cross selalu memotong Center dan kedua sisi Side
				table.insert(centerClips, { sA - CLIP_PAD, sB + CLIP_PAD })
				table.insert(sideClipsPos, { sA - CLIP_PAD, sB + CLIP_PAD })
				table.insert(sideClipsNeg, { sA - CLIP_PAD, sB + CLIP_PAD })

				local validStops: { StopBarInfo } = {}
				if cwStopMode ~= "Off" then
					for _, cand in candidates do
						local stS = cand.s
						if stS >= cwStopW * 0.5 + 0.3 and stS <= totalCenterArc - cwStopW * 0.5 - 0.3 then
							local latSign = 0
							if cwStopMode == "Left" then
								-- LHD (Indonesia/Jepang/UK): di frame slice (+lateral = kiri dari +tangent)
								latSign = cand.approachDir
							elseif cwStopMode == "Right" then
								-- RHD (US/Eropa): sisi kanan dari arah datang
								latSign = -cand.approachDir
							end
							table.insert(validStops, { s = stS, latSign = latSign })
							local stClipA = stS - cwStopW * 0.5 - CLIP_PAD
							local stClipB = stS + cwStopW * 0.5 + CLIP_PAD
							if latSign == 0 then
								table.insert(centerClips, { stClipA, stClipB })
								table.insert(sideClipsPos, { stClipA, stClipB })
								table.insert(sideClipsNeg, { stClipA, stClipB })
							elseif latSign > 0 then
								table.insert(sideClipsPos, { stClipA, stClipB })
							else
								table.insert(sideClipsNeg, { stClipA, stClipB })
							end
						end
					end
				end
				table.insert(cwZones, {
					sA = sA,
					sB = sB,
					stops = validStops,
				})
			end
			if cwMode == "Blue" or cwMode == "BothEnds" then
				local sA = math.clamp(END_MARGIN + cwOffset, 0.3, math.max(0.3, totalCenterArc - effLen - 0.3))
				local sB = math.min(totalCenterArc - 0.3, sA + effLen)
				-- Kendaraan mendekat ke zebra Blue datang dari Red -> Blue (approachDir = -1)
				pushZone(sA, sB, { { s = sB + cwStopGap + cwStopW * 0.5, approachDir = -1 } })
			end
			if cwMode == "Red" or cwMode == "BothEnds" then
				local sB = math.clamp(totalCenterArc - END_MARGIN - cwOffset, effLen + 0.3, totalCenterArc - 0.3)
				local sA = math.max(0.3, sB - effLen)
				-- Kendaraan mendekat ke zebra Red datang dari Blue -> Red (approachDir = +1)
				pushZone(sA, sB, { { s = sA - cwStopGap - cwStopW * 0.5, approachDir = 1 } })
			end
			if cwMode == "Center" then
				local halfL = effLen * 0.5
				local sMid = math.clamp(totalCenterArc * 0.5 + cwOffset, halfL + 0.3, math.max(halfL + 0.3, totalCenterArc - halfL - 0.3))
				local sA = math.max(0.3, sMid - halfL)
				local sB = math.min(totalCenterArc - 0.3, sMid + halfL)
				-- Mid-block: kedua arah punya Stop Line berseberangan (staggered saat Left/Right!)
				pushZone(sA, sB, {
					{ s = sA - cwStopGap - cwStopW * 0.5, approachDir = 1 },
					{ s = sB + cwStopGap + cwStopW * 0.5, approachDir = -1 },
				})
			end
		end

		local function subtractClips(s0: number, s1: number, clips: { { number } }): { { number } }
			local segs: { { number } } = { { s0, s1 } }
			for _, cl in clips do
				local c0, c1 = cl[1], cl[2]
				local nextSegs: { { number } } = {}
				for _, seg in segs do
					local a, b = seg[1], seg[2]
					if c1 <= a or c0 >= b then
						table.insert(nextSegs, seg)
					else
						if c0 > a + 0.05 then
							table.insert(nextSegs, { a, c0 })
						end
						if c1 < b - 0.05 then
							table.insert(nextSegs, { c1, b })
						end
					end
				end
				segs = nextSegs
				if #segs == 0 then
					break
				end
			end
			return segs
		end

		local drawnMarkings = if haveLaneMarkings and not aborted then laneMarkings else {}
		for _, marking in drawnMarkings do
			if aborted then
				break
			end
			local color = marking.color
			local mat = marking.material or SAND
			local markW = marking.width or MARK_WIDTH
			local latAt = marking.latAt
			local uMin = marking.uMin or 0
			local uMax = marking.uMax or 1
			local isDotted = marking.isDotted == true
			local zKind = marking.zoneKind or "Side"
			local clipsForMarking: { { number } }? = nil
			if #cwZones > 0 and zKind ~= "Edge" then
				if zKind == "Center" then
					clipsForMarking = centerClips
				else
					local sampleMidIdx = math.clamp(math.round((totalNumSegments + 1) * 0.5), 1, totalNumSegments + 1)
					clipsForMarking = if latAt(sampleMidIdx) >= 0 then sideClipsPos else sideClipsNeg
				end
			end
			local dotOffset = marking.dotOffset or 0
			local mDashLen = marking.dashLength or 8
			local mDashGap = marking.dashGap or 10
			local mPeriod = mDashLen + mDashGap

			if isDotted then
				-- Pecah setiap slice sesuai DashLength & DashGap khusus milik zona ini
				local phaseShift = dotOffset - mDashGap * 0.5
				local emitted = 0
				for i = 1, totalNumSegments do
					if aborted then
						break
					end
					parameters:Pause()
					local uSegA, uSegB = sliceUs[i], sliceUs[i + 1]
					local duSeg = uSegB - uSegA
					local cA = math.max(uSegA, uMin)
					local cB = math.min(uSegB, uMax)
					if duSeg < 1e-6 or cB - cA <= 1e-5 then
						continue
					end
					local paFull = sliceCFrames[i] * Vector3.new(latAt(i), hRoadTop + MARK_Y_OFFSET, 0)
					local pbFull = sliceCFrames[i + 1] * Vector3.new(latAt(i + 1), hRoadTop + MARK_Y_OFFSET, 0)
					local fracA = (cA - uSegA) / duSeg
					local fracB = (cB - uSegA) / duSeg
					local paBase = paFull:Lerp(pbFull, fracA)
					local pbBase = paFull:Lerp(pbFull, fracB)
					local s0Full = centerlineArcLength[i]
					local s1Full = centerlineArcLength[i + 1]
					local s0Base = s0Full + (s1Full - s0Full) * fracA
					local s1Base = s0Full + (s1Full - s0Full) * fracB
					local dsBase = s1Base - s0Base
					if (pbBase - paBase).Magnitude < 1e-4 or dsBase < 1e-4 then
						continue
					end

					local subIntervals = if clipsForMarking then subtractClips(s0Base, s1Base, clipsForMarking) else { { s0Base, s1Base } }
					for _, sub in subIntervals do
						local s0, s1 = sub[1], sub[2]
						local ds = s1 - s0
						if ds < 1e-4 then
							continue
						end
						local subFA = (s0 - s0Base) / dsBase
						local subFB = (s1 - s0Base) / dsBase
						local pa = paBase:Lerp(pbBase, subFA)
						local pb = paBase:Lerp(pbBase, subFB)
						local upF0 = fracA + (fracB - fracA) * subFA
						local upF1 = fracA + (fracB - fracA) * subFB
						local a = s0 + phaseShift
						local b = s1 + phaseShift
						local kStart = math.floor(a / mPeriod)
						local kEnd = math.floor(b / mPeriod)
						for k = kStart, kEnd do
							local dashStart = k * mPeriod
							local dashEnd = dashStart + mDashLen
							local clipA = math.max(a, dashStart)
							local clipB = math.min(b, dashEnd)
							if clipB - clipA > 0.05 then
								local u0 = (clipA - a) / ds
								local u1 = (clipB - a) / ds
								local dA = pa:Lerp(pb, u0)
								local dB = pa:Lerp(pb, u1)
								local dVec = dB - dA
								local dLen = dVec.Magnitude
								if dLen > 0.05 then
									local dirUnit = dVec / dLen
									local padStart = if clipA == a and a > dashStart + 1e-4 and subFA < 1e-4 then 0.03 else 0
									local padEnd = if clipB == b and b < dashEnd - 1e-4 and subFB > 1 - 1e-4 then 0.03 else 0
									local upRaw = sliceCFrames[i].UpVector:Lerp(sliceCFrames[i + 1].UpVector, upF0 + (upF1 - upF0) * (u0 + u1) * 0.5)
									local upVec = if upRaw.Magnitude > 1e-4 then upRaw.Unit else sliceCFrames[i].UpVector
									emitMarkingPart(
										dA - dirUnit * padStart,
										dB + dirUnit * padEnd,
										upVec,
										color,
										mat,
										markW,
										clipA - dashStart
									)
									emitted += 1
									if emitted >= 500 then
										break
									end
									if emitted % 25 == 0 then
										parameters:Pause()
									end
								end
							end
						end
						if emitted >= 500 then
							break
						end
					end
					if emitted >= 500 then
						break
					end
				end
			else
				for i = 1, totalNumSegments do
					if aborted then
						break
					end
					parameters:Pause()
					local uSegA, uSegB = sliceUs[i], sliceUs[i + 1]
					local duSeg = uSegB - uSegA
					local cA = math.max(uSegA, uMin)
					local cB = math.min(uSegB, uMax)
					if duSeg < 1e-6 or cB - cA <= 1e-5 then
						continue
					end
					local paFull = sliceCFrames[i] * Vector3.new(latAt(i), hRoadTop + MARK_Y_OFFSET, 0)
					local pbFull = sliceCFrames[i + 1] * Vector3.new(latAt(i + 1), hRoadTop + MARK_Y_OFFSET, 0)
					local fracA = (cA - uSegA) / duSeg
					local fracB = (cB - uSegA) / duSeg
					local paBase = paFull:Lerp(pbFull, fracA)
					local pbBase = paFull:Lerp(pbFull, fracB)
					local s0Full = centerlineArcLength[i]
					local s1Full = centerlineArcLength[i + 1]
					local s0Base = s0Full + (s1Full - s0Full) * fracA
					local s1Base = s0Full + (s1Full - s0Full) * fracB
					local dsBase = s1Base - s0Base
					if (pbBase - paBase).Magnitude < 1e-4 or dsBase < 1e-4 then
						continue
					end

					local subIntervals = if clipsForMarking then subtractClips(s0Base, s1Base, clipsForMarking) else { { s0Base, s1Base } }
					for _, sub in subIntervals do
						local s0, s1 = sub[1], sub[2]
						local subFA = (s0 - s0Base) / dsBase
						local subFB = (s1 - s0Base) / dsBase
						local pa = paBase:Lerp(pbBase, subFA)
						local pb = paBase:Lerp(pbBase, subFB)
						local segDist = (pb - pa).Magnitude
						if segDist < 1e-4 then
							continue
						end
						local dirUnit = (pb - pa) / segDist
						local padA = if i > 1 and fracA < 1e-4 and subFA < 1e-4 then 0.025 else 0
						local padB = if i < totalNumSegments and fracB > 1 - 1e-4 and subFB > 1 - 1e-4 then 0.025 else 0
						local upF = fracA + (fracB - fracA) * (subFA + subFB) * 0.5
						local upRaw = sliceCFrames[i].UpVector:Lerp(sliceCFrames[i + 1].UpVector, upF)
						local upVec = if upRaw.Magnitude > 1e-4 then upRaw.Unit else sliceCFrames[i].UpVector
						emitMarkingPart(
							pa - dirUnit * padA,
							pb + dirUnit * padB,
							upVec,
							color,
							mat,
							markW,
							s0
						)
					end
				end
			end
		end

		-- Gambar Zebra Cross (Crosswalk) & Stop Line mengikuti kontur 3D + lebar dinamis per-slice
		if #cwZones > 0 and not aborted then
			local function sampleAtArc(sTarget: number): (CFrame, number)
				local clampedS = math.clamp(sTarget, 0, totalCenterArc)
				local idx = 1
				while idx < totalNumSegments and centerlineArcLength[idx + 1] < clampedS do
					idx += 1
				end
				local s0 = centerlineArcLength[idx]
				local s1 = centerlineArcLength[idx + 1]
				local ds = s1 - s0
				local u = if ds > 1e-5 then math.clamp((clampedS - s0) / ds, 0, 1) else 0
				local cf = sliceCFrames[idx]:Lerp(sliceCFrames[idx + 1], u)
				local rHalf = sliceRoadHalfs[idx] + (sliceRoadHalfs[idx + 1] - sliceRoadHalfs[idx]) * u
				return cf, rHalf
			end

			local function safeCrosswalkSpan(rHalf: number): number
				local defaultMargin = math.min(1.5, rHalf * 0.16)
				local span = rHalf - defaultMargin
				if edgeCfg.style ~= "Off" then
					local insideEdge = edgeBaseLatForHalf(rHalf) - edgeBundleHalf - 0.7
					if insideEdge > rHalf * 0.35 then
						span = math.min(span, insideEdge)
					end
				end
				return math.max(0.4, span)
			end

			local periodCW = cwStripeW + cwStripeGap
			local isFlatStraight = totalCost < 0.01 and not hasThicknessTaper and not hasWidthTaper
			for _, z in cwZones do
				if aborted then
					break
				end
				local steps = if isFlatStraight then 1 else math.clamp(math.ceil((z.sB - z.sA) / 3.5), 2, 8)
				local sampleCFs: { CFrame } = {}
				local minSpan = math.huge
				for st = 0, steps do
					local sCur = z.sA + (z.sB - z.sA) * (st / steps)
					local cfCur, rHCur = sampleAtArc(sCur)
					sampleCFs[st + 1] = cfCur
					minSpan = math.min(minSpan, safeCrosswalkSpan(rHCur))
				end
				local usable = minSpan * 2
				local count = math.max(1, math.floor((usable + cwStripeGap) / periodCW))
				local totalSpan = count * cwStripeW + (count - 1) * cwStripeGap
				local startLat = -totalSpan * 0.5 + cwStripeW * 0.5
				for k = 0, count - 1 do
					if aborted then
						break
					end
					local lat = startLat + k * periodCW
					-- Jangan menggambar strip zebra cross menembus Center Median bila aktif
					if effMedianW > 0.01 and math.abs(lat) < medHalf + 0.5 then
						continue
					end
					for st = 1, steps do
						local pA = sampleCFs[st] * Vector3.new(lat, hRoadTop + MARK_Y_OFFSET, 0)
						local pB = sampleCFs[st + 1] * Vector3.new(lat, hRoadTop + MARK_Y_OFFSET, 0)
						local segLen = (pB - pA).Magnitude
						if segLen >= 0.05 then
							local dirU = (pB - pA) / segLen
							local padA = if st > 1 then 0.03 else 0
							local padB = if st < steps then 0.03 else 0
							local upRaw = sampleCFs[st].UpVector + sampleCFs[st + 1].UpVector
							local upVec = if upRaw.Magnitude > 1e-4 then upRaw.Unit else sampleCFs[st].UpVector
							emitMarkingPart(pA - dirU * padA, pB + dirU * padB, upVec, cwColor, cwMaterial, cwStripeW, 0)
						end
					end
					if k % 6 == 0 then
						parameters:Pause()
					end
				end
				-- Stop Line (Full = penuh kiri-kanan, Left/Right = separuh lajur yang mendekat berhenti rapi sebelum Center/Median)
				for _, stBar in z.stops do
					if aborted then
						break
					end
					local cfSt, rHSt = sampleAtArc(stBar.s)
					local stopSpan = safeCrosswalkSpan(rHSt)
					local minInner = if effMedianW > 0.01 then (medHalf + 0.65) else (centerBundleHalf + 0.65)
					if stBar.latSign == 0 then
						if effMedianW > 0.01 then
							local innerC = math.min(minInner, stopSpan * 0.55)
							for _, sgn in { -1, 1 } do
								local pA = cfSt * Vector3.new(sgn * innerC, hRoadTop + MARK_Y_OFFSET, 0)
								local pB = cfSt * Vector3.new(sgn * stopSpan, hRoadTop + MARK_Y_OFFSET, 0)
								emitMarkingPart(pA, pB, cfSt.UpVector, cwColor, cwMaterial, cwStopW, 0)
							end
						else
							local pA = cfSt * Vector3.new(-stopSpan, hRoadTop + MARK_Y_OFFSET, 0)
							local pB = cfSt * Vector3.new(stopSpan, hRoadTop + MARK_Y_OFFSET, 0)
							emitMarkingPart(pA, pB, cfSt.UpVector, cwColor, cwMaterial, cwStopW, 0)
						end
					else
						local innerClear = math.min(minInner, stopSpan * 0.55)
						local latA = stBar.latSign * innerClear
						local latB = stBar.latSign * stopSpan
						local pA = cfSt * Vector3.new(latA, hRoadTop + MARK_Y_OFFSET, 0)
						local pB = cfSt * Vector3.new(latB, hRoadTop + MARK_Y_OFFSET, 0)
						emitMarkingPart(pA, pB, cfSt.UpVector, cwColor, cwMaterial, cwStopW, 0)
					end
				end
			end
		end

		--[[
			Blend skirts: sloped fill along each outer edge that ramps down into the surrounding
			terrain, hiding the hard road/terrain seam. They jut outside the model's bounding box
			and don't factor into the Width computation. One simple box part per segment per side
			keeps the part count low; on the inside of curves the boxes just overlap, which is
			fine for buried fill.
		--]]
		if attributes.Blend and not aborted then
			local blendColor = attributes.BlendColor
			local blendMaterial = attributes.BlendMaterial
			local blendAngle = math.rad(attributes.BlendAngle or 30)
			local cosA, sinA = math.cos(blendAngle), math.sin(blendAngle)
			for _, sgn in { -1, 1 } do
				local sideEnabled = (sgn < 0 and hasLeftSide) or (sgn > 0 and hasRightSide)
				local prevAlongU, prevDownU
				for i = 1, totalNumSegments do
					if aborted then
						break
					end
					parameters:Pause()
					local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
					local blendTopA = if sideEnabled and sliceSwWidths[i] > 0.01 then sliceSideHeights[i] else hRoadTop
					local blendTopB = if sideEnabled and sliceSwWidths[i + 1] > 0.01 then sliceSideHeights[i + 1] else hRoadTop
					local topA = fa * Vector3.new(sgn * sliceHalfWidths[i], blendTopA, 0)
					local topB = fb * Vector3.new(sgn * sliceHalfWidths[i + 1], blendTopB, 0)
					local slopeA = fa:VectorToWorldSpace(Vector3.new(sgn * cosA, -sinA, 0)) * BLEND_LENGTH
					local slopeB = fb:VectorToWorldSpace(Vector3.new(sgn * cosA, -sinA, 0)) * BLEND_LENGTH

					if hasVerticality or hasThicknessTaper or hasWidthTaper then
						-- Climbing or tapered road: draw skirt quads sharing slice edges so no gaps open
						quad(topA, topB, topB + slopeB, topA + slopeA, blendColor, blendMaterial, "", BLEND_THICKNESS)
						continue
					end

					local along = topB - topA
					local alongLen = along.Magnitude
					if alongLen < 1e-4 then
						prevAlongU, prevDownU = nil, nil
						continue
					end
					local alongU = along.Unit
					local meanSlope = (slopeA + slopeB) / 2
					local downSlope = meanSlope - alongU * meanSlope:Dot(alongU)
					if downSlope.Magnitude < 1e-4 then
						prevAlongU, prevDownU = nil, nil
						continue
					end
					local downU = downSlope.Unit
					local normal = alongU:Cross(downU)
					if normal.Y < 0 then
						normal = -normal
					end
					local center = (topA + topB) / 2 + downU * (BLEND_LENGTH / 2) - normal * (BLEND_THICKNESS / 2)
					local part = createPart(
						"BlendFill",
						blendColor,
						blendMaterial,
						Vector3.new(alongLen, BLEND_THICKNESS, BLEND_LENGTH),
						CFrame.fromMatrix(center, alongU, normal)
					)
					safeParent(part)

					if prevDownU then
						local gapA = topA + prevDownU * BLEND_LENGTH
						local gapB = topA + downU * BLEND_LENGTH
						if (gapB - gapA):Dot(prevAlongU + alongU) > 1e-4 then
							tri(topA, gapA, gapB, blendColor, blendMaterial, "", BLEND_THICKNESS)
						end
					end
					prevAlongU, prevDownU = alongU, downU
				end
			end
		end

		-- Snapping helpers
		if attributes.AdjustShowSnappingHelper and not aborted then
			local function helperCube(color, x, y, z)
				local cube = createPart(
					"SnappingHelper",
					color,
					Enum.Material.SmoothPlastic,
					Vector3.new(4, 4, 4),
					CFrame.new(flipSign * x, y + 2, z)
				)
				cube.CanCollide = false
				safeParent(cube)
			end
			local blue = Color3.fromRGB(0, 100, 255)
			local red = Color3.fromRGB(255, 40, 40)
			helperCube(blue, p0x - halfWidthStart, climbY(0), -halfZ + 2)
			helperCube(blue, p0x + halfWidthStart, climbY(0), -halfZ + 2)
			helperCube(red, p1x - halfWidthEnd, climbY(1), halfZ - 2)
			helperCube(red, p1x + halfWidthEnd, climbY(1), halfZ - 2)
		end
	end,
}

return Generator
