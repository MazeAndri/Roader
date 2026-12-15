--!strict
-- TerrainTools.luau
-- Integrasi Workspace.Terrain untuk plugin Roader:
-- 1. SnapNodeToTerrain: menarik endpoint menempel ke permukaan Terrain + opsional menyesuaikan Grade.
-- 2. CarveAndFillSegment: memotong bukit/rumput di atas jalan dan menimbun tanggul di bawah badan jalan.

local ChangeHistoryService = game:GetService("ChangeHistoryService")

local RoadMath = require(script.Parent.RoadMath)

local TerrainTools = {}

-- Mengambil posisi dan normal permukaan Terrain (atau part tanah non-Roader) tepat di bawah/atas worldPos.
function TerrainTools.ProbeTerrainAt(worldPos: Vector3, ignoreInstances: { Instance }?): (Vector3?, Vector3?)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }

	local origin = Vector3.new(worldPos.X, worldPos.Y + 250, worldPos.Z)
	local hit = workspace:Raycast(origin, Vector3.new(0, -600, 0), params)
	if hit then
		return hit.Position, hit.Normal
	end

	-- Fallback ke Baseplate / part non-Roader jika belum ada Terrain di koordinat itu
	local fallbackParams = RaycastParams.new()
	fallbackParams.FilterType = Enum.RaycastFilterType.Exclude
	local excludes: { Instance } = {}
	if ignoreInstances then
		for _, inst in ipairs(ignoreInstances) do
			table.insert(excludes, inst)
		end
	end
	fallbackParams.FilterDescendantsInstances = excludes

	local hitPart = workspace:Raycast(origin, Vector3.new(0, -600, 0), fallbackParams)
	if hitPart then
		return hitPart.Position, hitPart.Normal
	end
	return nil, nil
end

-- Menghitung sudut Grade (pitch derajat) agar arah look sejajar permukaan normal Terrain.
function TerrainTools.ComputeGradeFromNormal(yawDeg: number, normal: Vector3): number
	local lookFlat = CFrame.fromOrientation(0, math.rad(yawDeg), 0).LookVector
	-- Proyeksikan lookFlat ke bidang tegak lurus normal: v_proj = v - (v.n)*n
	local proj = lookFlat - normal * lookFlat:Dot(normal)
	if proj.Magnitude < 1e-3 then
		return 0
	end
	local dir = proj.Unit
	local pitchRad = math.asin(math.clamp(dir.Y, -0.7, 0.7))
	return RoadMath.Round(math.clamp(math.deg(pitchRad), -45, 45), 1)
end

-- Memotong Terrain di atas jalan (Air) dan menimbun Terrain di bawah dasar jalan (Ground) sepanjang 1 segmen.
function TerrainTools.CarveAndFillModel(pm: ProceduralModel, fillMaterial: Enum.Material?): boolean
	local terrain = workspace.Terrain
	if not terrain then
		return false
	end

	local rType = pm:GetAttribute("RoaderType")
	local lanes = tonumber(pm:GetAttribute("Lanes")) or 1
	local laneWidth = tonumber(pm:GetAttribute("LaneWidth")) or 16
	local roadThickness = tonumber(pm:GetAttribute("RoadThickness")) or 2
	local sidePathWidth = tonumber(pm:GetAttribute("SidePathWidth")) or 0
	local sidePathHeight = tonumber(pm:GetAttribute("SidePathHeight")) or 0.4
	local sidePathSide = tostring(pm:GetAttribute("SidePathSide") or "Both")

	local hasLeft = sidePathWidth > 0.05 and (sidePathSide == "Both" or sidePathSide == "Left")
	local hasRight = sidePathWidth > 0.05 and (sidePathSide == "Both" or sidePathSide == "Right")
	local extraL = if hasLeft then sidePathWidth else 0
	local extraR = if hasRight then sidePathWidth else 0
	local roadW = lanes * laneWidth
	local totalW = roadW + extraL + extraR
	local xBias = (extraR - extraL) * 0.5
	local mat = fillMaterial or Enum.Material.Ground

	local carveH = 14
	local fillDepth = 10

	if rType == "TJunction" or rType == "XJunction" then
		local armReach = roadW * 0.5 + math.max(sidePathWidth, 4) + 6
		local yaw = tonumber(pm:GetAttribute("StartYaw")) or 0
		local grade = tonumber(pm:GetAttribute("StartGrade")) or 0
		local bank = tonumber(pm:GetAttribute("StartBank")) or 0
		local baseCF = pm.WorldPivot * CFrame.fromOrientation(math.rad(grade), math.rad(yaw), math.rad(bank))
		local boxSpan = armReach * 2 + 4

		-- Bersihkan ruang udara di atas persimpangan
		terrain:FillBlock(
			baseCF * CFrame.new(0, sidePathHeight + carveH * 0.5 + 0.25, 0),
			Vector3.new(boxSpan, carveH, boxSpan),
			Enum.Material.Air
		)
		-- Timbun tanah pendukung di bawah dasar persimpangan
		terrain:FillBlock(
			baseCF * CFrame.new(0, -(roadThickness + fillDepth * 0.5) + 0.2, 0),
			Vector3.new(boxSpan + 4, fillDepth, boxSpan + 4),
			mat
		)
		return true
	end

	-- Segmen lurus / kurva
	local startPos = pm.WorldPivot.Position
	local endOffset = pm:GetAttribute("EndOffset")
	if typeof(endOffset) ~= "Vector3" then
		return false
	end
	local endPos = pm.WorldPivot:PointToWorldSpace(endOffset)
	local startYaw = tonumber(pm:GetAttribute("StartYaw")) or 0
	local startGrade = tonumber(pm:GetAttribute("StartGrade")) or 0
	local startBank = tonumber(pm:GetAttribute("StartBank")) or 0
	local endYaw = tonumber(pm:GetAttribute("EndYaw")) or 0
	local endGrade = tonumber(pm:GetAttribute("EndGrade")) or 0
	local endBank = tonumber(pm:GetAttribute("EndBank")) or 0

	local chord = (endPos - startPos).Magnitude
	local steps = math.clamp(math.ceil(chord / 6), 4, 60)
	local frames = RoadMath.SampleSegment(
		startPos, startYaw, startGrade, startBank,
		endPos, endYaw, endGrade, endBank,
		totalW, steps
	)

	for i = 1, #frames - 1 do
		local f0 = frames[i]
		local f1 = frames[i + 1]
		local mid = (f0.Position + f1.Position) * 0.5
		local segVec = f1.Position - f0.Position
		local segLen = segVec.Magnitude + 3.0
		if segVec.Magnitude < 0.05 then
			continue
		end
		local segLook = segVec.Unit
		local avgUp = (f0.Up + f1.Up).Unit
		local segRight = segLook:Cross(avgUp).Unit
		local segUp = segRight:Cross(segLook).Unit
		local segCF = CFrame.fromMatrix(mid, segRight, segUp, -segLook)

		-- 1. Carve udara di atas permukaan jalan agar tidak ketimbun tanah/rumput
		terrain:FillBlock(
			segCF * CFrame.new(xBias, sidePathHeight + carveH * 0.5 + 0.3, 0),
			Vector3.new(totalW + 3, carveH, segLen),
			Enum.Material.Air
		)
		-- 2. Fill tanah pendukung di bawah dasar ketebalan jalan
		terrain:FillBlock(
			segCF * CFrame.new(xBias, -(roadThickness + fillDepth * 0.5) + 0.25, 0),
			Vector3.new(totalW + 5, fillDepth, segLen),
			mat
		)

		-- Yield ringan tiap 12 blok agar Studio tidak pernah membeku
		if i % 12 == 0 then
			task.wait()
		end
	end

	return true
end

-- Menjalankan Carve & Fill untuk daftar model jalan dengan dukungan Undo/Redo (ChangeHistoryService).
function TerrainTools.CarveAndFillModels(models: { ProceduralModel }, fillMaterial: Enum.Material?): number
	if #models == 0 then
		return 0
	end
	local rec = ChangeHistoryService:TryBeginRecording("Roader_CarveFillTerrain", "Roader: Carve & Fill Terrain")
	local count = 0
	for _, pm in ipairs(models) do
		if TerrainTools.CarveAndFillModel(pm, fillMaterial) then
			count += 1
		end
	end
	if rec then
		ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
	end
	return count
end

return TerrainTools
