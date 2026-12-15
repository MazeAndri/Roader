--!strict
-- Main.server.luau
-- Entry point utama Plugin Roblox Studio: Roader v1.0
-- Menghubungkan toolbar Studio, floating panel RoaderUI, 3D GizmoController, RoadNetwork, dan TerrainTools.

if not plugin then
	return
end

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local RunService = game:GetService("RunService")

-- Jangan aktifkan UI editor plugin saat sedang masuk mode Playtest Client/Server
if RunService:IsRunning() then
	return
end

-- Mendukung baik struktur Folder Roader/{Main, Modules} maupun Modules di bawah Main
local Modules = (script:FindFirstChild("Modules") or (script.Parent and script.Parent:WaitForChild("Modules"))) :: Folder
local GizmoController = require(Modules:WaitForChild("GizmoController"))
local RoadNetwork = require(Modules:WaitForChild("RoadNetwork"))
local RoaderUI = require(Modules:WaitForChild("RoaderUI"))
local TerrainTools = require(Modules:WaitForChild("TerrainTools"))

local toolbar = plugin:CreateToolbar("Roader")
local toggleBtn = toolbar:CreateButton(
	"Roader_Toggle",
	"Open Roader — Procedural Road & Side Path Builder",
	"rbxassetid://6031075938",
	"Roader"
)
toggleBtn.ClickableWhenViewportHidden = true

local isActive = false
local selectedEp: RoadNetwork.EndpointRef? = nil
local ui: RoaderUI.RoaderUI? = nil
local gizmos: GizmoController.GizmoController? = nil
local mouseDownConn: RBXScriptConnection? = nil
local mouseMoveConn: RBXScriptConnection? = nil
local mouseUpConn: RBXScriptConnection? = nil
local undoConn: RBXScriptConnection? = nil
local redoConn: RBXScriptConnection? = nil

local function refreshSelection(ep: RoadNetwork.EndpointRef?)
	selectedEp = ep
	if gizmos then
		gizmos:Refresh(ep)
	end
	-- Ambil ulang state terbaru dari gizmos setelah sinkronisasi
	local refreshed: RoadNetwork.EndpointRef? = nil
	if ep and ep.Model.Parent ~= nil then
		for _, item in ipairs(RoadNetwork.GetAllEndpoints()) do
			if item.Model == ep.Model and item.Slot == ep.Slot then
				refreshed = item
				break
			end
		end
	end
	selectedEp = refreshed
	if ui then
		ui:SetSelectedEndpoint(refreshed)
	end
end

local function closeSession()
	if not isActive then
		return
	end
	isActive = false
	selectedEp = nil
	toggleBtn:SetActive(false)

	if mouseDownConn then
		mouseDownConn:Disconnect()
		mouseDownConn = nil
	end
	if mouseMoveConn then
		mouseMoveConn:Disconnect()
		mouseMoveConn = nil
	end
	if mouseUpConn then
		mouseUpConn:Disconnect()
		mouseUpConn = nil
	end
	if undoConn then
		undoConn:Disconnect()
		undoConn = nil
	end
	if redoConn then
		redoConn:Disconnect()
		redoConn = nil
	end
	if gizmos then
		gizmos:Destroy()
		gizmos = nil
	end
	if ui then
		ui:Destroy()
		ui = nil
	end
end

local function openSession()
	if isActive then
		return
	end
	isActive = true
	toggleBtn:SetActive(true)
	plugin:Activate(true)

	-- Pastikan ModuleScript generator ProceduralModel selalu siap saat plugin dibuka
	pcall(function()
		RoadNetwork.EnsureGeneratorScript()
	end)

	ui = RoaderUI.new({
		OnAddRoad = function(kind: string, presetId: string, alignToWorld: boolean)
			local pm, focusSlot = RoadNetwork.CreateInFrontOfCamera(kind, presetId, alignToWorld)
			for _, ep in ipairs(RoadNetwork.GetAllEndpoints()) do
				if ep.Model == pm and ep.Slot == focusSlot then
					refreshSelection(ep)
					return
				end
			end
			refreshSelection(nil)
		end,

		OnSetAngles = function(yaw: number, grade: number, bank: number)
			if not selectedEp then
				return
			end
			local rec = ChangeHistoryService:TryBeginRecording("Roader_SetAngles", "Roader: Set Endpoint Angles")
			RoadNetwork.SetEndpointAngles(selectedEp, yaw, grade, bank)
			if rec then
				ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
			end
			refreshSelection(selectedEp)
		end,

		OnSetAttribute = function(key: string, value: any)
			if not selectedEp then
				return
			end
			RoadNetwork.SetModelAttribute(selectedEp.Model, key, value)
			refreshSelection(selectedEp)
		end,

		OnSnapTerrain = function()
			if not selectedEp then
				return
			end
			local roadsFolder = workspace:FindFirstChild("Roader_Roads")
			local ignore = if roadsFolder then { roadsFolder } else nil
			local hitPos, hitNormal = TerrainTools.ProbeTerrainAt(selectedEp.WorldPos, ignore)
			if not hitPos then
				if ui then
					ui:SetStatusMessage("No terrain or ground surface found below this node.")
				end
				return
			end

			local rec = ChangeHistoryService:TryBeginRecording("Roader_SnapTerrain", "Roader: Snap Node to Terrain")
			RoadNetwork.MoveEndpoint(selectedEp, hitPos + Vector3.new(0, 0.15, 0), false)
			if hitNormal then
				local newGrade = TerrainTools.ComputeGradeFromNormal(selectedEp.Yaw, hitNormal)
				RoadNetwork.SetEndpointAngles(selectedEp, selectedEp.Yaw, newGrade, selectedEp.Bank)
			end
			if rec then
				ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
			end
			refreshSelection(selectedEp)
			if ui then
				ui:SetStatusMessage("Snapped node to terrain & aligned grade smoothly!")
			end
		end,

		OnCarveFillSelected = function()
			if not selectedEp then
				return
			end
			TerrainTools.CarveAndFillModels({ selectedEp.Model }, Enum.Material.Ground)
			if ui then
				ui:SetStatusMessage("Terrain carved above and filled beneath this road segment.")
			end
		end,

		OnCarveFillAll = function()
			local all = RoadNetwork.GetAllModels()
			local n = TerrainTools.CarveAndFillModels(all, Enum.Material.Ground)
			if ui then
				ui:SetStatusMessage(string.format("Terrain carved & filled for %d road segment(s).", n))
			end
		end,

		OnBakeSelected = function()
			if not selectedEp then
				return
			end
			local baked = RoadNetwork.BakeModels({ selectedEp.Model })
			if ui and baked then
				ui:SetStatusMessage("Baked selected road into Workspace." .. baked.Name .. "!")
			end
		end,

		OnBakeAll = function()
			local all = RoadNetwork.GetAllModels()
			local baked = RoadNetwork.BakeModels(all)
			if ui then
				if baked then
					ui:SetStatusMessage(string.format("Baked %d road(s) into Workspace.%s!", #all, baked.Name))
				else
					ui:SetStatusMessage("No Roader roads in Workspace to bake yet.")
				end
			end
		end,

		OnDeleteSelected = function()
			if not selectedEp then
				return
			end
			RoadNetwork.DeleteModel(selectedEp.Model)
			refreshSelection(nil)
		end,

		OnDeselect = function()
			refreshSelection(nil)
		end,

		OnClose = function()
			closeSession()
		end,
	})

	gizmos = GizmoController.new({
		OnSelectEndpoint = function(ep: RoadNetwork.EndpointRef?)
			refreshSelection(ep)
		end,
		OnEndpointChanged = function(ep: RoadNetwork.EndpointRef)
			selectedEp = ep
			if ui then
				ui:SetSelectedEndpoint(ep)
			end
		end,
		OnExtendRequested = function(ep: RoadNetwork.EndpointRef, turnDeg: number)
			local newPm, focusSlot = RoadNetwork.ExtendFromEndpoint(ep, turnDeg, 48)
			for _, item in ipairs(RoadNetwork.GetAllEndpoints()) do
				if item.Model == newPm and item.Slot == focusSlot then
					refreshSelection(item)
					return
				end
			end
			refreshSelection(nil)
		end,
	})

	local mouse = plugin:GetMouse()
	mouseDownConn = mouse.Button1Down:Connect(function()
		if not isActive or not gizmos then
			return
		end
		if ui and ui:IsPointOverUI(mouse.X, mouse.Y) then
			return
		end
		gizmos:HandleMouseDown(mouse.UnitRay, mouse.X, mouse.Y)
	end)

	mouseMoveConn = mouse.Move:Connect(function()
		if not isActive or not gizmos or not gizmos:IsInteracting() then
			return
		end
		gizmos:HandleMouseMove(mouse.UnitRay, mouse.X, mouse.Y)
	end)

	mouseUpConn = mouse.Button1Up:Connect(function()
		if not isActive or not gizmos then
			return
		end
		gizmos:HandleMouseUp()
	end)

	-- Segarkan gizmo & UI otomatis ketika user menekan Ctrl+Z / Ctrl+Y
	undoConn = ChangeHistoryService.OnUndo:Connect(function()
		task.defer(function()
			if isActive then
				refreshSelection(selectedEp)
			end
		end)
	end)
	redoConn = ChangeHistoryService.OnRedo:Connect(function()
		task.defer(function()
			if isActive then
				refreshSelection(selectedEp)
			end
		end)
	end)

	refreshSelection(nil)
end

toggleBtn.Click:Connect(function()
	if isActive then
		closeSession()
	else
		openSession()
	end
end)

plugin.Deactivation:Connect(function()
	closeSession()
end)

plugin.Unloading:Connect(function()
	closeSession()
end)
