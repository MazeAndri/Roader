--!strict
-- RoadNetwork.luau
-- Mengelola seluruh jaringan jalan Roader di Workspace.Roader_Roads:
-- - Inisialisasi ModuleScript `RoaderGenerator` di ReplicatedStorage.RoaderGenerators
-- - Tambah segmen Straight / Curve / T Junction / X Junction
-- - Sistem Endpoint & Auto-Snap/Link antar ujung jalan (geser 1 node -> semua cabang ikut update mulus!)
-- - Extend segmen langsung dari endpoint terbuka
-- - Bake to Static Model (konversi ProceduralModel -> Model biasa ringan untuk produksi!)

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoadMath = require(script.Parent.RoadMath)
local RoadPresets = require(script.Parent.RoadPresets)
local RoaderGeneratorSource = require(script.Parent.RoaderGeneratorSource)

export type EndpointRef = {
	Model: ProceduralModel,
	Slot: string, -- "Start" | "End" | "ArmA" | "ArmB" | "ArmC" | "ArmD"
	WorldPos: Vector3,
	Yaw: number,
	Grade: number,
	Bank: number,
	NodeId: string,
	IsConnected: boolean,
	RoaderType: string,
	ArmYawOffset: number,
}

local RoadNetwork = {}

local ROADS_FOLDER_NAME = "Roader_Roads"
local GEN_FOLDER_NAME = "RoaderGenerators"
local GEN_SCRIPT_NAME = "RoaderGenerator"
local SNAP_RADIUS = 4.5

-- Memastikan folder `Workspace.Roader_Roads` tersedia.
function RoadNetwork.GetOrCreateRoadsFolder(): Folder
	local f = workspace:FindFirstChild(ROADS_FOLDER_NAME)
	if f and f:IsA("Folder") then
		return f
	end
	local folder = Instance.new("Folder")
	folder.Name = ROADS_FOLDER_NAME
	folder.Parent = workspace
	return folder
end

-- Memastikan ModuleScript generator native `ProceduralModel` ada dan versinya selalu mutakhir.
function RoadNetwork.EnsureGeneratorScript(): ModuleScript
	local folder = ReplicatedStorage:FindFirstChild(GEN_FOLDER_NAME)
	if not (folder and folder:IsA("Folder")) then
		folder = Instance.new("Folder")
		folder.Name = GEN_FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end

	local ms = folder:FindFirstChild(GEN_SCRIPT_NAME)
	if not (ms and ms:IsA("ModuleScript")) then
		ms = Instance.new("ModuleScript")
		ms.Name = GEN_SCRIPT_NAME
		ms.Parent = folder
	end

	local mod = ms :: ModuleScript
	if mod:GetAttribute("RoaderGenVersion") ~= RoaderGeneratorSource.Version or mod.Source ~= RoaderGeneratorSource.Source then
		mod.Source = RoaderGeneratorSource.Source
		mod:SetAttribute("RoaderGenVersion", RoaderGeneratorSource.Version)
	end
	return mod
end

-- Mengembalikan seluruh ProceduralModel yang dikelola oleh Roader.
function RoadNetwork.GetAllModels(): { ProceduralModel }
	local out: { ProceduralModel } = {}
	local folder = workspace:FindFirstChild(ROADS_FOLDER_NAME)
	if not folder then
		return out
	end
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("ProceduralModel") and child:GetAttribute("RoaderType") ~= nil then
			table.insert(out, child)
		end
	end
	return out
end

-- Menghitung jarak ujung lengan persimpangan dari pusat WorldPivot.
function RoadNetwork.GetJunctionArmReach(pm: ProceduralModel): number
	local lanes = tonumber(pm:GetAttribute("Lanes")) or 1
	local laneWidth = tonumber(pm:GetAttribute("LaneWidth")) or 16
	local sidePathWidth = tonumber(pm:GetAttribute("SidePathWidth")) or 0
	return (lanes * laneWidth) * 0.5 + math.max(sidePathWidth, 4) + 6
end

-- Menghitung seluruh EndpointRef milik sebuah ProceduralModel.
function RoadNetwork.GetModelEndpoints(pm: ProceduralModel): { EndpointRef }
	local rType = tostring(pm:GetAttribute("RoaderType") or "Segment")
	local list: { EndpointRef } = {}

	if rType == "Segment" then
		local startPos = pm.WorldPivot.Position
		local endOff = pm:GetAttribute("EndOffset")
		local endPos = if typeof(endOff) == "Vector3"
			then pm.WorldPivot:PointToWorldSpace(endOff)
			else startPos + Vector3.new(0, 0, -48)

		table.insert(list, {
			Model = pm,
			Slot = "Start",
			WorldPos = startPos,
			Yaw = tonumber(pm:GetAttribute("StartYaw")) or 0,
			Grade = tonumber(pm:GetAttribute("StartGrade")) or 0,
			Bank = tonumber(pm:GetAttribute("StartBank")) or 0,
			NodeId = tostring(pm:GetAttribute("StartNodeId") or ""),
			IsConnected = false,
			RoaderType = rType,
			ArmYawOffset = 0,
		})
		table.insert(list, {
			Model = pm,
			Slot = "End",
			WorldPos = endPos,
			Yaw = tonumber(pm:GetAttribute("EndYaw")) or 0,
			Grade = tonumber(pm:GetAttribute("EndGrade")) or 0,
			Bank = tonumber(pm:GetAttribute("EndBank")) or 0,
			NodeId = tostring(pm:GetAttribute("EndNodeId") or ""),
			IsConnected = false,
			RoaderType = rType,
			ArmYawOffset = 0,
		})
	else
		-- Persimpangan T (3 lengan) atau X (4 lengan)
		local yaw = tonumber(pm:GetAttribute("StartYaw")) or 0
		local grade = tonumber(pm:GetAttribute("StartGrade")) or 0
		local bank = tonumber(pm:GetAttribute("StartBank")) or 0
		local rootCF = RoadMath.MakeNodeCFrame(pm.WorldPivot.Position, yaw, grade, bank)
		local reach = RoadNetwork.GetJunctionArmReach(pm)

		-- Konvensi: setiap lengan persimpangan mengarah KELUAR dari pusat persimpangan
		local armDefs = {
			{ slot = "ArmA", localOffset = Vector3.new(0, 0, -reach), yawOff = 0 },
			{ slot = "ArmB", localOffset = Vector3.new(0, 0, reach), yawOff = 180 },
			{ slot = "ArmC", localOffset = Vector3.new(reach, 0, 0), yawOff = -90 },
		}
		if rType == "XJunction" then
			table.insert(armDefs, { slot = "ArmD", localOffset = Vector3.new(-reach, 0, 0), yawOff = 90 })
		end

		for _, def in ipairs(armDefs) do
			local armCF = rootCF * CFrame.new(def.localOffset) * CFrame.Angles(0, math.rad(def.yawOff), 0)
			local aYaw, aGrade, aBank = RoadMath.ExtractAngles(armCF)
			table.insert(list, {
				Model = pm,
				Slot = def.slot,
				WorldPos = armCF.Position,
				Yaw = RoadMath.Round(aYaw, 1),
				Grade = RoadMath.Round(aGrade, 1),
				Bank = RoadMath.Round(aBank, 1),
				NodeId = tostring(pm:GetAttribute(def.slot .. "NodeId") or ""),
				IsConnected = false,
				RoaderType = rType,
				ArmYawOffset = def.yawOff,
			})
		end
	end

	return list
end

-- Mengembalikan seluruh endpoint di jaringan beserta status `IsConnected`.
function RoadNetwork.GetAllEndpoints(): { EndpointRef }
	local all: { EndpointRef } = {}
	local counts: { [string]: number } = {}

	for _, pm in ipairs(RoadNetwork.GetAllModels()) do
		for _, ep in ipairs(RoadNetwork.GetModelEndpoints(pm)) do
			table.insert(all, ep)
			if ep.NodeId ~= "" then
				counts[ep.NodeId] = (counts[ep.NodeId] or 0) + 1
			end
		end
	end

	for _, ep in ipairs(all) do
		if ep.NodeId ~= "" and (counts[ep.NodeId] or 0) > 1 then
			ep.IsConnected = true
		end
	end

	return all
end

-- Mencari endpoint lain dalam jarak snap agar sambungan bisa magnet otomatis.
function RoadNetwork.FindSnapTarget(worldPos: Vector3, excludeModel: ProceduralModel?, excludeNodeId: string?): EndpointRef?
	local best: EndpointRef? = nil
	local bestDist = SNAP_RADIUS
	for _, ep in ipairs(RoadNetwork.GetAllEndpoints()) do
		if ep.Model ~= excludeModel and (excludeNodeId == nil or excludeNodeId == "" or ep.NodeId ~= excludeNodeId) then
			local d = (ep.WorldPos - worldPos).Magnitude
			if d < bestDist then
				bestDist = d
				best = ep
			end
		end
	end
	return best
end

-- Menerapkan default attributes dari preset ke ProceduralModel baru.
local function applyCommonAttributes(pm: ProceduralModel, presetId: string, overrides: { [string]: any }?)
	local preset = RoadPresets.Get(presetId)
	pm:SetAttribute("Preset", preset.Id)
	for k, v in pairs(preset.DefaultAttributes) do
		pm:SetAttribute(k, v)
	end
	if overrides then
		for k, v in pairs(overrides) do
			pm:SetAttribute(k, v)
		end
	end
end

-- Menyalin parameter gaya & sizing dari model sumber (berguna saat Extend dari endpoint!).
function RoadNetwork.CopyStyleAttributes(src: ProceduralModel): { [string]: any }
	local keys = {
		"Preset", "Lanes", "LaneWidth", "RoadThickness",
		"SidePathWidth", "SidePathHeight", "SidePathSide",
		"LaneMarkings", "Guardrail", "AutoProps", "PropSpacing",
	}
	local copy: { [string]: any } = {}
	for _, k in ipairs(keys) do
		local v = src:GetAttribute(k)
		if v ~= nil then
			copy[k] = v
		end
	end
	return copy
end

-- Menghitung titik spawn aman di depan kamera Studio (menempel Baseplate/Terrain bila ada).
function RoadNetwork.ComputeSpawnTransform(alignToWorld: boolean): (Vector3, number)
	local cam = workspace.CurrentCamera
	local camCF = if cam then cam.CFrame else CFrame.new(0, 20, 40)
	local rawTarget = camCF.Position + camCF.LookVector * 48

	-- Raycast ke tanah/baseplate di bawah rawTarget
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local roadsFolder = workspace:FindFirstChild(ROADS_FOLDER_NAME)
	params.FilterDescendantsInstances = if roadsFolder then { roadsFolder } else {}

	local hit = workspace:Raycast(Vector3.new(rawTarget.X, rawTarget.Y + 120, rawTarget.Z), Vector3.new(0, -350, 0), params)
	local groundY = if hit then hit.Position.Y else 0
	local spawnPos = Vector3.new(rawTarget.X, groundY + 0.05, rawTarget.Z)

	local _, yawRad, _ = camCF:ToOrientation()
	local yawDeg = math.deg(yawRad)
	if alignToWorld then
		yawDeg = math.floor((yawDeg + 45) / 90) * 90
		spawnPos = Vector3.new(math.floor(spawnPos.X + 0.5), RoadMath.Round(spawnPos.Y, 2), math.floor(spawnPos.Z + 0.5))
	end
	return spawnPos, RoadMath.NormalizeDeg(RoadMath.Round(yawDeg, 1))
end

-- Membuat segmen baru (Straight, Curve, TJunction, XJunction) di depan kamera.
function RoadNetwork.CreateInFrontOfCamera(kind: string, presetId: string, alignToWorld: boolean): (ProceduralModel, string)
	local rec = ChangeHistoryService:TryBeginRecording("Roader_Add_" .. kind, "Roader: Add " .. kind)
	local gen = RoadNetwork.EnsureGeneratorScript()
	local folder = RoadNetwork.GetOrCreateRoadsFolder()
	local spawnPos, yawDeg = RoadNetwork.ComputeSpawnTransform(alignToWorld)

	local pm = Instance.new("ProceduralModel")
	pm.Generator = gen

	local focusSlot = "End"

	if kind == "TJunction" or kind == "XJunction" then
		pm.Name = kind
		pm:SetAttribute("RoaderType", kind)
		applyCommonAttributes(pm, presetId, nil)
		pm:SetAttribute("StartYaw", yawDeg)
		pm:SetAttribute("StartGrade", 0)
		pm:SetAttribute("StartBank", 0)
		pm:SetAttribute("ArmANodeId", HttpService:GenerateGUID(false))
		pm:SetAttribute("ArmBNodeId", HttpService:GenerateGUID(false))
		pm:SetAttribute("ArmCNodeId", HttpService:GenerateGUID(false))
		if kind == "XJunction" then
			pm:SetAttribute("ArmDNodeId", HttpService:GenerateGUID(false))
		end
		pm.WorldPivot = CFrame.new(spawnPos)
		focusSlot = "ArmA"
	else
		-- Straight atau Curve
		local isCurve = (kind == "Curve")
		pm.Name = if isCurve then "CurveRoad" else "StraightRoad"
		pm:SetAttribute("RoaderType", "Segment")
		applyCommonAttributes(pm, presetId, nil)

		local forward = RoadMath.MakeNodeCFrame(Vector3.zero, yawDeg, 0, 0).LookVector
		local right = RoadMath.MakeNodeCFrame(Vector3.zero, yawDeg, 0, 0).RightVector
		local startPos = spawnPos - forward * 24
		local endPos = if isCurve
			then spawnPos + forward * 28 + right * 20
			else spawnPos + forward * 24
		local endYaw = if isCurve then RoadMath.NormalizeDeg(yawDeg - 45) else yawDeg

		pm:SetAttribute("StartYaw", yawDeg)
		pm:SetAttribute("StartGrade", 0)
		pm:SetAttribute("StartBank", 0)
		pm:SetAttribute("EndYaw", endYaw)
		pm:SetAttribute("EndGrade", 0)
		pm:SetAttribute("EndBank", 0)
		pm:SetAttribute("EndOffset", endPos - startPos)
		pm:SetAttribute("StartNodeId", HttpService:GenerateGUID(false))
		pm:SetAttribute("EndNodeId", HttpService:GenerateGUID(false))
		pm.WorldPivot = CFrame.new(startPos)
		focusSlot = "End"
	end

	pm.Parent = folder
	pcall(function()
		pm:ForceGeneration()
	end)

	if rec then
		ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
	end
	return pm, focusSlot
end

-- Menyambung segmen baru keluar dari sebuah Endpoint terbuka (klik Extend Cone!).
-- `turnDeg`: 0 = lurus, +35 = belok kiri, -35 = belok kanan.
function RoadNetwork.ExtendFromEndpoint(ep: EndpointRef, turnDeg: number, length: number?): (ProceduralModel, string)
	local rec = ChangeHistoryService:TryBeginRecording("Roader_Extend", "Roader: Extend Road")
	local gen = RoadNetwork.EnsureGeneratorScript()
	local folder = RoadNetwork.GetOrCreateRoadsFolder()

	-- Arah keluar dari endpoint: jika Slot == "Start", jalan keluar berlawanan dengan StartYaw (+180 deg)
	local outYaw = ep.Yaw
	local outGrade = ep.Grade
	local outBank = ep.Bank
	if ep.Slot == "Start" then
		outYaw = RoadMath.NormalizeDeg(ep.Yaw + 180)
		outGrade = -ep.Grade
		outBank = -ep.Bank
	end

	local segLen = length or 48
	local outCF = RoadMath.MakeNodeCFrame(ep.WorldPos, outYaw, outGrade, outBank)
	local endYaw = RoadMath.NormalizeDeg(outYaw + turnDeg)
	local endPos: Vector3
	if math.abs(turnDeg) < 1 then
		endPos = ep.WorldPos + outCF.LookVector * segLen
	else
		local midYaw = RoadMath.NormalizeDeg(outYaw + turnDeg * 0.5)
		local midDir = RoadMath.MakeNodeCFrame(Vector3.zero, midYaw, outGrade, 0).LookVector
		endPos = ep.WorldPos + midDir * segLen
	end

	-- Pastikan shared NodeId terisi di model sumber agar kedua segmen selalu tersambung
	local sharedId = ep.NodeId
	if sharedId == "" then
		sharedId = HttpService:GenerateGUID(false)
		if ep.Slot == "Start" then
			ep.Model:SetAttribute("StartNodeId", sharedId)
		elseif ep.Slot == "End" then
			ep.Model:SetAttribute("EndNodeId", sharedId)
		else
			ep.Model:SetAttribute(ep.Slot .. "NodeId", sharedId)
		end
	end

	local pm = Instance.new("ProceduralModel")
	pm.Name = if math.abs(turnDeg) > 1 then "CurveRoad" else "StraightRoad"
	pm.Generator = gen
	pm:SetAttribute("RoaderType", "Segment")

	local style = RoadNetwork.CopyStyleAttributes(ep.Model)
	applyCommonAttributes(pm, tostring(style.Preset or "PebblePath"), style)

	pm:SetAttribute("StartYaw", RoadMath.Round(outYaw, 1))
	pm:SetAttribute("StartGrade", RoadMath.Round(outGrade, 1))
	pm:SetAttribute("StartBank", RoadMath.Round(outBank, 1))
	pm:SetAttribute("EndYaw", RoadMath.Round(endYaw, 1))
	pm:SetAttribute("EndGrade", RoadMath.Round(outGrade, 1))
	pm:SetAttribute("EndBank", RoadMath.Round(outBank, 1))
	pm:SetAttribute("EndOffset", endPos - ep.WorldPos)
	pm:SetAttribute("StartNodeId", sharedId)
	pm:SetAttribute("EndNodeId", HttpService:GenerateGUID(false))
	pm.WorldPivot = CFrame.new(ep.WorldPos)
	pm.Parent = folder

	pcall(function()
		pm:ForceGeneration()
	end)

	if rec then
		ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
	end
	return pm, "End"
end

-- Memperbarui posisi suatu endpoint (dan otomatis menyeret semua segmen yang berbagi NodeId yang sama!).
function RoadNetwork.MoveEndpoint(ep: EndpointRef, newWorldPos: Vector3, allowSnap: boolean?): Vector3
	local targetPos = newWorldPos
	local snapEp: EndpointRef? = nil
	if allowSnap then
		snapEp = RoadNetwork.FindSnapTarget(newWorldPos, ep.Model, ep.NodeId)
		if snapEp then
			targetPos = snapEp.WorldPos
		end
	end

	local affectedNodeId = ep.NodeId
	local function applyToEndpoint(targetEp: EndpointRef, pos: Vector3)
		local pm = targetEp.Model
		if targetEp.RoaderType == "Segment" then
			if targetEp.Slot == "Start" then
				local oldEndWorld = pm.WorldPivot:PointToWorldSpace(pm:GetAttribute("EndOffset") :: Vector3)
				pm.WorldPivot = CFrame.new(pos)
				pm:SetAttribute("EndOffset", oldEndWorld - pos)
			else
				local startWorld = pm.WorldPivot.Position
				pm:SetAttribute("EndOffset", pos - startWorld)
			end
		else
			-- Memindahkan persimpangan secara keseluruhan mengikuti delta posisi lengannya
			local delta = pos - targetEp.WorldPos
			pm.WorldPivot = pm.WorldPivot + delta
		end
		pcall(function()
			pm:ForceGeneration()
		end)
	end

	if affectedNodeId ~= "" then
		for _, other in ipairs(RoadNetwork.GetAllEndpoints()) do
			if other.NodeId == affectedNodeId then
				applyToEndpoint(other, targetPos)
			end
		end
	else
		applyToEndpoint(ep, targetPos)
	end

	-- Jika berhasil snap ke endpoint lain, gabungkan NodeId mereka agar resmi tersambung!
	if snapEp then
		local mergedId = if snapEp.NodeId ~= "" then snapEp.NodeId else HttpService:GenerateGUID(false)
		if snapEp.NodeId == "" then
			local attrName = if snapEp.Slot == "Start" or snapEp.Slot == "End" then snapEp.Slot .. "NodeId" else snapEp.Slot .. "NodeId"
			snapEp.Model:SetAttribute(attrName, mergedId)
		end
		local srcAttr = ep.Slot .. "NodeId"
		ep.Model:SetAttribute(srcAttr, mergedId)
	end

	return targetPos
end

-- Memperbarui sudut Direction/Grade/Bank pada endpoint terpilih (+ menyinkronkan segmen yang tersambung).
function RoadNetwork.SetEndpointAngles(ep: EndpointRef, yaw: number, grade: number, bank: number)
	local nYaw = RoadMath.NormalizeDeg(RoadMath.Round(yaw, 1))
	local nGrade = RoadMath.Round(math.clamp(grade, -45, 45), 1)
	local nBank = RoadMath.Round(math.clamp(bank, -40, 40), 1)

	local function applyAngles(targetEp: EndpointRef, y: number, g: number, b: number)
		local pm = targetEp.Model
		if targetEp.RoaderType == "Segment" then
			if targetEp.Slot == "Start" then
				pm:SetAttribute("StartYaw", y)
				pm:SetAttribute("StartGrade", g)
				pm:SetAttribute("StartBank", b)
			else
				pm:SetAttribute("EndYaw", y)
				pm:SetAttribute("EndGrade", g)
				pm:SetAttribute("EndBank", b)
			end
		else
			pm:SetAttribute("StartYaw", RoadMath.NormalizeDeg(RoadMath.Round(y - targetEp.ArmYawOffset, 1)))
			pm:SetAttribute("StartGrade", g)
			pm:SetAttribute("StartBank", b)
		end
		pcall(function()
			pm:ForceGeneration()
		end)
	end

	applyAngles(ep, nYaw, nGrade, nBank)

	-- Jika tersambung ke segmen lain pada NodeId yang sama, arah tangen diselaraskan otomatis agar mulus C1!
	if ep.NodeId ~= "" and ep.RoaderType == "Segment" then
		for _, other in ipairs(RoadNetwork.GetAllEndpoints()) do
			if other.NodeId == ep.NodeId and not (other.Model == ep.Model and other.Slot == ep.Slot) and other.RoaderType == "Segment" then
				if other.Slot ~= ep.Slot then
					-- End tersambung ke Start: sudut sama persis
					applyAngles(other, nYaw, nGrade, nBank)
				else
					-- Start-Start atau End-End: sudut berlawanan 180 derajat
					applyAngles(other, RoadMath.NormalizeDeg(nYaw + 180), -nGrade, -nBank)
				end
			end
		end
	end
end

-- Mengubah satu attribute pada ProceduralModel dan memicu rebuild langsung.
function RoadNetwork.SetModelAttribute(pm: ProceduralModel, key: string, value: any)
	local rec = ChangeHistoryService:TryBeginRecording("Roader_Attr_" .. key, "Roader: Set " .. key)
	pm:SetAttribute(key, value)
	pcall(function()
		pm:ForceGeneration()
	end)
	if rec then
		ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
	end
end

-- Menghapus 1 model segmen/persimpangan dengan dukungan Undo.
function RoadNetwork.DeleteModel(pm: ProceduralModel)
	local rec = ChangeHistoryService:TryBeginRecording("Roader_Delete", "Roader: Delete Road Segment")
	pm.Parent = nil
	if rec then
		ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
	end
end

-- Mengonversi 1 atau semua ProceduralModel menjadi Model statis biasa (ringan, anti-reset untuk produksi!).
function RoadNetwork.BakeModels(models: { ProceduralModel }): Model?
	if #models == 0 then
		return nil
	end
	local rec = ChangeHistoryService:TryBeginRecording("Roader_Bake", "Roader: Bake Roads to Static Model")
	local baked = Instance.new("Model")
	baked.Name = "Roader_BakedRoads"
	baked.Parent = workspace

	for idx, pm in ipairs(models) do
		local genFolder = pm:FindFirstChild("Generated")
		if genFolder then
			local sub = Instance.new("Model")
			sub.Name = pm.Name .. "_" .. tostring(idx)
			for _, child in ipairs(genFolder:GetChildren()) do
				local clone = child:Clone()
				clone.Parent = sub
			end
			sub.Parent = baked
		end
	end

	if rec then
		ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
	end
	return baked
end

return RoadNetwork
