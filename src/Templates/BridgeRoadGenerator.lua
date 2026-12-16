--!optimize 2
--!native
-- Generator prosedural BridgeRoad untuk Roader v1.0.0:
-- Dek jalan 100% datar & lurus (tidak pernah miring), dasar jalan menempel di Node (Y = 0),
-- mendukung penuh 3 zona marka, trotoar + kanstin + nat, pagar jembatan, 4 gaya struktur atas
-- (Girder / Truss / Arch / CableStayed), serta pilar bawah (Columns / Pier / None) dengan
-- dukungan tinggi per-pilar hasil tombol "Snap Pillars to Ground".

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
	LaneCount = 2,
	SidewalkWidth = 6,
	RoadThickness = 2,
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
	-- Atribut khusus jembatan (BridgeRoad)
	BridgeStyle = "Girder",
	BridgeStructureHeight = 26,
	BridgeStructureColor = Color3.fromRGB(200, 205, 212),
	BridgeStructureMaterial = Enum.Material.Metal,
	BridgeRailing = "Barrier",
	BridgePillarStyle = "Pier",
	BridgePillarShape = "Round",
	BridgePillarCount = 2,
	BridgePillarWidth = 4.5,
	BridgePillarSpacing = 48,
	BridgePillarHeight = 30,
	BridgePillarHeights = "",
	BridgePillarColor = Color3.fromRGB(156, 163, 175),
	BridgePillarMaterial = Enum.Material.Concrete,
	-- Marka & tampilan permukaan (konsisten dengan StraightRoadGenerator)
	TextureLaneMarkings = false,
	HaveLaneMarkings = true,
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
	-- Konfigurasi Zebra Cross / Crosswalk di atas dek jembatan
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
	-- Kanstin / Curb & Trotoar Marker + Nat Beton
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
	RoadMaterial = Enum.Material.Concrete,
	SidewalkMaterial = Enum.Material.Concrete,
	CenterlineColor = Color3.fromRGB(244, 205, 47),
	LaneMarkingColor = Color3.fromRGB(163, 161, 165),
	RoadColor = Color3.fromRGB(128, 128, 136),
	SidewalkColor = Color3.fromRGB(163, 162, 165),
}

local SMOOTH = Enum.SurfaceType.Smooth
local SAND = Enum.Material.Sand
local MARK_THICKNESS = 0.05
-- Pusat marka tepat di setengah tebal (+0.025) agar sisi bawah persis 0.000 di atas aspal (0 melayang, 0 overlap)
local MARK_Y_OFFSET = MARK_THICKNESS * 0.5
local JOINT_THICKNESS = 0.02
local JOINT_Y_OFFSET = JOINT_THICKNESS * 0.5
local CENTER_OFFSET = 1
local EDGE_INSET = 2.6

local function createPart(name: string, color: Color3, material: Enum.Material, size: Vector3, cframe: CFrame): Part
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

-- Batang struktur (balok atau silinder) yang menghubungkan pA ke pB secara presisi di ruang 3D
local function emitBeam(
	container: Instance,
	name: string,
	pA: Vector3,
	pB: Vector3,
	thickX: number,
	thickY: number,
	color: Color3,
	material: Enum.Material,
	isCylinder: boolean?
)
	local diff = pB - pA
	local len = diff.Magnitude
	if len < 0.05 then
		return
	end
	local dir = diff / len
	local upRef = if math.abs(dir.Y) > 0.96 then Vector3.zAxis else Vector3.yAxis
	local cf = CFrame.lookAt((pA + pB) * 0.5, pB, upRef)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	p.Name = name
	p.Color = color
	p.Material = material
	if isCylinder then
		p.Shape = Enum.PartType.Cylinder
		-- Sumbu panjang Cylinder Roblox ada di sumbu X lokal; putar +90° terhadap Y agar sejajar LookVector (-Z)
		p.Size = Vector3.new(len, thickY, thickX)
		p.CFrame = cf * CFrame.Angles(0, math.pi * 0.5, 0)
	else
		p.Size = Vector3.new(thickX, thickY, len)
		p.CFrame = cf
	end
	p.Parent = container
end

-- Formula identik dengan RoadMath.bridgePillarLocalZs agar posisi pilar & raycast Snap Pillars cocok 1-ke-1
local function computePillarLocalZs(length: number, spacing: number): { number }
	local effSpacing = math.clamp(spacing, 16, 200)
	local endMargin = math.min(12, length * 0.2)
	local usable = length - 2 * endMargin
	if usable < 4 then
		return { 0 }
	end
	local count = math.max(1, math.floor(usable / effSpacing) + 1)
	if count == 1 then
		return { 0 }
	end
	local zs = {}
	local spanStart = -usable * 0.5
	local step = usable / (count - 1)
	for i = 0, count - 1 do
		table.insert(zs, spanStart + step * i)
	end
	return zs
end

local function parsePillarHeights(raw: any): { number }
	local out = {}
	if type(raw) ~= "string" or raw == "" then
		return out
	end
	for token in string.gmatch(raw, "[^,]+") do
		local n = tonumber(token)
		if n and n == n then
			table.insert(out, math.clamp(n, 2, 300))
		end
	end
	return out
end

local Generator: GeneratorModuleDefinition<typeof(defaultAttributes)> = {
	Attributes = defaultAttributes,
	OnGenerate = function(parameters: GenerationFunctionParams<typeof(defaultAttributes)>, targetContainer: GeneratedFolder)
		local attributes = parameters.Attributes
		local size = parameters.Size

		local function resolveMaterial(val: any, fallback: Enum.Material): Enum.Material
			if typeof(val) == "EnumItem" and (val :: EnumItem).EnumType == Enum.Material then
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
		local function resolveColor(val: any, fallback: Color3): Color3
			if typeof(val) == "Color3" then
				return val :: Color3
			end
			return fallback
		end

		local laneCount = math.max(if type(attributes.LaneCount) == "number" then math.round(attributes.LaneCount) else 2, 1)
		local laneWidth = math.max(if type(attributes.LaneWidth) == "number" then attributes.LaneWidth else 16, 4)
		local sidewalkWidth = math.max(if type(attributes.SidewalkWidth) == "number" then attributes.SidewalkWidth else 0, 0)
		local roadThickness = math.clamp(if type(attributes.RoadThickness) == "number" then attributes.RoadThickness else 2, 0.2, 120)
		local curbHeight = math.clamp(if type(attributes.SidewalkHeight) == "number" then attributes.SidewalkHeight else 0.6, 0, 8)
		local sidewalkSide = if type(attributes.SidewalkSide) == "string" then attributes.SidewalkSide else "Both"
		local guardrail = if type(attributes.Guardrail) == "string" then attributes.Guardrail else "None"
		local autoProps = if type(attributes.AutoProps) == "string" then attributes.AutoProps else "None"
		local propSide = if type(attributes.PropSide) == "string" then attributes.PropSide else "Both"
		local propSpacing = math.clamp(if type(attributes.PropSpacing) == "number" then attributes.PropSpacing else 40, 12, 200)

		local roadColor = resolveColor(attributes.RoadColor, Color3.fromRGB(128, 128, 136))
		local roadMaterial = resolveMaterial(attributes.RoadMaterial, Enum.Material.Concrete)
		local sidewalkColor = resolveColor(attributes.SidewalkColor, Color3.fromRGB(163, 162, 165))
		local sidewalkMaterial = resolveMaterial(attributes.SidewalkMaterial, Enum.Material.Concrete)

		-- Konfigurasi jembatan
		local bridgeStyle = if type(attributes.BridgeStyle) == "string" then attributes.BridgeStyle else "Girder"
		local bridgeStructH = math.clamp(if type(attributes.BridgeStructureHeight) == "number" then attributes.BridgeStructureHeight else 26, 8, 180)
		local bridgeStructColor = resolveColor(attributes.BridgeStructureColor, Color3.fromRGB(200, 205, 212))
		local bridgeStructMat = resolveMaterial(attributes.BridgeStructureMaterial, Enum.Material.Metal)
		local bridgeRailing = if type(attributes.BridgeRailing) == "string" then attributes.BridgeRailing else "Barrier"
		local rawPillarStyle = if type(attributes.BridgePillarStyle) == "string" then attributes.BridgePillarStyle else "Pier"
		-- Kompatibilitas versi sebelumnya: "Columns" -> "Pier", "SlabPile" -> "Arch"
		local pillarStyle = if rawPillarStyle == "Columns"
			then "Pier"
			elseif rawPillarStyle == "SlabPile" then "Arch"
			else rawPillarStyle
		local pillarShape = if type(attributes.BridgePillarShape) == "string" then attributes.BridgePillarShape else "Round"
		local pillarCount = math.clamp(if type(attributes.BridgePillarCount) == "number" then math.round(attributes.BridgePillarCount) else 2, 1, 6)
		local pillarWidth = math.clamp(if type(attributes.BridgePillarWidth) == "number" then attributes.BridgePillarWidth else 4.5, 1.5, 30)
		local pillarSpacing = math.clamp(if type(attributes.BridgePillarSpacing) == "number" then attributes.BridgePillarSpacing else 48, 16, 200)
		local pillarHeight = math.clamp(if type(attributes.BridgePillarHeight) == "number" then attributes.BridgePillarHeight else 30, 2, 300)
		local customPillarHeights = parsePillarHeights(attributes.BridgePillarHeights)
		local pillarColor = resolveColor(attributes.BridgePillarColor, Color3.fromRGB(156, 163, 175))
		local pillarMat = resolveMaterial(attributes.BridgePillarMaterial, Enum.Material.Concrete)

		-- Konfigurasi Highway (Center Median & Hard Shoulder): wajib sinkron dengan RoadMath.getHighwayExtraWidth
		local medianStyle = if type(attributes.MedianStyle) == "string" then attributes.MedianStyle else "Off"
		local rawMedianW = math.clamp(if type(attributes.MedianWidth) == "number" then attributes.MedianWidth else 6, 2, 24)
		local effMedianW = if medianStyle ~= "Off" and laneCount >= 2 then rawMedianW else 0
		local medHalf = effMedianW * 0.5
		local medianProps = if type(attributes.MedianProps) == "string" then attributes.MedianProps else "Off"
		local medianPropSpacing = math.clamp(if type(attributes.MedianPropSpacing) == "number" then attributes.MedianPropSpacing else 72, 20, 200)
		local effShoulderW = math.clamp(if type(attributes.ShoulderWidth) == "number" then attributes.ShoulderWidth else 0, 0, 24)
		local shoulderColor = resolveColor(attributes.ShoulderColor, roadColor:Lerp(Color3.fromRGB(115, 120, 128), 0.22))
		local medianColor = resolveColor(
			attributes.MedianColor,
			if medianStyle == "Island" then Color3.fromRGB(76, 110, 56) else Color3.fromRGB(168, 172, 178)
		)
		local medianMaterial = resolveMaterial(
			attributes.MedianMaterial,
			if medianStyle == "Island" then Enum.Material.Grass else Enum.Material.Concrete
		)

		-- Dimensi dek jembatan (selalu lurus & datar, dasar di bottom = 0)
		local length = math.max(size.Z, 16)
		local halfZ = length * 0.5
		local width = laneCount * laneWidth + effMedianW + 2 * effShoulderW + 2 * sidewalkWidth
		local halfWidth = width * 0.5
		local roadHalfWidth = halfWidth - sidewalkWidth
		local bottom = -size.Y * 0.5 -- selalu 0 karena Size.Y = 0
		local hRoadTop = bottom + roadThickness
		local hSideTop = bottom + roadThickness + curbHeight
		local hasLeftSide = sidewalkWidth > 0 and (sidewalkSide == "Both" or sidewalkSide == "Left")
		local hasRightSide = sidewalkWidth > 0 and (sidewalkSide == "Both" or sidewalkSide == "Right")

		local function sideTopY(sgn: number): number
			local hasSide = (sgn < 0 and hasLeftSide) or (sgn > 0 and hasRightSide)
			return if hasSide then hSideTop else hRoadTop
		end

		------------------------------------------------------------------------
		-- 1. DEK ASPAL (+ BAHU JALAN) & TROTOAR + KANSTIN + NAT + MARKA TROTOAR
		------------------------------------------------------------------------
		if effShoulderW > 0.01 then
			local mainHalf = math.max(0.1, roadHalfWidth - effShoulderW)
			local mainDeck = createPart(
				"Fill",
				roadColor,
				roadMaterial,
				Vector3.new(mainHalf * 2, roadThickness, length),
				CFrame.new(0, bottom + roadThickness * 0.5, 0)
			)
			mainDeck.Parent = targetContainer
			for _, sgn in { -1, 1 } do
				local shPart = createPart(
					"Fill",
					shoulderColor,
					roadMaterial,
					Vector3.new(effShoulderW, roadThickness, length),
					CFrame.new(sgn * (mainHalf + effShoulderW * 0.5), bottom + roadThickness * 0.5, 0)
				)
				shPart.Parent = targetContainer
			end
		else
			local asphalt = createPart(
				"Fill",
				roadColor,
				roadMaterial,
				Vector3.new(roadHalfWidth * 2, roadThickness, length),
				CFrame.new(0, bottom + roadThickness * 0.5, 0)
			)
			asphalt.Parent = targetContainer
		end

		local curbStyle = if type(attributes.CurbStyle) == "string" then attributes.CurbStyle else "Off"
		local curbColor1 = resolveColor(attributes.CurbColor1, Color3.fromRGB(236, 236, 236))
		local curbColor2 = resolveColor(attributes.CurbColor2, Color3.fromRGB(34, 36, 42))
		local curbMaterial = resolveMaterial(attributes.CurbMaterial, Enum.Material.Concrete)
		local curbWidth = math.clamp(if type(attributes.CurbWidth) == "number" then attributes.CurbWidth else 0.9, 0.2, 6)
		local curbStripeLength = math.clamp(if type(attributes.CurbStripeLength) == "number" then attributes.CurbStripeLength else 4, 0.8, 40)

		if sidewalkWidth > 0 then
			local sideTotalThick = roadThickness + curbHeight
			local hasCurb = curbStyle ~= "Off"
			local effCurbW = if hasCurb then math.min(curbWidth, sidewalkWidth) else 0
			local walkInnerAbs = roadHalfWidth + effCurbW
			local walkSpanAbs = halfWidth - walkInnerAbs

			local swJointsEnabled = attributes.SidewalkJoints == true
			local swJointSpacing = math.clamp(if type(attributes.SidewalkJointSpacing) == "number" then attributes.SidewalkJointSpacing else 8, 2, 40)

			local swMarkStyle = if type(attributes.SidewalkMarkStyle) == "string" then attributes.SidewalkMarkStyle else "Off"
			local swMarkColor = resolveColor(attributes.SidewalkMarkColor, Color3.fromRGB(234, 185, 38))
			local swMarkMat = resolveMaterial(attributes.SidewalkMarkMaterial, Enum.Material.DiamondPlate)
			local swMarkLines = math.clamp(if type(attributes.SidewalkMarkLines) == "number" then math.round(attributes.SidewalkMarkLines) else 1, 1, 3)
			local swMarkWidth = math.clamp(if type(attributes.SidewalkMarkWidth) == "number" then attributes.SidewalkMarkWidth else 1.0, 0.15, 6)
			local swMarkLen = math.clamp(if type(attributes.SidewalkMarkLength) == "number" then attributes.SidewalkMarkLength else 6, 0.5, 60)
			local swMarkGap = math.clamp(if type(attributes.SidewalkMarkGap) == "number" then attributes.SidewalkMarkGap else 4, 0.5, 60)
			local swMarkAlign = if type(attributes.SidewalkMarkAlign) == "string" then attributes.SidewalkMarkAlign else "Center"
			local swMarkOffset = math.clamp(if type(attributes.SidewalkMarkOffset) == "number" then attributes.SidewalkMarkOffset else 0, -20, 20)

			for _, sgn in { -1, 1 } do
				local drawSide = (sgn < 0 and hasLeftSide) or (sgn > 0 and hasRightSide)
				if not drawSide then
					-- Sisi trotoar dimatikan: isi bahu setinggi aspal agar lebar bounding pas
					local shoulder = createPart(
						"Fill",
						roadColor,
						roadMaterial,
						Vector3.new(sidewalkWidth, roadThickness, length),
						CFrame.new(sgn * (roadHalfWidth + sidewalkWidth * 0.5), bottom + roadThickness * 0.5, 0)
					)
					shoulder.Parent = targetContainer
					continue
				end

				-- Badan trotoar (mundur selebar effCurbW agar 0% overlap dengan kanstin)
				if walkSpanAbs > 0.02 then
					local swCenterX = sgn * (walkInnerAbs + walkSpanAbs * 0.5)
					local sw = createPart(
						"Fill",
						sidewalkColor,
						sidewalkMaterial,
						Vector3.new(walkSpanAbs, sideTotalThick, length),
						CFrame.new(swCenterX, bottom + sideTotalThick * 0.5, 0)
					)
					sw.Parent = targetContainer
				end

				-- Kanstin / Curb (Solid atau Striped belang 2 warna)
				if hasCurb and effCurbW > 0.02 then
					local curbCenterX = sgn * (roadHalfWidth + effCurbW * 0.5)
					if curbStyle == "Striped" then
						local kMax = math.min(400, math.ceil(length / curbStripeLength))
						local blockLen = length / kMax
						for k = 0, kMax - 1 do
							local zMid = -halfZ + (k + 0.5) * blockLen
							local col = if (k % 2 == 0) then curbColor1 else curbColor2
							local cp = createPart(
								"Fill",
								col,
								curbMaterial,
								Vector3.new(effCurbW, sideTotalThick, blockLen),
								CFrame.new(curbCenterX, bottom + sideTotalThick * 0.5, zMid)
							)
							cp.Parent = targetContainer
							if k % 30 == 0 then
								parameters:Pause()
							end
						end
					else
						local cp = createPart(
							"Fill",
							curbColor1,
							curbMaterial,
							Vector3.new(effCurbW, sideTotalThick, length),
							CFrame.new(curbCenterX, bottom + sideTotalThick * 0.5, 0)
						)
						cp.Parent = targetContainer
					end
				end

				-- Nat beton melintang trotoar
				if swJointsEnabled and walkSpanAbs > 0.2 and length > swJointSpacing then
					local jointColor = sidewalkColor:Lerp(Color3.fromRGB(22, 24, 28), 0.42)
					local swCenterX = sgn * (walkInnerAbs + walkSpanAbs * 0.5)
					local kMax = math.min(300, math.floor((length - 0.5) / swJointSpacing))
					for k = 1, kMax do
						local zPos = -halfZ + k * swJointSpacing
						local jp = createPart(
							"SidewalkJoint",
							jointColor,
							Enum.Material.SmoothPlastic,
							Vector3.new(walkSpanAbs, JOINT_THICKNESS, 0.14),
							CFrame.new(swCenterX, hSideTop + JOINT_Y_OFFSET, zPos)
						)
						jp.CanCollide = false
						jp.Parent = targetContainer
						if k % 30 == 0 then
							parameters:Pause()
						end
					end
				end

				-- Marka trotoar (Guiding Block / Bike Lane)
				if swMarkStyle ~= "Off" and walkSpanAbs > 0.25 then
					local mw = math.min(swMarkWidth, walkSpanAbs * 0.8)
					local pitch = mw + math.max(mw * 0.75, 0.3)
					local bundleHalf = ((swMarkLines - 1) * pitch + mw) * 0.5
					local baseDist: number
					if swMarkAlign == "Inner" then
						baseDist = walkInnerAbs + bundleHalf + 0.35 + swMarkOffset
					elseif swMarkAlign == "Outer" then
						baseDist = halfWidth - bundleHalf - 0.35 - swMarkOffset
					else
						baseDist = (walkInnerAbs + halfWidth) * 0.5 + swMarkOffset
					end
					local minDist = walkInnerAbs + bundleHalf
					local maxDist = math.max(minDist, halfWidth - bundleHalf)
					baseDist = math.clamp(baseDist, minDist, maxDist)
					local yMark = hSideTop + MARK_Y_OFFSET

					for kLine = 1, swMarkLines do
						local lineOff = (kLine - (swMarkLines + 1) * 0.5) * pitch
						local lat = sgn * (baseDist + lineOff)
						if swMarkStyle == "Dashed" then
							local period = swMarkLen + swMarkGap
							local phaseShift = -swMarkGap * 0.5
							local a, b = phaseShift, length + phaseShift
							local emitted = 0
							for k = math.floor(a / period), math.floor(b / period) do
								local cA = math.max(a, k * period)
								local cB = math.min(b, k * period + swMarkLen)
								if cB - cA > 0.05 then
									local segL = cB - cA
									local zMid = -halfZ + ((cA + cB) * 0.5 - phaseShift)
									local mp = createPart(
										"SidewalkMarking",
										swMarkColor,
										swMarkMat,
										Vector3.new(mw, MARK_THICKNESS, segL),
										CFrame.new(lat, yMark, zMid)
									)
									mp.CanCollide = false
									mp.Parent = targetContainer
									emitted += 1
									if emitted >= 400 then
										break
									end
								end
							end
						else
							local mp = createPart(
								"SidewalkMarking",
								swMarkColor,
								swMarkMat,
								Vector3.new(mw, MARK_THICKNESS, length),
								CFrame.new(lat, yMark, 0)
							)
							mp.CanCollide = false
							mp.Parent = targetContainer
						end
					end
				end
			end
		end

		------------------------------------------------------------------------
		-- 2. MARKA JALAN (3 ZONA: CENTER / SIDE / EDGE)
		------------------------------------------------------------------------
		local haveLaneMarkings = attributes.HaveLaneMarkings ~= false
		local textureLaneMarkings = attributes.TextureLaneMarkings == true
		if haveLaneMarkings then
			local legacyStyle = if type(attributes.MarkingStyle) == "string" then attributes.MarkingStyle else "Dashed"
			local legacyDashLen = math.clamp(if type(attributes.DashLength) == "number" then attributes.DashLength else 8, 0.5, 60)
			local legacyDashGap = math.clamp(if type(attributes.DashGap) == "number" then attributes.DashGap else 10, 0.5, 60)
			local legacyEdgeDashed = attributes.DashEdgeLines == true
			local legacyCenterCol = resolveColor(attributes.CenterlineColor, Color3.fromRGB(244, 205, 47))
			local legacyLaneCol = resolveColor(attributes.LaneMarkingColor, Color3.fromRGB(220, 220, 218))

			local function readZone(prefix: string, defStyle: string, defCol: Color3, defLines: number, defLen: number, defGap: number)
				local st = attributes[prefix .. "Style"]
				local col = attributes[prefix .. "Color"]
				local mat = attributes[prefix .. "Material"]
				local lines = attributes[prefix .. "Lines"]
				local w = attributes[prefix .. "Width"]
				local len = attributes[prefix .. "Length"]
				local gap = attributes[prefix .. "Gap"]
				return {
					style = if type(st) == "string" then st else defStyle,
					color = resolveColor(col, defCol),
					material = resolveMaterial(mat, SAND),
					lines = math.clamp(if type(lines) == "number" then math.round(lines) else defLines, 1, 3),
					width = math.clamp(if type(w) == "number" then w else 0.8, 0.15, 4),
					length = math.clamp(if type(len) == "number" then len else defLen, 0.5, 60),
					gap = math.clamp(if type(gap) == "number" then gap else defGap, 0.5, 60),
				}
			end

			local defCenterStyle = if legacyStyle == "DoubleSolid" or legacyStyle == "Solid" then "Solid" else "Dashed"
			local defCenterLines = if legacyStyle == "DoubleSolid" then 2 else 1
			local defEdgeStyle = if legacyEdgeDashed then "Dashed" else "Solid"
			local centerCfg = readZone("CenterMark", defCenterStyle, legacyCenterCol, defCenterLines, legacyDashLen, legacyDashGap)
			local sideCfg = readZone("SideMark", "Dashed", legacyLaneCol, 1, legacyDashLen, legacyDashGap)
			local edgeCfg = readZone("EdgeMark", defEdgeStyle, legacyLaneCol, 1, legacyDashLen, legacyDashGap)

			local laneMarkings = {}
			local function addBundle(baseLat: number, cfg, zoneKind: string?)
				if cfg.style == "Off" then
					return
				end
				local n = cfg.lines
				local pitch = cfg.width + math.max(cfg.width * 0.75, 0.35)
				for k = 1, n do
					local off = (k - (n + 1) * 0.5) * pitch
					local lat = baseLat + off
					if math.abs(lat) < roadHalfWidth - 0.05 then
						table.insert(laneMarkings, {
							lat = lat,
							color = cfg.color,
							material = cfg.material,
							width = cfg.width,
							isDotted = cfg.style == "Dashed",
							dashLength = cfg.length,
							dashGap = cfg.gap,
							zoneKind = zoneKind or "Side",
						})
					end
				end
			end

			-- 1. Edge Marker: formula identik dengan StraightRoadGenerator agar 0.000 stud meleset di sambungan!
			local edgeBundleHalf = 0
			local edgeBaseLat = math.max(0.1, roadHalfWidth - 2.2)
			do
				local edgeN = edgeCfg.lines
				local edgeW = edgeCfg.width
				local edgePitch = edgeW + math.max(edgeW * 0.75, 0.35)
				edgeBundleHalf = ((edgeN - 1) * edgePitch + edgeW) * 0.5
				if effShoulderW > 0.01 then
					edgeBaseLat = math.max(0.1, roadHalfWidth - effShoulderW - edgeBundleHalf)
				else
					local rawEdgeOffset = if type(attributes.EdgeMarkOffset) == "number" then attributes.EdgeMarkOffset else 2.2
					local edgeOffset = math.clamp(rawEdgeOffset, 0, math.max(0, roadHalfWidth - edgeBundleHalf - 0.1))
					edgeBaseLat = math.max(0.1, roadHalfWidth - edgeOffset - edgeBundleHalf)
				end
				addBundle(-edgeBaseLat, edgeCfg, "Edge")
				addBundle(edgeBaseLat, edgeCfg, "Edge")
			end

			local centerBundleHalf = if centerCfg.style ~= "Off"
				then (((centerCfg.lines - 1) * (centerCfg.width + math.max(centerCfg.width * 0.75, 0.35)) + centerCfg.width) * 0.5)
				else 0

			-- 2. Center & Side Markers (identik dengan StraightRoadGenerator + dukungan Center Median)
			if effMedianW > 0.01 then
				local innerLat = math.max(0.2, medHalf - centerBundleHalf)
				addBundle(-innerLat, centerCfg, "Center")
				addBundle(innerLat, centerCfg, "Center")
				if laneCount >= 3 then
					local lanesEach = math.floor(laneCount / 2)
					local eachSpan = (laneCount * laneWidth) * 0.5
					local stepLW = eachSpan / math.max(lanesEach, 1)
					for i = 1, lanesEach - 1 do
						local lat = medHalf + i * stepLW
						addBundle(-lat, sideCfg, "Side")
						addBundle(lat, sideCfg, "Side")
					end
				end
			else
				local isOneWay = laneCount % 2 == 1
				if not isOneWay or laneCount == 1 then
					addBundle(0, centerCfg, "Center")
				end
				if laneCount >= 3 then
					if not isOneWay then
						local halfL = laneCount / 2
						for i = 1, halfL - 1 do
							addBundle(-i * laneWidth, sideCfg, "Side")
							addBundle(i * laneWidth, sideCfg, "Side")
						end
					else
						local perSide = (laneCount - 1) / 2
						local halfLW = laneWidth * 0.5
						for i = 1, perSide do
							local lat = halfLW + (i - 1) * laneWidth
							addBundle(-lat, sideCfg, "Side")
							addBundle(lat, sideCfg, "Side")
						end
					end
				end
			end

			-- 3. Zebra Cross / Crosswalk & Stop Line (Off / Full / Left LHD / Right RHD)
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
			local cwColor = resolveColor(attributes.CrosswalkColor, Color3.fromRGB(238, 238, 236))
			local cwMaterial = resolveMaterial(attributes.CrosswalkMaterial, SAND)
			local cwZones: { { sA: number, sB: number, stops: { { s: number, latSign: number } } } } = {}
			local centerClips: { { number } } = {}
			local sideClipsPos: { { number } } = {}
			local sideClipsNeg: { { number } } = {}
			if cwMode ~= "Off" and length >= 3 then
				local END_MARGIN = 2.0
				local CLIP_PAD = 1.4
				local effLen = math.min(cwLength, math.max(2, length * (if cwMode == "BothEnds" then 0.4 else 0.85)))
				local function pushZone(sA: number, sB: number, candidates: { { s: number, approachDir: number } })
					if sB - sA < 0.8 then
						return
					end
					table.insert(centerClips, { sA - CLIP_PAD, sB + CLIP_PAD })
					table.insert(sideClipsPos, { sA - CLIP_PAD, sB + CLIP_PAD })
					table.insert(sideClipsNeg, { sA - CLIP_PAD, sB + CLIP_PAD })
					local validStops: { { s: number, latSign: number } } = {}
					if cwStopMode ~= "Off" then
						for _, cand in candidates do
							local stS = cand.s
							if stS >= cwStopW * 0.5 + 0.3 and stS <= length - cwStopW * 0.5 - 0.3 then
								local latSign = 0
								if cwStopMode == "Left" then
									latSign = cand.approachDir
								elseif cwStopMode == "Right" then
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
					table.insert(cwZones, { sA = sA, sB = sB, stops = validStops })
				end
				if cwMode == "Blue" or cwMode == "BothEnds" then
					local sA = math.clamp(END_MARGIN + cwOffset, 0.3, math.max(0.3, length - effLen - 0.3))
					local sB = math.min(length - 0.3, sA + effLen)
					pushZone(sA, sB, { { s = sB + cwStopGap + cwStopW * 0.5, approachDir = -1 } })
				end
				if cwMode == "Red" or cwMode == "BothEnds" then
					local sB = math.clamp(length - END_MARGIN - cwOffset, effLen + 0.3, length - 0.3)
					local sA = math.max(0.3, sB - effLen)
					pushZone(sA, sB, { { s = sA - cwStopGap - cwStopW * 0.5, approachDir = 1 } })
				end
				if cwMode == "Center" then
					local halfL = effLen * 0.5
					local sMid = math.clamp(length * 0.5 + cwOffset, halfL + 0.3, math.max(halfL + 0.3, length - halfL - 0.3))
					local sA = math.max(0.3, sMid - halfL)
					local sB = math.min(length - 0.3, sMid + halfL)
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

			local yRoadMark = hRoadTop + MARK_Y_OFFSET
			local function emitRoadMark(lat: number, zMid: number, segLen: number, cfg, texOffsetU: number)
				if segLen < 0.05 then
					return
				end
				local part = createPart(
					"RoadMarking",
					cfg.color,
					cfg.material,
					Vector3.new(segLen, MARK_THICKNESS, cfg.width),
					CFrame.new(lat, yRoadMark, zMid) * CFrame.Angles(0, math.pi * 0.5, 0)
				)
				part.CanCollide = false
				if textureLaneMarkings then
					local texture = Instance.new("Texture")
					texture.Face = Enum.NormalId.Top
					texture.Color3 = cfg.color
					texture.ColorMap = "rbxassetid://127451784449848"
					texture.StudsPerTileU = 21.4
					texture.StudsPerTileV = cfg.width
					texture.OffsetStudsU = texOffsetU % 21.4
					texture.Parent = part
					part.Transparency = 1
				end
				part.Parent = targetContainer
			end

			for _, m in laneMarkings do
				local spans: { { number } } = { { 0, length } }
				if #cwZones > 0 and m.zoneKind ~= "Edge" then
					local clips = if m.zoneKind == "Center"
						then centerClips
						elseif m.lat >= 0 then sideClipsPos
						else sideClipsNeg
					spans = subtractClips(0, length, clips)
				end
				if m.isDotted then
					local period = m.dashLength + m.dashGap
					local phaseShift = -m.dashGap * 0.5
					local emitted = 0
					for _, sp in spans do
						local a, b = sp[1] + phaseShift, sp[2] + phaseShift
						for k = math.floor(a / period), math.floor(b / period) do
							local cA = math.max(a, k * period)
							local cB = math.min(b, k * period + m.dashLength)
							if cB - cA > 0.05 then
								local segL = cB - cA
								local zMid = -halfZ + ((cA + cB) * 0.5 - phaseShift)
								emitRoadMark(m.lat, zMid, segL, m, cA - k * period)
								emitted += 1
								if emitted >= 500 then
									break
								end
							end
						end
						if emitted >= 500 then
							break
						end
					end
				else
					for _, sp in spans do
						local segL = sp[2] - sp[1]
						if segL > 0.05 then
							emitRoadMark(m.lat, -halfZ + (sp[1] + sp[2]) * 0.5, segL, m, sp[1])
						end
					end
				end
			end

			if #cwZones > 0 then
				local defaultMargin = math.min(1.5, roadHalfWidth * 0.16)
				local cwSpan = roadHalfWidth - defaultMargin
				if edgeCfg.style ~= "Off" then
					local insideEdge = edgeBaseLat - edgeBundleHalf - 0.7
					if insideEdge > roadHalfWidth * 0.35 then
						cwSpan = math.min(cwSpan, insideEdge)
					end
				end
				cwSpan = math.max(0.4, cwSpan)
				local periodCW = cwStripeW + cwStripeGap
				local count = math.max(1, math.floor((cwSpan * 2 + cwStripeGap) / periodCW))
				local totalSpan = count * cwStripeW + (count - 1) * cwStripeGap
				local startLat = -totalSpan * 0.5 + cwStripeW * 0.5
				local cwCfg = { color = cwColor, material = cwMaterial, width = cwStripeW }
				for _, z in cwZones do
					local segL = z.sB - z.sA
					local zMid = -halfZ + (z.sA + z.sB) * 0.5
					for k = 0, count - 1 do
						local lat = startLat + k * periodCW
						if effMedianW > 0.01 and math.abs(lat) < medHalf + 0.5 then
							continue
						end
						emitRoadMark(lat, zMid, segL, cwCfg, 0)
					end
					for _, stBar in z.stops do
						local minInner = if effMedianW > 0.01 then (medHalf + 0.65) else (centerBundleHalf + 0.65)
						local function emitStopBarSpan(latA: number, latB: number)
							local barLen = math.abs(latB - latA)
							if barLen >= 0.05 then
								local stopPart = createPart(
									"RoadMarking",
									cwColor,
									cwMaterial,
									Vector3.new(barLen, MARK_THICKNESS, cwStopW),
									CFrame.new((latA + latB) * 0.5, yRoadMark, -halfZ + stBar.s)
								)
								stopPart.CanCollide = false
								stopPart.Parent = targetContainer
							end
						end
						if stBar.latSign == 0 then
							if effMedianW > 0.01 then
								local innerC = math.min(minInner, cwSpan * 0.55)
								emitStopBarSpan(-cwSpan, -innerC)
								emitStopBarSpan(innerC, cwSpan)
							else
								emitStopBarSpan(-cwSpan, cwSpan)
							end
						else
							local innerClear = math.min(minInner, cwSpan * 0.55)
							emitStopBarSpan(stBar.latSign * innerClear, stBar.latSign * cwSpan)
						end
					end
				end
			end
		end

		-- Helper distribusi simetris & lampu arsitektural (identik dengan StraightRoad/CurveRoad, det = +1!)
		local function computeSymmetricPropZs(totalLen: number, spacing: number, maxCount: number): { number }
			local zs: { number } = {}
			if totalLen < math.max(spacing * 0.45, 6) then
				return zs
			end
			local count = math.clamp(math.round(totalLen / spacing), 1, maxCount)
			local step = totalLen / count
			for k = 1, count do
				table.insert(zs, -halfZ + (k - 0.5) * step)
			end
			return zs
		end

		local function emitArchitecturalLamp(
			anchorPos: Vector3,
			armDirX: Vector3,
			poleH: number,
			armReach: number,
			isDouble: boolean,
			pedestalW: number,
			pedestalH: number
		)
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
				p.Parent = targetContainer
			end

			if pedestalH > 0.05 then
				local sink = math.min(0.18, pedestalH * 0.4)
				createPart("LampBase", Color3.fromRGB(122, 126, 134), Enum.Material.Concrete, Vector3.new(pedestalW, pedestalH + sink, pedestalW), baseCF * CFrame.new(0, (pedestalH - sink) * 0.5, 0)).Parent = targetContainer
			end
			local flangeW = math.max(0.68, pedestalW * 0.86)
			createPart("LampFlange", darkMetal, Enum.Material.Metal, Vector3.new(flangeW, 0.14, flangeW), baseCF * CFrame.new(0, pedestalH + 0.07, 0)).Parent = targetContainer

			local shaftBaseY = pedestalH + 0.14
			local shaftH = math.max(4, poleH - shaftBaseY)
			local lowH = shaftH * 0.46
			local highH = shaftH - lowH + 0.2
			local rotVert = CFrame.Angles(0, 0, math.pi * 0.5)
			makeCyl("LampPoleLower", poleCol, Enum.Material.Metal, lowH, 0.58, baseCF * CFrame.new(0, shaftBaseY + lowH * 0.5, 0) * rotVert, true)
			makeCyl("LampPoleUpper", poleTopCol, Enum.Material.Metal, highH, 0.40, baseCF * CFrame.new(0, shaftBaseY + lowH + highH * 0.5 - 0.1, 0) * rotVert, true)
			makeCyl("LampCap", darkMetal, Enum.Material.Metal, 0.24, 0.48, baseCF * CFrame.new(0, poleH + 0.08, 0) * rotVert, false)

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
				head.Parent = targetContainer
				local glow = createPart("LampGlow", Color3.fromRGB(255, 232, 186), Enum.Material.Neon, Vector3.new(1.75, 0.14, 0.84), baseCF * CFrame.new(tipX, tipY - 0.12, 0))
				glow.CanCollide = false
				local pl = Instance.new("PointLight")
				pl.Color = Color3.fromRGB(255, 226, 174)
				pl.Brightness = 1.6
				pl.Range = 44
				pl.Parent = glow
				glow.Parent = targetContainer
			end
		end

		-- 2b. CENTER MEDIAN HIGHWAY (Jersey / Guardrail / Island) + MEDIAN PROPS di atas dek jembatan
		if effMedianW > 0.01 then
			local jerseyBaseW = math.clamp(effMedianW * 0.42, 1.6, 2.5)
			local jerseyH = 3.45
			local islandHalf = math.max(0.75, medHalf - math.min(0.9, medHalf * 0.25))
			local islandCurbW = math.min(0.75, islandHalf * 0.38)
			local islandH = 0.80
			local medPropBaseY = if medianStyle == "Jersey"
				then jerseyH
				elseif medianStyle == "Island" then islandH
				else 0

			if medianStyle == "Jersey" then
				local tiers = {
					{ w = jerseyBaseW, h = jerseyH * 0.20, yMid = jerseyH * 0.10, c = medianColor:Lerp(Color3.fromRGB(96, 100, 108), 0.20) },
					{ w = jerseyBaseW * 0.68, h = jerseyH * 0.26, yMid = jerseyH * 0.33, c = medianColor },
					{ w = jerseyBaseW * 0.42, h = jerseyH * 0.48, yMid = jerseyH * 0.70, c = medianColor:Lerp(Color3.new(1, 1, 1), 0.05) },
					{ w = jerseyBaseW * 0.46, h = jerseyH * 0.06, yMid = jerseyH * 0.97, c = medianColor:Lerp(Color3.new(1, 1, 1), 0.12) },
				}
				for _, tDef in tiers do
					local p = createPart("JerseyBarrier", tDef.c, medianMaterial, Vector3.new(tDef.w, tDef.h, length), CFrame.new(0, hRoadTop + tDef.yMid, 0))
					p.Parent = targetContainer
				end
				local zDelin = -halfZ + 14
				local dCnt = 0
				while zDelin <= halfZ - 6 and dCnt < 120 do
					local ref = createPart("MedianCatEye", Color3.fromRGB(255, 180, 38), Enum.Material.Neon, Vector3.new(0.55, 0.16, 0.65), CFrame.new(0, hRoadTop + jerseyH + 0.06, zDelin))
					ref.CanCollide = false
					ref.Parent = targetContainer
					zDelin += 28
					dCnt += 1
				end
			elseif medianStyle == "Guardrail" then
				local railOff = math.min(0.60, medHalf * 0.45)
				for _, sgn in { -1, 1 } do
					local rTop = createPart("MedianGuardrail", Color3.fromRGB(174, 180, 188), Enum.Material.DiamondPlate, Vector3.new(0.28, 0.92, length), CFrame.new(sgn * railOff, hRoadTop + 2.1, 0))
					rTop.Parent = targetContainer
					local rLow = createPart("MedianRubRail", Color3.fromRGB(122, 128, 136), Enum.Material.Metal, Vector3.new(0.20, 0.34, length), CFrame.new(sgn * railOff, hRoadTop + 1.05, 0))
					rLow.Parent = targetContainer
				end
				local zP = -halfZ + 2
				local pCnt = 0
				while zP <= halfZ - 1 and pCnt < 250 do
					local post = createPart("MedianPost", Color3.fromRGB(98, 104, 112), Enum.Material.Metal, Vector3.new(0.42, 2.7, 0.42), CFrame.new(0, hRoadTop + 1.35, zP))
					post.Parent = targetContainer
					zP += 12
					pCnt += 1
				end
			elseif medianStyle == "Island" then
				local curbCol = Color3.fromRGB(194, 198, 204)
				for _, sgn in { -1, 1 } do
					local cLat = sgn * (islandHalf - islandCurbW * 0.5)
					local cP = createPart("MedianCurb", curbCol, Enum.Material.Concrete, Vector3.new(islandCurbW, islandH, length), CFrame.new(cLat, hRoadTop + islandH * 0.5, 0))
					cP.Parent = targetContainer
				end
				local innerSpan = math.max(0.1, (islandHalf - islandCurbW) * 2)
				local fP = createPart("MedianFill", medianColor, medianMaterial, Vector3.new(innerSpan, islandH - 0.06, length), CFrame.new(0, hRoadTop + (islandH - 0.06) * 0.5, 0))
				fP.Parent = targetContainer
			end

			if medianProps ~= "Off" then
				local medZs = computeSymmetricPropZs(length, medianPropSpacing, 120)
				local armReach = math.clamp(medHalf + 4.8, 5.2, 11.5)
				local medPedW = if medianStyle == "Jersey" then math.min(0.92, jerseyBaseW * 0.44) else 1.15
				local medPedH = if medianStyle == "Jersey" then 0.38 else 0.72
				local baseY = hRoadTop + medPropBaseY
				for _, zM in medZs do
					if medianProps == "DoubleLamp" then
						emitArchitecturalLamp(Vector3.new(0, baseY, zM), Vector3.xAxis, 20, armReach, true, medPedW, medPedH)
					elseif medianProps == "Reflector" then
						local postH = if medianStyle == "Jersey" then 1.35 else 2.8
						local body = createPart("MedianReflectorPost", Color3.fromRGB(52, 56, 64), Enum.Material.Metal, Vector3.new(postH, 0.30, 0.30), CFrame.new(0, baseY + postH * 0.5, zM) * CFrame.Angles(0, 0, math.pi * 0.5))
						body.Shape = Enum.PartType.Cylinder
						body.CanCollide = false
						body.Parent = targetContainer
						local band = createPart("MedianReflectorBand", Color3.fromRGB(255, 182, 42), Enum.Material.Neon, Vector3.new(0.42, 0.36, 0.36), CFrame.new(0, baseY + postH - 0.38, zM) * CFrame.Angles(0, 0, math.pi * 0.5))
						band.Shape = Enum.PartType.Cylinder
						band.CanCollide = false
						band.Parent = targetContainer
					end
				end
			end
		end

		parameters:Pause()

		------------------------------------------------------------------------
		-- 3. BALOK GIRDER BAWAH DEK (UNDER-DECK GIRDERS)
		-- Dilewati saat Support Pillars = Arch agar dinding bata/beton arch naik penuh mulus sampai Y = 0!
		------------------------------------------------------------------------
		local isArchViaduct = pillarStyle == "Arch"
		local girderDepth = if isArchViaduct then 0 else math.clamp(1.2 + width * 0.025, 1.4, 3.2)
		local girderLen = math.max(length - 1.0, 2)
		local girderColor = bridgeStructColor:Lerp(Color3.fromRGB(36, 40, 46), 0.28)
		local beamCount = math.clamp(math.floor(width / 16) + 1, 2, 5)
		local outerBeamX = math.max(halfWidth - 2.2, 1.5)
		local beamXs: { number } = {}
		for b = 0, beamCount - 1 do
			local frac = if beamCount == 1 then 0.5 else b / (beamCount - 1)
			local bx = -outerBeamX + frac * (2 * outerBeamX)
			table.insert(beamXs, bx)
			if not isArchViaduct then
				local web = createPart(
					"BridgeGirder",
					girderColor,
					bridgeStructMat,
					Vector3.new(1.1, girderDepth, girderLen),
					CFrame.new(bx, bottom - girderDepth * 0.5, 0)
				)
				web.Parent = targetContainer
				-- Sayap bawah (bottom flange) untuk gaya Girder agar tampak seperti balok I-beam asli
				if bridgeStyle == "Girder" then
					local flange = createPart(
						"BridgeGirderFlange",
						girderColor,
						bridgeStructMat,
						Vector3.new(2.0, 0.34, girderLen),
						CFrame.new(bx, bottom - girderDepth + 0.17, 0)
					)
					flange.Parent = targetContainer
				end
			end
		end

		-- Fascia tepi bawah dek + balok diafragma melintang tiap ~16 stud (khusus non-Arch viaduct)
		if not isArchViaduct then
			local fasciaH = girderDepth * 0.72
			for _, sgn in { -1, 1 } do
				local fascia = createPart(
					"BridgeFascia",
					bridgeStructColor,
					bridgeStructMat,
					Vector3.new(0.85, fasciaH, girderLen),
					CFrame.new(sgn * (halfWidth - 0.425), bottom - fasciaH * 0.5, 0)
				)
				fascia.Parent = targetContainer
			end

			local crossCount = math.clamp(math.floor(girderLen / 16), 2, 48)
			for i = 0, crossCount do
				local zPos = -girderLen * 0.5 + (i / crossCount) * girderLen
				local cross = createPart(
					"BridgeCrossBeam",
					girderColor,
					bridgeStructMat,
					Vector3.new(math.max(width - 1.2, 2), girderDepth * 0.62, 0.85),
					CFrame.new(0, bottom - girderDepth * 0.52, zPos)
				)
				cross.Parent = targetContainer
			end
		end

		------------------------------------------------------------------------
		-- 4. PAGAR JEMBATAN (BRIDGE RAILING) + GUARDRAIL / PROPS OPSIONAL
		------------------------------------------------------------------------
		if bridgeRailing == "Barrier" then
			local barrierColor = pillarColor:Lerp(Color3.fromRGB(225, 228, 232), 0.25)
			local railMetal = Color3.fromRGB(82, 90, 102)
			local postCount = math.clamp(math.floor(length / 8), 2, 90)
			for _, sgn in { -1, 1 } do
				local baseY = sideTopY(sgn)
				local rx = sgn * (halfWidth - 0.55)
				-- Dinding parapet beton utama
				local wall = createPart(
					"BridgeParapet",
					barrierColor,
					pillarMat,
					Vector3.new(1.1, 2.6, length),
					CFrame.new(rx, baseY + 1.3, 0)
				)
				wall.Parent = targetContainer
				-- Rel logam di atas dinding parapet
				local topRail = createPart(
					"BridgeHandrail",
					railMetal,
					Enum.Material.Metal,
					Vector3.new(0.28, 0.22, length),
					CFrame.new(rx, baseY + 3.45, 0)
				)
				topRail.Parent = targetContainer
				local postSpan = math.max(length - 0.7, 1)
				for k = 0, postCount do
					local zp = -postSpan * 0.5 + (k / postCount) * postSpan
					local post = createPart(
						"BridgeHandrailPost",
						railMetal,
						Enum.Material.Metal,
						Vector3.new(0.22, 0.85, 0.22),
						CFrame.new(rx, baseY + 2.6 + 0.425, zp)
					)
					post.Parent = targetContainer
				end
			end
		elseif bridgeRailing == "Metal" then
			local railColor = bridgeStructColor:Lerp(Color3.fromRGB(64, 72, 82), 0.3)
			local postCount = math.clamp(math.floor(length / 8), 2, 90)
			local postSpan = math.max(length - 0.7, 1)
			for _, sgn in { -1, 1 } do
				local baseY = sideTopY(sgn)
				local rx = sgn * (halfWidth - 0.35)
				for _, ry in { 0.55, 1.9, 3.45 } do
					local bar = createPart(
						"BridgeMetalRail",
						railColor,
						Enum.Material.Metal,
						Vector3.new(0.24, 0.22, length),
						CFrame.new(rx, baseY + ry, 0)
					)
					bar.Parent = targetContainer
				end
				for k = 0, postCount do
					local zp = -postSpan * 0.5 + (k / postCount) * postSpan
					local post = createPart(
						"BridgeMetalPost",
						railColor,
						Enum.Material.Metal,
						Vector3.new(0.3, 3.6, 0.3),
						CFrame.new(rx, baseY + 1.8, zp)
					)
					post.Parent = targetContainer
				end
			end
		end

		-- Guardrail standar Roader (opsional jika user mengaktifkannya)
		if guardrail ~= "None" then
			local railColor = Color3.fromRGB(190, 196, 206)
			local postColor = Color3.fromRGB(110, 118, 128)
			local grPostCount = math.clamp(math.floor(length / 10), 2, 80)
			for _, sgn in { -1, 1 } do
				if guardrail == "Both" or (guardrail == "Left" and sgn < 0) or (guardrail == "Right" and sgn > 0) then
					local baseY = sideTopY(sgn)
					local gx = sgn * (halfWidth - (if bridgeRailing ~= "None" then 1.35 else 0.35))
					local beam = createPart("Guardrail", railColor, Enum.Material.Metal, Vector3.new(0.24, 0.72, length), CFrame.new(gx, baseY + 2.1, 0))
					beam.Parent = targetContainer
					for k = 0, grPostCount do
						local zp = -halfZ + (k / grPostCount) * length
						local post = createPart("GuardrailPost", postColor, Enum.Material.Metal, Vector3.new(0.26, 2.35, 0.26), CFrame.new(gx, baseY + 1.175, zp))
						post.Parent = targetContainer
					end
				end
			end
		end

		-- Roadside Props (StreetLamp / Bollard): matematika & tampilan identik dengan StraightRoad / CurveRoad
		if autoProps ~= "None" then
			local propInset = if bridgeRailing ~= "None" then 1.85 else 1.2
			local sideZs = computeSymmetricPropZs(length, propSpacing, 120)
			local function emitBridgeSideProp(sgn: number, pz: number)
				local baseY = sideTopY(sgn)
				local hasSide = (if sgn < 0 then hasLeftSide else hasRightSide) and sidewalkWidth > 0.05
				local pxAbs = if hasSide
					then math.clamp(halfWidth - propInset, roadHalfWidth + 0.65, math.max(roadHalfWidth + 0.65, halfWidth - 0.65))
					else math.max(0.2, halfWidth - propInset)
				local px = sgn * pxAbs
				if autoProps == "StreetLamp" then
					emitArchitecturalLamp(Vector3.new(px, baseY, pz), Vector3.new(-sgn, 0, 0), 16, 4.6, false, 1.05, 0.65)
				elseif autoProps == "Bollard" then
					local body = createPart("BollardBody", Color3.fromRGB(58, 62, 70), Enum.Material.Metal, Vector3.new(3.1, 0.62, 0.62), CFrame.new(px, baseY + 1.55, pz) * CFrame.Angles(0, 0, math.pi * 0.5))
					body.Shape = Enum.PartType.Cylinder
					body.Parent = targetContainer
					local strip = createPart("BollardStrip", Color3.fromRGB(245, 190, 72), Enum.Material.Neon, Vector3.new(0.36, 0.66, 0.66), CFrame.new(px, baseY + 2.65, pz) * CFrame.Angles(0, 0, math.pi * 0.5))
					strip.Shape = Enum.PartType.Cylinder
					strip.CanCollide = false
					strip.Parent = targetContainer
				end
			end
			for idx, pz in sideZs do
				if propSide == "Left" then
					emitBridgeSideProp(-1, pz)
				elseif propSide == "Right" then
					emitBridgeSideProp(1, pz)
				elseif propSide == "Zigzag" then
					emitBridgeSideProp(if idx % 2 == 1 then 1 else -1, pz)
				else
					emitBridgeSideProp(-1, pz)
					emitBridgeSideProp(1, pz)
				end
			end
		end

		parameters:Pause()

		------------------------------------------------------------------------
		-- 5. STRUKTUR ATAS JEMBATAN (4 GAYA: GIRDER / TRUSS / ARCH / CABLESTAYED)
		------------------------------------------------------------------------
		local structDeckTop = math.max(hRoadTop, if (hasLeftSide or hasRightSide) then hSideTop else hRoadTop)
		local structSideX = halfWidth + 0.95
		local towerZs: { number } = {} -- diisi saat CableStayed agar pilar biasa tidak bentrok dengan pylon

		-- Hitung posisi pilar & tinggi masing-masing lebih dulu (dipakai juga oleh kaki menara CableStayed)
		local pillarZs = computePillarLocalZs(length, pillarSpacing)
		local function pillarHeightAtIndex(idx: number): number
			if customPillarHeights[idx] ~= nil then
				return customPillarHeights[idx]
			end
			return pillarHeight
		end
		local function nearestPillarHeight(zQuery: number): number
			local bestH = pillarHeight
			local bestD = math.huge
			for idx, pz in pillarZs do
				local d = math.abs(pz - zQuery)
				if d < bestD then
					bestD = d
					bestH = pillarHeightAtIndex(idx)
				end
			end
			return bestH
		end

		if bridgeStyle == "Girder" and not isArchViaduct then
			-- Coping bawah tepi dek (di bawah Y = 0, sejajar persis di dalam ±halfWidth agar 0% menonjol di sambungan jalan!)
			local copingH = 0.55
			for _, sgn in { -1, 1 } do
				local coping = createPart(
					"BridgeCoping",
					bridgeStructColor,
					bridgeStructMat,
					Vector3.new(1.05, copingH, girderLen),
					CFrame.new(sgn * (halfWidth - 0.525), bottom - copingH * 0.5, 0)
				)
				coping.Parent = targetContainer
			end

		elseif bridgeStyle == "Truss" then
			local H = math.clamp(bridgeStructH, 10, 120)
			local bayTarget = math.clamp(H * 0.85, 14, 30)
			local numBays = math.max(3, math.round(length / bayTarget))
			local bayLen = length / numBays
			local yBot = structDeckTop - 0.2
			local yTop = yBot + H
			local chordT = 1.15
			local diagT = 0.82

			for _, sgn in { -1, 1 } do
				local sx = sgn * structSideX
				-- Bottom chord penuh sepanjang bentang
				emitBeam(targetContainer, "TrussBottomChord", Vector3.new(sx, yBot, -halfZ), Vector3.new(sx, yBot, halfZ), chordT, chordT, bridgeStructColor, bridgeStructMat)
				-- Top chord dari bay 1 sampai bay numBays-1
				local zTopStart = -halfZ + bayLen
				local zTopEnd = halfZ - bayLen
				emitBeam(targetContainer, "TrussTopChord", Vector3.new(sx, yTop, zTopStart), Vector3.new(sx, yTop, zTopEnd), chordT, chordT, bridgeStructColor, bridgeStructMat)
				-- Portal diagonal ujung depan & belakang
				emitBeam(targetContainer, "TrussPortal", Vector3.new(sx, yBot, -halfZ), Vector3.new(sx, yTop, zTopStart), chordT, chordT, bridgeStructColor, bridgeStructMat)
				emitBeam(targetContainer, "TrussPortal", Vector3.new(sx, yBot, halfZ), Vector3.new(sx, yTop, zTopEnd), chordT, chordT, bridgeStructColor, bridgeStructMat)

				-- Tiang vertikal & diagonal antar bay
				for k = 1, numBays - 1 do
					local zk = -halfZ + k * bayLen
					emitBeam(targetContainer, "TrussPost", Vector3.new(sx, yBot, zk), Vector3.new(sx, yTop, zk), diagT, diagT, bridgeStructColor, bridgeStructMat)
					-- Outrigger bracket pengikat rangka luar ke girder bawah dek
					local brk = createPart(
						"TrussBracket",
						girderColor,
						bridgeStructMat,
						Vector3.new(2.2, 0.9, 0.9),
						CFrame.new(sgn * (halfWidth + 0.1), bottom - 0.45, zk)
					)
					brk.Parent = targetContainer
					if k < numBays - 1 then
						local zNext = -halfZ + (k + 1) * bayLen
						if k % 2 == 1 then
							emitBeam(targetContainer, "TrussDiag", Vector3.new(sx, yBot, zk), Vector3.new(sx, yTop, zNext), diagT, diagT, bridgeStructColor, bridgeStructMat)
						else
							emitBeam(targetContainer, "TrussDiag", Vector3.new(sx, yTop, zk), Vector3.new(sx, yBot, zNext), diagT, diagT, bridgeStructColor, bridgeStructMat)
						end
					end
					if k % 8 == 0 then
						parameters:Pause()
					end
				end
			end

			-- Palang atas (overhead cross-bracing) hanya jika tinggi bersih >= 15 st agar truk tinggi tetap aman lewat
			if H >= 15 then
				for k = 1, numBays - 1 do
					local zk = -halfZ + k * bayLen
					emitBeam(targetContainer, "TrussOverhead", Vector3.new(-structSideX, yTop, zk), Vector3.new(structSideX, yTop, zk), 0.9, 0.9, bridgeStructColor, bridgeStructMat)
					if k < numBays - 1 then
						local zNext = -halfZ + (k + 1) * bayLen
						emitBeam(targetContainer, "TrussOverheadX", Vector3.new(-structSideX, yTop, zk), Vector3.new(structSideX, yTop, zNext), 0.55, 0.55, bridgeStructColor, bridgeStructMat)
						emitBeam(targetContainer, "TrussOverheadX", Vector3.new(structSideX, yTop, zk), Vector3.new(-structSideX, yTop, zNext), 0.55, 0.55, bridgeStructColor, bridgeStructMat)
					end
				end
			end

		elseif bridgeStyle == "Arch" then
			local H = math.clamp(bridgeStructH, 10, 140)
			local endMargin = math.min(5, length * 0.05)
			local archSpan = math.max(length - 2 * endMargin, 10)
			local zA0 = -archSpan * 0.5
			local archSegs = math.clamp(math.ceil(archSpan / 7), 12, 36)
			local cableColor = bridgeStructColor:Lerp(Color3.fromRGB(235, 240, 248), 0.25)

			local function archY(u: number): number
				return structDeckTop + H * 4 * u * (1 - u)
			end

			local archPtsZ = {}
			local archPtsY = {}
			for i = 0, archSegs do
				local u = i / archSegs
				archPtsZ[i + 1] = zA0 + u * archSpan
				archPtsY[i + 1] = archY(u)
			end

			for _, sgn in { -1, 1 } do
				local sx = sgn * structSideX
				-- Tie-beam datar di tepi dek
				emitBeam(targetContainer, "ArchTieBeam", Vector3.new(sx, structDeckTop, -halfZ), Vector3.new(sx, structDeckTop, halfZ), 1.2, 1.2, bridgeStructColor, bridgeStructMat)
				for i = 1, archSegs do
					local p0 = Vector3.new(sx, archPtsY[i], archPtsZ[i])
					local p1 = Vector3.new(sx, archPtsY[i + 1], archPtsZ[i + 1])
					emitBeam(targetContainer, "ArchRib", p0, p1, 1.45, 1.85, bridgeStructColor, bridgeStructMat)
				end
				-- Hanger rods vertikal dari busur ke dek
				local hangerStep = math.max(1, math.floor(archSegs / 14))
				for i = 2, archSegs, hangerStep do
					local hy = archPtsY[i]
					local hz = archPtsZ[i]
					if hy - structDeckTop > 1.8 then
						emitBeam(targetContainer, "ArchHanger", Vector3.new(sx, structDeckTop, hz), Vector3.new(sx, hy, hz), 0.36, 0.36, cableColor, Enum.Material.Metal, true)
					end
				end
			end

			-- Wind-bracing melintang atas hanya di zona aman (tinggi bersih >= 15 st)
			local prevHighZ: number? = nil
			local prevHighY: number? = nil
			local braceStep = math.max(2, math.floor(archSegs / 10))
			for i = 2, archSegs, braceStep do
				local hy = archPtsY[i]
				local hz = archPtsZ[i]
				if hy >= structDeckTop + 15 then
					emitBeam(targetContainer, "ArchCrossBrace", Vector3.new(-structSideX, hy, hz), Vector3.new(structSideX, hy, hz), 0.8, 0.8, bridgeStructColor, bridgeStructMat)
					if prevHighZ and prevHighY then
						emitBeam(targetContainer, "ArchWindX", Vector3.new(-structSideX, prevHighY, prevHighZ), Vector3.new(structSideX, hy, hz), 0.45, 0.45, bridgeStructColor, bridgeStructMat)
						emitBeam(targetContainer, "ArchWindX", Vector3.new(structSideX, prevHighY, prevHighZ), Vector3.new(-structSideX, hy, hz), 0.45, 0.45, bridgeStructColor, bridgeStructMat)
					end
					prevHighZ, prevHighY = hz, hy
				else
					prevHighZ, prevHighY = nil, nil
				end
			end

		elseif bridgeStyle == "CableStayed" then
			local H = math.clamp(math.max(bridgeStructH, 24), 24, 180)
			if length < 160 then
				towerZs = { 0 }
			else
				towerZs = { -length * 0.24, length * 0.24 }
			end

			local pylonX = halfWidth + 1.9
			local anchorX = halfWidth + 0.55
			local cableColor = Color3.fromRGB(224, 230, 238)

			for _, tz in towerZs do
				local tDepth = if pillarStyle == "None" then girderDepth + 2 else nearestPillarHeight(tz)
				local legW, legD = 3.0, 3.6
				local lowerLegW, lowerLegD = 3.5, 4.2
				local lowerH = math.max(tDepth, girderDepth + 1)

				for _, sgn in { -1, 1 } do
					local tx = sgn * pylonX
					-- Tiang pylon bawah dek hingga pondasi
					local lowLeg = createPart(
						"BridgePylonLower",
						bridgeStructColor,
						bridgeStructMat,
						Vector3.new(lowerLegW, lowerH, lowerLegD),
						CFrame.new(tx, bottom - lowerH * 0.5, tz)
					)
					lowLeg.Parent = targetContainer
					if pillarStyle ~= "None" then
						local foot = createPart(
							"BridgePylonFooting",
							pillarColor,
							pillarMat,
							Vector3.new(lowerLegW + 2.6, 2.2, lowerLegD + 2.6),
							CFrame.new(tx, bottom - lowerH + 1.1, tz)
						)
						foot.Parent = targetContainer
					end
					-- Menara pylon atas dek
					local upLeg = createPart(
						"BridgePylonUpper",
						bridgeStructColor,
						bridgeStructMat,
						Vector3.new(legW, H + roadThickness, legD),
						CFrame.new(tx, bottom + (H + roadThickness) * 0.5, tz)
					)
					upLeg.Parent = targetContainer
				end

				-- Balok penopang bawah dek (pier cap pylon)
				local capUnder = createPart(
					"BridgePylonUnderBeam",
					bridgeStructColor,
					bridgeStructMat,
					Vector3.new(pylonX * 2 + lowerLegW, 2.2, 3.6),
					CFrame.new(0, bottom - girderDepth - 1.1, tz)
				)
				capUnder.Parent = targetContainer

				-- Portal cross-beam atas clearance kendaraan + balok mahkota puncak
				local portalY = structDeckTop + math.clamp(H * 0.44, 16, math.max(16, H - 6))
				local crownY = structDeckTop + H - 2.2
				local portalBeam = createPart(
					"BridgePylonPortal",
					bridgeStructColor,
					bridgeStructMat,
					Vector3.new(pylonX * 2 - legW, 2.2, 2.8),
					CFrame.new(0, portalY, tz)
				)
				portalBeam.Parent = targetContainer
				if crownY - portalY > 4 then
					local crownBeam = createPart(
						"BridgePylonCrown",
						bridgeStructColor,
						bridgeStructMat,
						Vector3.new(pylonX * 2 - legW, 2.4, 3.0),
						CFrame.new(0, crownY, tz)
					)
					crownBeam.Parent = targetContainer
				end

				-- Kipas kabel stay (kiri & kanan, arah -Z & +Z)
				local halfReach = if #towerZs == 1
					then math.max(halfZ - 6, 8)
					else math.max(math.min(length * 0.22, halfZ - math.abs(tz) - 4), 8)
				local numCables = math.clamp(math.floor(halfReach / 11), 3, 9)
				for _, sgn in { -1, 1 } do
					local tx = sgn * pylonX
					local ax = sgn * anchorX
					for _, zDir in { -1, 1 } do
						for c = 1, numCables do
							local frac = c / numCables
							local mastY = structDeckTop + H * (0.52 + 0.42 * frac)
							local deckZ = tz + zDir * (5 + frac * (halfReach - 5))
							if math.abs(deckZ) <= halfZ - 1.5 then
								emitBeam(
									targetContainer,
									"BridgeStayCable",
									Vector3.new(tx, mastY, tz),
									Vector3.new(ax, structDeckTop + 0.4, deckZ),
									0.3,
									0.3,
									cableColor,
									Enum.Material.Metal,
									true
								)
							end
						end
					end
				end
				parameters:Pause()
			end
		end

		------------------------------------------------------------------------
		-- 6. PILAR BAWAH (PIER / CUTWATER / ARCH / NONE)
		-- Mendukung bentuk Round (bulat) / Square (kotak), jumlah tiang 1..6,
		-- diameter/lebar tiang custom, Tapered PierCap (WedgePart), Bearing pads,
		-- serta jembatan lengkung bawah (Arch Viaduct) antar pilar!
		------------------------------------------------------------------------
		if pillarStyle ~= "None" then
			local capW = math.max(width - 2.0, 4)
			local bearingColor = Color3.fromRGB(36, 40, 46)
			local footingColor = pillarColor:Lerp(Color3.fromRGB(64, 70, 78), 0.18)

			-- Helper kepala pilar trapesium miring (Tapered PierCap + Bearing pads di bawah setiap Girder)
			local function emitTaperedPierCap(pz: number, yCapTop: number, capTotalH: number, capDepth: number, coreW: number)
				local bearingH = math.min(0.45, capTotalH * 0.16)
				local bodyTop = yCapTop - bearingH
				local bodyH = math.max(capTotalH - bearingH, 0.8)
				local topBandH = math.max(bodyH * 0.45, 0.5)
				local slopeH = bodyH - topBandH

				-- Bantalan elastomer (Bearing) tepat di bawah setiap balok Girder longitudinal
				for _, bx in beamXs do
					if math.abs(bx) <= capW * 0.5 - 0.6 then
						local brg = createPart(
							"BridgeBearing",
							bearingColor,
							Enum.Material.Metal,
							Vector3.new(2.1, bearingH, math.min(2.2, capDepth * 0.65)),
							CFrame.new(bx, yCapTop - bearingH * 0.5, pz)
						)
						brg.Parent = targetContainer
					end
				end

				-- Pelat atas PierCap penuh selebar capW
				local topSlab = createPart(
					"BridgePierCap",
					pillarColor,
					pillarMat,
					Vector3.new(capW, topBandH, capDepth),
					CFrame.new(0, bodyTop - topBandH * 0.5, pz)
				)
				topSlab.Parent = targetContainer

				if slopeH > 0.15 then
					local clampedCoreW = math.clamp(coreW, 2, capW)
					local ySlopeTop = bodyTop - topBandH
					local core = createPart(
						"BridgePierCap",
						pillarColor,
						pillarMat,
						Vector3.new(clampedCoreW, slopeH, capDepth),
						CFrame.new(0, ySlopeTop - slopeH * 0.5, pz)
					)
					core.Parent = targetContainer

					local wingW = (capW - clampedCoreW) * 0.5
					if wingW > 0.2 then
						for _, sgn in { -1, 1 } do
							local w = Instance.new("WedgePart")
							w.Anchored = true
							w.TopSurface = SMOOTH
							w.BottomSurface = SMOOTH
							w.Name = "BridgePierCapWing"
							w.Color = pillarColor
							w.Material = pillarMat
							-- Sayap bawah trapesium terbalik: sisi datar di atas (+Y), miring menghadap luar & bawah
							local lookDir = Vector3.new(sgn, 0, 0)
							local upDir = Vector3.new(0, -1, 0)
							local rightDir = lookDir:Cross(upDir)
							w.Size = Vector3.new(capDepth, slopeH, wingW)
							w.CFrame = CFrame.fromMatrix(
								Vector3.new(sgn * (clampedCoreW * 0.5 + wingW * 0.5), ySlopeTop - slopeH * 0.5, pz),
								rightDir,
								upDir,
								-lookDir
							)
							w.Parent = targetContainer
						end
					end
				end
			end

			for idx, pz in pillarZs do
				-- Lewati pilar reguler yang terlalu dekat dengan menara CableStayed agar tidak tumpang tindih
				local nearTower = false
				for _, tz in towerZs do
					if math.abs(pz - tz) < 12 then
						nearTower = true
						break
					end
				end
				if nearTower then
					continue
				end

				local pH = pillarHeightAtIndex(idx)
				local yTop = bottom - girderDepth
				local yBot = bottom - pH
				local avail = yTop - yBot

				if avail <= 1.2 then
					local padH = math.max(pH - girderDepth * 0.2, 0.8)
					local pad = createPart(
						"BridgePillar",
						pillarColor,
						pillarMat,
						Vector3.new(capW, padH, math.max(pillarWidth, 3.6)),
						CFrame.new(0, bottom - padH * 0.5, pz)
					)
					pad.Parent = targetContainer
					continue
				end

				if pillarStyle == "Cutwater" then
					-- Gaya Bina Marga / KemenPU (Foto 5): Tapered PierCap + badan pier ujung membulat pemecah arus + Pile Cap + grup tiang pancang
					local capH = math.min(3.2, avail * 0.22)
					local pileGroupH = math.min(math.max(avail * 0.22, 3.0), 10.0)
					local pileCapH = math.min(2.2, avail * 0.14)
					if avail < capH + pileCapH + 3.0 then
						pileGroupH = 0
					end
					local shaftTopY = yTop - capH
					local shaftBotY = yBot + pileGroupH + pileCapH
					local shaftH = math.max(shaftTopY - shaftBotY, 0.8)

					-- Lebar & ketebalan badan pier cutwater
					local totalWallW = math.clamp(pillarWidth * 2.2, math.min(capW * 0.42, 8), capW - 2.0)
					local wallThick = math.clamp(pillarWidth, 2.4, 12)
					local noseR = wallThick * 0.5
					local straightW = math.max(totalWallW - wallThick, 1.0)
					local capDepth = math.max(wallThick + 1.6, 4.4)

					emitTaperedPierCap(pz, yTop, capH, capDepth, totalWallW)

					-- Badan pilar tengah + 2 hidung silinder membulat (cutwater pemecah arus sungai di kiri & kanan)
					local midWall = createPart(
						"BridgePillar",
						pillarColor,
						pillarMat,
						Vector3.new(straightW, shaftH, wallThick),
						CFrame.new(0, shaftBotY + shaftH * 0.5, pz)
					)
					midWall.Parent = targetContainer
					for _, sgn in { -1, 1 } do
						emitBeam(
							targetContainer,
							"BridgePillarNose",
							Vector3.new(sgn * straightW * 0.5, shaftBotY, pz),
							Vector3.new(sgn * straightW * 0.5, shaftTopY, pz),
							wallThick,
							wallThick,
							pillarColor,
							pillarMat,
							true
						)
					end

					-- Pile Cap (pangkal bertingkat di bawah badan pilar)
					local pileCapW = totalWallW + 3.6
					local pileCapD = wallThick + 3.6
					local trimH = math.min(0.65, pileCapH * 0.32)
					local trim = createPart(
						"BridgePileCapTrim",
						pillarColor,
						pillarMat,
						Vector3.new(totalWallW + 1.4, trimH, wallThick + 1.4),
						CFrame.new(0, shaftBotY - trimH * 0.5, pz)
					)
					trim.Parent = targetContainer
					local mainCapH = math.max(pileCapH - trimH, 0.5)
					local pileCap = createPart(
						"BridgePillarFooting",
						footingColor,
						pillarMat,
						Vector3.new(pileCapW, mainCapH, pileCapD),
						CFrame.new(0, yBot + pileGroupH + mainCapH * 0.5, pz)
					)
					pileCap.Parent = targetContainer

					-- Grup tiang pancang silinder di bawah Pile Cap (2 baris × N pancang, persis diagram Bina Marga)
					if pileGroupH > 0.6 then
						local pileDiam = math.clamp(wallThick * 0.32, 1.0, 2.2)
						local pilesPerRow = math.clamp(math.floor(pileCapW / (pileDiam * 2.2)), 2, 6)
						local spanX = math.max(pileCapW - pileDiam * 2.0, 1.0)
						local rowOffZ = math.max(pileCapD * 0.5 - pileDiam * 1.1, pileDiam * 0.7)
						for _, zSgn in { -1, 1 } do
							local rowZ = pz + zSgn * rowOffZ
							for pIdx = 0, pilesPerRow - 1 do
								local frac = if pilesPerRow == 1 then 0.5 else pIdx / (pilesPerRow - 1)
								local px = -spanX * 0.5 + frac * spanX
								emitBeam(
									targetContainer,
									"BridgePile",
									Vector3.new(px, yBot, rowZ),
									Vector3.new(px, yBot + pileGroupH, rowZ),
									pileDiam,
									pileDiam,
									footingColor,
									pillarMat,
									true
								)
							end
						end
					end

				elseif pillarStyle == "Arch" then
					-- Gaya Arch Viaduct: pilar tengah, abutment ujung padat, & lengkungan mitered WedgePart dibangun menyatu sesudah loop ini
					continue

				else
					-- Gaya Pier (Foto 3 & Foto 4 kiri): Tapered PierCap miring + Bearing pads + 1..6 tiang Round (bulat) atau Square (kotak)
					local capH = math.min(3.2, avail * 0.24)
					local footH = math.min(2.2, avail * 0.20)
					local shaftH = math.max(avail - capH - footH, 0.4)
					local maxDiamByCap = (capW - 1.2) / math.max(pillarCount, 1) * 0.92
					local colDiam = math.clamp(pillarWidth, 1.5, math.max(1.5, maxDiamByCap))
					local capDepth = math.max(colDiam + 1.5, 4.0)

					local outerColX = if pillarCount == 1 then 0 else math.max(capW * 0.5 - colDiam * 0.85 - 1.2, colDiam * 0.6)
					local coreSpanW = if pillarCount == 1
						then math.min(colDiam + 1.4, capW)
						else math.min(outerColX * 2 + colDiam + 1.0, capW)

					emitTaperedPierCap(pz, yTop, capH, capDepth, coreSpanW)

					-- Cek apakah tapak pondasi antar kolom saling berdekatan -> satukan jadi shared footing agar 0% Z-fighting
					local footDiam = colDiam + 2.6
					local colPitch = if pillarCount > 1 then (outerColX * 2) / (pillarCount - 1) else math.huge
					local useSharedFooting = pillarCount > 1 and colPitch < footDiam + 0.6

					if useSharedFooting then
						local sharedFoot = createPart(
							"BridgePillarFooting",
							footingColor,
							pillarMat,
							Vector3.new(math.min(outerColX * 2 + footDiam, capW + 2.0), footH, footDiam),
							CFrame.new(0, yBot + footH * 0.5, pz)
						)
						sharedFoot.Parent = targetContainer
					end

					for c = 0, pillarCount - 1 do
						local frac = if pillarCount == 1 then 0.5 else c / (pillarCount - 1)
						local cx = if pillarCount == 1 then 0 else (-outerColX + frac * (2 * outerColX))
						if pillarShape == "Square" then
							local col = createPart(
								"BridgePillar",
								pillarColor,
								pillarMat,
								Vector3.new(colDiam, shaftH, colDiam),
								CFrame.new(cx, yBot + footH + shaftH * 0.5, pz)
							)
							col.Parent = targetContainer
							if not useSharedFooting then
								local ft = createPart(
									"BridgePillarFooting",
									footingColor,
									pillarMat,
									Vector3.new(footDiam, footH, footDiam),
									CFrame.new(cx, yBot + footH * 0.5, pz)
								)
								ft.Parent = targetContainer
							end
						else
							emitBeam(
								targetContainer,
								"BridgePillar",
								Vector3.new(cx, yBot + footH, pz),
								Vector3.new(cx, yTop - capH, pz),
								colDiam,
								colDiam,
								pillarColor,
								pillarMat,
								true
							)
							if not useSharedFooting then
								-- Tapak pondasi silinder bulat (persis Foto 3!)
								emitBeam(
									targetContainer,
									"BridgePillarFooting",
									Vector3.new(cx, yBot, pz),
									Vector3.new(cx, yBot + footH, pz),
									footDiam,
									footDiam,
									footingColor,
									pillarMat,
									true
								)
							end
						end
					end
				end

				if idx % 6 == 0 then
					parameters:Pause()
				end
			end

			-- Gaya Arch Viaduct: dinding & abutment penuh selebar dek (archW = width, naik penuh ke Y = 0),
			-- lis batu Cornice menutupi sisi samping dek/trotoar, serta busur & impost trim batu bersih tanpa tekstur miring!
			if pillarStyle == "Arch" then
				local pierThick = math.clamp(pillarWidth, 2.0, math.min(pillarSpacing * 0.42, 18))
				local halfPierT = pierThick * 0.5
				local archW = width
				local yCrown = bottom
				local isTiledMat = pillarMat == Enum.Material.Brick
					or pillarMat == Enum.Material.Cobblestone
					or pillarMat == Enum.Material.WoodPlanks
					or pillarMat == Enum.Material.Slate
				local trimMat = if isTiledMat then Enum.Material.Concrete else pillarMat
				local archTrimColor = pillarColor:Lerp(Color3.fromRGB(228, 224, 218), 0.22)
				local stoneAccentColor = pillarColor:Lerp(Color3.fromRGB(168, 165, 160), 0.24)
				local ringDepth = 0.24
				local ringH = 0.65

				-- Lis pinggir batu bertingkat (Cornice) sepanjang jembatan: menyatukan parapet, sisi trotoar, & dinding arch!
				for _, sgn in { -1, 1 } do
					local topY = sideTopY(sgn) + 0.06
					local upperBotY = bottom - 0.55
					local upperH = math.max(topY - upperBotY, 0.6)
					local corniceTop = createPart(
						"BridgeArchCornice",
						archTrimColor,
						trimMat,
						Vector3.new(0.28, upperH, length),
						CFrame.new(sgn * (halfWidth + 0.14), upperBotY + upperH * 0.5, 0)
					)
					corniceTop.Parent = targetContainer
					local subH = 0.36
					local corniceSub = createPart(
						"BridgeArchCorniceSub",
						stoneAccentColor,
						trimMat,
						Vector3.new(0.16, subH, length),
						CFrame.new(sgn * (halfWidth + 0.08), upperBotY - subH * 0.5, 0)
					)
					corniceSub.Parent = targetContainer
				end

				-- Pastikan minimal 2 titik tumpuan (kiri & kanan) agar jembatan pendek pun tetap punya 1 lengkungan penuh + 2 ujung padat!
				local archPierZs: { number } = {}
				if #pillarZs >= 2 then
					for _, pz in pillarZs do
						table.insert(archPierZs, pz)
					end
				else
					local inset = math.min(math.max(pierThick * 1.1, 6), halfZ * 0.45)
					archPierZs = { -halfZ + inset, halfZ - inset }
				end

				-- Hitung 1 tinggi springline bersama agar semua lengkungan & pelat impost bertemu 0.000 st
				-- dan puncak busur tetap punya jarak rapi di bawah cornice (-0.91 st)!
				local bayClearSpan = math.max(math.abs(archPierZs[2] - archPierZs[1]) - pierThick, 2.0)
				local minAvailAll = math.huge
				for idx = 1, #archPierZs do
					local hAt = nearestPillarHeight(archPierZs[idx])
					local av = math.max(hAt - 2.8, 2.0)
					if av < minAvailAll then
						minAvailAll = av
					end
				end
				if minAvailAll == math.huge then
					minAvailAll = math.max(pillarHeight - 2.8, 2.0)
				end
				local sharedRise = math.clamp(bayClearSpan * 0.36, 2.4, math.max(minAvailAll * 0.70, 2.4))
				local sharedCrownT = math.max(math.min(sharedRise * 0.22, 2.6), 2.0)
				local sharedEffRise = math.max(sharedRise - sharedCrownT, 1.2)
				local sharedYSpring = yCrown - sharedCrownT - sharedEffRise

				-- Helper menggambar 1 blok abutment/pilar padat antara z0..z1 (padLeft/padRight = 0 di tepi ujung jembatan agar 100% rata!)
				local function emitArchSolidBlock(z0: number, z1: number, pH: number, blockName: string, padLeft: number, padRight: number)
					local zLen = z1 - z0
					if zLen < 0.2 then
						return
					end
					local zMid = (z0 + z1) * 0.5
					local yBot = bottom - pH
					local avail = yCrown - yBot
					if avail <= 1.2 then
						local padH = math.max(pH, 0.8)
						local pad = createPart(blockName, pillarColor, pillarMat, Vector3.new(archW, padH, zLen), CFrame.new(0, bottom - padH * 0.5, zMid))
						pad.Parent = targetContainer
						return
					end
					local footH = math.min(2.2, avail * 0.18)
					local shaftH = math.max(avail - footH, 0.5)
					local shaft = createPart(
						blockName,
						pillarColor,
						pillarMat,
						Vector3.new(archW, shaftH, zLen),
						CFrame.new(0, yBot + footH + shaftH * 0.5, zMid)
					)
					shaft.Parent = targetContainer

					local impostH = math.min(0.95, math.max(avail * 0.055, 0.45))
					if sharedYSpring - impostH > yBot + footH + 0.4 then
						local impZ0 = z0 - 0.42 * padLeft
						local impZ1 = z1 + 0.42 * padRight
						local impost = createPart(
							"BridgeArchImpost",
							archTrimColor,
							trimMat,
							Vector3.new(archW + 0.7, impostH, impZ1 - impZ0),
							CFrame.new(0, sharedYSpring + 0.06 - impostH * 0.5, (impZ0 + impZ1) * 0.5)
						)
						impost.Parent = targetContainer
					end

					local ftZ0 = z0 - 0.75 * padLeft
					local ftZ1 = z1 + 0.75 * padRight
					local foot = createPart(
						"BridgePillarFooting",
						stoneAccentColor,
						trimMat,
						Vector3.new(archW + 1.5, footH, ftZ1 - ftZ0),
						CFrame.new(0, yBot + footH * 0.5, (ftZ0 + ftZ1) * 0.5)
					)
					foot.Parent = targetContainer
				end

				-- 1) Bangun abutment ujung kiri (padat & rata persis di -halfZ),
				--    pilar-pilar tengah, dan abutment ujung kanan (padat & rata persis di +halfZ)
				local leftPillarH = nearestPillarHeight(archPierZs[1])
				emitArchSolidBlock(-halfZ, archPierZs[1] + halfPierT, leftPillarH, "BridgeAbutment", 0, 1)

				for idx = 2, #archPierZs - 1 do
					local pz = archPierZs[idx]
					local nearTower = false
					for _, tz in towerZs do
						if math.abs(pz - tz) < 12 then
							nearTower = true
							break
						end
					end
					if not nearTower then
						emitArchSolidBlock(pz - halfPierT, pz + halfPierT, nearestPillarHeight(pz), "BridgePillar", 1, 1)
					end
				end

				local rightPillarH = nearestPillarHeight(archPierZs[#archPierZs])
				emitArchSolidBlock(archPierZs[#archPierZs] - halfPierT, halfZ, rightPillarH, "BridgeAbutment", 1, 0)

				-- Helper 2 WedgePart membentuk 1 segitiga presisi di ruang 3D (trim batu bersih, 0% Cylinder, 0% takikan!)
				local function emitArchRingTri(pa: Vector3, pb: Vector3, pc: Vector3, thickness: number)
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
					if crossV.Magnitude < 1e-4 * ab.Magnitude * ac.Magnitude or crossV.Magnitude < 1e-6 then
						return
					end
					local right = crossV.Unit
					local up = bc:Cross(right).Unit
					local back = bc.Unit
					local height = math.abs(ab:Dot(up))
					if height < 1e-3 then
						return
					end
					local function emitW(pos: Vector3, rx: Vector3, vz: Vector3, depth: number)
						if depth < 1e-3 then
							return
						end
						local w = Instance.new("WedgePart")
						w.Anchored = true
						w.TopSurface = SMOOTH
						w.BottomSurface = SMOOTH
						w.Name = "BridgeArchRing"
						w.Color = archTrimColor
						w.Material = trimMat
						w.Size = Vector3.new(thickness, height, depth)
						w.CFrame = CFrame.fromMatrix(pos, rx, up, vz)
						w.Parent = targetContainer
					end
					emitW((a2 + b2) * 0.5, right, back, math.abs(ab:Dot(back)))
					emitW((a2 + c2) * 0.5, -right, -back, math.abs(ac:Dot(back)))
				end

				-- 2) Lengkungan penuh antar setiap pasangan pilar/abutment (24..36 segmen + list busur trim batu 100% WedgePart!)
				for idx = 1, #archPierZs - 1 do
					local zA = archPierZs[idx] + halfPierT
					local zB = archPierZs[idx + 1] - halfPierT
					local clearSpan = zB - zA
					if clearSpan > 1.5 then
						local segs = math.clamp(math.ceil(clearSpan / 1.8), 24, 36)
						local zCenter = (zA + zB) * 0.5
						local halfSpan = clearSpan * 0.5
						local ptsZ, ptsY = {}, {}
						local outZ, outY = {}, {}

						-- Hitung titik kurva dalam (I) & titik kurva luar mitered (O) memakai normal analitik elips
						for k = 0, segs do
							local th = (k / segs) * math.pi
							local cosT = math.cos(th)
							local sinT = math.sin(th)
							local iz = zCenter - halfSpan * cosT
							local iy = sharedYSpring + sharedEffRise * sinT
							ptsZ[k + 1] = iz
							ptsY[k + 1] = iy
							local nzRaw = -sharedEffRise * cosT
							local nyRaw = halfSpan * sinT
							local nLen = math.sqrt(nzRaw * nzRaw + nyRaw * nyRaw)
							local nz = if nLen > 1e-4 then nzRaw / nLen else 0
							local ny = if nLen > 1e-4 then nyRaw / nLen else 1
							outZ[k + 1] = iz + nz * ringH
							outY[k + 1] = iy + ny * ringH
						end

						for s = 1, segs do
							local z0, z1 = ptsZ[s], ptsZ[s + 1]
							local dz = z1 - z0
							if dz < 0.02 then
								continue
							end
							local y0, y1 = ptsY[s], ptsY[s + 1]
							local yHigh, yLow = math.max(y0, y1), math.min(y0, y1)
							local dy = yHigh - yLow
							local zMid = (z0 + z1) * 0.5

							if dy >= 0.05 then
								local hRect = yCrown - yHigh
								if hRect > 0.02 then
									local rect = createPart(
										"BridgeArchSpandrel",
										pillarColor,
										pillarMat,
										Vector3.new(archW, hRect, dz),
										CFrame.new(0, yHigh + hRect * 0.5, zMid)
									)
									rect.Parent = targetContainer
								end
								local w = Instance.new("WedgePart")
								w.Anchored = true
								w.TopSurface = SMOOTH
								w.BottomSurface = SMOOTH
								w.Name = "BridgeArchVault"
								w.Color = pillarColor
								w.Material = pillarMat
								local lookDir = if y1 > y0 then Vector3.zAxis else -Vector3.zAxis
								local upDir = Vector3.new(0, -1, 0)
								local rightDir = lookDir:Cross(upDir)
								w.Size = Vector3.new(archW, dy, dz)
								w.CFrame = CFrame.fromMatrix(
									Vector3.new(0, yLow + dy * 0.5, zMid),
									rightDir,
									upDir,
									-lookDir
								)
								w.Parent = targetContainer
							else
								local yAvg = (y0 + y1) * 0.5
								local hRect = math.max(yCrown - yAvg, 0.4)
								local rect = createPart(
									"BridgeArchSpandrel",
									pillarColor,
									pillarMat,
									Vector3.new(archW, hRect, dz),
									CFrame.new(0, yCrown - hRect * 0.5, zMid)
								)
								rect.Parent = targetContainer
							end

							-- List busur trapesium mitered persis di luar ±halfWidth (0% Z-fighting dengan dinding bata!)
							local oz0, oy0 = outZ[s], outY[s]
							local oz1, oy1 = outZ[s + 1], outY[s + 1]
							for _, sgn in { -1, 1 } do
								local rx = sgn * (halfWidth + ringDepth * 0.5)
								local pI0 = Vector3.new(rx, y0, z0)
								local pI1 = Vector3.new(rx, y1, z1)
								local pO1 = Vector3.new(rx, oy1, oz1)
								local pO0 = Vector3.new(rx, oy0, oz0)
								emitArchRingTri(pI0, pI1, pO1, ringDepth)
								emitArchRingTri(pI0, pO1, pO0, ringDepth)
							end
						end
						parameters:Pause()
					end
				end
			end
		end
	end,
}

return Generator
