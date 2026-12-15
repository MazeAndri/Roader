--!strict
-- RoaderGeneratorSource.luau
-- Menyimpan kode sumber self-contained untuk ModuleScript `RoaderGenerator` yang dipakai ProceduralModel.
-- Dibuat self-contained agar tetap berjalan 100% stabil di dalam sandbox ProceduralModel native Roblox
-- bahkan saat Place dibuka tanpa plugin Roader aktif!

local RoaderGeneratorSource = {}

RoaderGeneratorSource.Version = "1.0.1"

RoaderGeneratorSource.Source = [==[
--!strict
-- RoaderGenerator (Auto-managed by Roader Plugin v1.0.0)
-- Generator native ProceduralModel untuk segmen jalan, persimpangan T/X, ketebalan padat ke bawah (-Y),
-- Side Path kiri/kanan, Lane Markings, Guardrail, dan Roadside Props.

local RoaderGenerator = {}

RoaderGenerator.Attributes = {
	RoaderType = "Segment",
	Preset = "PebblePath",
	EndOffset = Vector3.new(0, 0, -48),
	StartYaw = 0,
	StartGrade = 0,
	StartBank = 0,
	EndYaw = 0,
	EndGrade = 0,
	EndBank = 0,
	Lanes = 1,
	LaneWidth = 16,
	RoadThickness = 2,
	SidePathWidth = 0,
	SidePathHeight = 0.4,
	SidePathSide = "Both",
	LaneMarkings = "None",
	Guardrail = "None",
	AutoProps = "None",
	PropSpacing = 40,
}

local PRESETS = {
	PebblePath = {
		RoadMaterial = Enum.Material.Pebble,
		RoadColor = Color3.fromRGB(166, 164, 160),
		SidePathMaterial = Enum.Material.Concrete,
		SidePathColor = Color3.fromRGB(134, 132, 128),
		CurbColor = Color3.fromRGB(115, 114, 110),
		MarkingColor = Color3.fromRGB(236, 236, 232),
		CenterMarkingColor = Color3.fromRGB(228, 188, 68),
	},
}

local function getPreset(id: any)
	if type(id) == "string" and PRESETS[id] then
		return PRESETS[id]
	end
	return PRESETS.PebblePath
end

local function clampNum(v: any, minV: number, maxV: number, fallback: number): number
	if type(v) ~= "number" or v ~= v then
		return fallback
	end
	return math.clamp(v, minV, maxV)
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	mat: Enum.Material,
	color: Color3,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = mat
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.CanCollide = if canCollide == nil then true else canCollide
	p.Parent = parent
	return p
end

local function evalHermite(p0: Vector3, m0: Vector3, p1: Vector3, m1: Vector3, t: number): (Vector3, Vector3)
	local t2 = t * t
	local t3 = t2 * t
	local pos = p0 * (2 * t3 - 3 * t2 + 1)
		+ m0 * (t3 - 2 * t2 + t)
		+ p1 * (-2 * t3 + 3 * t2)
		+ m1 * (t3 - t2)
	local deriv = p0 * (6 * t2 - 6 * t)
		+ m0 * (3 * t2 - 4 * t + 1)
		+ p1 * (-6 * t2 + 6 * t)
		+ m1 * (3 * t2 - 2 * t)
	return pos, deriv
end

local function makeNodeCF(pos: Vector3, yawDeg: number, gradeDeg: number, bankDeg: number): CFrame
	return CFrame.new(pos) * CFrame.fromOrientation(math.rad(gradeDeg), math.rad(yawDeg), math.rad(bankDeg))
end

local function buildFrame(pos: Vector3, look: Vector3, bankDeg: number): (CFrame, Vector3, Vector3, Vector3)
	local worldUp = Vector3.yAxis
	if math.abs(look:Dot(worldUp)) > 0.98 then
		worldUp = Vector3.zAxis
	end
	local baseRight = look:Cross(worldUp).Unit
	local baseUp = baseRight:Cross(look).Unit
	local b = math.rad(bankDeg)
	local right = (baseRight * math.cos(b) + baseUp * math.sin(b)).Unit
	local up = right:Cross(look).Unit
	return CFrame.fromMatrix(pos, right, up, -look), right, up, look
end

-- Menambahkan garis marka berbasis SurfaceGui (mode Textured) agar sangat hemat Part.
local function applyTexturedMarkings(
	roadPart: Part,
	lanes: number,
	roadWidth: number,
	segLen: number,
	edgeColor: Color3,
	centerColor: Color3
)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "RoadMarkings"
	sg.Face = Enum.NormalId.Top
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 16
	sg.LightInfluence = 1
	sg.ZOffset = 0.01
	sg.ClipsDescendants = true
	sg.Parent = roadPart

	-- Garis tepi kiri & kanan
	local edgeW = math.clamp(0.45 / roadWidth, 0.012, 0.05)
	for _, xPos in ipairs({ 0.025, 1 - 0.025 - edgeW }) do
		local line = Instance.new("Frame")
		line.BackgroundColor3 = edgeColor
		line.BorderSizePixel = 0
		line.Size = UDim2.fromScale(edgeW, 1)
		line.Position = UDim2.fromScale(xPos, 0)
		line.Parent = sg
	end

	-- Garis pemisah antar lajur jika Lanes >= 2
	if lanes >= 2 then
		for laneIdx = 1, lanes - 1 do
			local frac = laneIdx / lanes
			local isCenter = math.abs(frac - 0.5) < 0.01
			if isCenter and lanes >= 2 then
				-- Garis tengah kuning ganda untuk >= 4 lajur, tunggal kuning putus-putus untuk 2 lajur
				if lanes >= 4 then
					for _, off in ipairs({ -0.012, 0.006 }) do
						local cLine = Instance.new("Frame")
						cLine.BackgroundColor3 = centerColor
						cLine.BorderSizePixel = 0
						cLine.Size = UDim2.fromScale(0.008, 1)
						cLine.Position = UDim2.fromScale(frac + off, 0)
						cLine.Parent = sg
					end
				else
					local dashCount = math.max(1, math.floor(segLen / 10))
					local step = 1 / dashCount
					for d = 0, dashCount - 1 do
						local dash = Instance.new("Frame")
						dash.BackgroundColor3 = centerColor
						dash.BorderSizePixel = 0
						dash.Size = UDim2.fromScale(0.012, step * 0.52)
						dash.Position = UDim2.fromScale(frac - 0.006, d * step + step * 0.24)
						dash.Parent = sg
					end
				end
			else
				local dashCount = math.max(1, math.floor(segLen / 10))
				local step = 1 / dashCount
				for d = 0, dashCount - 1 do
					local dash = Instance.new("Frame")
					dash.BackgroundColor3 = edgeColor
					dash.BorderSizePixel = 0
					dash.Size = UDim2.fromScale(0.01, step * 0.48)
					dash.Position = UDim2.fromScale(frac - 0.005, d * step + step * 0.26)
					dash.Parent = sg
				end
			end
		end
	end
end

-- Menambahkan garis marka berbasis Part tipis (mode Parts) yang menempel rapi di permukaan atas jalan.
local function buildPartMarkings(
	parent: Instance,
	segCF: CFrame,
	lanes: number,
	roadWidth: number,
	segLen: number,
	edgeColor: Color3,
	centerColor: Color3,
	distAccum: number
)
	local markThick = 0.05
	local yOff = markThick * 0.5 + 0.005
	local edgeOffset = roadWidth * 0.5 - 0.75

	-- Garis tepi putih kiri & kanan
	for _, sign in ipairs({ -1, 1 }) do
		local cf = segCF * CFrame.new(sign * edgeOffset, yOff, 0)
		makePart(parent, "EdgeMark", Vector3.new(0.42, markThick, segLen), cf, Enum.Material.SmoothPlastic, edgeColor, false)
	end

	-- Garis pembagi lajur
	if lanes >= 2 then
		for laneIdx = 1, lanes - 1 do
			local xLocal = -roadWidth * 0.5 + (roadWidth / lanes) * laneIdx
			local isCenter = math.abs(xLocal) < 0.05
			if isCenter and lanes >= 4 then
				for _, dx in ipairs({ -0.35, 0.35 }) do
					local cf = segCF * CFrame.new(xLocal + dx, yOff, 0)
					makePart(parent, "CenterMark", Vector3.new(0.32, markThick, segLen), cf, Enum.Material.SmoothPlastic, centerColor, false)
				end
			else
				-- Pola putus-putus merata sepanjang segmen (mendukung segmen lurus panjang maupun segmen kurva pendek!)
				local cycle = 12
				local dashLenTarget = 6
				local col = if isCenter then centerColor else edgeColor
				if segLen >= cycle then
					local localCursor = -(segLen * 0.5) + dashLenTarget * 0.5
					while localCursor <= (segLen * 0.5 - dashLenTarget * 0.35) do
						local cf = segCF * CFrame.new(xLocal, yOff, localCursor)
						makePart(parent, "LaneDash", Vector3.new(0.34, markThick, dashLenTarget), cf, Enum.Material.SmoothPlastic, col, false)
						localCursor += cycle
					end
				else
					local phase = distAccum % cycle
					if phase < 6.5 then
						local dashLen = math.min(segLen, 6.2)
						local cf = segCF * CFrame.new(xLocal, yOff, 0)
						makePart(parent, "LaneDash", Vector3.new(0.34, markThick, dashLen), cf, Enum.Material.SmoothPlastic, col, false)
					end
				end
			end
		end
	end
end

-- Membangun prop pinggir jalan (tiang lampu jalan atau bollard) tegak lurus gravitasi.
local function buildRoadsideProp(parent: Instance, propType: string, anchorPos: Vector3, outwardDir: Vector3)
	local flatOut = Vector3.new(outwardDir.X, 0, outwardDir.Z)
	if flatOut.Magnitude < 1e-3 then
		flatOut = Vector3.xAxis
	else
		flatOut = flatOut.Unit
	end
	local inward = -flatOut

	if propType == "StreetLamp" then
		local poleH = 14
		local baseCF = CFrame.lookAt(anchorPos, anchorPos + inward, Vector3.yAxis)
		makePart(parent, "LampBase", Vector3.new(1.1, 0.8, 1.1), baseCF * CFrame.new(0, 0.4, 0), Enum.Material.Concrete, Color3.fromRGB(92, 95, 100), true)
		makePart(parent, "LampPole", Vector3.new(0.45, poleH, 0.45), baseCF * CFrame.new(0, poleH * 0.5, 0), Enum.Material.Metal, Color3.fromRGB(62, 66, 74), true)
		makePart(parent, "LampArm", Vector3.new(0.35, 0.35, 3.6), baseCF * CFrame.new(0, poleH - 0.25, -1.7), Enum.Material.Metal, Color3.fromRGB(62, 66, 74), false)
		local head = makePart(parent, "LampGlow", Vector3.new(0.85, 0.25, 1.5), baseCF * CFrame.new(0, poleH - 0.5, -3.1), Enum.Material.Neon, Color3.fromRGB(255, 232, 185), false)
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 226, 175)
		pl.Brightness = 1.6
		pl.Range = 36
		pl.Parent = head
	elseif propType == "Bollard" then
		local baseCF = CFrame.lookAt(anchorPos, anchorPos + inward, Vector3.yAxis)
		makePart(parent, "BollardBody", Vector3.new(0.65, 3.2, 0.65), baseCF * CFrame.new(0, 1.6, 0), Enum.Material.Metal, Color3.fromRGB(58, 62, 70), true)
		makePart(parent, "BollardStrip", Vector3.new(0.7, 0.35, 0.7), baseCF * CFrame.new(0, 2.75, 0), Enum.Material.Neon, Color3.fromRGB(245, 190, 72), false)
	end
end

-- Membangun segmen lurus atau kurva penuh dengan ketebalan padat ke bawah (-Y) dan Side Path.
local function generateSegment(attrs: { [string]: any }, outFolder: Instance)
	local preset = getPreset(attrs.Preset)
	local endOffset = if typeof(attrs.EndOffset) == "Vector3" then attrs.EndOffset else Vector3.new(0, 0, -48)
	local startYaw = clampNum(attrs.StartYaw, -360, 360, 0)
	local startGrade = clampNum(attrs.StartGrade, -45, 45, 0)
	local startBank = clampNum(attrs.StartBank, -40, 40, 0)
	local endYaw = clampNum(attrs.EndYaw, -360, 360, 0)
	local endGrade = clampNum(attrs.EndGrade, -45, 45, 0)
	local endBank = clampNum(attrs.EndBank, -40, 40, 0)

	local lanes = math.floor(clampNum(attrs.Lanes, 1, 8, 1) + 0.5)
	local laneWidth = clampNum(attrs.LaneWidth, 4, 48, 16)
	local roadThickness = clampNum(attrs.RoadThickness, 0.2, 120, 2)
	local sidePathWidth = clampNum(attrs.SidePathWidth, 0, 32, 0)
	local sidePathHeight = clampNum(attrs.SidePathHeight, 0, 6, 0.4)
	local sidePathSide = if type(attrs.SidePathSide) == "string" then attrs.SidePathSide else "Both"
	local laneMarkings = if type(attrs.LaneMarkings) == "string" then attrs.LaneMarkings else "None"
	local guardrail = if type(attrs.Guardrail) == "string" then attrs.Guardrail else "None"
	local autoProps = if type(attrs.AutoProps) == "string" then attrs.AutoProps else "None"
	local propSpacing = clampNum(attrs.PropSpacing, 12, 160, 40)

	local hasLeftPath = sidePathWidth > 0.05 and (sidePathSide == "Both" or sidePathSide == "Left")
	local hasRightPath = sidePathWidth > 0.05 and (sidePathSide == "Both" or sidePathSide == "Right")
	local hasLeftRail = guardrail == "Both" or guardrail == "Left"
	local hasRightRail = guardrail == "Both" or guardrail == "Right"

	local roadWidth = lanes * laneWidth
	local totalSpanWidth = roadWidth
		+ (if hasLeftPath then sidePathWidth else 0)
		+ (if hasRightPath then sidePathWidth else 0)

	local p0 = Vector3.zero
	local p1 = endOffset
	local cf0 = makeNodeCF(p0, startYaw, startGrade, startBank)
	local cf1 = makeNodeCF(p1, endYaw, endGrade, endBank)
	local look0 = cf0.LookVector
	local look1 = cf1.LookVector

	local chord = (p1 - p0).Magnitude
	if chord < 0.2 then
		makePart(outFolder, "RoadSurface_0", Vector3.new(roadWidth, roadThickness, 4), cf0 * CFrame.new(0, -roadThickness * 0.5, 0), preset.RoadMaterial, preset.RoadColor, true)
		return
	end

	local tangentScale = math.max(chord * 0.95, 1.0)
	local m0 = look0 * tangentScale
	local m1 = look1 * tangentScale

	-- Adaptive subdivision otomatis (tanpa Detail Level manual!)
	local chordDir = (p1 - p0).Unit
	local angleBend = math.acos(math.clamp(look0:Dot(chordDir), -1, 1))
		+ math.acos(math.clamp(look1:Dot(chordDir), -1, 1))
		+ math.acos(math.clamp(look0:Dot(look1), -1, 1)) * 0.5
	local bankDiff = math.abs(endBank - startBank)

	local steps = 1
	if angleBend >= 0.015 or bankDiff >= 0.25 then
		local widthFactor = math.clamp(totalSpanWidth / 16, 0.75, 2.5)
		local sAngle = math.ceil((math.deg(angleBend) / 4.5) * math.sqrt(widthFactor))
		local sBank = math.ceil(bankDiff / 3.0)
		local sLen = math.ceil(chord / 10)
		steps = math.clamp(math.max(sAngle, sBank, math.min(sLen, 24), 4), 1, 72)
	end

	-- Kumpulkan sample frames sepanjang kurva
	local frames = table.create(steps + 1)
	for i = 0, steps do
		local t = i / steps
		local pos, deriv = evalHermite(p0, m0, p1, m1, t)
		local look = if deriv.Magnitude > 1e-4 then deriv.Unit else look0
		local smoothT = t * t * (3 - 2 * t)
		local bankNow = startBank + (endBank - startBank) * smoothT
		local cf, r, u, l = buildFrame(pos, look, bankNow)
		frames[i + 1] = { CF = cf, Pos = pos, Right = r, Up = u, Look = l }
	end

	local distAccum = 0
	local nextPropDist = propSpacing * 0.5
	local nextPostDist = 0

	for i = 1, steps do
		local f0 = frames[i]
		local f1 = frames[i + 1]

		local midPos = (f0.Pos + f1.Pos) * 0.5
		local segVec = f1.Pos - f0.Pos
		local centerLen = segVec.Magnitude
		if centerLen < 0.01 then
			continue
		end
		local segLook = segVec.Unit
		local avgUp = (f0.Up + f1.Up).Unit
		local segRight = segLook:Cross(avgUp).Unit
		local segUp = segRight:Cross(segLook).Unit

		-- Offset mikro bergantian agar tikungan tajam bebas Z-fighting (termasuk untuk SurfaceGui markings)
		local zFightOff = if (i % 2 == 0) then -0.005 else 0
		local segTopCF = CFrame.fromMatrix(midPos + segUp * zFightOff, segRight, segUp, -segLook)

		-- Hitung panjang tepi terluar agar tikungan rapat tanpa celah segitiga!
		local halfRoad = roadWidth * 0.5
		local dRoadL = ((f1.Pos - f1.Right * halfRoad) - (f0.Pos - f0.Right * halfRoad)).Magnitude
		local dRoadR = ((f1.Pos + f1.Right * halfRoad) - (f0.Pos + f0.Right * halfRoad)).Magnitude
		local roadSegLen = math.max(centerLen, dRoadL, dRoadR) + (if steps > 1 then 0.06 else 0)

		-- 1. BADAN JALAN UTAMA: Permukaan atas tepat di elevasi node, ketebalan penuh ke BAWAH (-Y)!
		local roadCenterCF = segTopCF * CFrame.new(0, -roadThickness * 0.5, 0)
		local roadPart = makePart(
			outFolder,
			"RoadSurface_" .. tostring(i),
			Vector3.new(roadWidth, roadThickness, roadSegLen),
			roadCenterCF,
			preset.RoadMaterial,
			preset.RoadColor,
			true
		)

		-- 2. LANE MARKINGS
		if laneMarkings == "Textured" then
			applyTexturedMarkings(roadPart, lanes, roadWidth, roadSegLen, preset.MarkingColor, preset.CenterMarkingColor)
		elseif laneMarkings == "Parts" then
			buildPartMarkings(outFolder, segTopCF, lanes, roadWidth, roadSegLen, preset.MarkingColor, preset.CenterMarkingColor, distAccum)
		end

		-- 3. SIDE PATH / TROTOAR KIRI & KANAN (ketebalan ikut turun penuh sampai dasar RoadThickness!)
		local sideTotalThick = roadThickness + sidePathHeight
		local sideYOffset = (sidePathHeight - roadThickness) * 0.5

		if hasLeftPath then
			local outDist = halfRoad + sidePathWidth
			local dSideL = ((f1.Pos - f1.Right * outDist) - (f0.Pos - f0.Right * outDist)).Magnitude
			local sideLen = math.max(roadSegLen, dSideL) + (if steps > 1 then 0.08 else 0)
			local sideCF = segTopCF * CFrame.new(-(halfRoad + sidePathWidth * 0.5), sideYOffset, 0)
			makePart(outFolder, "SidePathL_" .. tostring(i), Vector3.new(sidePathWidth, sideTotalThick, sideLen), sideCF, preset.SidePathMaterial, preset.SidePathColor, true)
		end

		if hasRightPath then
			local outDist = halfRoad + sidePathWidth
			local dSideR = ((f1.Pos + f1.Right * outDist) - (f0.Pos + f0.Right * outDist)).Magnitude
			local sideLen = math.max(roadSegLen, dSideR) + (if steps > 1 then 0.08 else 0)
			local sideCF = segTopCF * CFrame.new(halfRoad + sidePathWidth * 0.5, sideYOffset, 0)
			makePart(outFolder, "SidePathR_" .. tostring(i), Vector3.new(sidePathWidth, sideTotalThick, sideLen), sideCF, preset.SidePathMaterial, preset.SidePathColor, true)
		end

		-- 4. GUARDRAIL (Rel pembatas jalan + tiang penyangga mengikuti tepi terluar)
		local function addRail(sideSign: number, hasPathOnSide: boolean)
			local edgeDist = halfRoad + (if hasPathOnSide then sidePathWidth - 0.45 else 0.35)
			local liftY = (if hasPathOnSide then sidePathHeight else 0) + 2.2
			local a0 = f0.Pos + f0.Right * (sideSign * edgeDist) + f0.Up * liftY
			local a1 = f1.Pos + f1.Right * (sideSign * edgeDist) + f1.Up * liftY
			local rLen = (a1 - a0).Magnitude
			if rLen > 0.05 then
				local railCF = CFrame.lookAt((a0 + a1) * 0.5, a1, segUp)
				makePart(outFolder, "Guardrail_" .. (if sideSign < 0 then "L" else "R"), Vector3.new(0.32, 0.85, rLen + 0.06), railCF, Enum.Material.DiamondPlate, Color3.fromRGB(168, 174, 182), true)
			end
			if distAccum >= nextPostDist or i == 1 or i == steps then
				local postBaseY = if hasPathOnSide then sidePathHeight else 0
				local postH = 2.6
				local postPos = f0.Pos + f0.Right * (sideSign * edgeDist) + f0.Up * (postBaseY + postH * 0.5)
				local postCF = CFrame.fromMatrix(postPos, f0.Right, f0.Up, -f0.Look)
				makePart(outFolder, "GuardPost", Vector3.new(0.36, postH, 0.36), postCF, Enum.Material.Metal, Color3.fromRGB(108, 114, 122), true)
			end
		end

		if hasLeftRail then
			addRail(-1, hasLeftPath)
		end
		if hasRightRail then
			addRail(1, hasRightPath)
		end
		if distAccum >= nextPostDist then
			nextPostDist = distAccum + 10
		end

		-- 5. AUTO ROADSIDE PROPS (Lampu Jalan / Bollard)
		if autoProps ~= "None" and (distAccum + centerLen) >= nextPropDist then
			local localT = math.clamp((nextPropDist - distAccum) / centerLen, 0, 1)
			local pAt = f0.Pos:Lerp(f1.Pos, localT)
			local rAt = f0.Right:Lerp(f1.Right, localT).Unit
			local uAt = f0.Up:Lerp(f1.Up, localT).Unit

			local propSideDistL = halfRoad + (if hasLeftPath then sidePathWidth - 0.9 else 1.6)
			local propSideDistR = halfRoad + (if hasRightPath then sidePathWidth - 0.9 else 1.6)
			local propLiftL = if hasLeftPath then sidePathHeight else 0
			local propLiftR = if hasRightPath then sidePathHeight else 0

			-- Pasang selang-seling kiri-kanan untuk Lamp, atau kedua sisi untuk Bollard
			if autoProps == "Bollard" then
				buildRoadsideProp(outFolder, autoProps, pAt - rAt * propSideDistL + uAt * propLiftL, -rAt)
				buildRoadsideProp(outFolder, autoProps, pAt + rAt * propSideDistR + uAt * propLiftR, rAt)
			else
				local useRight = math.floor(nextPropDist / propSpacing) % 2 == 0
				if useRight then
					buildRoadsideProp(outFolder, autoProps, pAt + rAt * propSideDistR + uAt * propLiftR, rAt)
				else
					buildRoadsideProp(outFolder, autoProps, pAt - rAt * propSideDistL + uAt * propLiftL, -rAt)
				end
			end
			nextPropDist += propSpacing
		end

		distAccum += centerLen
	end
end

-- Membangun Persimpangan T (3 arah) dan Persimpangan X (4 arah) dengan ketebalan padat ke bawah (-Y).
local function generateJunction(attrs: { [string]: any }, outFolder: Instance, isFourWay: boolean)
	local preset = getPreset(attrs.Preset)
	local lanes = math.floor(clampNum(attrs.Lanes, 1, 8, 1) + 0.5)
	local laneWidth = clampNum(attrs.LaneWidth, 4, 48, 16)
	local roadThickness = clampNum(attrs.RoadThickness, 0.2, 120, 2)
	local sidePathWidth = clampNum(attrs.SidePathWidth, 0, 32, 0)
	local sidePathHeight = clampNum(attrs.SidePathHeight, 0, 6, 0.4)
	local sidePathSide = if type(attrs.SidePathSide) == "string" then attrs.SidePathSide else "Both"
	local laneMarkings = if type(attrs.LaneMarkings) == "string" then attrs.LaneMarkings else "None"

	local roadWidth = lanes * laneWidth
	local halfRoad = roadWidth * 0.5
	local armReach = halfRoad + math.max(sidePathWidth, 4) + 6

	local yaw = clampNum(attrs.StartYaw, -360, 360, 0)
	local grade = clampNum(attrs.StartGrade, -45, 45, 0)
	local bank = clampNum(attrs.StartBank, -40, 40, 0)
	local rootCF = makeNodeCF(Vector3.zero, yaw, grade, bank)

	-- 1. Pelat utama persimpangan (lurus dari ArmA -Z ke ArmB +Z)
	local mainLen = armReach * 2
	makePart(
		outFolder,
		"JunctionMain",
		Vector3.new(roadWidth, roadThickness, mainLen),
		rootCF * CFrame.new(0, -roadThickness * 0.5, 0),
		preset.RoadMaterial,
		preset.RoadColor,
		true
	)

	-- 2. Cabang samping (+X untuk T Junction, +X & -X untuk X Junction)
	if isFourWay then
		makePart(
			outFolder,
			"JunctionCross",
			Vector3.new(mainLen, roadThickness, roadWidth),
			rootCF * CFrame.new(0, -roadThickness * 0.5 - 0.002, 0),
			preset.RoadMaterial,
			preset.RoadColor,
			true
		)
	else
		local branchLen = armReach
		makePart(
			outFolder,
			"JunctionBranch",
			Vector3.new(branchLen, roadThickness, roadWidth),
			rootCF * CFrame.new(branchLen * 0.5, -roadThickness * 0.5 - 0.002, 0),
			preset.RoadMaterial,
			preset.RoadColor,
			true
		)
	end

	-- 3. Side Path / Trotoar sudut persimpangan (tebal penuh turun sejajar dasar RoadThickness!)
	if sidePathWidth > 0.05 and sidePathSide ~= "None" then
		local sideTotalThick = roadThickness + sidePathHeight
		local sideY = (sidePathHeight - roadThickness) * 0.5
		local cornerSpan = armReach - halfRoad

		-- Pojok-pojok sisi kanan (+X): selalu ada di T dan X
		for _, zSign in ipairs({ -1, 1 }) do
			-- Blok sudut L di kanan
			makePart(
				outFolder,
				"CornerSidePath_R",
				Vector3.new(sidePathWidth, sideTotalThick, cornerSpan),
				rootCF * CFrame.new(halfRoad + sidePathWidth * 0.5, sideY, zSign * (halfRoad + cornerSpan * 0.5)),
				preset.SidePathMaterial,
				preset.SidePathColor,
				true
			)
			makePart(
				outFolder,
				"CornerSidePath_R2",
				Vector3.new(cornerSpan, sideTotalThick, sidePathWidth),
				rootCF * CFrame.new(halfRoad + cornerSpan * 0.5, sideY - 0.001, zSign * (halfRoad + sidePathWidth * 0.5)),
				preset.SidePathMaterial,
				preset.SidePathColor,
				true
			)
		end

		if isFourWay then
			-- Pojok-pojok sisi kiri (-X) untuk X Junction
			for _, zSign in ipairs({ -1, 1 }) do
				makePart(
					outFolder,
					"CornerSidePath_L",
					Vector3.new(sidePathWidth, sideTotalThick, cornerSpan),
					rootCF * CFrame.new(-(halfRoad + sidePathWidth * 0.5), sideY, zSign * (halfRoad + cornerSpan * 0.5)),
					preset.SidePathMaterial,
					preset.SidePathColor,
					true
				)
				makePart(
					outFolder,
					"CornerSidePath_L2",
					Vector3.new(cornerSpan, sideTotalThick, sidePathWidth),
					rootCF * CFrame.new(-(halfRoad + cornerSpan * 0.5), sideY - 0.001, zSign * (halfRoad + sidePathWidth * 0.5)),
					preset.SidePathMaterial,
					preset.SidePathColor,
					true
				)
			end
		else
			-- Sisi kiri (-X) lurus utuh untuk T Junction
			makePart(
				outFolder,
				"BackSidePath_L",
				Vector3.new(sidePathWidth, sideTotalThick, mainLen),
				rootCF * CFrame.new(-(halfRoad + sidePathWidth * 0.5), sideY, 0),
				preset.SidePathMaterial,
				preset.SidePathColor,
				true
			)
		end
	end

	-- 4. Garis stop di tiap mulut persimpangan bila LaneMarkings aktif
	if laneMarkings ~= "None" then
		local markY = 0.03
		local stopDist = halfRoad + math.max(sidePathWidth, 2) + 1.5
		local arms = if isFourWay
			then {
				rootCF * CFrame.new(0, markY, -stopDist),
				rootCF * CFrame.new(0, markY, stopDist),
				rootCF * CFrame.new(stopDist, markY, 0) * CFrame.Angles(0, math.rad(90), 0),
				rootCF * CFrame.new(-stopDist, markY, 0) * CFrame.Angles(0, math.rad(90), 0),
			}
			else {
				rootCF * CFrame.new(0, markY, -stopDist),
				rootCF * CFrame.new(0, markY, stopDist),
				rootCF * CFrame.new(stopDist, markY, 0) * CFrame.Angles(0, math.rad(90), 0),
			}
		for idx, armCF in ipairs(arms) do
			makePart(
				outFolder,
				"StopLine_" .. tostring(idx),
				Vector3.new(roadWidth - 1.5, 0.05, 1.1),
				armCF,
				Enum.Material.SmoothPlastic,
				preset.MarkingColor,
				false
			)
		end
	end
end

function RoaderGenerator.OnGenerate(context: { Attributes: { [string]: any }, Size: Vector3 }, outFolder: Instance)
	local attrs = context.Attributes or {}
	local rType = attrs.RoaderType
	if rType == "TJunction" then
		generateJunction(attrs, outFolder, false)
	elseif rType == "XJunction" then
		generateJunction(attrs, outFolder, true)
	else
		generateSegment(attrs, outFolder)
	end
end

return RoaderGenerator
]==]

return RoaderGeneratorSource
