--!optimize 2
--!native
-- Packaged copy of the ProceduralCarts RoadIntersection generator, used by
-- RoadHelper as a fallback template when a place has no intersections yet.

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
	LaneWidthX = 16,
	LaneCountX = 1,
	LaneWidthZ = 16,
	LaneCountZ = 1,
	SidewalkWidth = 0,
	RoadThickness = 2,
	SidewalkHeight = 0.6,
	IntersectionAngle = 90,
	MaxAngle = 10,
	ThroughRoad = true,
	CrossingWidth = 0,
	Blend = false,
	BlendColor = Color3.fromRGB(66, 102, 12),
	BlendMaterial = Enum.Material.Grass,
	BlendAngle = 30,
	HaveLaneMarkings = true,
	TextureLaneMarkings = false,
	MarkingStyle = "Dashed",
	DashLength = 8,
	DashGap = 10,
	DashEdgeLines = false,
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
	-- Konfigurasi Zebra Cross / Crosswalk di persimpangan (dipakai bersama CrossingWidth)
	CrosswalkStripeWidth = 2,
	CrosswalkStripeGap = 2,
	CrosswalkStopMode = "Right",
	CrosswalkStopGap = 4.5,
	CrosswalkStopWidth = 1.4,
	CrosswalkStopLine = true,
	CrosswalkColor = Color3.fromRGB(238, 238, 236),
	CrosswalkMaterial = Enum.Material.Sand,
	CurbStyle = "Off",
	CurbColor1 = Color3.fromRGB(236, 236, 236),
	CurbColor2 = Color3.fromRGB(34, 36, 42),
	CurbMaterial = Enum.Material.Concrete,
	CurbWidth = 0.9,
	CurbStripeLength = 4,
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
	AdjustShowSnappingHelper = false,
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

local MARK_SETBACK = 2
local STOP_LINE_WIDTH = 2
-- The stop bar sits this far in from each open end, so the bounding box
-- controls how much open turning space the middle of the intersection has
local STOP_LINE_END_DISTANCE = 12
-- Crosswalk stripe width/spacing, and its gap to the stop bar
local CROSSWALK_STRIPE = 2
local CROSSWALK_GAP = 2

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
	RoadCrossIntersection: a four-way crossing of two StraightRoad-compatible
	roads. Road Z runs along +Z through the box centre; road X crosses it at
	IntersectionAngle (90 = perpendicular). Each road has its own lane count
	and lane width. A non-90 angle skews the crossing, which shifts where
	road X meets the ±X box faces (off centre along the face).

	The pavement decomposes into non-overlapping flat regions:
	- the central parallelogram where the two roads overlap,
	- four road stubs from the box faces to the parallelogram,
	- four corner fans bounded by a circular fillet of the two adjacent
	  pavement edges. The fillet's tangent length is maximised to the space
	  available in the box, so a bigger box gives smoother corner curves.
	Sidewalk (curb height) strips run along the stub edges and around the
	corner arcs. Markings continue along the stubs and end staggered along
	the crossing road's edge, with stop bars across the approach lanes.
]]

local Generator: GeneratorModuleDefinition<typeof(defaultAttributes)> = {
	Attributes = defaultAttributes,
	OnGenerate = function(parameters, targetContainer)
		local attributes = parameters.Attributes
		local size = parameters.Size
		local bottom = -size.Y / 2

		local sw = math.max(if type(attributes.SidewalkWidth) == "number" then attributes.SidewalkWidth else 0, 0)
		local roadThickness = math.clamp(if type(attributes.RoadThickness) == "number" then attributes.RoadThickness else 2, 0.2, 120)
		local curbHeight = math.clamp(if type(attributes.SidewalkHeight) == "number" then attributes.SidewalkHeight else 0.6, 0, 8)
		local wX = attributes.LaneCountX * attributes.LaneWidthX + 2 * sw
		local wZ = attributes.LaneCountZ * attributes.LaneWidthZ + 2 * sw
		local halfX = size.X / 2
		local halfZ = size.Z / 2

		local angle = math.rad(math.clamp(attributes.IntersectionAngle or 90, 25, 155))
		local sinA, cosA = math.sin(angle), math.cos(angle)

		-- Plan-view unit vectors (y = 0): road Z runs along uZ, road X along uX
		local uZ = Vector3.zAxis
		local uX = Vector3.new(sinA, 0, cosA)
		local nZ = Vector3.xAxis
		local nX = Vector3.new(cosA, 0, -sinA)

		-- Dasar bawah persimpangan sejajar persis dengan posisi Node (y = 0);
		-- ketebalan `roadThickness` menebal murni ke ATAS (+Y) dari dasar node!
		local hRoadTop = roadThickness
		local hSideTop = roadThickness + curbHeight

		local roadColor = attributes.RoadColor
		local sidewalkColor = attributes.SidewalkColor
		local centerlineColor = attributes.CenterlineColor
		local laneMarkingColor = attributes.LaneMarkingColor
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

		local function readZoneConfig(prefix: string, defaultStyle: string, defaultColor: Color3, defaultLines: number)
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

		local haveLaneMarkings = if attributes.HaveLaneMarkings ~= nil then attributes.HaveLaneMarkings else true
		local textureLaneMarkings = attributes.TextureLaneMarkings
		local centerCfg = readZoneConfig("Center", "Dashed", centerlineColor, 1)
		local sideCfg = readZoneConfig("Side", "Dashed", laneMarkingColor, 1)
		local edgeCfg = readZoneConfig("Edge", "Solid", laneMarkingColor, 1)
		local rawEdgeOffset = if type(attributes.EdgeMarkOffset) == "number" then attributes.EdgeMarkOffset else 2.2
		local edgePitch = edgeCfg.width + math.max(edgeCfg.width * 0.75, 0.35)
		local edgeBundleHalf = ((edgeCfg.lines - 1) * edgePitch + edgeCfg.width) * 0.5
		local edgeInsetEff = math.max(0, rawEdgeOffset) + edgeBundleHalf

		local curbStyle = if type(attributes.CurbStyle) == "string" then attributes.CurbStyle else "Off"
		local curbColor1 = if typeof(attributes.CurbColor1) == "Color3" then attributes.CurbColor1 else Color3.fromRGB(236, 236, 236)
		local curbColor2 = if typeof(attributes.CurbColor2) == "Color3" then attributes.CurbColor2 else Color3.fromRGB(34, 36, 42)
		local curbMaterial = resolveMaterial(attributes.CurbMaterial, SIDEWALK_MATERIAL)
		local curbWidth = math.clamp(if type(attributes.CurbWidth) == "number" then attributes.CurbWidth else 0.9, 0.2, 4)
		local curbStripeLength = math.clamp(if type(attributes.CurbStripeLength) == "number" then attributes.CurbStripeLength else 4, 1, 40)
		local hasCurb = curbStyle ~= "Off" and sw > 0.2
		local effCurbW = if hasCurb then math.min(curbWidth, sw * 0.6) else 0

		local swMarkCfg = readZoneConfig("Sidewalk", "Off", Color3.fromRGB(234, 185, 38), 1)
		swMarkCfg.lines = math.clamp(swMarkCfg.lines, 1, 5)
		swMarkCfg.material = resolveMaterial(attributes.SidewalkMarkMaterial, Enum.Material.DiamondPlate)
		swMarkCfg.width = math.clamp(if type(attributes.SidewalkMarkWidth) == "number" then attributes.SidewalkMarkWidth else 1.0, 0.1, 4)
		local swMarkAlign = if type(attributes.SidewalkMarkAlign) == "string" then attributes.SidewalkMarkAlign else "Center"
		local swMarkOffset = math.clamp(if type(attributes.SidewalkMarkOffset) == "number" then attributes.SidewalkMarkOffset else 0, -10, 10)
		local swJointsEnabled = attributes.SidewalkJoints == true
		local swJointSpacing = math.clamp(if type(attributes.SidewalkJointSpacing) == "number" then attributes.SidewalkJointSpacing else 8, 2, 40)

		local throughRoad = if attributes.ThroughRoad ~= nil then attributes.ThroughRoad else true
		local roadMaterial = resolveMaterial(attributes.RoadMaterial, ROAD_MATERIAL)
		local sidewalkMaterial = resolveMaterial(attributes.SidewalkMaterial, SIDEWALK_MATERIAL)
		local roadMaterialVariant = if roadMaterial == ROAD_MATERIAL then ROAD_MATERIAL_VARIANT else ""
		local sidewalkMaterialVariant = if sidewalkMaterial == SIDEWALK_MATERIAL then SIDEWALK_MATERIAL_VARIANT else ""

		local maxAngle = math.rad(attributes.MaxAngle or 10)
		local crossingWidth = math.max(attributes.CrossingWidth or 0, 0)
		local cwStripeW = math.clamp(if type(attributes.CrosswalkStripeWidth) == "number" then attributes.CrosswalkStripeWidth else CROSSWALK_STRIPE, 0.4, 8)
		local cwStripeGap = math.clamp(if type(attributes.CrosswalkStripeGap) == "number" then attributes.CrosswalkStripeGap else CROSSWALK_GAP, 0.4, 8)
		local cwStopMode = if type(attributes.CrosswalkStopMode) == "string"
			then attributes.CrosswalkStopMode
			else (if attributes.CrosswalkStopLine == false then "Off" else "Right")
		local cwStopGap = math.clamp(if type(attributes.CrosswalkStopGap) == "number" then attributes.CrosswalkStopGap else 4.5, 0.5, 30)
		local cwStopW = math.clamp(if type(attributes.CrosswalkStopWidth) == "number" then attributes.CrosswalkStopWidth else 1.4, 0.4, 6)
		local cwColor = if typeof(attributes.CrosswalkColor) == "Color3" then attributes.CrosswalkColor else edgeCfg.color
		local cwMaterial = resolveMaterial(attributes.CrosswalkMaterial, edgeCfg.material)
		local centerBundleHalf = if centerCfg.style ~= "Off"
			then (((centerCfg.lines - 1) * (centerCfg.width + math.max(centerCfg.width * 0.75, 0.35)) + centerCfg.width) * 0.5)
			else 0
		-- Cadangan bentang lurus ujung stub saat zebra cross aktif: memberi jarak dari ujung
		-- lengkungan sudut (1.5 st) + panjang zebra cross + stop gap/width + margin sambungan (1.5 st)
		-- sehingga zebra cross selalu berada di antara dua trotoar lurus yang saling berhadapan.
		local CW_CORNER_GAP = 1.5
		local CW_END_MARGIN = 1.5
		local cwStopExtra = if cwStopMode ~= "Off" then (cwStopGap + cwStopW) else 0
		local cwStubReserve = if crossingWidth > 0
			then (CW_CORNER_GAP + crossingWidth + cwStopExtra + CW_END_MARGIN)
			else 0

		local function at(p: Vector3, h: number): Vector3
			return Vector3.new(p.X, bottom + h, p.Z)
		end

		-- Penjaga aman saat generasi sebelumnya dibatalkan di tengah drag cepat:
		-- begitu targetContainer dikunci oleh engine, langsung hentikan generasi usang
		-- tanpa membanjiri Output dengan error "Parent property is locked".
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

		-- Hitung jumlah segmen busur dengan batas sagitta maksimum (dalam stud) agar
		-- pada sudut tumpul berjari-jari besar (mis. r=566 stud di Angle=25°), garis
		-- Edge / SidewalkMarking tidak memotong lurus menembus kanstin.
		local MAX_ARC_SAGITTA = 0.04
		local function arcStepsFor(sweepRad: number, radius: number, maxAng: number, minSteps: number?): number
			local angLimit = maxAng
			if radius > MAX_ARC_SAGITTA then
				local sagAng = 2 * math.acos(math.clamp(1 - MAX_ARC_SAGITTA / radius, -1, 1))
				if sagAng > 1e-4 then
					angLimit = math.min(angLimit, sagAng)
				end
			end
			return math.clamp(math.ceil(math.abs(sweepRad) / angLimit), minSteps or 2, 180)
		end

		-- two WedgeParts forming triangle pa-pb-pc, extruded to the underside
		local pauseCounter = 0
		local function tri(pa, pb, pc, color, material, mVariant, thickness)
			if aborted then
				return
			end
			pauseCounter += 1
			if pauseCounter >= 16 then
				pauseCounter = 0
				parameters:Pause()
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
				if aborted then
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

		local function roadQuad(p1, p2, p3, p4)
			quad(at(p1, hRoadTop), at(p2, hRoadTop), at(p3, hRoadTop), at(p4, hRoadTop),
				roadColor, roadMaterial, roadMaterialVariant, roadThickness)
		end
		local function walkQuad(p1, p2, p3, p4)
			if sw <= 0.01 then
				return
			end
			quad(at(p1, hSideTop), at(p2, hSideTop), at(p3, hSideTop), at(p4, hSideTop),
				sidewalkColor, sidewalkMaterial, sidewalkMaterialVariant, roadThickness + curbHeight)
		end

		-- Gambar 1 bentang lurus trotoar + kanstin (p1..p4 dengan p1->p2 ke arah badan jalan)
		local function walkStripWithCurb(outerA: Vector3, outerB: Vector3, inwardVec: Vector3, startStripeOdd: boolean?)
			if sw <= 0.01 then
				return
			end
			if not hasCurb then
				walkQuad(outerA, outerA + inwardVec, outerB + inwardVec, outerB)
			else
				local ratioWalk = (sw - effCurbW) / sw
				local walkIn = inwardVec * ratioWalk
				if ratioWalk > 0.01 then
					walkQuad(outerA, outerA + walkIn, outerB + walkIn, outerB)
				end
				local cA0 = outerA + walkIn
				local cB0 = outerB + walkIn
				local cA1 = outerA + inwardVec
				local cB1 = outerB + inwardVec
				if curbStyle == "Striped" then
					local totalLen = (cB0 - cA0).Magnitude
					local stepsC = math.max(1, math.round(totalLen / curbStripeLength))
					stepsC = math.min(stepsC, 120)
					for k = 0, stepsC - 1 do
						local u0 = k / stepsC
						local u1 = (k + 1) / stepsC
						local stripeParity = if startStripeOdd then (k + 1) else k
						local col = if (stripeParity % 2 == 0) then curbColor1 else curbColor2
						quad(
							at(cA0:Lerp(cB0, u0), hSideTop),
							at(cA1:Lerp(cB1, u0), hSideTop),
							at(cA1:Lerp(cB1, u1), hSideTop),
							at(cA0:Lerp(cB0, u1), hSideTop),
							col, curbMaterial, "", roadThickness + curbHeight
						)
					end
				else
					quad(at(cA0, hSideTop), at(cA1, hSideTop), at(cB1, hSideTop), at(cB0, hSideTop),
						curbColor1, curbMaterial, "", roadThickness + curbHeight)
				end
			end

			-- Nat Beton (Tile Joints) & Trotoar Marker pada bentang trotoar lurus di persimpangan
			local walkSpan = sw - effCurbW
			local stripLen = (outerB - outerA).Magnitude
			if walkSpan > 0.25 and stripLen > 0.4 then
				local inUnit = inwardVec.Unit
				if swJointsEnabled and stripLen > swJointSpacing then
					local jointColor = sidewalkColor:Lerp(Color3.fromRGB(22, 24, 28), 0.42)
					local kMax = math.min(80, math.floor((stripLen - 0.5) / swJointSpacing))
					for k = 1, kMax do
						local u = (k * swJointSpacing) / stripLen
						local pOut = at(outerA:Lerp(outerB, u), hSideTop + JOINT_Y_OFFSET)
						local pIn = pOut + inUnit * walkSpan
						local jp = createPart(
							"SidewalkJoint",
							jointColor,
							Enum.Material.SmoothPlastic,
							Vector3.new(walkSpan, JOINT_THICKNESS, 0.14),
							CFrame.lookAt((pOut + pIn) * 0.5, pIn) * CFrame.Angles(0, -math.pi / 2, 0)
						)
						jp.CanCollide = false
						safeParent(jp)
					end
				end
				if swMarkCfg.style ~= "Off" then
					local n = swMarkCfg.lines
					local mw = math.min(swMarkCfg.width, walkSpan * 0.8)
					local pitch = mw + math.max(mw * 0.75, 0.3)
					local bundleHalf = ((n - 1) * pitch + mw) * 0.5
					-- Di stub intersection, outerA adalah tepi luar trotoar dan inUnit menuju bibir kanstin (walkSpan)
					local distFromOuter: number
					if swMarkAlign == "Inner" then
						distFromOuter = walkSpan - bundleHalf - 0.35 - swMarkOffset
					elseif swMarkAlign == "Outer" then
						distFromOuter = bundleHalf + 0.35 + swMarkOffset
					else
						distFromOuter = walkSpan * 0.5 - swMarkOffset
					end
					distFromOuter = math.clamp(distFromOuter, bundleHalf, math.max(bundleHalf, walkSpan - bundleHalf))
					local dir = (outerB - outerA) / stripLen
					for kLine = 1, n do
						local off = (kLine - (n + 1) * 0.5) * pitch
						local shift = inUnit * (distFromOuter + off)
						local p0 = at(outerA + shift, hSideTop + MARK_Y_OFFSET)
						local p1 = at(outerB + shift, hSideTop + MARK_Y_OFFSET)
						if swMarkCfg.style == "Dashed" then
							local period = swMarkCfg.length + swMarkCfg.gap
							local pos = swMarkCfg.gap * 0.5
							local cnt = 0
							while pos < stripLen and cnt < 150 do
								local segEnd = math.min(pos + swMarkCfg.length, stripLen)
								if segEnd - pos >= 0.3 then
									local aP = p0 + dir * pos
									local bP = p0 + dir * segEnd
									local sp = createPart("SidewalkMarking", swMarkCfg.color, swMarkCfg.material, Vector3.new(segEnd - pos, MARK_THICKNESS, mw), CFrame.lookAt((aP + bP) * 0.5, bP) * CFrame.Angles(0, -math.pi / 2, 0))
									sp.CanCollide = false
									safeParent(sp)
								end
								pos += period
								cnt += 1
							end
						else
							local sp = createPart("SidewalkMarking", swMarkCfg.color, swMarkCfg.material, Vector3.new(stripLen, MARK_THICKNESS, mw), CFrame.lookAt((p0 + p1) * 0.5, p1) * CFrame.Angles(0, -math.pi / 2, 0))
							sp.CanCollide = false
							safeParent(sp)
						end
					end
				end
			end
		end

		-- Blend skirt: one sloped box hanging off an outer boundary edge,
		-- ramping down into the surrounding terrain. The intersection is flat
		-- and its boundary is concave everywhere, so plain (overlapping) boxes
		-- cover it fully with no gap wedges needed.
		local blendColor = attributes.BlendColor
		local blendMaterial = attributes.BlendMaterial
		local blendAngle = math.rad(attributes.BlendAngle or 30)
		local cosB, sinB = math.cos(blendAngle), math.sin(blendAngle)
		local blendTop = if sw > 0 then hSideTop else hRoadTop
		local function blendBox(a: Vector3, b: Vector3, outward: Vector3)
			local topA = at(a, blendTop)
			local topB = at(b, blendTop)
			local along = topB - topA
			local alongLen = along.Magnitude
			if alongLen < 0.05 then
				return
			end
			local alongU = along.Unit
			local downU = outward * cosB - Vector3.yAxis * sinB
			local normal = alongU:Cross(downU)
			if normal.Y < 0 then
				normal = -normal
			end
			local boxCenter = (topA + topB) / 2 + downU * (BLEND_LENGTH / 2) - normal * (BLEND_THICKNESS / 2)
			local part = createPart(
				"BlendFill",
				blendColor,
				blendMaterial,
				Vector3.new(alongLen, BLEND_THICKNESS, BLEND_LENGTH),
				CFrame.fromMatrix(boxCenter, alongU, normal)
			)
			safeParent(part)
		end

		-- Corner of the central parallelogram on side sZ of road Z (outer sidewalk edge
		-- x = sZ*wZ/2) and side sX of road X (outer sidewalk edge p.nX = sX*wX/2)
		local rWZ = math.max(wZ - 2 * sw, 0.2)
		local rWX = math.max(wX - 2 * sw, 0.2)
		local function cornerPoint(sZ, sX): Vector3
			local x = sZ * wZ / 2
			local z = (sX * wX / 2 - x * cosA) / -sinA
			return Vector3.new(x, 0, z)
		end
		-- Titik sudut pertemuan tepi ASPAL murni (tepat di bibir kanstin, tanpa menembus trotoar)
		-- sehingga 0% tumpang tindih / 0% Z-fighting antara aspal, kanstin, dan trotoar.
		local function roadCornerPoint(sZ, sX): Vector3
			local x = sZ * rWZ / 2
			local z = (sX * rWX / 2 - x * cosA) / -sinA
			return Vector3.new(x, 0, z)
		end

		-- Central overlap parallelogram (aspal murni di dalam bibir kanstin)
		roadQuad(roadCornerPoint(1, 1), roadCornerPoint(1, -1), roadCornerPoint(-1, -1), roadCornerPoint(-1, 1))

		-- Road Z stubs: from the z = s*halfZ face to road X's near asphalt edge
		for _, s in { -1, 1 } do
			local cPos = roadCornerPoint(1, -s)
			local cNeg = roadCornerPoint(-1, -s)
			-- Cegah stub terlipat balik jika model Intersection lama belum diperbesar pada sudut lancip
			if s > 0 then
				cPos = Vector3.new(cPos.X, 0, math.min(cPos.Z, halfZ))
				cNeg = Vector3.new(cNeg.X, 0, math.min(cNeg.Z, halfZ))
			else
				cPos = Vector3.new(cPos.X, 0, math.max(cPos.Z, -halfZ))
				cNeg = Vector3.new(cNeg.X, 0, math.max(cNeg.Z, -halfZ))
			end
			roadQuad(
				Vector3.new(-rWZ / 2, 0, s * halfZ),
				Vector3.new(rWZ / 2, 0, s * halfZ),
				cPos,
				cNeg
			)
		end
		-- Road X stubs: from the x = t*halfX face to road Z's near asphalt edge
		-- (Squared ends: perpendicular to the road at halfX along it, the
		-- length it would have at 90 degrees, so straight segments join flush)
		for _, t in { -1, 1 } do
			if not throughRoad and t == -1 then
				continue
			end
			local endCentre = uX * (t * halfX)
			local cNeg = roadCornerPoint(t, -1)
			local cPos = roadCornerPoint(t, 1)
			-- Cegah stub X terlipat balik pada model lama bersudut lancip
			local dNeg = cNeg:Dot(uX) * t
			if dNeg > halfX then
				cNeg = cNeg - uX * (t * (dNeg - halfX))
			end
			local dPos = cPos:Dot(uX) * t
			if dPos > halfX then
				cPos = cPos - uX * (t * (dPos - halfX))
			end
			roadQuad(
				endCentre + nX * (rWX / 2),
				endCentre - nX * (rWX / 2),
				cNeg,
				cPos
			)
		end

		-- Corner fillets: at each corner the two roads' outer edges meet; join them
		-- with an arc tangent to both, sized to the space available in the box.
		-- Aspal corner flare berhenti tepat di bibir kanstin (rCurb = r + sw), sementara
		-- kanstin [walkOutR, rCurb] dan trotoar [r, walkOutR] berbagi vertex busur yang sama
		-- persis agar 0% Z-fighting, 0% celah sisi, dan 0% irisan tipis belang di ujung.
		local function rotY(v: Vector3, a: number): Vector3
			local c, s = math.cos(a), math.sin(a)
			return Vector3.new(v.X * c + v.Z * s, 0, -v.X * s + v.Z * c)
		end
		local cornerData = {}
		for _, sZ in { -1, 1 } do
			for _, sX in { -1, 1 } do
				if not throughRoad and sZ == -1 then
					-- T junction: no corners on the far side of the crossbar
					continue
				end
				local Pin = cornerPoint(sZ, sX)
				local roadPin = roadCornerPoint(sZ, sX)
				local eZdir = Vector3.new(0, 0, -sX)
				local eXdir = uX * sZ
				-- Distances along the outer edges to the open end planes
				local dzAvail = (-sX * halfZ - Pin.Z) / -sX
				local dxAvail = halfX - sZ * Pin:Dot(uX)
				local availMin = math.min(dzAvail, dxAvail)
				-- Hentikan lengkung sudut sebelum zona lurus zebra cross agar kedua trotoar
				-- di tiap lengan sudah sejajar lurus sebelum garis zebra cross dimulai.
				local dzEff = dzAvail - cwStubReserve
				local dxEff = dxAvail - cwStubReserve
				local d = math.min(dzEff, dxEff)
				if cwStubReserve > 0 and availMin > 0.6 then
					-- Pertahankan mini-fillet >= 0.6 stud pada kotak sempit agar sudut trotoar
					-- tetap menyatu rapi tanpa celah.
					d = math.min(math.max(d, 0.6), availMin)
				end
				if d > 0.5 then
					local theta = math.acos(math.clamp(eZdir:Dot(eXdir), -1, 1))
					local r = d * math.tan(theta / 2)
					local bis = (eZdir + eXdir).Unit
					local center = Pin + bis * (d / math.cos(theta / 2))
					local T1 = Pin + eZdir * d
					local T2 = Pin + eXdir * d
					local v1 = T1 - center
					local v2 = T2 - center
					local sweep = math.atan2(v2.X, v2.Z) - math.atan2(v1.X, v1.Z)
					if sweep > math.pi then
						sweep -= 2 * math.pi
					elseif sweep < -math.pi then
						sweep += 2 * math.pi
					end
					local rCurb = r + sw
					local walkOutR = r + sw - effCurbW
					local walkSpanCorner = sw - effCurbW

					-- Bangun satu daftar sudut terpadu untuk aspal flare, kanstin, dan trotoar
					-- agar vertex tepi 100% cocok dan belang kanstin terbagi rata tanpa sisa tipis.
					local rOuterCheck = rCurb + edgeInsetEff
					local arcDirs: { Vector3 } = {}
					local arcColors: { Color3 } = {}
					local arcCount: number
					if hasCurb and curbStyle == "Striped" then
						local rCurbMid = r + sw - effCurbW * 0.5
						local totalCurbArc = math.abs(sweep) * rCurbMid
						local stripeCount = math.max(1, math.min(180, math.round(totalCurbArc / curbStripeLength)))
						local stripeAng = sweep / stripeCount
						local subPerStripe = arcStepsFor(stripeAng, rOuterCheck, maxAngle, 1)
						arcCount = stripeCount * subPerStripe
						for i = 0, arcCount do
							arcDirs[i + 1] = rotY(v1, sweep * i / arcCount) / r
						end
						for i = 1, arcCount do
							local stripeIdx = math.floor((i - 1) / subPerStripe)
							arcColors[i] = if (stripeIdx % 2 == 0) then curbColor1 else curbColor2
						end
					else
						arcCount = arcStepsFor(sweep, rOuterCheck, maxAngle, 2)
						for i = 0, arcCount do
							arcDirs[i + 1] = rotY(v1, sweep * i / arcCount) / r
						end
						for i = 1, arcCount do
							arcColors[i] = curbColor1
						end
					end

					-- Daftar sudut halus untuk marka (pakai batas sagitta 0.04 stud pada rOuterCheck
					-- agar garis Edge & Trotoar Marker di sudut tumpul r besar tidak memotong kanstin!)
					local steps = arcStepsFor(sweep, rOuterCheck, maxAngle, 2)
					local dirs = {}
					for i = 0, steps do
						dirs[i + 1] = rotY(v1, sweep * i / steps) / r
					end

					-- Drivable asphalt flare: berhenti tepat di bibir kanstin (rCurb), 0% overlap trotoar!
					for i = 1, arcCount do
						tri(
							at(roadPin, hRoadTop),
							at(center + arcDirs[i] * rCurb, hRoadTop),
							at(center + arcDirs[i + 1] * rCurb, hRoadTop),
							roadColor, roadMaterial, roadMaterialVariant, roadThickness
						)
					end

					-- Sidewalk band + Kanstin berbagi vertex arcDirs yang sama persis (0% celah/step!)
					for i = 1, arcCount do
						local inA = center + arcDirs[i] * r
						local inB = center + arcDirs[i + 1] * r
						local walkA = center + arcDirs[i] * walkOutR
						local walkB = center + arcDirs[i + 1] * walkOutR
						local outA = center + arcDirs[i] * rCurb
						local outB = center + arcDirs[i + 1] * rCurb
						if not hasCurb then
							walkQuad(inA, outA, outB, inB)
						else
							if walkSpanCorner > 0.02 then
								walkQuad(inA, walkA, walkB, inB)
							end
							quad(
								at(walkA, hSideTop),
								at(outA, hSideTop),
								at(outB, hSideTop),
								at(walkB, hSideTop),
								arcColors[i], curbMaterial, "", roadThickness + curbHeight
							)
						end
					end

					-- Nat Beton Melintang (Tile Joints) di sepanjang lengkung sudut persimpangan
					if swJointsEnabled and walkSpanCorner > 0.25 then
						local rWalkMid = r + walkSpanCorner * 0.5
						local totalWalkArc = math.abs(sweep) * rWalkMid
						if totalWalkArc > swJointSpacing then
							local jointColor = sidewalkColor:Lerp(Color3.fromRGB(22, 24, 28), 0.42)
							local kMax = math.min(80, math.floor((totalWalkArc - 0.5) / swJointSpacing))
							for k = 1, kMax do
								local frac = (k * swJointSpacing) / totalWalkArc
								local dU = rotY(v1, sweep * frac) / r
								local pOut = at(center + dU * r, hSideTop + JOINT_Y_OFFSET)
								local pIn = at(center + dU * (r + walkSpanCorner), hSideTop + JOINT_Y_OFFSET)
								local jp = createPart(
									"SidewalkJoint",
									jointColor,
									Enum.Material.SmoothPlastic,
									Vector3.new(walkSpanCorner, JOINT_THICKNESS, 0.14),
									CFrame.lookAt((pOut + pIn) * 0.5, pIn) * CFrame.Angles(0, -math.pi / 2, 0)
								)
								jp.CanCollide = false
								safeParent(jp)
							end
						end
					end

					-- Trotoar Marker (Guiding Block / Bike Line / Neon) melengkung menyambung penuh di sudut persimpangan
					if swMarkCfg.style ~= "Off" and walkSpanCorner > 0.25 then
						local n = swMarkCfg.lines
						local mw = math.min(swMarkCfg.width, walkSpanCorner * 0.8)
						local pitch = mw + math.max(mw * 0.75, 0.3)
						local bundleHalf = ((n - 1) * pitch + mw) * 0.5
						local distFromOuter: number
						if swMarkAlign == "Inner" then
							distFromOuter = walkSpanCorner - bundleHalf - 0.35 - swMarkOffset
						elseif swMarkAlign == "Outer" then
							distFromOuter = bundleHalf + 0.35 + swMarkOffset
						else
							distFromOuter = walkSpanCorner * 0.5 - swMarkOffset
						end
						distFromOuter = math.clamp(distFromOuter, bundleHalf, math.max(bundleHalf, walkSpanCorner - bundleHalf))
						local miterExt = (mw / 2) * math.tan(math.abs(sweep) / (2 * steps))

						for kLine = 1, n do
							local off = (kLine - (n + 1) * 0.5) * pitch
							local rLine = r + distFromOuter + off
							if swMarkCfg.style == "Dashed" then
								local totalLineArc = math.abs(sweep) * rLine
								local period = swMarkCfg.length + swMarkCfg.gap
								local pos = swMarkCfg.gap * 0.5
								local cnt = 0
								while pos < totalLineArc and cnt < 120 do
									local segEnd = math.min(pos + swMarkCfg.length, totalLineArc)
									if segEnd - pos >= 0.25 then
										local ang0 = sweep * (pos / totalLineArc)
										local ang1 = sweep * (segEnd / totalLineArc)
										local subN = arcStepsFor(ang1 - ang0, rLine, maxAngle, 1)
										for sub = 0, subN - 1 do
											local a0 = ang0 + (ang1 - ang0) * (sub / subN)
											local a1 = ang0 + (ang1 - ang0) * ((sub + 1) / subN)
											local p0 = at(center + (rotY(v1, a0) / r) * rLine, hSideTop + MARK_Y_OFFSET)
											local p1 = at(center + (rotY(v1, a1) / r) * rLine, hSideTop + MARK_Y_OFFSET)
											local segLen = (p1 - p0).Magnitude
											if segLen >= 0.1 then
												local pad = if sub > 0 then 0.03 else 0
												local padE = if sub < subN - 1 then 0.03 else 0
												local dirU = (p1 - p0) / segLen
												local q0 = p0 - dirU * pad
												local q1 = p1 + dirU * padE
												local sp = createPart("SidewalkMarking", swMarkCfg.color, swMarkCfg.material, Vector3.new((q1 - q0).Magnitude, MARK_THICKNESS, mw), CFrame.lookAt((q0 + q1) * 0.5, q1) * CFrame.Angles(0, -math.pi / 2, 0))
												sp.CanCollide = false
												safeParent(sp)
											end
										end
									end
									pos += period
									cnt += 1
								end
							else
								for i = 1, steps do
									local p0 = at(center + dirs[i] * rLine, hSideTop + MARK_Y_OFFSET)
									local p1 = at(center + dirs[i + 1] * rLine, hSideTop + MARK_Y_OFFSET)
									local segLen = (p1 - p0).Magnitude
									if segLen >= 0.1 then
										local dirU = (p1 - p0) / segLen
										-- Miter hanya pada sambungan dalam; jangan menonjol keluar di ujung terbuka (i==1 / i==steps)
										local padA = if i > 1 then miterExt else 0
										local padB = if i < steps then miterExt else 0
										local q0 = p0 - dirU * padA
										local q1 = p1 + dirU * padB
										local sp = createPart("SidewalkMarking", swMarkCfg.color, swMarkCfg.material, Vector3.new((q1 - q0).Magnitude, MARK_THICKNESS, mw), CFrame.lookAt((q0 + q1) * 0.5, q1) * CFrame.Angles(0, -math.pi / 2, 0))
										sp.CanCollide = false
										safeParent(sp)
									end
								end
							end
						end
					end

					-- Straight sidewalk strips from the arc ends to the open ends
					local t1NextOdd = hasCurb and curbStyle == "Striped" and (arcColors[1] == curbColor1)
					local t2NextOdd = hasCurb and curbStyle == "Striped" and (arcColors[arcCount] == curbColor1)
					if dzAvail - d > 1e-3 then
						local inward = nZ * (-sZ * sw)
						local endEdge = Pin + eZdir * dzAvail
						walkStripWithCurb(T1, endEdge, inward, t1NextOdd)
					end
					if dxAvail - d > 1e-3 then
						local inward = nX * (-sX * sw)
						local endEdge = Pin + eXdir * dxAvail
						walkStripWithCurb(T2, endEdge, inward, t2NextOdd)
					end
					if attributes.Blend then
						for i = 1, steps do
							local aPt = center + dirs[i] * r
							local bPt = center + dirs[i + 1] * r
							blendBox(aPt, bPt, -(dirs[i] + dirs[i + 1]).Unit)
						end
						if dzAvail - d > 1e-3 then
							blendBox(T1, Pin + eZdir * dzAvail, nZ * sZ)
						end
						if dxAvail - d > 1e-3 then
							blendBox(T2, Pin + eXdir * dxAvail, nX * sX)
						end
					end
					-- Simpan geometri lengkung untuk marka Edge (multi-line & dashed di sudut belokan)
					cornerData[sZ .. "," .. sX] = {
						center = center,
						v1 = v1,
						r = r,
						sweep = sweep,
						steps = steps,
						dirs = dirs,
						edgeExtend = (edgeCfg.width / 2) * math.tan(math.abs(sweep) / (2 * steps)),
						tZ = -sX * Pin.Z + d,
						tX = sZ * Pin:Dot(uX) + d,
					}
				end
			end
		end

		-- T junction: the far side of the crossbar has no corners; its
		-- sidewalk runs straight through from end to end instead
		if not throughRoad then
			local a = Vector3.new(-wZ / 2, 0, -halfZ)
			local b = Vector3.new(-wZ / 2, 0, halfZ)
			local inward = Vector3.new(sw, 0, 0)
			walkStripWithCurb(a, b, inward)
			if attributes.Blend then
				blendBox(a, b, -Vector3.xAxis)
			end
		end

		--[[
			Markings: each road's lane markings continue along its stubs and
			end staggered along the crossing road's near pavement edge, plus a
			stop bar across the approach lanes of each stub.
		]]
		if haveLaneMarkings then
			local markingCount = 0
			local function markingStrip(a: Vector3, b: Vector3, color, width, mat: Enum.Material?)
				local pa, pb = at(a, hRoadTop + MARK_Y_OFFSET), at(b, hRoadTop + MARK_Y_OFFSET)
				local len = (pb - pa).Magnitude
				if len < 0.3 then
					return
				end
				local part = createPart(
					"RoadMarking",
					color,
					mat or SAND,
					Vector3.new(len, MARK_THICKNESS, width),
					CFrame.lookAt((pa + pb) / 2, pb) * CFrame.Angles(0, -math.pi / 2, 0)
				)
				part.CanCollide = false
				if textureLaneMarkings then
					local texture = Instance.new("Texture")
					texture.Face = Enum.NormalId.Top
					texture.Color3 = color
					texture.ColorMap = "rbxassetid://127451784449848"
					texture.StudsPerTileU = 21.4
					texture.StudsPerTileV = width
					markingCount += 1
					texture.OffsetStudsU = (markingCount * 7.31) % 21.4
					texture.Parent = part
					part.Transparency = 1
				end
				safeParent(part)
			end

			local function markingStripDashed(a: Vector3, b: Vector3, color, width, mat: Enum.Material?, dLen: number, dGap: number)
				local total = (b - a).Magnitude
				if total < 0.3 then
					return
				end
				local dir = (b - a) / total
				local period = dLen + dGap
				local pos = dGap * 0.5
				local count = 0
				while pos < total and count < 200 do
					local segEnd = math.min(pos + dLen, total)
					if segEnd - pos >= 0.3 then
						markingStrip(a + dir * pos, a + dir * segEnd, color, width, mat)
					end
					pos += period
					count += 1
				end
			end

			-- Marka stub persimpangan mengikuti konfigurasi independen Center / Side / Edge
			local function buildMarkings(laneWidth, numLanes, w)
				local roadHalf = w / 2 - sw
				local markings = {}
				local function addBundle(baseLat: number, cfg, isEdge: boolean?)
					if cfg.style == "Off" then
						return
					end
					local n = cfg.lines
					local mw = cfg.width
					local pitch = mw + math.max(mw * 0.75, 0.35)
					for k = 1, n do
						local offset = (k - (n + 1) * 0.5) * pitch
						table.insert(markings, {
							lat = baseLat + offset,
							color = cfg.color,
							material = cfg.material,
							width = mw,
							isEdge = isEdge,
							isDotted = cfg.style == "Dashed",
							dashLength = cfg.length,
							dashGap = cfg.gap,
						})
					end
				end

				local edgeBase = math.max(0.1, roadHalf - math.min(edgeInsetEff, math.max(0, roadHalf - 0.1)))
				addBundle(-edgeBase, edgeCfg, true)
				addBundle(edgeBase, edgeCfg, true)
				-- Center hanya pada jumlah jalur genap atau 1 jalur; ganjil >= 3 punya lajur tengah utuh di lat = 0
				if numLanes == 1 or (numLanes % 2 == 0) then
					addBundle(0, centerCfg, false)
				end
				if numLanes >= 3 then
					if numLanes % 2 == 0 then
						for i = 1, numLanes / 2 - 1 do
							addBundle(-i * laneWidth, sideCfg, false)
							addBundle(i * laneWidth, sideCfg, false)
						end
					else
						local halfLaneWidth = laneWidth / 2
						for i = 1, (numLanes - 1) / 2 do
							local lat = halfLaneWidth + (i - 1) * laneWidth
							addBundle(-lat, sideCfg, false)
							addBundle(lat, sideCfg, false)
						end
					end
				end
				return markings
			end

			-- Lengkung marka tepi (Edge) di sudut belokan persimpangan: mendukung multi-line (1..10) & Solid/Dashed
			if edgeCfg.style ~= "Off" then
				local eN = edgeCfg.lines
				local eW = edgeCfg.width
				local ePitch = eW + math.max(eW * 0.75, 0.35)
				for _, data in cornerData do
					for kLine = 1, eN do
						local lineOff = (kLine - (eN + 1) * 0.5) * ePitch
						local rEdge = data.r + sw + edgeInsetEff + lineOff
						if edgeCfg.style == "Dashed" then
							local totalArc = math.abs(data.sweep) * rEdge
							local period = edgeCfg.length + edgeCfg.gap
							local pos = edgeCfg.gap * 0.5
							local cnt = 0
							while pos < totalArc and cnt < 120 do
								local segEnd = math.min(pos + edgeCfg.length, totalArc)
								if segEnd - pos >= 0.25 then
									local ang0 = data.sweep * (pos / totalArc)
									local ang1 = data.sweep * (segEnd / totalArc)
									local subN = arcStepsFor(ang1 - ang0, rEdge, maxAngle, 1)
									for sub = 0, subN - 1 do
										local a0 = ang0 + (ang1 - ang0) * (sub / subN)
										local a1 = ang0 + (ang1 - ang0) * ((sub + 1) / subN)
										local p0 = data.center + (rotY(data.v1, a0) / data.r) * rEdge
										local p1 = data.center + (rotY(data.v1, a1) / data.r) * rEdge
										markingStrip(p0, p1, edgeCfg.color, eW, edgeCfg.material)
									end
								end
								pos += period
								cnt += 1
							end
						else
							for i = 1, data.steps do
								local p0 = data.center + data.dirs[i] * rEdge
								local p1 = data.center + data.dirs[i + 1] * rEdge
								local dir = (p1 - p0).Unit
								-- Jangan memperpanjang ujung pertama & terakhir agar garis Edge tidak keluar dari kotak persimpangan
								local padA = if i > 1 then data.edgeExtend else 0
								local padB = if i < data.steps then data.edgeExtend else 0
								markingStrip(
									p0 - dir * padA,
									p1 + dir * padB,
									edgeCfg.color,
									eW,
									edgeCfg.material
								)
							end
						end
					end
				end
			end

			local function drawStubMarkings(u, n, w, laneWidth, numLanes, othN, othW, faceDistFn, edgeCutFn, stubs, skipEdgeLatSide)
				local markings = buildMarkings(laneWidth, numLanes, w)
				local roadHalf = math.max(0.2, w / 2 - sw)
				local edgeLine = math.max(0.1, roadHalf - math.min(edgeInsetEff, math.max(0, roadHalf - 0.1)))
				-- Bentang zebra cross & garis henti menyesuaikan tepi trotoar (atau sisi dalam marka Edge bila aktif)
				local span = roadHalf - math.min(1.5, roadHalf * 0.16)
				if edgeCfg.style ~= "Off" then
					local insideEdge = edgeLine - edgeBundleHalf - 0.7
					if insideEdge > roadHalf * 0.35 then
						span = math.min(span, insideEdge)
					end
				end
				span = math.max(0.4, span)
				for _, s in stubs do
					local dir = u * s
					local dDotOth = dir:Dot(othN)
					local othSide = math.sign(dDotOth)
					local function tInnerAt(lat)
						return (othSide * othW / 2 - (n * lat):Dot(othN)) / dDotOth
					end
					local tCutMin = math.max(tInnerAt(-edgeLine), tInnerAt(edgeLine)) + MARK_SETBACK
					local tEdgePos = edgeCutFn(s, 1)
					local tEdgeNeg = edgeCutFn(s, -1)
					-- Titik terjauh tempat lengkung kedua sudut stub sudah selesai dan trotoar lurus berhadapan
					local tCornerMax = math.max(tCutMin, tEdgePos or 0, tEdgeNeg or 0)
					local tEnd = faceDistFn(0, s)

					local tBar: number
					local walkNear: number? = nil
					local walkFar: number? = nil
					if crossingWidth > 0 then
						local endMargin = CW_END_MARGIN
						local cornerGap = CW_CORNER_GAP
						local effStopGap = cwStopGap
						local avail = math.max(0, tEnd - tCornerMax)
						local needed = cornerGap + crossingWidth + (if cwStopMode ~= "Off" then (effStopGap + cwStopW) else 0) + endMargin
						if avail < needed then
							-- Fallback lembut pada kotak persimpangan lama yang sempit agar zebra cross tetap di dalam kotak
							local deficit = needed - avail
							local trimEnd = math.min(deficit, math.max(0, endMargin - 0.4))
							endMargin -= trimEnd
							deficit -= trimEnd
							local trimCorner = math.min(deficit, math.max(0, cornerGap - 0.4))
							cornerGap -= trimCorner
							deficit -= trimCorner
							if cwStopMode ~= "Off" and deficit > 0 then
								local trimGap = math.min(deficit, math.max(0, effStopGap - 1.2))
								effStopGap -= trimGap
							end
						end
						if cwStopMode ~= "Off" then
							tBar = tEnd - endMargin - cwStopW * 0.5
							walkFar = tBar - cwStopW * 0.5 - effStopGap
						else
							walkFar = tEnd - endMargin
							tBar = walkFar
						end
						walkNear = (walkFar :: number) - crossingWidth
						local minAllowedNear = math.min(
							tCornerMax + cornerGap,
							tEnd - endMargin - crossingWidth - (if cwStopMode ~= "Off" then (effStopGap + cwStopW) else 0)
						)
						if (walkNear :: number) < minAllowedNear then
							walkNear = minAllowedNear
							walkFar = (walkNear :: number) + crossingWidth
							if cwStopMode ~= "Off" then
								tBar = (walkFar :: number) + effStopGap + cwStopW * 0.5
							else
								tBar = walkFar :: number
							end
						end
					else
						tBar = math.max(tEnd - STOP_LINE_END_DISTANCE, tCutMin + cwStopW / 2)
					end

					-- Tentukan arah lajur yang terkena garis henti separuh jalan (Left LHD / Right RHD)
					local stopLatSign = 0
					if cwStopMode == "Left" or cwStopMode == "Right" then
						local inbound = -dir
						local rightDir = Vector3.new(-inbound.Z, 0, inbound.X)
						local rhdSign = math.sign(rightDir:Dot(n))
						stopLatSign = if cwStopMode == "Left" then -rhdSign else rhdSign
					end
					local tMarksAfterBar = tBar + cwStopW / 2 + 1
					local tMarksAfterWalk = if walkFar then (walkFar + 1) else tCutMin

					for _, marking in markings do
						if skipEdgeLatSide and marking.isEdge and math.sign(marking.lat) == skipEdgeLatSide then
							continue
						end
						local base = n * marking.lat
						local tFace = faceDistFn(marking.lat, s)
						if marking.isEdge then
							local tEdge = edgeCutFn(s, math.sign(marking.lat)) or tMarksAfterBar
							if tFace > tEdge then
								if marking.isDotted then
									markingStripDashed(base + dir * tEdge, base + dir * tFace, marking.color, marking.width, marking.material, marking.dashLength, marking.dashGap)
								else
									markingStrip(base + dir * tEdge, base + dir * tFace, marking.color, marking.width, marking.material)
								end
							end
						else
							-- Pada Stop Line separuh jalan (Left/Right), marka Center & lajur keluar tetap
							-- menerus rapi sampai zebra cross (tidak terpotong oleh garis henti lajur masuk).
							local tStart = tMarksAfterBar
							if cwStopMode == "Off" then
								tStart = tMarksAfterWalk
							elseif stopLatSign ~= 0 then
								local isCenterLine = math.abs(marking.lat) <= centerBundleHalf + 0.25
								if isCenterLine or math.sign(marking.lat) ~= stopLatSign then
									tStart = tMarksAfterWalk
								end
							end
							if tFace > tStart then
								if marking.isDotted then
									markingStripDashed(base + dir * tStart, base + dir * tFace, marking.color, marking.width, marking.material, marking.dashLength, marking.dashGap)
								else
									markingStrip(base + dir * tStart, base + dir * tFace, marking.color, marking.width, marking.material)
								end
							end
						end
					end
					-- Stop bar (Off / Full / Left LHD / Right RHD)
					if cwStopMode ~= "Off" then
						if cwStopMode == "Full" then
							markingStrip(n * -span + dir * tBar, n * span + dir * tBar, cwColor, cwStopW, cwMaterial)
						else
							local innerClear = math.min(centerBundleHalf + 0.65, span * 0.4)
							local latA = stopLatSign * innerClear
							local latB = stopLatSign * span
							markingStrip(n * latA + dir * tBar, n * latB + dir * tBar, cwColor, cwStopW, cwMaterial)
						end
					end
					if crossingWidth > 0 and walkNear and walkFar then
						local periodCW = cwStripeW + cwStripeGap
						local usable = span * 2
						local count = math.max(1, math.floor((usable + cwStripeGap) / periodCW))
						local totalSpan = count * cwStripeW + (count - 1) * cwStripeGap
						local startLat = -totalSpan * 0.5 + cwStripeW * 0.5
						for k = 0, count - 1 do
							local lat = startLat + k * periodCW
							markingStrip(n * lat + dir * walkNear, n * lat + dir * walkFar, cwColor, cwStripeW, cwMaterial)
						end
					end
				end
			end

			drawStubMarkings(uZ, nZ, wZ, attributes.LaneWidthZ, attributes.LaneCountZ, nX, wX, function(lat, s)
				return halfZ
			end, function(s, latSide)
				local data = cornerData[latSide .. "," .. -s]
				return if data then data.tZ else nil
			end, { -1, 1 }, if throughRoad then nil else -1)
			if not throughRoad and edgeCfg.style ~= "Off" then
				local farEdge = nZ * -(math.max(0.1, wZ / 2 - sw - edgeInsetEff))
				if edgeCfg.style == "Dashed" then
					markingStripDashed(farEdge + uZ * -halfZ, farEdge + uZ * halfZ, edgeCfg.color, edgeCfg.width, edgeCfg.material, edgeCfg.length, edgeCfg.gap)
				else
					markingStrip(farEdge + uZ * -halfZ, farEdge + uZ * halfZ, edgeCfg.color, edgeCfg.width, edgeCfg.material)
				end
			end
			-- Squared ends: every road X marking runs to the same end plane
			drawStubMarkings(uX, nX, wX, attributes.LaneWidthX, attributes.LaneCountX, nZ, wZ, function(lat, s)
				return halfX
			end, function(s, latSide)
				local data = cornerData[s .. "," .. latSide]
				return if data then data.tX else nil
			end, if throughRoad then { -1, 1 } else { 1 })
		end

		-- Snapping helpers: box-aligned cubes marking the corners of each open
		-- end — blue for the Z road's ends, red for the X road's ends
		if attributes.AdjustShowSnappingHelper then
			-- Cubes stay box aligned like every generator's snapping helpers.
			-- The angled X ends position theirs about the slanted end's centre
			-- with world-aligned offsets, so they meet the markers of a world
			-- aligned road segment (angled via its end Dir adjust) exactly like
			-- a straight-to-straight joint.
			local function helperCube(color, p)
				local cube = createPart(
					"SnappingHelper",
					color,
					Enum.Material.SmoothPlastic,
					Vector3.new(4, 4, 4),
					CFrame.new(p.X, bottom + 2, p.Z)
				)
				cube.CanCollide = false
				safeParent(cube)
			end
			local blue = Color3.fromRGB(0, 100, 255)
			local red = Color3.fromRGB(255, 40, 40)
			for _, s in { -1, 1 } do
				helperCube(blue, Vector3.new(-wZ / 2, 0, s * (halfZ - 2)))
				helperCube(blue, Vector3.new(wZ / 2, 0, s * (halfZ - 2)))
				if throughRoad or s == 1 then
					local endCentre = uX * (s * halfX)
					helperCube(red, Vector3.new(endCentre.X - s * 2, 0, endCentre.Z - wX / 2))
					helperCube(red, Vector3.new(endCentre.X - s * 2, 0, endCentre.Z + wX / 2))
				end
			end
		end
	end,
}

return Generator
