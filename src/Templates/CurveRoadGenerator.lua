--!optimize 2
--!native
-- Packaged copy of the ProceduralCarts CurveRoad generator, used by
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
	SidewalkWidth = 0,
	RoadThickness = 2,
	RoadThicknessBlue = 0,
	RoadThicknessRed = 0,
	SidewalkHeight = 0.6,
	SidewalkSide = "Both",
	Guardrail = "None",
	AutoProps = "None",
	PropSpacing = 40,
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
local ROAD_MATERIAL_VARIANT = "RoadSurface"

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
local MARK_THICKNESS = 0.04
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

--[[
	Width is derived from the lane layout rather than being an input:

	Width = (numLanes * laneWidth) + (sidewalkWidth * 2)

	Lane markings (edge lines, centre lines, dotted dividers) are painted within the
	roadway, so they don't add to the total width.
--]]

local Generator: GeneratorModuleDefinition<typeof(defaultAttributes)> = {
	Attributes = defaultAttributes,
	OnGenerate = function(parameters, targetContainer)
		local attributes = parameters.Attributes
		local size = parameters.Size
		local bottom = -size.Y / 2

		-- Lane layout drives the geometry: the lane count sets everything, and Width is the
		-- lanes plus the two sidewalks. An odd lane count means a shared center lane.
		-- Lane markings are painted within the roadway, so they don't widen it.
		local laneWidth = attributes.LaneWidth
		local numLanes = attributes.LaneCount
		local isCenterLaneDrawn = numLanes % 2 ~= 0

		local sidewalkWidth = math.max(if type(attributes.SidewalkWidth) == "number" then attributes.SidewalkWidth else 0, 0)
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
		local propSpacing = math.clamp(if type(attributes.PropSpacing) == "number" then attributes.PropSpacing else 40, 12, 160)

		local width = numLanes * laneWidth + (sidewalkWidth * 2)
		local halfWidth = width / 2
		local roadHalfWidth = halfWidth - sidewalkWidth

		-- sliceCFrames ditempatkan tepat pada permukaan atas aspal (climbY(u) + thickAt(u)),
		-- sehingga dasar bawah sejajar Node (y = 0) dan transisi tebal Blue->Red melandai mulus!
		local hRoadTop = 0
		local hSideTop = curbHeight
		local edgeLine = roadHalfWidth - EDGE_INSET
		-- Blue adjustments apply to the entry end of the road (u = 0), red to the exit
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
		local centerlineColor = attributes.CenterlineColor
		local laneMarkingColor = attributes.LaneMarkingColor
		local textureLaneMarkings = attributes.TextureLaneMarkings
		local haveLaneMarkings = if attributes.HaveLaneMarkings ~= nil then attributes.HaveLaneMarkings else true
		local centerCfg = readZoneConfig("Center", "Dashed", centerlineColor, 1)
		local sideCfg = readZoneConfig("Side", "Dashed", laneMarkingColor, 1)
		local edgeCfg = readZoneConfig("Edge", "Solid", laneMarkingColor, 1)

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

		local dirStart = math.rad(attributes.AdjustBlueDir or 0)
		local dirEnd = math.rad(attributes.AdjustRedDir or 0)
		local halfX = size.X / 2
		local halfZ = size.Z / 2

		-- 2D plan-view rotation on (x, z), clockwise-positive: heading (0, 1) = +Z
		-- rotated by a positive angle tips toward +X.
		local function rot2(x, z, angle)
			local c, s = math.cos(angle), math.sin(angle)
			return x * c + z * s, -x * s + z * c
		end

		-- End poses: entry runs +Z and exit runs +X at zero turns. AdjustBlueDir and
		-- AdjustRedDir yaw each end about the vertical axis through its end-edge centre
		-- point (the snapping helpers mark the nominal box-aligned corners).
		local p0x, p0z = -halfX + halfWidth, -halfZ
		local t0x, t0z = rot2(0, 1, dirStart)
		local p1x, p1z = halfX, halfZ - halfWidth
		local t1x, t1z = rot2(1, 0, dirEnd)

		-- Fillet construction: intersect the entry ray and the reversed exit ray at a
		-- corner K, then join them with the largest arc tangent to both. Jika tangen
		-- sejajar (denom ≈ 0, mis. Dir = 90°) atau sinar berpotongan di belakang ujung,
		-- otomatis fallback ke biarc bebas singularitas agar kurva tidak NaN/lepas.
		local vx, vz = p1x - p0x, p1z - p0z
		local denom = t0x * t1z - t0z * t1x -- cross(T0, T1); negative = clockwise turn
		local rayA, rayB = 0, 0
		local useFillet = false
		if math.abs(denom) > 1e-4 then
			rayA = (vx * t1z - vz * t1x) / denom
			rayB = -(vx * t0z - vz * t0x) / denom
			if rayA > 0.01 and rayB > 0.01 then
				useFillet = true
			end
		end

		local totalLen: number
		local pathAt: (number) -> (number, number, number, number)
		if useFillet then
			local sweepAngle = math.acos(math.clamp(t0x * t1x + t0z * t1z, -1, 1))
			local side = if denom < 0 then 1 else -1
			local tanHalf = math.max(math.tan(sweepAngle / 2), 1e-4)
			local filletT = math.max(math.min(rayA, rayB), 0.01)
			local r = filletT / tanHalf
			local lEntry = math.max(rayA - filletT, 0)
			local lExit = math.max(rayB - filletT, 0)
			local arcLen = r * sweepAngle
			totalLen = math.max(lEntry + arcLen + lExit, 1e-4)

			-- arc start point, arc centre, and exit tangent point
			local ax, az = p0x + t0x * lEntry, p0z + t0z * lEntry
			local ox, oz = ax + t0z * side * r, az - t0x * side * r
			local bx, bz = p1x - t1x * lExit, p1z - t1z * lExit

			pathAt = function(s)
				if s <= lEntry then
					return p0x + t0x * s, p0z + t0z * s, t0x, t0z
				elseif s <= lEntry + arcLen then
					local phi = side * (s - lEntry) / r
					local rx, rz = rot2(ax - ox, az - oz, phi)
					local fx, fz = rot2(t0x, t0z, phi)
					return ox + rx, oz + rz, fx, fz
				end
				local s2 = s - lEntry - arcLen
				return bx + t1x * s2, bz + t1z * s2, t1x, t1z
			end
		else
			-- Fallback biarc: menghubungkan (p0, t0) ke (p1, t1) secara mulus pada semua sudut Dir
			local qa = 2 * (1 - (t0x * t1x + t0z * t1z))
			local qb = 2 * (vx * (t0x + t1x) + vz * (t0z + t1z))
			local qc = -(vx * vx + vz * vz)
			local jx, jz, jtx, jtz
			if qa >= 1e-9 then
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

			local function makeArc(px, pz, tx, tz, qx, qz)
				local cx, cz = qx - px, qz - pz
				local chord2 = cx * cx + cz * cz
				local crossTC = tx * cz - tz * cx
				if chord2 < 1e-12 or math.abs(crossTC) < 1e-9 * chord2 then
					return { straight = true, len = math.sqrt(chord2), px = px, pz = pz, tx = tx, tz = tz }
				end
				local nx, nz = tz, -tx
				local tc = chord2 / (2 * (nx * cx + nz * cz))
				local ox, oz = px + nx * tc, pz + nz * tc
				local radius = math.abs(tc)
				local sweep = math.atan2(qx - ox, qz - oz) - math.atan2(px - ox, pz - oz)
				if tc > 0 then
					sweep %= (2 * math.pi)
				else
					sweep = -((-sweep) % (2 * math.pi))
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
			totalLen = math.max(arc1.len + arc2.len, 1e-4)

			pathAt = function(s)
				if s <= arc1.len then
					return arcAt(arc1, s)
				end
				return arcAt(arc2, math.min(s - arc1.len, arc2.len))
			end
		end

		local climbSign = if attributes.Flip then -1 else 1
		local climbBase = if attributes.Flip then size.Y else 0
		-- Cubic Hermite vertical profile: anchored exactly to the bounding box bottom at
		-- the start and top at the end (mirrored by Flip, grades included), with end
		-- slopes set by AdjustBlueGrade/AdjustRedGrade (the grade basis functions u(u-1)^2 and
		-- u^2(u-1) vanish at both ends, so the anchors hold for any grade). Zero grades
		-- reduce this to the old smoothstep, flat at both ends.
		local gradeStartM = climbSign * gradeStartSlope * totalLen
		local gradeEndM = climbSign * gradeEndSlope * totalLen
		local function climbY(u)
			return bottom + climbBase
				+ climbSign * size.Y * (u * u * (3 - 2 * u))
				+ gradeStartM * (u * (u - 1) * (u - 1))
				+ gradeEndM * (u * u * (u - 1))
		end
		local function climbDeriv(u)
			return (climbSign * size.Y * (6 * u * (1 - u))
				+ gradeStartM * (3 * u * u - 4 * u + 1)
				+ gradeEndM * (3 * u * u - 2 * u)) / totalLen
		end
		-- Profil ketebalan smoothstep C1 (turunan 0 di kedua ujung) untuk transisi tebal halus
		local function thickAt(u)
			return thickStart + (thickEnd - thickStart) * (u * u * (3 - 2 * u))
		end
		local function thickDeriv(u)
			return ((thickEnd - thickStart) * (6 * u * (1 - u))) / totalLen
		end
		-- Bank rolls the cross-section about the (pitched) tangent — i.e. it applies
		-- after dir and grade — blending from AdjustBlueBank (entry) to AdjustRedBank (exit) with a
		-- smoothstep so each end hits its configured bank exactly, with zero roll rate.
		local function bankAt(u)
			return bankStart + (bankEnd - bankStart) * (u * u * (3 - 2 * u))
		end
		local function pathSliceCFrameAt(s)
			local x, z, fx, fz = pathAt(s)
			local u = s / totalLen
			local lateral = Vector3.new(fz, 0, -fx)
			local tangent = Vector3.new(fx, climbDeriv(u) + thickDeriv(u), fz).Unit
			local up = tangent:Cross(lateral)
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

		-- A path with no meaningful direction change (dead straight and flat) has
		-- nothing to subdivide for; skip the segment floor and emit minimal slices.
		local innerSliceCount = if totalCost < 0.01 and not hasThicknessTaper
			then 1
			else math.max(1, MIN_SEGMENTS - 2, math.ceil(totalCost) - 1)
		if hasThicknessTaper then
			local minT = math.max(math.min(thickStart, thickEnd) * 0.4, 0.12)
			local taperSlices = math.min(48, math.ceil(math.abs(thickEnd - thickStart) / minT))
			innerSliceCount = math.max(innerSliceCount, MIN_SEGMENTS - 2, taperSlices)
		end
		local totalNumSegments = innerSliceCount + 2
		local fullCost = totalCost / (innerSliceCount + 1)
		local sliceCFrames = {}
		local sliceThicks = {}
		sliceCFrames[1] = pathSliceCFrameAt(0)
		sliceThicks[1] = thickAt(0)
		for i = 0, innerSliceCount do
			local s = if fullCost > 0.01 and not (hasThicknessTaper and totalCost < 0.05)
				then sForCost(fullCost * (0.5 + i))
				else (i + 0.5) / (innerSliceCount + 1) * totalLen
			sliceCFrames[i + 2] = pathSliceCFrameAt(s)
			sliceThicks[i + 2] = thickAt(s / totalLen)
		end
		sliceCFrames[totalNumSegments + 1] = pathSliceCFrameAt(totalLen)
		sliceThicks[totalNumSegments + 1] = thickAt(1)
		-- ends need no squaring: the end slices use the exact turned end headings, with
		-- pitch exactly equal to the configured end grade (zero by default)

		-- two WedgeParts forming triangle pa-pb-pc, extruded `thickness` to the underside
		local function tri(pa, pb, pc, color, material, mVariant, thickness)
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
			if crossV.Magnitude < 1e-3 * ab.Magnitude * ac.Magnitude or crossV.Magnitude < 1e-6 then
				return
			end
			local right = crossV.Unit
			local up = bc:Cross(right).Unit
			local back = bc.Unit
			local height = math.abs(ab:Dot(up))
			local upN = if right.Y >= 0 then right else -right
			local shift = -upN * (thickness / 2)
			local function wedge(pos, rx, vz, depth)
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
				w.Parent = targetContainer
			end
			wedge((a2 + b2) / 2, right, back, math.abs(ab:Dot(back)))
			wedge((a2 + c2) / 2, -right, -back, math.abs(ac:Dot(back)))
		end
		-- Planar rectangle fast path: one box Part covers what would otherwise take
		-- four WedgeParts. Every asphalt/curb quad on a straight flat run hits this.
		local function quad(p1, p2, p3, p4, color, material, mVariant, thickness)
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
				w.Parent = targetContainer
				return
			end
			tri(p1, p2, p3, color, material, mVariant, thickness)
			tri(p1, p3, p4, color, material, mVariant, thickness)
		end
		-- Quad dengan dukungan transisi ketebalan mulus (thickA di tepi p1-p2, thickB di tepi p3-p4)
		local function taperQuad(p1, p2, p3, p4, thickA, thickB, color, material, mVariant)
			if math.abs(thickB - thickA) < 1e-4 then
				quad(p1, p2, p3, p4, color, material, mVariant, thickA)
				return
			end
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
							local baseP = createPart(
								"Fill",
								color,
								material,
								Vector3.new(wLen, hMin, lLen),
								CFrame.fromMatrix(Vector3.new(cx, bottom + hMin * 0.5, cz), eW / wLen, Vector3.yAxis)
							)
							baseP.MaterialVariant = mVariant
							baseP.Parent = targetContainer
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
							w.Parent = targetContainer
							return
						elseif dh > 1e-4 then
							local baseW = math.max(wLen - 0.004, wLen * 0.99)
							local baseP = createPart(
								"Fill",
								color,
								material,
								Vector3.new(baseW, hMin, lLen),
								CFrame.fromMatrix(Vector3.new(cx, bottom + hMin * 0.5, cz), eW / wLen, Vector3.yAxis)
							)
							baseP.MaterialVariant = mVariant
							baseP.Parent = targetContainer
							local slabT = math.min(math.max(dh + 0.055, 0.055), math.max(hMin - 0.005, 0.05))
							quad(p1, p2, p3, p4, color, material, mVariant, slabT)
							return
						else
							quad(p1, p2, p3, p4, color, material, mVariant, actA)
							return
						end
					end
				end
			end
			local hMin = math.min(thickA, thickB)
			local hMax = math.max(thickA, thickB)
			local dh = hMax - hMin
			local dropA = thickA - hMin
			local dropB = thickB - hMin
			quad(
				p1 - Vector3.new(0, dropA, 0),
				p2 - Vector3.new(0, dropA, 0),
				p3 - Vector3.new(0, dropB, 0),
				p4 - Vector3.new(0, dropB, 0),
				color, material, mVariant, hMin
			)
			quad(p1, p2, p3, p4, color, material, mVariant, math.min(math.max(dh + 0.055, 0.055), math.max(hMin - 0.005, 0.05)))
		end

		--[[
			Draw the actual road
		--]]
		-- Bangun daftar marka dari 3 zona independen: Center (tengah), Side (pembagi lajur), Edge (ujung dekat trotoar).
		local laneMarkings = {}
		local function addBundle(baseLat: number, cfg, skipBoundary: boolean?)
			if cfg.style == "Off" then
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
					lat = baseLat + offset,
					color = cfg.color,
					material = cfg.material,
					width = w,
					isDotted = isDotted,
					dashLength = cfg.length,
					dashGap = cfg.gap,
					skipAsphaltBoundary = skipBoundary,
				})
			end
		end

		-- 1. Edge Marker (kiri & kanan dekat trotoar; EdgeMarkOffset = 0 berarti mepet pas bibir trotoar)
		do
			local edgeN = edgeCfg.lines
			local edgeW = edgeCfg.width
			local edgePitch = edgeW + math.max(edgeW * 0.75, 0.35)
			local edgeBundleHalf = ((edgeN - 1) * edgePitch + edgeW) * 0.5
			local rawEdgeOffset = if type(attributes.EdgeMarkOffset) == "number" then attributes.EdgeMarkOffset else 2.2
			local edgeOffset = math.clamp(rawEdgeOffset, 0, math.max(0, roadHalfWidth - edgeBundleHalf - 0.1))
			local edgeBaseLat = math.max(0.1, roadHalfWidth - edgeOffset - edgeBundleHalf)
			addBundle(-edgeBaseLat, edgeCfg, true)
			addBundle(edgeBaseLat, edgeCfg, true)
		end

		-- 2. Center Marker: hanya digambar di lat = 0 pada jalur genap (2, 4, 6...) atau 1 jalur;
		-- pada jalur ganjil (3, 5, 7...) posisi lat = 0 adalah badan lajur tengah sehingga tidak boleh dibelah.
		if not isCenterLaneDrawn or numLanes == 1 then
			addBundle(0, centerCfg, true)
		end

		-- 3. Side Marker (pembagi antar lajur untuk Traffic Lanes >= 3)
		if numLanes >= 3 then
			if not isCenterLaneDrawn then
				local half = numLanes / 2
				for i = 1, half - 1 do
					addBundle(-i * laneWidth, sideCfg, true)
					addBundle(i * laneWidth, sideCfg, true)
				end
			else
				local markingsOnEachSide = (numLanes - 1) / 2
				local halfLaneWidth = laneWidth / 2
				for i = 1, markingsOnEachSide do
					local lat = halfLaneWidth + (i - 1) * laneWidth
					addBundle(-lat, sideCfg, true)
					addBundle(lat, sideCfg, true)
				end
			end
		end

		table.sort(laneMarkings, function(a, b)
			return a.lat < b.lat
		end)

		-- Asphalt surface: one quad-strip per lane, with boundaries at marking centers.
		-- The outer strips (-halfWidth → first marking and last marking → +halfWidth)
		-- cover the road shoulders that sit under the raised curbs.
		local asphaltBoundaries
		if hasVerticality then
			-- Road climbs: split at every marking so each quad stays close to planar
			asphaltBoundaries = {}

			table.insert(asphaltBoundaries, -roadHalfWidth)
			for _, marking in laneMarkings do
				if not marking.skipAsphaltBoundary and math.abs(marking.lat) < roadHalfWidth - 0.05 then
					table.insert(asphaltBoundaries, marking.lat)
				end
			end
			table.insert(asphaltBoundaries, roadHalfWidth)
		else
			-- Flat road: a single strip across the road width is always planar
			asphaltBoundaries = { -roadHalfWidth, roadHalfWidth }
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
			local subdivided = { asphaltBoundaries[1] }
			for i = 2, #asphaltBoundaries do
				local a, b = asphaltBoundaries[i - 1], asphaltBoundaries[i]
				local pieces = math.max(math.ceil((b - a) / maxStripWidth - 0.01), 1)
				for piece = 1, pieces - 1 do
					table.insert(subdivided, a + (b - a) * piece / pieces)
				end
				table.insert(subdivided, b)
			end
			asphaltBoundaries = subdivided
		end

		for segIndex = 1, totalNumSegments do
			local thisSlice = sliceCFrames[segIndex]
			local nextSlice = sliceCFrames[segIndex + 1]
			local thickA = sliceThicks[segIndex]
			local thickB = sliceThicks[segIndex + 1]

			for boundIndex = 1, #asphaltBoundaries - 1 do
				local leftEdge = asphaltBoundaries[boundIndex]
				local rightEdge = asphaltBoundaries[boundIndex + 1]
				local stripWidth = rightEdge - leftEdge
				if stripWidth > 0.01 then
					taperQuad(
						thisSlice * Vector3.new(leftEdge, hRoadTop, 0),
						thisSlice * Vector3.new(rightEdge, hRoadTop, 0),
						nextSlice * Vector3.new(rightEdge, hRoadTop, 0),
						nextSlice * Vector3.new(leftEdge, hRoadTop, 0),
						thickA,
						thickB,
						roadColor,
						roadMaterial,
						roadMaterialVariant
					)
				end
			end
		end

		-- Helper panjang busur kumulatif pada offset lateral tertentu (agar Kanstin, Tile Joints,
		-- & Trotoar Marker di tikungan tajam sisi dalam maupun luar punya panjang blok yang seragam!)
		local function buildArcLengthsAt(latOffset: number, yOffset: number): { number }
			local arc = { [1] = 0 }
			for i = 1, totalNumSegments do
				local a = sliceCFrames[i] * Vector3.new(latOffset, yOffset, 0)
				local b = sliceCFrames[i + 1] * Vector3.new(latOffset, yOffset, 0)
				arc[i + 1] = arc[i] + (b - a).Magnitude
			end
			return arc
		end

		local centerlineArcLength = buildArcLengthsAt(0, hRoadTop + 0.05)

		-- Side Path / Trotoar + Kanstin (Curb) kiri & kanan: tebal padat penuh sejajar dasar `roadThickness` (-Y)!
		local hasLeftSide = sidewalkWidth > 0.01 and (sidewalkSide == "Both" or sidewalkSide == "Left")
		local hasRightSide = sidewalkWidth > 0.01 and (sidewalkSide == "Both" or sidewalkSide == "Right")
		local sideTotalThick = roadThickness + curbHeight
		local hasCurb = curbStyle ~= "Off" and sidewalkWidth > 0.2
		local effCurbW = if hasCurb then math.min(curbWidth, sidewalkWidth * 0.6) else 0
		if sidewalkWidth > 0.01 then
			-- Hitung posisi lateral Trotoar Marker lebih awal agar mesh trotoar pada tikungan
			-- menanjak ikut dipecah tepat di bawah garis marka (0% marka tenggelam!).
			local walkInnerAbs = roadHalfWidth + effCurbW
			local walkOuterAbs = halfWidth
			local walkSpanAbs = walkOuterAbs - walkInnerAbs
			local swMarkLats: { number } = {}
			if swMarkCfg.style ~= "Off" and walkSpanAbs > 0.25 then
				local nM = swMarkCfg.lines
				local mwM = math.min(swMarkCfg.width, walkSpanAbs * 0.8)
				local pitchM = mwM + math.max(mwM * 0.75, 0.3)
				local bundleHalfM = ((nM - 1) * pitchM + mwM) * 0.5
				local baseDistM: number
				if swMarkAlign == "Inner" then
					baseDistM = walkInnerAbs + bundleHalfM + 0.35 + swMarkOffset
				elseif swMarkAlign == "Outer" then
					baseDistM = walkOuterAbs - bundleHalfM - 0.35 - swMarkOffset
				else
					baseDistM = (walkInnerAbs + walkOuterAbs) * 0.5 + swMarkOffset
				end
				local minDistM = walkInnerAbs + bundleHalfM
				local maxDistM = math.max(minDistM, walkOuterAbs - bundleHalfM)
				baseDistM = math.clamp(baseDistM, minDistM, maxDistM)
				for kLine = 1, nM do
					local lineOff = (kLine - (nM + 1) * 0.5) * pitchM
					table.insert(swMarkLats, baseDistM + lineOff)
				end
			end

			local swBounds = { walkInnerAbs, walkOuterAbs }
			if walkSpanAbs > 0.02 and (hasVerticality or totalCost >= 0.01) then
				for _, mLat in swMarkLats do
					if mLat > walkInnerAbs + 0.05 and mLat < walkOuterAbs - 0.05 then
						table.insert(swBounds, mLat)
					end
				end
				table.sort(swBounds)
				local uniqSW = { swBounds[1] }
				for idx = 2, #swBounds do
					if swBounds[idx] - uniqSW[#uniqSW] > 0.05 then
						table.insert(uniqSW, swBounds[idx])
					end
				end
				if maxSegmentTwist > 0.001 then
					local swTwistDev = 0.06 * maxAngle / math.rad(10)
					local maxSWStrip = math.max(0.8, (2 * swTwistDev) / math.sin(math.min(maxSegmentTwist, math.pi) / 2))
					local subSW = { uniqSW[1] }
					for idx = 2, #uniqSW do
						local a, b = uniqSW[idx - 1], uniqSW[idx]
						local pieces = math.max(math.ceil((b - a) / maxSWStrip - 0.01), 1)
						for piece = 1, pieces - 1 do
							table.insert(subSW, a + (b - a) * piece / pieces)
						end
						table.insert(subSW, b)
					end
					uniqSW = subSW
				end
				swBounds = uniqSW
			end

			for _, sgn in { -1, 1 } do
				local drawSide = (sgn < 0 and hasLeftSide) or (sgn > 0 and hasRightSide)
				if not drawSide then
					local innerLat = sgn * roadHalfWidth
					local outerLat = sgn * halfWidth
					for i = 1, totalNumSegments do
						local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
						taperQuad(
							fa * Vector3.new(innerLat, hRoadTop, 0),
							fa * Vector3.new(outerLat, hRoadTop, 0),
							fb * Vector3.new(outerLat, hRoadTop, 0),
							fb * Vector3.new(innerLat, hRoadTop, 0),
							sliceThicks[i], sliceThicks[i + 1],
							roadColor, roadMaterial, roadMaterialVariant
						)
					end
					continue
				end
				-- Badan trotoar mundur selebar effCurbW agar 0% overlap / 0% Z-fighting dengan kanstin
				local walkInnerLat = sgn * walkInnerAbs
				if walkSpanAbs > 0.02 then
					for i = 1, totalNumSegments do
						local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
						local sideTA = sliceThicks[i] + curbHeight
						local sideTB = sliceThicks[i + 1] + curbHeight
						for bIdx = 1, #swBounds - 1 do
							local b0 = sgn * swBounds[bIdx]
							local b1 = sgn * swBounds[bIdx + 1]
							taperQuad(
								fa * Vector3.new(b0, hSideTop, 0),
								fa * Vector3.new(b1, hSideTop, 0),
								fb * Vector3.new(b1, hSideTop, 0),
								fb * Vector3.new(b0, hSideTop, 0),
								sideTA,
								sideTB,
								sidewalkColor,
								sidewalkMaterial,
								sidewalkMaterialVariant
							)
						end
					end
				end
				-- Bibir Kanstin / Curb (1 warna Solid atau belang 2 warna Striped)
				if hasCurb then
					local curbInnerLat = sgn * roadHalfWidth
					local curbOuterLat = walkInnerLat
					if curbStyle == "Striped" then
						-- Pakai panjang busur sisi kanstin sendiri agar di tikungan dalam tidak gepeng dan di luar tidak melar
						local curbArc = buildArcLengthsAt((curbInnerLat + curbOuterLat) * 0.5, hSideTop)
						local emittedCurb = 0
						for i = 1, totalNumSegments do
							parameters:Pause()
							local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
							local s0 = curbArc[i]
							local s1 = curbArc[i + 1]
							local ds = s1 - s0
							if ds < 1e-4 then
								continue
							end
							local kStart = math.floor(s0 / curbStripeLength)
							local kEnd = math.floor(s1 / curbStripeLength)
							for k = kStart, kEnd do
								local blkA = math.max(s0, k * curbStripeLength)
								local blkB = math.min(s1, (k + 1) * curbStripeLength)
								if blkB - blkA > 0.03 then
									local u0 = (blkA - s0) / ds
									local u1 = (blkB - s0) / ds
									local cfA = fa:Lerp(fb, u0)
									local cfB = fa:Lerp(fb, u1)
									local col = if (k % 2 == 0) then curbColor1 else curbColor2
									local curbTA = sliceThicks[i] + (sliceThicks[i + 1] - sliceThicks[i]) * u0 + curbHeight
									local curbTB = sliceThicks[i] + (sliceThicks[i + 1] - sliceThicks[i]) * u1 + curbHeight
									taperQuad(
										cfA * Vector3.new(curbInnerLat, hSideTop, 0),
										cfA * Vector3.new(curbOuterLat, hSideTop, 0),
										cfB * Vector3.new(curbOuterLat, hSideTop, 0),
										cfB * Vector3.new(curbInnerLat, hSideTop, 0),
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
							local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
							taperQuad(
								fa * Vector3.new(curbInnerLat, hSideTop, 0),
								fa * Vector3.new(curbOuterLat, hSideTop, 0),
								fb * Vector3.new(curbOuterLat, hSideTop, 0),
								fb * Vector3.new(curbInnerLat, hSideTop, 0),
								sliceThicks[i] + curbHeight,
								sliceThicks[i + 1] + curbHeight,
								curbColor1,
								curbMaterial,
								""
							)
						end
					end
				end
			end

			-- Nat Beton Melintang (Tile Joints) pakai panjang busur masing-masing sisi trotoar
			if swJointsEnabled then
				local walkInner = roadHalfWidth + effCurbW
				local walkOuter = halfWidth
				if walkOuter - walkInner > 0.2 then
					local jointColor = sidewalkColor:Lerp(Color3.fromRGB(22, 24, 28), 0.42)
					local walkMid = (walkInner + walkOuter) * 0.5
					for _, sgn in { -1, 1 } do
						local drawSide = (sgn < 0 and hasLeftSide) or (sgn > 0 and hasRightSide)
						if not drawSide then
							continue
						end
						local walkArc = buildArcLengthsAt(sgn * walkMid, hSideTop + 0.02)
						local totalSideArc = walkArc[totalNumSegments + 1] or 0
						if totalSideArc <= swJointSpacing then
							continue
						end
						local segCursor = 1
						local emittedJoints = 0
						local kMax = math.floor((totalSideArc - 0.5) / swJointSpacing)
						for k = 1, kMax do
							local sTarget = k * swJointSpacing
							while segCursor < totalNumSegments and walkArc[segCursor + 1] < sTarget do
								segCursor += 1
							end
							local s0 = walkArc[segCursor]
							local s1 = walkArc[segCursor + 1]
							local ds = s1 - s0
							if ds > 1e-4 then
								local u = math.clamp((sTarget - s0) / ds, 0, 1)
								local cf = sliceCFrames[segCursor]:Lerp(sliceCFrames[segCursor + 1], u)
								local pIn = cf * Vector3.new(sgn * walkInner, hSideTop + 0.02, 0)
								local pOut = cf * Vector3.new(sgn * walkOuter, hSideTop + 0.02, 0)
								local spanLen = (pOut - pIn).Magnitude
								if spanLen > 0.1 then
									local jp = createPart(
										"SidewalkJoint",
										jointColor,
										Enum.Material.SmoothPlastic,
										Vector3.new(spanLen, 0.03, 0.14),
										CFrame.lookAt((pIn + pOut) * 0.5, pOut, cf.UpVector) * CFrame.Angles(0, -math.pi / 2, 0)
									)
									jp.CanCollide = false
									jp.Parent = targetContainer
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

			-- Trotoar Marker (Guiding Block / Bike Lane / Neon Accent) di atas permukaan trotoar (y = hSideTop + 0.04)
			if swMarkCfg.style ~= "Off" then
				local walkInner = roadHalfWidth + effCurbW
				local walkOuter = halfWidth
				local walkSpan = walkOuter - walkInner
				if walkSpan > 0.25 then
					local n = swMarkCfg.lines
					local mw = math.min(swMarkCfg.width, walkSpan * 0.8)
					local pitch = mw + math.max(mw * 0.75, 0.3)
					local bundleHalf = ((n - 1) * pitch + mw) * 0.5
					local baseDist: number
					if swMarkAlign == "Inner" then
						baseDist = walkInner + bundleHalf + 0.35 + swMarkOffset
					elseif swMarkAlign == "Outer" then
						baseDist = walkOuter - bundleHalf - 0.35 - swMarkOffset
					else
						baseDist = (walkInner + walkOuter) * 0.5 + swMarkOffset
					end
					local minDist = walkInner + bundleHalf
					local maxDist = math.max(minDist, walkOuter - bundleHalf)
					baseDist = math.clamp(baseDist, minDist, maxDist)

					local isDottedSW = swMarkCfg.style == "Dashed"
					local mDashLen = swMarkCfg.length
					local mDashGap = swMarkCfg.gap
					local mPeriod = mDashLen + mDashGap
					local yMark = hSideTop + 0.05

					local function emitSWMark(pStart: Vector3, pEnd: Vector3, upVec: Vector3)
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
						part.Parent = targetContainer
					end

					for _, sgn in { -1, 1 } do
						local drawSide = (sgn < 0 and hasLeftSide) or (sgn > 0 and hasRightSide)
						if not drawSide then
							continue
						end
						for kLine = 1, n do
							local lineOff = (kLine - (n + 1) * 0.5) * pitch
							local lat = sgn * (baseDist + lineOff)
							if isDottedSW then
								local swMarkArc = buildArcLengthsAt(lat, yMark)
								local phaseShift = -mDashGap * 0.5
								local emittedSW = 0
								for i = 1, totalNumSegments do
									parameters:Pause()
									local pa = sliceCFrames[i] * Vector3.new(lat, yMark, 0)
									local pb = sliceCFrames[i + 1] * Vector3.new(lat, yMark, 0)
									local s0 = swMarkArc[i]
									local s1 = swMarkArc[i + 1]
									local ds = s1 - s0
									if (pb - pa).Magnitude < 1e-4 or ds < 1e-4 then
										continue
									end
									local a = s0 + phaseShift
									local b = s1 + phaseShift
									for k = math.floor(a / mPeriod), math.floor(b / mPeriod) do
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
									parameters:Pause()
									local pa = sliceCFrames[i] * Vector3.new(lat, yMark, 0)
									local pb = sliceCFrames[i + 1] * Vector3.new(lat, yMark, 0)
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

		-- Guardrail & Auto Roadside Props (StreetLamp / Bollard)
		local hasLeftRail = guardrail == "Both" or guardrail == "Left"
		local hasRightRail = guardrail == "Both" or guardrail == "Right"
		if hasLeftRail or hasRightRail or autoProps ~= "None" then
			local distAcc = 0
			local nextPost = 0
			local nextProp = propSpacing * 0.5
			local function addPropAt(anchorPos: Vector3, outwardDir: Vector3)
				local flatOut = Vector3.new(outwardDir.X, 0, outwardDir.Z)
				flatOut = if flatOut.Magnitude > 1e-3 then flatOut.Unit else Vector3.xAxis
				local baseCF = CFrame.lookAt(anchorPos, anchorPos - flatOut, Vector3.yAxis)
				if autoProps == "StreetLamp" then
					local poleH = 14
					createPart("LampBase", Color3.fromRGB(92, 95, 100), Enum.Material.Concrete, Vector3.new(1.1, 0.8, 1.1), baseCF * CFrame.new(0, 0.4, 0)).Parent = targetContainer
					createPart("LampPole", Color3.fromRGB(62, 66, 74), Enum.Material.Metal, Vector3.new(0.45, poleH, 0.45), baseCF * CFrame.new(0, poleH * 0.5, 0)).Parent = targetContainer
					local arm = createPart("LampArm", Color3.fromRGB(62, 66, 74), Enum.Material.Metal, Vector3.new(0.35, 0.35, 3.6), baseCF * CFrame.new(0, poleH - 0.25, -1.7))
					arm.CanCollide = false
					arm.Parent = targetContainer
					local glow = createPart("LampGlow", Color3.fromRGB(255, 232, 185), Enum.Material.Neon, Vector3.new(0.85, 0.25, 1.5), baseCF * CFrame.new(0, poleH - 0.5, -3.1))
					glow.CanCollide = false
					local pl = Instance.new("PointLight")
					pl.Color = Color3.fromRGB(255, 226, 175)
					pl.Brightness = 1.6
					pl.Range = 36
					pl.Parent = glow
					glow.Parent = targetContainer
				elseif autoProps == "Bollard" then
					createPart("BollardBody", Color3.fromRGB(58, 62, 70), Enum.Material.Metal, Vector3.new(0.65, 3.2, 0.65), baseCF * CFrame.new(0, 1.6, 0)).Parent = targetContainer
					local strip = createPart("BollardStrip", Color3.fromRGB(245, 190, 72), Enum.Material.Neon, Vector3.new(0.7, 0.35, 0.7), baseCF * CFrame.new(0, 2.75, 0))
					strip.CanCollide = false
					strip.Parent = targetContainer
				end
			end

			for i = 1, totalNumSegments do
				parameters:Pause()
				local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
				local segLen = (fb.Position - fa.Position).Magnitude
				if segLen < 1e-3 then
					continue
				end
				for _, sgn in { -1, 1 } do
					local railOn = (sgn < 0 and hasLeftRail) or (sgn > 0 and hasRightRail)
					if railOn then
						local hasSideHere = (sgn < 0 and hasLeftSide) or (sgn > 0 and hasRightSide)
						local edgeLat = sgn * (halfWidth - 0.4)
						local baseH = if hasSideHere then hSideTop else hRoadTop
						local a0 = fa * Vector3.new(edgeLat, baseH + 2.2, 0)
						local a1 = fb * Vector3.new(edgeLat, baseH + 2.2, 0)
						local rLen = (a1 - a0).Magnitude
						if rLen > 0.05 then
							local rail = createPart("Guardrail", Color3.fromRGB(168, 174, 182), Enum.Material.DiamondPlate, Vector3.new(0.32, 0.85, rLen + 0.06), CFrame.lookAt((a0 + a1) * 0.5, a1, fa.UpVector))
							rail.Parent = targetContainer
						end
						if distAcc >= nextPost or i == 1 or i == totalNumSegments then
							local post = createPart("GuardPost", Color3.fromRGB(108, 114, 122), Enum.Material.Metal, Vector3.new(0.36, 2.6, 0.36), fa * CFrame.new(edgeLat, baseH + 1.3, 0))
							post.Parent = targetContainer
						end
					end
				end
				if distAcc >= nextPost then
					nextPost = distAcc + 12
				end
				if autoProps ~= "None" and (distAcc + segLen) >= nextProp then
					local tProp = math.clamp((nextProp - distAcc) / segLen, 0, 1)
					local cfProp = fa:Lerp(fb, tProp)
					local edgeL = -(halfWidth - 0.9)
					local edgeR = halfWidth - 0.9
					local yL = if hasLeftSide then hSideTop else hRoadTop
					local yR = if hasRightSide then hSideTop else hRoadTop
					if autoProps == "Bollard" then
						addPropAt(cfProp * Vector3.new(edgeL, yL, 0), -cfProp.RightVector)
						addPropAt(cfProp * Vector3.new(edgeR, yR, 0), cfProp.RightVector)
					else
						if math.floor(nextProp / propSpacing) % 2 == 0 then
							addPropAt(cfProp * Vector3.new(edgeR, yR, 0), cfProp.RightVector)
						else
							addPropAt(cfProp * Vector3.new(edgeL, yL, 0), -cfProp.RightVector)
						end
					end
					nextProp += propSpacing
				end
				distAcc += segLen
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
			part.Parent = targetContainer
		end

		-- HaveLaneMarkings = false skips painting entirely
		local drawnMarkings = if haveLaneMarkings then laneMarkings else {}
		for _, marking in drawnMarkings do
			local color = marking.color
			local mat = marking.material or SAND
			local markW = marking.width or MARK_WIDTH
			local lat = marking.lat
			local isDotted = marking.isDotted == true
			local dotOffset = marking.dotOffset or 0
			local mDashLen = marking.dashLength or 8
			local mDashGap = marking.dashGap or 10
			local mPeriod = mDashLen + mDashGap

			if isDotted then
				-- Pecah setiap slice sesuai DashLength & DashGap khusus milik zona ini
				local phaseShift = dotOffset - mDashGap * 0.5
				local emitted = 0
				for i = 1, totalNumSegments do
					parameters:Pause()
					local pa = sliceCFrames[i] * Vector3.new(lat, hRoadTop + 0.05, 0)
					local pb = sliceCFrames[i + 1] * Vector3.new(lat, hRoadTop + 0.05, 0)
					local segDist = (pb - pa).Magnitude
					local s0 = centerlineArcLength[i]
					local s1 = centerlineArcLength[i + 1]
					local ds = s1 - s0
					if segDist < 1e-4 or ds < 1e-4 then
						continue
					end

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
								local padStart = if clipA == a and a > dashStart + 1e-4 then 0.03 else 0
								local padEnd = if clipB == b and b < dashEnd - 1e-4 then 0.03 else 0
								local upRaw = sliceCFrames[i].UpVector:Lerp(sliceCFrames[i + 1].UpVector, (u0 + u1) * 0.5)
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
			else
				for i = 1, totalNumSegments do
					parameters:Pause()
					local pa = sliceCFrames[i] * Vector3.new(lat, hRoadTop + 0.05, 0)
					local pb = sliceCFrames[i + 1] * Vector3.new(lat, hRoadTop + 0.05, 0)
					local segDist = (pb - pa).Magnitude
					if segDist < 1e-4 then
						continue
					end
					local dirUnit = (pb - pa) / segDist
					local padA = if i > 1 then 0.025 else 0
					local padB = if i < totalNumSegments then 0.025 else 0
					local upRaw = sliceCFrames[i].UpVector + sliceCFrames[i + 1].UpVector
					local upVec = if upRaw.Magnitude > 1e-4 then upRaw.Unit else sliceCFrames[i].UpVector
					emitMarkingPart(
						pa - dirUnit * padA,
						pb + dirUnit * padB,
						upVec,
						color,
						mat,
						markW,
						centerlineArcLength[i]
					)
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
		if attributes.Blend then
			local blendColor = attributes.BlendColor
			local blendMaterial = attributes.BlendMaterial
			local blendAngle = math.rad(attributes.BlendAngle or 30)
			local cosA, sinA = math.cos(blendAngle), math.sin(blendAngle)
			-- No sidewalk means no raised curb: the skirt attaches at road level instead
			local blendTop = if sidewalkWidth > 0 then hSideTop else hRoadTop
			for _, sgn in { -1, 1 } do
				local prevAlongU, prevDownU
				for i = 1, totalNumSegments do
					parameters:Pause()
					local fa, fb = sliceCFrames[i], sliceCFrames[i + 1]
					local topA = fa * Vector3.new(sgn * halfWidth, blendTop, 0)
					local topB = fb * Vector3.new(sgn * halfWidth, blendTop, 0)
					local slopeA = fa:VectorToWorldSpace(Vector3.new(sgn * cosA, -sinA, 0)) * BLEND_LENGTH
					local slopeB = fb:VectorToWorldSpace(Vector3.new(sgn * cosA, -sinA, 0)) * BLEND_LENGTH

					if hasVerticality or hasThicknessTaper then
						-- Climbing road: the skirt surface twists along the climb, so draw it as
						-- quads that follow the slice frames, like the road surface does. Adjacent
						-- quads share their slice edges exactly, so no gaps open at the joints.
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
					-- Mean slope, projected perpendicular to the chord. Where curvature changes
					-- across a segment (e.g. the straight/arc junctions) the two slice slopes
					-- don't tilt symmetrically fore/aft, so the raw average has an along-track
					-- component that would drift the box off its joints; anchoring to the top
					-- edge and removing that component keeps the boxes registered exactly.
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
					part.Parent = targetContainer

					-- On the outward side of a bend the boxes fan apart, leaving a triangular
					-- gap at the joint (flat road => a plain isoceles triangle), which tri()
					-- fills with just two back-to-back wedges. On the inward side the boxes
					-- overlap instead, which the signed test skips.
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

		-- Snapping helpers: cubes marking the nominal box-aligned corners of each end
		-- face (where the edge corners sit at zero turn) — blue at the entry end, red
		-- at the exit end, matching the AdjustBlue*/AdjustRed* parameters. The cubes
		-- stay box aligned (unrotated) regardless of turn, since ends pivot about
		-- their centre.
		if attributes.AdjustShowSnappingHelper then
			-- Each cube is pushed 2 studs into the bounds along the road's nominal
			-- (un-turned) end direction only — never laterally, so an end's two cubes
			-- stay exactly a road width apart — and rests atop the snap level.
			local function helperCube(color, x, y, z)
				local cube = createPart(
					"SnappingHelper",
					color,
					Enum.Material.SmoothPlastic,
					Vector3.new(4, 4, 4),
					CFrame.new(x, y + 2, z)
				)
				cube.CanCollide = false
				cube.Parent = targetContainer
			end
			local blue = Color3.fromRGB(0, 100, 255)
			local red = Color3.fromRGB(255, 40, 40)
			helperCube(blue, p0x - halfWidth, climbY(0), -halfZ + 2)
			helperCube(blue, p0x + halfWidth, climbY(0), -halfZ + 2)
			helperCube(red, halfX - 2, climbY(1), p1z - halfWidth)
			helperCube(red, halfX - 2, climbY(1), p1z + halfWidth)
		end
	end,
}

return Generator
