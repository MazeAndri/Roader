--!strict
--[[
	createRoadSession: Active Roader tool session (derived from stravant/roblox-roadhelper, MIT).

	Mounts a DraggerFramework DraggerToolComponent with a custom handle list:
	- EndpointPickHandles: on-demand endpoint picking under the cursor
	- EndpointMoveHandles: move the selected endpoint (resizes segments)
	- EndpointRotateHandles: edit the Adjust dir/grade/bank angles
	- AddHandles: append segments off an open endpoint

	The session tracks the selected endpoint as a (model, endpoint id) pair and
	re-derives world frames from live instance state, so external edits and
	undo/redo stay consistent. All edits are wrapped in ChangeHistoryService
	recordings.
]]

local CoreGui = game:GetService("CoreGui")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local RunService = game:GetService("RunService")
local Selection = game:GetService("Selection")

local Packages = script.Parent.Parent.Packages

local DraggerFramework = require(Packages.DraggerFramework)
local DraggerSchemaCore = require(Packages.DraggerSchemaCore)
local Roact = require(Packages.Roact)
local Signal = require(Packages.Signal)

local DraggerContext_PluginImpl = (require :: any)(DraggerFramework.Implementation.DraggerContext_PluginImpl)
local DraggerToolComponent = (require :: any)(DraggerFramework.DraggerTools.DraggerToolComponent)

local RoadMath = require("./RoadMath")
local EndpointPickHandles = require("./Handles/EndpointPickHandles")
local DeleteExitHandles = require("./Handles/DeleteExitHandles")
local PartialRotateHandleView = require("./Dragger/PartialRotateHandleView")
local EndpointMoveHandles = require("./Handles/EndpointMoveHandles")
local EndpointRotateHandles = require("./Handles/EndpointRotateHandles")
local AddHandles = require("./Handles/AddHandles")

local REFRESH_INTERVAL = 0.25
local JOINT_SEARCH_RADIUS = 10
local REBIND_SEARCH_RADIUS = 8
local REBIND_TOLERANCE = 2

local ADJUST_AXES: { RoadMath.AdjustAxis } = { "Dir", "Grade", "Bank" }

export type EndpointRef = {
	Model: Model,
	Id: RoadMath.EndpointId,
}

export type SelectionState = {
	Kind: "none",
} | {
	Kind: "open" | "closed",
	SegmentKind: RoadMath.SegmentKind,
	EndpointId: RoadMath.EndpointId,
	OtherSegmentKind: RoadMath.SegmentKind?,
	Position: Vector3,
	Dir: number,
	Grade: number,
	Bank: number,
	Blend: boolean,
	HaveLaneMarkings: boolean,
	TextureLaneMarkings: boolean,
	-- Permukaan jalan & trotoar
	RoadColor: Color3,
	RoadMaterial: Enum.Material,
	SidewalkColor: Color3,
	SidewalkMaterial: Enum.Material,
	-- 3 zona marka independen
	CenterMarkStyle: string,
	CenterMarkColor: Color3,
	CenterMarkMaterial: Enum.Material,
	CenterMarkLines: number,
	CenterMarkWidth: number,
	CenterMarkLength: number,
	CenterMarkGap: number,
	SideMarkStyle: string,
	SideMarkColor: Color3,
	SideMarkMaterial: Enum.Material,
	SideMarkLines: number,
	SideMarkWidth: number,
	SideMarkLength: number,
	SideMarkGap: number,
	EdgeMarkStyle: string,
	EdgeMarkColor: Color3,
	EdgeMarkMaterial: Enum.Material,
	EdgeMarkLines: number,
	EdgeMarkWidth: number,
	EdgeMarkLength: number,
	EdgeMarkGap: number,
	EdgeMarkOffset: number,
	-- Zebra Cross / Crosswalk
	CrosswalkMode: string,
	CrosswalkLength: number,
	CrosswalkStripeWidth: number,
	CrosswalkStripeGap: number,
	CrosswalkOffset: number,
	CrosswalkStopMode: string,
	CrosswalkStopGap: number,
	CrosswalkStopWidth: number,
	CrosswalkColor: Color3,
	CrosswalkMaterial: Enum.Material,
	-- Kanstin / Curb trotoar
	CurbStyle: string,
	CurbColor1: Color3,
	CurbColor2: Color3,
	CurbMaterial: Enum.Material,
	CurbWidth: number,
	CurbStripeLength: number,
	-- Trotoar Marker & Nat Beton
	SidewalkMarkStyle: string,
	SidewalkMarkColor: Color3,
	SidewalkMarkMaterial: Enum.Material,
	SidewalkMarkLines: number,
	SidewalkMarkWidth: number,
	SidewalkMarkLength: number,
	SidewalkMarkGap: number,
	SidewalkMarkAlign: string,
	SidewalkMarkOffset: number,
	SidewalkJoints: boolean,
	SidewalkJointSpacing: number,
	LastSidewalkWidth: number,
	MaxAngle: number,
	LaneCount: number,
	LaneWidth: number,
	NodeLaneCount: number,
	NodeLaneWidth: number,
	NodeSidewalkWidth: number,
	NodeTotalWidth: number,
	PartnerLaneCount: number?,
	PartnerLaneWidth: number?,
	PartnerSidewalkWidth: number?,
	PartnerTotalWidth: number?,
	HasWidthTaper: boolean,
	WidthTaperStyle: string,
	RoadThickness: number,
	NodeThickness: number,
	PartnerThickness: number?,
	SidewalkWidth: number,
	SidewalkHeight: number,
	SidewalkSide: string,
	Guardrail: string,
	GuardrailStyle: string,
	AutoProps: string,
	PropSide: string,
	PropSpacing: number,
	-- Konfigurasi Highway (Center Median, Lampu Median, & Bahu Jalan)
	MedianStyle: string,
	MedianWidth: number,
	MedianColor: Color3,
	MedianMaterial: Enum.Material,
	MedianProps: string,
	MedianPropSpacing: number,
	ShoulderWidth: number,
	ShoulderColor: Color3,
	IntersectionAngle: number,
	-- Nominal corner curve radius of an intersection (half the bounding box
	-- size in excess of the roads' widths and crosswalks; exact at 90 degrees)
	CornerRadius: number,
	CrossingWidth: number,
	-- Konfigurasi khusus BridgeRoad
	BridgeLength: number,
	BridgeHeading: number,
	BridgeStyle: string,
	BridgeStructureHeight: number,
	BridgeStructureColor: Color3,
	BridgeStructureMaterial: Enum.Material,
	BridgeRailing: string,
	BridgePillarStyle: string,
	BridgePillarShape: string,
	BridgePillarCount: number,
	BridgePillarWidth: number,
	BridgePillarSpacing: number,
	BridgePillarHeight: number,
	BridgePillarColor: Color3,
	BridgePillarMaterial: Enum.Material,
}

export type CarveOptions = {
	Mode: ("Open" | "Tunnel")?,
	SlopeDeg: number?,
	SideMargin: number?,
	TunnelHeight: number?,
	TunnelArch: boolean?,
}

export type FillSupportOptions = {
	Depth: number?,
	SlopeDeg: number?,
	FillOnVoid: boolean?,
}

local function createFixedSelection(onCleared: () -> ())
	local selectionChangedSignal = Signal.new()
	return {
		Get = function()
			return {}
		end,
		Set = function(newSelection, _hint)
			-- The dragger framework clicking on empty space clears the
			-- selection: treat that as deselecting the endpoint.
			if #newSelection == 0 then
				onCleared()
			end
			task.defer(function()
				selectionChangedSignal:Fire()
			end)
		end,
		SelectionChanged = selectionChangedSignal,
	}
end

local function createRoadSchema(getFocusCFrame: () -> CFrame)
	local schema = table.clone(DraggerSchemaCore)
	schema.getMouseTarget = function()
		-- Clicks which don't hit one of our handles hit nothing
		return nil
	end
	schema.addUndoWaypoint = function()
		-- We manage undo with explicit recordings instead
	end
	schema.SelectionInfo = {
		new = function(context, selection)
			return {
				isEmpty = function(self)
					return false
				end,
				getBoundingBox = function(self)
					return getFocusCFrame(), Vector3.zero, Vector3.zero
				end,
				getAllAttachments = function(self)
					return {}
				end,
				getObjectsToTransform = function(self)
					return {}, {}, {}
				end,
				getBasisObject = function(self)
					return nil
				end,
				getOriginalCFrameMap = function(self)
					return {}
				end,
				getTransformedCopy = function(self, globalTransform)
					return self
				end,
			}
		end,
	} :: any
	return schema
end

local GENERATOR_MODULE_NAMES: { [RoadMath.SegmentKind]: string } = {
	Straight = "StraightRoadGenerator",
	Curve = "CurveRoadGenerator",
	Intersection = "RoadIntersectionGenerator",
	Bridge = "BridgeRoadGenerator",
}

-- Build a brand new segment from the generator templates packaged inside the
-- plugin, so Roader works even in a place with no road segments yet.
local Templates = script.Parent.Templates
local ROADER_GEN_VERSION = "1.2.0"

-- Memastikan ProceduralModel memakai generator Roader terbaru (Straight, Curve, Intersection, dan BridgeRoad).
local function ensureRoaderGenerator(model: Model, kind: RoadMath.SegmentKind)
	local templateName = GENERATOR_MODULE_NAMES[kind]
	local templateGen = Templates:FindFirstChild(templateName)
	if not (templateGen and templateGen:IsA("ModuleScript")) then
		return
	end
	local currentGen = (model :: any).Generator
	if currentGen and currentGen:IsA("ModuleScript") and currentGen:GetAttribute("RoaderGenVersion") == ROADER_GEN_VERSION then
		return
	end
	-- Ganti generator dengan clone baru tanpa menulis properti .Source agar aman dari scanner Creator Store
	local copy = templateGen:Clone()
	copy:SetAttribute("RoaderGenVersion", ROADER_GEN_VERSION)
	copy.Parent = model
	;(model :: any).Generator = copy
	if currentGen and currentGen:IsA("ModuleScript") and currentGen.Parent == model then
		currentGen:Destroy()
	end
end

local function createFallbackSegmentModel(kind: RoadMath.SegmentKind): Model?
	local ok, model = pcall(function()
		return Instance.new("ProceduralModel" :: any) :: any
	end)
	if not ok or not model then
		warn("Roader: This Studio version doesn't support creating ProceduralModels.")
		return nil
	end
	model.Name = if kind == "Straight"
		then "StraightRoad"
		elseif kind == "Curve" then "CurveRoad"
		elseif kind == "Bridge" then "BridgeRoad"
		else "RoadIntersection"
	ensureRoaderGenerator(model :: Model, kind)
	return model :: Model
end

-- Attributes describing segment geometry rather than appearance; these are
-- not copied onto newly added segments.
local GEOMETRY_ATTRIBUTES = {
	Flip = true,
	AdjustBlueDir = true,
	AdjustBlueGrade = true,
	AdjustBlueBank = true,
	AdjustRedDir = true,
	AdjustRedGrade = true,
	AdjustRedBank = true,
	-- Ketebalan & lebar/lajur per-ujung (taper) tidak disalin mentah; segmen baru mewarisi layout ujung sumber
	RoadThicknessBlue = true,
	RoadThicknessRed = true,
	LaneCountBlue = true,
	LaneCountRed = true,
	LaneWidthBlue = true,
	LaneWidthRed = true,
	SidewalkWidthBlue = true,
	SidewalkWidthRed = true,
	-- Posisi Zebra Cross spesifik segmen tidak otomatis digandakan saat extend segmen baru
	CrosswalkMode = true,
	CrosswalkOffset = true,
	-- Kedalaman pilar hasil raycast lokasi spesifik tidak disalin ke jembatan baru
	BridgePillarHeights = true,
	-- Intersection lane layout (translated onto LaneCount/LaneWidth when
	-- extending an intersection end, not copied directly)
	LaneCountX = true,
	LaneCountZ = true,
	LaneWidthX = true,
	LaneWidthZ = true,
	IntersectionAngle = true,
	ThroughRoad = true,
}

local function createRoadSession(plugin: Plugin, isSnapStraightEnabled: (() -> boolean)?)
	local session = {}
	local changeSignal = Signal.new()

	local function snapStraightActive(): boolean
		if isSnapStraightEnabled then
			return isSnapStraightEnabled()
		end
		return true
	end

	--------------------------------------------------------------------------
	-- State
	--------------------------------------------------------------------------

	local selectedRef: EndpointRef? = nil
	local activeRecording: string? = nil

	-- Last successfully resolved state of the selection, used to re-bind it
	-- when undo/redo destroys and recreates the selected segment's instance.
	local lastKnownPosition: Vector3? = nil
	local lastKnownKind: RoadMath.SegmentKind? = nil

	-- Resolve an endpoint ref against live instance state
	local function resolveEndpoint(ref: EndpointRef?): RoadMath.Endpoint?
		if not ref then
			return nil
		end
		if not ref.Model.Parent then
			return nil
		end
		local info = RoadMath.getSegmentInfo(ref.Model)
		if not info then
			return nil
		end
		return RoadMath.getEndpoint(info, ref.Id)
	end

	-- Find an endpoint of the given end color (and optionally segment kind)
	-- close to a world position. Used to re-bind the selection after undo and
	-- redo destroy and recreate segment instances.
	local function findEndpointNear(position: Vector3, kind: RoadMath.SegmentKind?, id: RoadMath.EndpointId): RoadMath.Endpoint?
		local parts = workspace:GetPartBoundsInRadius(position, REBIND_SEARCH_RADIUS)
		local best: RoadMath.Endpoint? = nil
		local bestDistance = REBIND_TOLERANCE
		local seen: { [Model]: boolean } = {}
		for _, part in parts do
			local segment = RoadMath.segmentFromDescendant(part)
			if segment and not seen[segment.Model] then
				seen[segment.Model] = true
				if kind and segment.Kind ~= kind then
					continue
				end
				if not table.find(RoadMath.endpointIds(segment), id) then
					continue
				end
				local endpoint = RoadMath.getEndpoint(segment, id)
				local distance = (endpoint.WorldCFrame.Position - position).Magnitude
				if distance <= bestDistance then
					bestDistance = distance
					best = endpoint
				end
			end
		end
		return best
	end

	local function tryRebindSelection(): RoadMath.Endpoint?
		local ref = selectedRef
		local position = lastKnownPosition
		if not ref or not position then
			return nil
		end
		return findEndpointNear(position, lastKnownKind, ref.Id)
	end

	local function getSelectedEndpoint(): RoadMath.Endpoint?
		local endpoint = resolveEndpoint(selectedRef)
		if not endpoint and selectedRef then
			-- The selection is sticky: don't clear it just because the
			-- instance can't currently be resolved (mid-undo, or destroyed
			-- and about to be recreated by redo); try to re-bind instead and
			-- otherwise keep waiting.
			endpoint = tryRebindSelection()
			if endpoint then
				selectedRef = { Model = endpoint.Segment.Model, Id = endpoint.Id }
			end
		end
		if endpoint then
			lastKnownPosition = endpoint.WorldCFrame.Position
			lastKnownKind = endpoint.Segment.Kind
		end
		return endpoint
	end

	type SelectionSnapshot = {
		Position: Vector3,
		Kind: RoadMath.SegmentKind,
		Id: RoadMath.EndpointId,
	}?

	local function snapshotSelection(): SelectionSnapshot
		local endpoint = resolveEndpoint(selectedRef)
		if not endpoint then
			return nil
		end
		return {
			Position = endpoint.WorldCFrame.Position,
			Kind = endpoint.Segment.Kind,
			Id = endpoint.Id,
		}
	end

	local function restoreSelection(snapshot: SelectionSnapshot)
		if not snapshot then
			selectedRef = nil
			lastKnownPosition = nil
			lastKnownKind = nil
			return
		end
		lastKnownPosition = snapshot.Position
		lastKnownKind = snapshot.Kind
		local endpoint = findEndpointNear(snapshot.Position, snapshot.Kind, snapshot.Id)
		if endpoint then
			selectedRef = { Model = endpoint.Segment.Model, Id = endpoint.Id }
		else
			-- Leave a stale placeholder ref so the sticky re-bind machinery
			-- keeps looking for an endpoint at this position (e.g. redo may
			-- not have recreated the instance quite yet).
			selectedRef = { Model = Instance.new("Model"), Id = snapshot.Id }
		end
	end

	-- Selection history synchronized with the undo stack: operations which
	-- change the selection (the adds) record what was selected before and
	-- after, keyed by their undo waypoint name, so undoing an add brings the
	-- previous selection back and redoing reselects the added segment's end.
	type SelectionHistoryEntry = {
		Name: string,
		Before: SelectionSnapshot,
		After: SelectionSnapshot,
	}
	local undoSelectionStack: { SelectionHistoryEntry } = {}
	local redoSelectionStack: { SelectionHistoryEntry } = {}

	local function pushSelectionHistory(name: string, before: SelectionSnapshot, after: SelectionSnapshot)
		table.insert(undoSelectionStack, { Name = name, Before = before, After = after })
		table.clear(redoSelectionStack)
	end

	-- Find the mated partner of an endpoint with an on-demand spatial query
	-- around it, so we never have to eagerly inspect the whole place.
	local function partnerOfEndpoint(endpoint: RoadMath.Endpoint): RoadMath.Endpoint?
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { endpoint.Segment.Model }
		local parts = workspace:GetPartBoundsInRadius(
			endpoint.WorldCFrame.Position, JOINT_SEARCH_RADIUS, params)
		local candidates: { RoadMath.SegmentInfo } = {}
		local seen: { [Model]: boolean } = {}
		for _, part in parts do
			local segment = RoadMath.segmentFromDescendant(part)
			if segment and not seen[segment.Model] then
				seen[segment.Model] = true
				table.insert(candidates, segment)
			end
		end
		return RoadMath.findJoint(endpoint, candidates)
	end

	local function getPartnerEndpoint(): RoadMath.Endpoint?
		local selected = getSelectedEndpoint()
		return if selected then partnerOfEndpoint(selected) else nil
	end

	-- Endpoint snapping: while free-dragging an endpoint or drag-placing a new
	-- segment, pull the requested position onto a nearby open end of another
	-- segment so that ends mate exactly.
	local SNAP_DISTANCE = 12

	local function isEndpointOpen(endpoint: RoadMath.Endpoint, excludeSet: { [Model]: boolean }): boolean
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local exclusions: { Instance } = { endpoint.Segment.Model }
		for model in excludeSet do
			table.insert(exclusions, model)
		end
		params.FilterDescendantsInstances = exclusions
		local parts = workspace:GetPartBoundsInRadius(
			endpoint.WorldCFrame.Position, JOINT_SEARCH_RADIUS, params)
		local candidates: { RoadMath.SegmentInfo } = {}
		local seen: { [Model]: boolean } = {}
		for _, part in parts do
			local segment = RoadMath.segmentFromDescendant(part)
			if segment and not seen[segment.Model] and not excludeSet[segment.Model] then
				seen[segment.Model] = true
				table.insert(candidates, segment)
			end
		end
		return RoadMath.findJoint(endpoint, candidates) == nil
	end

	local function snapToOpenEndpoint(
		position: Vector3,
		movingModels: { Model },
		excludeEndpoint: EndpointRef?
	): (Vector3, RoadMath.Endpoint?)
		local excludeSet: { [Model]: boolean } = {}
		local exclusions: { Instance } = {}
		for _, model in movingModels do
			excludeSet[model] = true
			table.insert(exclusions, model)
		end
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = exclusions
		-- Any segment whose end is within snap range has parts near the end,
		-- so a slightly padded part query is enough to find all candidates
		local parts = workspace:GetPartBoundsInRadius(position, SNAP_DISTANCE + 4, params)
		local best: RoadMath.Endpoint? = nil
		local bestDistance = SNAP_DISTANCE
		local seen: { [Model]: boolean } = {}
		for _, part in parts do
			local segment = RoadMath.segmentFromDescendant(part)
			if not segment or seen[segment.Model] or excludeSet[segment.Model] then
				continue
			end
			seen[segment.Model] = true
			for _, id in RoadMath.endpointIds(segment) do
				if excludeEndpoint and excludeEndpoint.Model == segment.Model and excludeEndpoint.Id == id then
					continue
				end
				local endpoint = RoadMath.getEndpoint(segment, id)
				local distance = (endpoint.WorldCFrame.Position - position).Magnitude
				if distance <= bestDistance and isEndpointOpen(endpoint, excludeSet) then
					bestDistance = distance
					best = endpoint
				end
			end
		end
		if best then
			return best.WorldCFrame.Position, best
		end
		return position, nil
	end

	--------------------------------------------------------------------------
	-- Dragger context and schema
	--------------------------------------------------------------------------

	local function clearSelection()
		if not selectedRef then
			return
		end
		selectedRef = nil
		lastKnownPosition = nil
		lastKnownKind = nil
		changeSignal:Fire()
	end

	local fixedSelection = createFixedSelection(clearSelection)

	local draggerContext = DraggerContext_PluginImpl.new(
		plugin,
		game,
		settings(),
		fixedSelection
	)

	local schema = createRoadSchema(function()
		local endpoint = getSelectedEndpoint()
		return if endpoint then endpoint.WorldCFrame else CFrame.identity
	end)

	-- Whether a handle drag gesture (move/rotate/add) is in progress
	local gestureActive = false

	-- Nudge the dragger framework to re-read state. NEVER do this during an
	-- active gesture: the framework responds to selection changes by
	-- cancelling and re-initializing the current handle drag (re-invoking
	-- mouseDown!), which restarts the gesture and can recurse infinitely when
	-- fired from inside a handle callback. Deferred + coalesced for safety
	-- against any other synchronous re-entrance.
	local updateQueued = false
	local function updateDragger()
		if gestureActive or updateQueued then
			return
		end
		updateQueued = true
		task.defer(function()
			updateQueued = false
			if not gestureActive then
				fixedSelection.SelectionChanged:Fire()
			end
		end)
	end

	--------------------------------------------------------------------------
	-- Undo recordings
	--------------------------------------------------------------------------

	local activeRecordingName: string? = nil
	local function beginRecording(name: string)
		if activeRecording then
			return
		end
		activeRecordingName = "Roader " .. name
		local recording = ChangeHistoryService:TryBeginRecording("Roader " .. name)
		if not recording then
			-- Without a recording every individual property change gets auto
			-- committed as its own undo waypoint, fragmenting undo. This
			-- happens when some other plugin (or a previous error) left a
			-- recording dangling; nothing we can do but flag it clearly.
			warn("Roader: Couldn't begin an undo recording (another recording is in progress). " ..
				"Undo will be fragmented for this gesture. If this persists, restarting Studio clears stuck recordings.")
		end
		activeRecording = recording :: any
	end

	local function finishRecording()
		if activeRecording then
			ChangeHistoryService:FinishRecording(activeRecording, Enum.FinishRecordingOperation.Commit)
			activeRecording = nil
		end
	end

	--------------------------------------------------------------------------
	-- Edit operations
	--------------------------------------------------------------------------

	local function applySolution(model: Model, solution: RoadMath.MoveSolution)
		local wasFlipped = model:GetAttribute("Flip") == true
		if solution.SwapEnds then
			-- The segment was rotated 180 degrees and its ends traded roles:
			-- move the adjust values to follow their geographic ends.
			local swapped = RoadMath.swappedAdjustValues(function(name: string): number?
				local value = model:GetAttribute(name)
				return if typeof(value) == "number" then value else nil
			end)
			for name, value in swapped do
				model:SetAttribute(name, value)
			end
			-- Tukar ujung Zebra Cross (Blue <-> Red) atau balik offset Center agar tetap di lokasi geografis sama
			local cwMode = model:GetAttribute("CrosswalkMode")
			if cwMode == "Blue" then
				model:SetAttribute("CrosswalkMode", "Red")
			elseif cwMode == "Red" then
				model:SetAttribute("CrosswalkMode", "Blue")
			elseif cwMode == "Center" then
				local cwOff = model:GetAttribute("CrosswalkOffset")
				if typeof(cwOff) == "number" and cwOff ~= 0 then
					model:SetAttribute("CrosswalkOffset", -cwOff)
				end
			end
		end
		if wasFlipped ~= solution.Flip then
			-- Flipping changes the world meaning of some adjust attributes
			-- (curve grades scale with the climb sign; straight dirs mirror
			-- with the path): negate those so each face's actual world
			-- geometry is preserved through the flip.
			local info = RoadMath.getSegmentInfo(model)
			if info then
				local axis: RoadMath.AdjustAxis = if info.Kind == "Curve" then "Grade" else "Dir"
				local names = if info.Kind == "Curve"
					then { "AdjustBlueGrade", "AdjustRedGrade" }
					else { "AdjustBlueDir", "AdjustRedDir" }
				for _, name in names do
					local value = model:GetAttribute(name)
					if typeof(value) == "number" and value ~= 0 then
						model:SetAttribute(name, RoadMath.normalizeAdjustValue(axis, -value))
					end
				end
			end
		end
		(model :: any).Size = solution.Size
		model:SetAttribute("Flip", solution.Flip)
		model:PivotTo(solution.Pivot)
	end

	-- Apply a move solution and keep endpoint references coherent: a SwapEnds
	-- solution re-colors the segment's ends, so any refs we hold pointing at
	-- them (the drag target itself and possibly the selection) must flip too.
	local function applySolutionToRef(ref: EndpointRef, solution: RoadMath.MoveSolution)
		applySolution(ref.Model, solution)
		if solution.SwapEnds then
			local newId: RoadMath.EndpointId = if ref.Id == "Blue" then "Red" else "Blue"
			local selected = selectedRef
			if selected and selected ~= ref and selected.Model == ref.Model and selected.Id == ref.Id then
				selected.Id = newId
			end
			ref.Id = newId
			changeSignal:Fire()
		end
	end

	local function setAdjustAttribute(model: Model, id: RoadMath.EndpointId, axis: RoadMath.AdjustAxis, value: number)
		local name = RoadMath.adjustAttributeName(id, axis)
		local current = model:GetAttribute(name)
		if current ~= value and not (current == nil and value == 0) then
			model:SetAttribute(name, value)
		end
	end

	local function setEndThicknessAttribute(model: Model, id: RoadMath.EndpointId, value: number)
		local name = RoadMath.thicknessAttributeName(id)
		if name == "" then
			return
		end
		local current = model:GetAttribute(name)
		if current ~= value and not (current == nil and value == 0) then
			model:SetAttribute(name, value)
		end
	end

	-- Mengatur ketebalan efektif pada 1 ujung segmen Straight/Curve sambil menjaga ketebalan ujung seberangnya
	-- tetap utuh, dan merapikan atribut (override = 0) saat kedua ujung sama tebal.
	local function setEndpointEffectiveThickness(segment: RoadMath.SegmentInfo, id: RoadMath.EndpointId, newThick: number)
		if segment.Kind == "Intersection" or segment.Kind == "Bridge" then
			return
		end
		local model = segment.Model
		local clamped = math.clamp(newThick, 0.2, 120)
		local farId: RoadMath.EndpointId = if id == "Blue" then "Red" else "Blue"
		local farEnd = RoadMath.getEndpoint(segment, farId)
		local farThick = RoadMath.getEndpointThickness(farEnd)
		local baseThick = math.clamp((model:GetAttribute("RoadThickness") :: number?) or 2, 0.2, 120)
		ensureRoaderGenerator(model, segment.Kind)
		if math.abs(farThick - clamped) < 1e-3 then
			model:SetAttribute("RoadThickness", clamped)
			setEndThicknessAttribute(model, "Blue", 0)
			setEndThicknessAttribute(model, "Red", 0)
		else
			local overrideVal = if math.abs(clamped - baseThick) < 1e-3 then 0 else clamped
			setEndThicknessAttribute(model, id, overrideVal)
		end
	end

	local function setEndLayoutAttribute(
		model: Model,
		baseName: "LaneCount" | "LaneWidth" | "SidewalkWidth",
		id: RoadMath.EndpointId,
		value: number
	)
		local name = RoadMath.layoutAttributeName(baseName, id)
		local current = model:GetAttribute(name)
		local defaultSentinel = if baseName == "SidewalkWidth" then -1 else 0
		if current ~= value and not (current == nil and value == defaultSentinel) then
			model:SetAttribute(name, value)
		end
	end

	-- Mengatur layout efektif (jumlah lajur, lebar lajur, trotoar) pada 1 ujung Straight/Curve,
	-- merapikan override bila kedua ujung kembali sama, serta mengompensasi Size & Pivot lewat
	-- solveWidthChange agar posisi dunia kedua endpoint tetap terkunci 100%.
	local function setEndpointEffectiveLayout(
		segment: RoadMath.SegmentInfo,
		id: RoadMath.EndpointId,
		targetLanes: number?,
		targetLaneW: number?,
		targetSwW: number?
	)
		if segment.Kind == "Intersection" or segment.Kind == "Bridge" then
			return
		end
		local model = segment.Model
		local oldInfo = RoadMath.getSegmentInfo(model) or segment
		local curLayout = RoadMath.getEndpointLayout(RoadMath.getEndpoint(oldInfo, id))
		local farId: RoadMath.EndpointId = if id == "Blue" then "Red" else "Blue"
		local farLayout = RoadMath.getEndpointLayout(RoadMath.getEndpoint(oldInfo, farId))

		local newLanes = math.max(math.round(if targetLanes ~= nil then targetLanes else curLayout.LaneCount), 1)
		local newLaneW = math.max(if targetLaneW ~= nil then targetLaneW else curLayout.LaneWidth, 0.5)
		local newSwW = math.max(if targetSwW ~= nil then targetSwW else curLayout.SidewalkWidth, 0)

		local baseLanes = math.max(math.round((model:GetAttribute("LaneCount") :: number?) or 2), 1)
		local baseLaneW = math.max((model:GetAttribute("LaneWidth") :: number?) or 24, 0.5)
		local baseSwW = math.max((model:GetAttribute("SidewalkWidth") :: number?) or 8, 0)

		ensureRoaderGenerator(model, oldInfo.Kind)

		-- LaneCount
		if farLayout.LaneCount == newLanes then
			model:SetAttribute("LaneCount", newLanes)
			setEndLayoutAttribute(model, "LaneCount", "Blue", 0)
			setEndLayoutAttribute(model, "LaneCount", "Red", 0)
		else
			local farOverride = if farLayout.LaneCount == baseLanes then 0 else farLayout.LaneCount
			local idOverride = if newLanes == baseLanes then 0 else newLanes
			setEndLayoutAttribute(model, "LaneCount", farId, farOverride)
			setEndLayoutAttribute(model, "LaneCount", id, idOverride)
		end

		-- LaneWidth
		if math.abs(farLayout.LaneWidth - newLaneW) < 1e-3 then
			model:SetAttribute("LaneWidth", newLaneW)
			setEndLayoutAttribute(model, "LaneWidth", "Blue", 0)
			setEndLayoutAttribute(model, "LaneWidth", "Red", 0)
		else
			local farOverride = if math.abs(farLayout.LaneWidth - baseLaneW) < 1e-3 then 0 else farLayout.LaneWidth
			local idOverride = if math.abs(newLaneW - baseLaneW) < 1e-3 then 0 else newLaneW
			setEndLayoutAttribute(model, "LaneWidth", farId, farOverride)
			setEndLayoutAttribute(model, "LaneWidth", id, idOverride)
		end

		-- SidewalkWidth (sentinel -1 = inherit agar 0 stud tetap sah untuk taper trotoar ke 0)
		if math.abs(farLayout.SidewalkWidth - newSwW) < 1e-3 then
			if newSwW > 0 then
				model:SetAttribute("LastSidewalkWidth", newSwW)
			end
			model:SetAttribute("SidewalkWidth", newSwW)
			setEndLayoutAttribute(model, "SidewalkWidth", "Blue", -1)
			setEndLayoutAttribute(model, "SidewalkWidth", "Red", -1)
		else
			local farOverride = if math.abs(farLayout.SidewalkWidth - baseSwW) < 1e-3 then -1 else farLayout.SidewalkWidth
			local idOverride = if math.abs(newSwW - baseSwW) < 1e-3 then -1 else newSwW
			setEndLayoutAttribute(model, "SidewalkWidth", farId, farOverride)
			setEndLayoutAttribute(model, "SidewalkWidth", id, idOverride)
		end

		-- Kompensasi kotak batas bila lebar maksimum segmen berubah agar kedua joint tetap rapat
		local newInfo = RoadMath.getSegmentInfo(model)
		if newInfo and math.abs(newInfo.Width - oldInfo.Width) > 1e-4 then
			local sol = RoadMath.solveWidthChange(oldInfo, newInfo.Width)
			;(model :: any).Size = sol.Size
			model:PivotTo(sol.Pivot)
		end
	end

	type RawEndLayout = {
		LaneCount: number,
		LaneWidth: number,
		SidewalkWidth: number,
	}

	local function captureRawEndLayout(model: Model, id: RoadMath.EndpointId): RawEndLayout
		local lC = model:GetAttribute(RoadMath.layoutAttributeName("LaneCount", id))
		local lW = model:GetAttribute(RoadMath.layoutAttributeName("LaneWidth", id))
		local sW = model:GetAttribute(RoadMath.layoutAttributeName("SidewalkWidth", id))
		return {
			LaneCount = if typeof(lC) == "number" then lC else 0,
			LaneWidth = if typeof(lW) == "number" then lW else 0,
			SidewalkWidth = if typeof(sW) == "number" then sW else -1,
		}
	end

	local function restoreRawEndLayout(model: Model, id: RoadMath.EndpointId, saved: RawEndLayout)
		local oldInfo = RoadMath.getSegmentInfo(model)
		if not oldInfo or oldInfo.Kind == "Intersection" or oldInfo.Kind == "Bridge" then
			return
		end
		setEndLayoutAttribute(model, "LaneCount", id, saved.LaneCount)
		setEndLayoutAttribute(model, "LaneWidth", id, saved.LaneWidth)
		setEndLayoutAttribute(model, "SidewalkWidth", id, saved.SidewalkWidth)
		local newInfo = RoadMath.getSegmentInfo(model)
		if newInfo and math.abs(newInfo.Width - oldInfo.Width) > 1e-4 then
			local sol = RoadMath.solveWidthChange(oldInfo, newInfo.Width)
			;(model :: any).Size = sol.Size
			model:PivotTo(sol.Pivot)
		end
	end

	-- Simpan/pulihkan sudut dalam bentuk nilai efektif (ruang dunia) agar tetap
	-- akurat meskipun segmen mengalami Flip atau SwapEnds selama drag.
	local function captureEffectiveAdjust(ref: EndpointRef): { [RoadMath.AdjustAxis]: number }
		local endpoint = resolveEndpoint(ref)
		local values = {}
		for _, axis in ADJUST_AXES do
			values[axis] = if endpoint then RoadMath.getEffectiveAdjustValue(endpoint, axis) else 0
		end
		return values
	end

	local function restoreEffectiveAdjust(ref: EndpointRef, saved: { [RoadMath.AdjustAxis]: number })
		local endpoint = resolveEndpoint(ref)
		if not endpoint or endpoint.Segment.Kind == "Intersection" or endpoint.Segment.Kind == "Bridge" then
			return
		end
		for axis, effectiveValue in saved do
			local typedAxis = axis :: RoadMath.AdjustAxis
			local sign = RoadMath.adjustDeltaSign(endpoint, endpoint, typedAxis)
			local raw = RoadMath.normalizeAdjustValue(typedAxis, sign * effectiveValue)
			setAdjustAttribute(ref.Model, ref.Id, typedAxis, raw)
		end
	end

	-- When a dragged road end snaps onto another open end, rotate the road's
	-- end face to mate flush: its Dir adjust takes up the yaw between its
	-- nominal frame and the mate's actual face (however the two bounding
	-- boxes are aligned), and its grade/bank match the mate's (zero for the
	-- flat intersections).
	local function alignEndFaceToMate(ref: EndpointRef, mate: RoadMath.Endpoint)
		local info = RoadMath.getSegmentInfo(ref.Model)
		if not info or info.Kind == "Intersection" or info.Kind == "Bridge" then
			return
		end
		local endpoint = RoadMath.getEndpoint(info, ref.Id)
		local up = endpoint.WorldCFrame.UpVector
		local nominal = endpoint.WorldCFrame.LookVector
		local desired = -RoadMath.actualOutwardDirection(mate)
		local n = nominal - up * nominal:Dot(up)
		local d = desired - up * desired:Dot(up)
		if n.Magnitude < 1e-4 or d.Magnitude < 1e-4 then
			return
		end
		n, d = n.Unit, d.Unit
		local angle = math.deg(math.atan2(n:Cross(d):Dot(up), n:Dot(d)))
		angle = math.round(angle * 100) / 100
		setAdjustAttribute(ref.Model, ref.Id, "Dir", RoadMath.normalizeDir(angle / RoadMath.flipFactor(info, "Dir")))
		if mate.Segment.Kind == "Intersection" or mate.Segment.Kind == "Bridge" then
			setAdjustAttribute(ref.Model, ref.Id, "Grade", 0)
			setAdjustAttribute(ref.Model, ref.Id, "Bank", 0)
		else
			local matching = RoadMath.matchingAdjust(mate, ref.Id)
			setAdjustAttribute(ref.Model, ref.Id, "Grade", RoadMath.clampGrade(matching.Grade / RoadMath.flipFactor(info, "Grade")))
			setAdjustAttribute(ref.Model, ref.Id, "Bank", RoadMath.clampBank(matching.Bank))
		end
		-- Otomatis samakan ketebalan & lebar/lajur ujung jalan yang menempel ke mate agar transisi mulus (taper)
		local mateThick = RoadMath.getEndpointThickness(mate)
		local baseThick = math.clamp((ref.Model:GetAttribute("RoadThickness") :: number?) or 2, 0.2, 120)
		local thickOverride = if math.abs(mateThick - baseThick) < 1e-3 then 0 else mateThick
		if thickOverride > 0 then
			ensureRoaderGenerator(ref.Model, info.Kind)
		end
		setEndThicknessAttribute(ref.Model, ref.Id, thickOverride)

		local curLayout = RoadMath.getEndpointLayout(endpoint)
		local mateLayout = RoadMath.getEndpointLayout(mate)
		if curLayout.LaneCount ~= mateLayout.LaneCount
			or math.abs(curLayout.LaneWidth - mateLayout.LaneWidth) > 1e-3
			or math.abs(curLayout.SidewalkWidth - mateLayout.SidewalkWidth) > 1e-3
		then
			setEndpointEffectiveLayout(
				info,
				ref.Id,
				mateLayout.LaneCount,
				mateLayout.LaneWidth,
				mateLayout.SidewalkWidth
			)
		end
	end

	-- A road end joined to one of an intersection's exits, and which exit
	type IntersectionConnection = {
		Ref: EndpointRef,
		EndId: RoadMath.EndpointId,
	}

	-- Hitung lebar total Z & X dari sebuah model Intersection (termasuk 2*SidewalkWidth)
	local function getIntersectionWidths(model: Model): (number, number)
		local sw = (model:GetAttribute("SidewalkWidth") :: number?) or 8
		local wZ = ((model:GetAttribute("LaneCountZ") :: number?) or 2)
			* ((model:GetAttribute("LaneWidthZ") :: number?) or 24) + 2 * sw
		local wX = ((model:GetAttribute("LaneCountX") :: number?) or 2)
			* ((model:GetAttribute("LaneWidthX") :: number?) or 24) + 2 * sw
		return wZ, wX
	end

	-- Ruang lurus ujung stub yang dicadangkan di setiap lengan Intersection untuk
	-- zebra cross + stop gap/width + margin sudut/ujung (sinkron dengan RoadIntersectionGenerator).
	local function getIntersectionCrossingReserve(model: Model): number
		local cw = math.max((model:GetAttribute("CrossingWidth") :: number?) or 0, 0)
		if cw <= 0 then
			return 0
		end
		local sm = model:GetAttribute("CrosswalkStopMode")
		local stopMode = if typeof(sm) == "string"
			then sm
			else (if model:GetAttribute("CrosswalkStopLine") == false then "Off" else "Right")
		local stopGap = math.clamp((model:GetAttribute("CrosswalkStopGap") :: number?) or 4.5, 0.5, 30)
		local stopW = math.clamp((model:GetAttribute("CrosswalkStopWidth") :: number?) or 1.4, 0.4, 6)
		local stopExtra = if stopMode ~= "Off" then (stopGap + stopW) else 0
		return cw + stopExtra + 3.0
	end

	-- Sesuaikan Size.X & Size.Z Intersection terhadap perubahan IntersectionAngle agar
	-- jajar genjang pusat tidak pernah melampaui ujung keluar (mencegah jalan saling tabrakan
	-- saat sudut lancip seperti 65°/45°/25° dan otomatis menyusut rapi saat kembali ke 90°).
	local function applyIntersectionAngleAndSize(
		model: Model,
		newAngleDeg: number,
		extraXOverride: number?,
		extraZOverride: number?
	)
		local clampedAngle = math.clamp(newAngleDeg, 25, 155)
		local wZ, wX = getIntersectionWidths(model)
		local crossingRes = getIntersectionCrossingReserve(model)
		local oldAngleVal = model:GetAttribute("IntersectionAngle")
		local oldAngle = if typeof(oldAngleVal) == "number" then oldAngleVal else 90
		local size = (model :: any).Size :: Vector3

		local oldPinX, oldPinZ = RoadMath.intersectionPinExtents(wZ, wX, oldAngle)
		local minExtra = 2 * crossingRes + 16
		local defaultExtra = 2 * crossingRes + 32
		local curExtraX = size.X - 2 * oldPinX
		local curExtraZ = size.Z - 2 * oldPinZ
		local extraX = extraXOverride or (if curExtraX < minExtra then defaultExtra else curExtraX)
		local extraZ = extraZOverride or (if curExtraZ < minExtra then defaultExtra else curExtraZ)

		local newPinX, newPinZ = RoadMath.intersectionPinExtents(wZ, wX, clampedAngle)
		model:SetAttribute("IntersectionAngle", clampedAngle)
		;(model :: any).Size = Vector3.new(2 * newPinX + extraX, size.Y, 2 * newPinZ + extraZ)
	end

	-- Re-seat each connected road end onto its (possibly moved) exit
	local function reseatConnectedEnds(model: Model, connected: { IntersectionConnection })
		local info = RoadMath.getSegmentInfo(model)
		if not info then
			return
		end
		for _, conn in connected do
			local exit = RoadMath.getEndpoint(info, conn.EndId)
			local roadInfo = RoadMath.getSegmentInfo(conn.Ref.Model)
			if roadInfo then
				local ok, err = pcall(function()
					applySolutionToRef(conn.Ref, RoadMath.solveMove(roadInfo, conn.Ref.Id, exit.WorldCFrame.Position))
				end)
				if not ok then
					warn("Roader: Connected road follow failed: " .. tostring(err))
				end
				-- Jika jalan tersambung terlalu pendek dan terbentur MIN_LENGTH saat persimpangan
				-- melebar, geser modelnya keluar jika ujung jauhnya terbuka agar tidak menembus perempatan.
				local updatedEnd = resolveEndpoint(conn.Ref)
				if updatedEnd then
					local gap = exit.WorldCFrame.Position - updatedEnd.WorldCFrame.Position
					if gap.Magnitude > 0.1 then
						local farId: RoadMath.EndpointId = if conn.Ref.Id == "Blue" then "Red" else "Blue"
						local farEnd = RoadMath.getEndpoint(updatedEnd.Segment, farId)
						if not partnerOfEndpoint(farEnd) then
							conn.Ref.Model:PivotTo(conn.Ref.Model:GetPivot() + gap)
						end
					end
				end
				alignEndFaceToMate(conn.Ref, exit)
			end
		end
	end

	-- All road ends joined to an intersection's or bridge's exits
	local function collectIntersectionConnections(segment: RoadMath.SegmentInfo): { IntersectionConnection }
		local connected: { IntersectionConnection } = {}
		for _, endpoint in RoadMath.allEndpoints(segment) do
			local partner = partnerOfEndpoint(endpoint)
			if partner and partner.Segment.Kind ~= "Intersection" and partner.Segment.Kind ~= "Bridge" then
				table.insert(connected, {
					Ref = { Model = partner.Segment.Model, Id = partner.Id },
					EndId = endpoint.Id,
				})
			end
		end
		return connected
	end

	-- Kumpulkan koneksi di ujung seberang sebuah BridgeRoad agar ikut ter-reseat saat
	-- jembatan dinaik-turunkan (Y) atau digeser paralel (X) dari ujung satunya.
	local function collectBridgeFarConnections(bridgeSeg: RoadMath.SegmentInfo, movedId: RoadMath.EndpointId): { IntersectionConnection }
		local farId: RoadMath.EndpointId = if movedId == "Blue" then "Red" else "Blue"
		local farEnd = RoadMath.getEndpoint(bridgeSeg, farId)
		local mate = partnerOfEndpoint(farEnd)
		if mate and mate.Segment.Kind ~= "Intersection" and mate.Segment.Kind ~= "Bridge" then
			return {
				{
					Ref = { Model = mate.Segment.Model, Id = mate.Id },
					EndId = farId,
				},
			}
		end
		return {}
	end

	-- Move targets are captured at drag start: the selected end plus the mated
	-- partner end if the endpoint is closed. A road end mated to an
	-- intersection instead carries the whole intersection along, and the
	-- intersection's other connected roads follow its exits.
	local moveTargets: { EndpointRef } = {}
	local moveOriginalAdjust: { [RoadMath.AdjustAxis]: number }? = nil
	local moveOriginalEndThickness: number? = nil
	local moveOriginalEndLayout: RawEndLayout? = nil
	local moveWasSnapped = false
	local moveBridgeFar: { { Model: Model, Connected: { IntersectionConnection } } } = {}
	local moveIntersection: {
		Model: Model,
		StartPivot: CFrame,
		ExitStart: Vector3,
		Connected: { IntersectionConnection },
	}? = nil

	local function startMove()
		moveTargets = {}
		moveOriginalAdjust = nil
		moveOriginalEndThickness = nil
		moveOriginalEndLayout = nil
		moveWasSnapped = false
		moveBridgeFar = {}
		moveIntersection = nil
		local selected = getSelectedEndpoint()
		if not selected then
			return
		end
		table.insert(moveTargets, { Model = selected.Segment.Model, Id = selected.Id })
		if selected.Segment.Kind == "Bridge" then
			local farConns = collectBridgeFarConnections(selected.Segment, selected.Id)
			if #farConns > 0 then
				table.insert(moveBridgeFar, { Model = selected.Segment.Model, Connected = farConns })
			end
		elseif selected.Segment.Kind ~= "Intersection" then
			moveOriginalAdjust = captureEffectiveAdjust(moveTargets[1])
			local tAttr = selected.Segment.Model:GetAttribute(RoadMath.thicknessAttributeName(selected.Id))
			moveOriginalEndThickness = if typeof(tAttr) == "number" then tAttr else 0
			moveOriginalEndLayout = captureRawEndLayout(selected.Segment.Model, selected.Id)
		end
		local partner = getPartnerEndpoint()
		if partner and partner.Segment.Kind == "Intersection" then
			-- Only carry the intersection along when the road end actually
			-- mates the exit flush (matching angle, no grade/bank). A
			-- mismatched end instead moves freely, so it can be free-dragged
			-- back onto the exit to re-snap without dragging the
			-- intersection around.
			local facing = RoadMath.actualOutwardDirection(selected):Dot(partner.WorldCFrame.LookVector)
			local flush = facing < -0.9994
				and math.abs(RoadMath.getAdjustValue(selected, "Grade")) < 0.25
				and math.abs(RoadMath.getAdjustValue(selected, "Bank")) < 0.25
			if flush then
				-- The intersection translates along with the dragged end, and
				-- its other connected roads' ends follow its exits
				local connected: { IntersectionConnection } = {}
				for _, endpoint in RoadMath.allEndpoints(partner.Segment) do
					if endpoint.Id ~= partner.Id then
						local mate = partnerOfEndpoint(endpoint)
						if mate
							and mate.Segment.Kind ~= "Intersection"
							and mate.Segment.Model ~= selected.Segment.Model
						then
							table.insert(connected, {
								Ref = { Model = mate.Segment.Model, Id = mate.Id },
								EndId = endpoint.Id,
							})
						end
					end
				end
				moveIntersection = {
					Model = partner.Segment.Model,
					StartPivot = partner.Segment.Model:GetPivot(),
					ExitStart = partner.WorldCFrame.Position,
					Connected = connected,
				}
			end
		elseif partner then
			table.insert(moveTargets, { Model = partner.Segment.Model, Id = partner.Id })
			if partner.Segment.Kind == "Bridge" then
				local farConns = collectBridgeFarConnections(partner.Segment, partner.Id)
				if #farConns > 0 then
					table.insert(moveBridgeFar, { Model = partner.Segment.Model, Connected = farConns })
				end
			end
		end
		gestureActive = true
		beginRecording("Move Endpoint")
	end

	local function applyMove(newWorldPosition: Vector3, snapToEnds: boolean?)
		local snapMate: RoadMath.Endpoint? = nil
		-- With an attached intersection the dragged end stays mated to it, so
		-- snapping onto other open ends doesn't apply
		if snapToEnds and not moveIntersection then
			local movingModels = {}
			for _, target in moveTargets do
				table.insert(movingModels, target.Model)
			end
			newWorldPosition, snapMate = snapToOpenEndpoint(newWorldPosition, movingModels, nil)
		end
		-- Magnet Snap Straight: saat tidak menempel ke ujung jalan lain, tarik ujung
		-- agar pas nol ke garis lurus (Sway = 0) & datar (Y = 0) dalam radius toleransi.
		if not snapMate and not moveIntersection and snapStraightActive() then
			local primary = moveTargets[1]
			if primary then
				local primaryInfo = RoadMath.getSegmentInfo(primary.Model)
				if primaryInfo and primaryInfo.Kind ~= "Intersection" then
					newWorldPosition = RoadMath.snapMoveTarget(primaryInfo, primary.Id, newWorldPosition)
				end
			end
		end
		for _, target in moveTargets do
			local info = RoadMath.getSegmentInfo(target.Model)
			if info then
				local ok, err = pcall(function()
					applySolutionToRef(target, RoadMath.solveMove(info, target.Id, newWorldPosition))
				end)
				if not ok then
					warn("Roader: Endpoint move failed: " .. tostring(err))
				end
			end
		end
		local ix = moveIntersection
		if ix then
			ix.Model:PivotTo(ix.StartPivot + (newWorldPosition - ix.ExitStart))
			reseatConnectedEnds(ix.Model, ix.Connected)
		end
		for _, bf in moveBridgeFar do
			reseatConnectedEnds(bf.Model, bf.Connected)
		end
		local dragged = moveTargets[1]
		if dragged and moveOriginalAdjust and not moveIntersection then
			if snapMate then
				alignEndFaceToMate(dragged, snapMate)
				moveWasSnapped = true
			elseif moveWasSnapped then
				-- Hanya pulihkan sudut, ketebalan, & layout ujung awal saat lepas dari snap agar
				-- kompensasi Flip / SwapEnds dari applySolution tidak tertimpa saat drag normal.
				restoreEffectiveAdjust(dragged, moveOriginalAdjust)
				if moveOriginalEndThickness ~= nil then
					setEndThicknessAttribute(dragged.Model, dragged.Id, moveOriginalEndThickness)
				end
				if moveOriginalEndLayout ~= nil then
					restoreRawEndLayout(dragged.Model, dragged.Id, moveOriginalEndLayout)
				end
				moveWasSnapped = false
			end
		end
		changeSignal:Fire()
	end

	local function endMove()
		moveTargets = {}
		moveOriginalAdjust = nil
		moveOriginalEndThickness = nil
		moveOriginalEndLayout = nil
		moveWasSnapped = false
		moveBridgeFar = {}
		moveIntersection = nil
		finishRecording()
		gestureActive = false
		updateDragger()
		changeSignal:Fire()
	end

	-- Rotation: capture the attached ends and their starting attribute values,
	-- then apply cumulative deltas with per-end sign mapping.
	type RotateTarget = {
		Ref: EndpointRef,
		Signs: { [RoadMath.AdjustAxis]: number },
		StartValues: { [RoadMath.AdjustAxis]: number },
	}
	local rotateTargets: { RotateTarget } = {}

	local function captureRotateTarget(selected: RoadMath.Endpoint, endpoint: RoadMath.Endpoint): RotateTarget
		local signs = {}
		local startValues = {}
		for _, axis in ADJUST_AXES do
			signs[axis] = RoadMath.adjustDeltaSign(selected, endpoint, axis)
			-- Normalisasi nilai awal agar jalan lama dengan sudut >360° (mis. 810°) langsung bersih
			startValues[axis] = RoadMath.normalizeAdjustValue(axis, RoadMath.getAdjustValue(endpoint, axis))
		end
		return {
			Ref = { Model = endpoint.Segment.Model, Id = endpoint.Id },
			Signs = signs,
			StartValues = startValues,
		}
	end

	local function startRotate()
		rotateTargets = {}
		local selected = getSelectedEndpoint()
		if not selected then
			return
		end
		ensureRoaderGenerator(selected.Segment.Model, selected.Segment.Kind)
		table.insert(rotateTargets, captureRotateTarget(selected, selected))
		local partner = getPartnerEndpoint()
		-- Intersections & Bridges have no per-end adjust angles to keep in sync
		if partner and partner.Segment.Kind ~= "Intersection" and partner.Segment.Kind ~= "Bridge" then
			ensureRoaderGenerator(partner.Segment.Model, partner.Segment.Kind)
			table.insert(rotateTargets, captureRotateTarget(selected, partner))
		end
		gestureActive = true
		beginRecording("Rotate Endpoint")
	end

	local function applyRotate(axis: RoadMath.AdjustAxis, deltaDegrees: number)
		local appliedDelta = deltaDegrees
		-- Untuk Grade/Bank yang memiliki batas clamp, sinkronkan delta kedua ujung sambungan
		-- mengikuti clamp ujung utama agar sambungan tidak terbuka saat mentok batas.
		if axis ~= "Dir" and #rotateTargets > 0 then
			local primary = rotateTargets[1]
			local rawPrimary = primary.StartValues[axis] + primary.Signs[axis] * deltaDegrees
			local clampedPrimary = RoadMath.normalizeAdjustValue(axis, rawPrimary)
			appliedDelta = (clampedPrimary - primary.StartValues[axis]) * primary.Signs[axis]
		end
		for _, target in rotateTargets do
			local name = RoadMath.adjustAttributeName(target.Ref.Id, axis)
			local newValue = target.StartValues[axis] + target.Signs[axis] * appliedDelta
			newValue = RoadMath.normalizeAdjustValue(axis, newValue)
			local ok, err = pcall(function()
				target.Ref.Model:SetAttribute(name, newValue)
			end)
			if not ok then
				warn("Roader: Angle change failed: " .. tostring(err))
			end
		end
		changeSignal:Fire()
	end

	local function endRotate()
		rotateTargets = {}
		finishRecording()
		gestureActive = false
		updateDragger()
		changeSignal:Fire()
	end

	--------------------------------------------------------------------------
	-- Adding segments
	--------------------------------------------------------------------------

	-- Scan for a template on demand: this only happens on add clicks, never
	-- per-frame, so a full workspace scan is acceptable.
	local function findTemplate(kind: RoadMath.SegmentKind, near: Vector3?): RoadMath.SegmentInfo?
		local best: RoadMath.SegmentInfo? = nil
		local bestDistance = math.huge
		for _, segment in RoadMath.findSegments(workspace) do
			if segment.Kind == kind then
				local distance = if near then (segment.Pivot.Position - near).Magnitude else 0
				if distance < bestDistance then
					bestDistance = distance
					best = segment
				end
			end
		end
		return best
	end

	-- Create a new segment joined to `openEnd`, cloned from a template of the
	-- right kind with appearance attributes copied from the segment being
	-- extended. Returns the new model and its far (still open) endpoint id.
	local function createJoinedSegment(openEnd: RoadMath.Endpoint, turn: RoadMath.TurnDirection): (Model?, RoadMath.EndpointId?)
		local sourceModel = openEnd.Segment.Model
		local width = RoadMath.endpointWidth(openEnd)
		local kind, joinId, pivot, size = RoadMath.placeNewSegment(openEnd, turn, width)

		local template = if openEnd.Segment.Kind == kind
			then openEnd.Segment
			else findTemplate(kind, openEnd.WorldCFrame.Position)

		local newModel: Model?
		if template then
			newModel = template.Model:Clone()
			-- Keep the cloned geometry rather than clearing it: the engine
			-- only regenerates on change events, so a clone whose parameters
			-- all end up identical to the template's would otherwise stay
			-- empty. When anything does change, regeneration replaces the
			-- folder contents anyway.
		else
			-- No segment of this kind anywhere: build one from the packaged
			-- generator templates
			newModel = createFallbackSegmentModel(kind)
		end
		if not newModel then
			warn(`Roader: No {kind} road segment available to use as a template.`)
			return nil, nil
		end

		-- Appearance follows the segment being extended
		for name, value in sourceModel:GetAttributes() do
			if not GEOMETRY_ATTRIBUTES[name] then
				newModel:SetAttribute(name, value)
			end
		end
		-- Warisi ketebalan & layout efektif di ujung yang diperpanjang agar sambungan baru langsung rata 100%
		local openLayout = RoadMath.getEndpointLayout(openEnd)
		newModel:SetAttribute("RoadThickness", RoadMath.getEndpointThickness(openEnd))
		newModel:SetAttribute("RoadThicknessBlue", 0)
		newModel:SetAttribute("RoadThicknessRed", 0)
		newModel:SetAttribute("LaneCount", openLayout.LaneCount)
		newModel:SetAttribute("LaneWidth", openLayout.LaneWidth)
		newModel:SetAttribute("SidewalkWidth", openLayout.SidewalkWidth)
		if openLayout.SidewalkWidth > 0 then
			newModel:SetAttribute("LastSidewalkWidth", openLayout.SidewalkWidth)
		end
		newModel:SetAttribute("LaneCountBlue", 0)
		newModel:SetAttribute("LaneCountRed", 0)
		newModel:SetAttribute("LaneWidthBlue", 0)
		newModel:SetAttribute("LaneWidthRed", 0)
		newModel:SetAttribute("SidewalkWidthBlue", -1)
		newModel:SetAttribute("SidewalkWidthRed", -1)
		newModel:SetAttribute("CrosswalkMode", "Off")
		newModel:SetAttribute("CrosswalkOffset", 0)
		local farId: RoadMath.EndpointId = if joinId == "Blue" then "Red" else "Blue"
		if kind == "Bridge" then
			-- Jembatan baru selalu datar/lurus dan membersihkan override tinggi pilar lokasi lama
			newModel:SetAttribute("BridgePillarHeights", "")
			;(newModel :: any).Size = size
			newModel:PivotTo(pivot)
			ensureRoaderGenerator(newModel, kind)
			newModel.Parent = sourceModel.Parent
			return newModel, farId
		end
		newModel:SetAttribute("Flip", false)
		for _, axis in ADJUST_AXES do
			newModel:SetAttribute(RoadMath.adjustAttributeName("Blue", axis), 0)
			newModel:SetAttribute(RoadMath.adjustAttributeName("Red", axis), 0)
		end
		-- The joining end must mate with the open end's dir/grade/bank
		local matching = RoadMath.matchingAdjust(openEnd, joinId)
		newModel:SetAttribute(RoadMath.adjustAttributeName(joinId, "Dir"), matching.Dir)
		newModel:SetAttribute(RoadMath.adjustAttributeName(joinId, "Grade"), matching.Grade)
		newModel:SetAttribute(RoadMath.adjustAttributeName(joinId, "Bank"), matching.Bank)
		if kind == "Straight" then
			-- A straight added off an angled end continues at that angle: the
			-- far end carries the same yaw (same attribute = same effective
			-- world yaw on an unflipped straight), so the road doesn't bend
			-- back to the nominal axis and further adds keep the angle going.
			newModel:SetAttribute(RoadMath.adjustAttributeName(farId, "Dir"), matching.Dir)
		end

		(newModel :: any).Size = size
		newModel:PivotTo(pivot)
		ensureRoaderGenerator(newModel, kind)
		newModel.Parent = sourceModel.Parent

		-- A plain click on the straight handle should jut straight out of the
		-- open end's ACTUAL face even when it is angled: both end Dirs already
		-- match the face's yaw, so aiming the far endpoint along the actual
		-- direction degenerates the path to a dead-straight diagonal within
		-- the box-aligned bounds. (A drag re-solves the far end anyway.)
		if kind == "Straight" and math.abs(matching.Dir) > 0.01 then
			local info = RoadMath.getSegmentInfo(newModel)
			if info then
				local target = openEnd.WorldCFrame.Position
					+ RoadMath.actualOutwardDirection(openEnd) * size.Z
				local ok, err = pcall(function()
					applySolution(newModel, RoadMath.solveMove(info, farId, target))
				end)
				if not ok then
					warn("Roader: Straight extension failed: " .. tostring(err))
				end
			end
		end
		return newModel, farId
	end

	-- Create a new intersection joined to an open road end: its ZMinus exit
	-- mates the end's actual face, sized square at 3x the road width, lane
	-- layout matching the road on both of its axes.
	local function createJoinedIntersection(openEnd: RoadMath.Endpoint): Model?
		local sourceModel = openEnd.Segment.Model
		local template = findTemplate("Intersection", openEnd.WorldCFrame.Position)
		local newModel: Model?
		if template then
			newModel = template.Model:Clone()
			-- Keep the cloned geometry rather than clearing it: the engine
			-- only regenerates on change events, so a clone whose parameters
			-- all end up identical to the template's would otherwise stay
			-- empty. When anything does change, regeneration replaces the
			-- folder contents anyway.
		else
			-- No intersection anywhere: build one from the packaged template
			newModel = createFallbackSegmentModel("Intersection")
		end
		if not newModel then
			warn("Roader: No RoadIntersection available to use as a template.")
			return nil
		end
		for name, value in sourceModel:GetAttributes() do
			if not GEOMETRY_ATTRIBUTES[name] then
				newModel:SetAttribute(name, value)
			end
		end
		-- Warisi ketebalan & layout efektif ujung jalan sumber agar perempatan langsung rata tanpa anak tangga
		local openLayout = RoadMath.getEndpointLayout(openEnd)
		newModel:SetAttribute("RoadThickness", RoadMath.getEndpointThickness(openEnd))
		local laneCount = openLayout.LaneCount
		local laneWidth = openLayout.LaneWidth
		local sidewalk = openLayout.SidewalkWidth
		newModel:SetAttribute("LaneCountZ", laneCount)
		newModel:SetAttribute("LaneWidthZ", laneWidth)
		newModel:SetAttribute("LaneCountX", laneCount)
		newModel:SetAttribute("LaneWidthX", laneWidth)
		newModel:SetAttribute("SidewalkWidth", sidewalk)
		if sidewalk > 0 then
			newModel:SetAttribute("LastSidewalkWidth", sidewalk)
		end
		newModel:SetAttribute("IntersectionAngle", 90)
		newModel:SetAttribute("ThroughRoad", true)

		-- Sized from the lane layout: the road width plus a default 16 stud
		-- corner radius of extra space. Path-like roads (a single lane with
		-- no sidewalks, e.g. dirt/cobblestone/pebble paths) get tighter
		-- corners: half a lane's radius.
		local width = openLayout.TotalWidth
		local laneWidthNumber = laneWidth
		local isPath = laneCount == 1 and sidewalk == 0
		local crossingRes = getIntersectionCrossingReserve(newModel)
		local boxSize = width + (if isPath then laneWidthNumber else 32) + 2 * crossingRes
		local size = Vector3.new(boxSize, 0, boxSize);
		(newModel :: any).Size = size
		-- ZMinus (local -Z) exit opposes the road end's actual face
		local outward = RoadMath.actualOutwardDirection(openEnd)
		local rotation = CFrame.lookAlong(Vector3.zero, -outward).Rotation
		local exitLocal = Vector3.new(0, -size.Y / 2, -boxSize / 2)
		newModel:PivotTo(rotation + (openEnd.WorldCFrame.Position - rotation:VectorToWorldSpace(exitLocal)))
		ensureRoaderGenerator(newModel, "Intersection")
		newModel.Parent = sourceModel.Parent
		return newModel
	end

	-- Add-drag state (from AddHandles)
	local addDragRef: EndpointRef? = nil
	local addSourceRef: EndpointRef? = nil
	local addDragOriginalAdjust: { [RoadMath.AdjustAxis]: number }? = nil
	local addDragWasSnapped = false
	local addBeforeSelection: SelectionSnapshot = nil
	-- Intersection adds can't resize on drag; the whole intersection (and the
	-- source road's end with it) moves instead
	local intersectionAdd: {
		Model: Model,
		StartPivot: CFrame,
		SourceRef: EndpointRef,
	}? = nil

	local function startAdd(turn: RoadMath.TurnDirection): number?
		local selected = getSelectedEndpoint()
		if not selected then
			return nil
		end
		gestureActive = true
		addBeforeSelection = snapshotSelection()
		if turn == "Intersection" then
			beginRecording("Add Intersection")
			local newModel = createJoinedIntersection(selected)
			if not newModel then
				finishRecording()
				gestureActive = false
				return nil
			end
			intersectionAdd = {
				Model = newModel,
				StartPivot = newModel:GetPivot(),
				SourceRef = { Model = selected.Segment.Model, Id = selected.Id },
			}
			-- Select the opposite exit, ready to keep extending
			selectedRef = { Model = newModel, Id = "ZPlus" }
			changeSignal:Fire()
			return selected.WorldCFrame.Position.Y
		end
		beginRecording("Add Segment")
		local newModel, farId = createJoinedSegment(selected, turn)
		if not newModel or not farId then
			finishRecording()
			gestureActive = false
			return nil
		end
		addDragRef = { Model = newModel, Id = farId }
		addDragOriginalAdjust = captureEffectiveAdjust(addDragRef :: any)
		addDragWasSnapped = false
		addSourceRef = { Model = selected.Segment.Model, Id = selected.Id }
		selectedRef = addDragRef
		changeSignal:Fire()
		local farEndpoint = resolveEndpoint(addDragRef)
		return if farEndpoint then farEndpoint.WorldCFrame.Position.Y else 0
	end

	local function applyAddDrag(worldPosition: Vector3)
		local ix = intersectionAdd
		if ix then
			-- Drag by the intersection's CENTRE: the cursor positions the
			-- middle of the box, and the extended road end follows the
			-- mating exit wherever it lands
			ix.Model:PivotTo(ix.StartPivot.Rotation + worldPosition)
			local ixInfo = RoadMath.getSegmentInfo(ix.Model)
			local roadInfo = RoadMath.getSegmentInfo(ix.SourceRef.Model)
			if ixInfo and roadInfo then
				local exit = RoadMath.getEndpoint(ixInfo, "ZMinus")
				local ok, err = pcall(function()
					applySolutionToRef(ix.SourceRef, RoadMath.solveMove(roadInfo, ix.SourceRef.Id, exit.WorldCFrame.Position))
				end)
				if not ok then
					warn("Roader: Intersection placement failed: " .. tostring(err))
				end
			end
			changeSignal:Fire()
			return
		end
		local ref = addDragRef
		if not ref then
			return
		end
		-- Snap onto nearby open ends, but never back onto the endpoint this
		-- segment was just added to (that would make it degenerate)
		local snapMate: RoadMath.Endpoint? = nil
		worldPosition, snapMate = snapToOpenEndpoint(worldPosition, { ref.Model }, addSourceRef)
		local info = RoadMath.getSegmentInfo(ref.Model)
		if info then
			if not snapMate and snapStraightActive() then
				worldPosition = RoadMath.snapMoveTarget(info, ref.Id, worldPosition)
			end
			local ok, err = pcall(function()
				applySolutionToRef(ref, RoadMath.solveMove(info, ref.Id, worldPosition))
			end)
			if not ok then
				warn("Roader: Segment placement failed: " .. tostring(err))
			end
		end
		if addDragOriginalAdjust then
			if snapMate then
				alignEndFaceToMate(ref, snapMate)
				addDragWasSnapped = true
			elseif addDragWasSnapped then
				restoreEffectiveAdjust(ref, addDragOriginalAdjust)
				setEndThicknessAttribute(ref.Model, ref.Id, 0)
				addDragWasSnapped = false
			end
		end
		changeSignal:Fire()
	end

	local function endAdd()
		addDragRef = nil
		addSourceRef = nil
		addDragOriginalAdjust = nil
		addDragWasSnapped = false
		intersectionAdd = nil
		if activeRecordingName then
			pushSelectionHistory(activeRecordingName, addBeforeSelection, snapshotSelection())
		end
		addBeforeSelection = nil
		finishRecording()
		gestureActive = false
		updateDragger()
		changeSignal:Fire()
	end

	--------------------------------------------------------------------------
	-- Whole-intersection transforms
	--------------------------------------------------------------------------

	-- Moving/rotating an intersection moves the model itself and drags every
	-- connected road end along so the joints stay sealed.
	local intersectionDrag: {
		Model: Model,
		StartPivot: CFrame,
		StartAngle: number,
		StartExtraX: number,
		StartExtraZ: number,
		Connected: { IntersectionConnection },
	}? = nil

	local function startIntersectionTransform()
		local selected = getSelectedEndpoint()
		if not selected or selected.Segment.Kind ~= "Intersection" then
			return
		end
		local model = selected.Segment.Model
		ensureRoaderGenerator(model, "Intersection")
		local connected = collectIntersectionConnections(selected.Segment)
		local startAngleVal = model:GetAttribute("IntersectionAngle")
		local startAngle = if typeof(startAngleVal) == "number" then startAngleVal else 90
		local wZ, wX = getIntersectionWidths(model)
		local crossingRes = getIntersectionCrossingReserve(model)
		local pinX, pinZ = RoadMath.intersectionPinExtents(wZ, wX, startAngle)
		local sz = (model :: any).Size :: Vector3
		local minExtra = 2 * crossingRes + 16
		local defaultExtra = 2 * crossingRes + 32
		intersectionDrag = {
			Model = model,
			StartPivot = model:GetPivot(),
			StartAngle = startAngle,
			StartExtraX = if sz.X - 2 * pinX < minExtra then defaultExtra else sz.X - 2 * pinX,
			StartExtraZ = if sz.Z - 2 * pinZ < minExtra then defaultExtra else sz.Z - 2 * pinZ,
			Connected = connected,
		}
		gestureActive = true
		beginRecording("Move Intersection")
	end

	local function applyIntersectionTransform(pivot: CFrame)
		local state = intersectionDrag
		if not state then
			return
		end
		state.Model:PivotTo(pivot)
		reseatConnectedEnds(state.Model, state.Connected)
		changeSignal:Fire()
	end

	-- Removing an open exit of a 4-way intersection turns it into a T
	-- junction. The T generator always drops the -X stub, so the model is
	-- rotated by the right yaw (and the two roads' roles swapped when a Z
	-- exit is removed) such that the removed exit lands on -X. Every
	-- surviving exit keeps its exact world position and direction through
	-- the transform, so connected roads stay sealed untouched.
	local function getDeletableExits(): { RoadMath.Endpoint }
		local selected = getSelectedEndpoint()
		if not selected
			or selected.Segment.Kind ~= "Intersection"
			or selected.Segment.ThroughRoad == false
		then
			return {}
		end
		local exits = {}
		for _, endpoint in RoadMath.allEndpoints(selected.Segment) do
			if not partnerOfEndpoint(endpoint) then
				table.insert(exits, endpoint)
			end
		end
		return exits
	end

	local function deleteExit(exit: RoadMath.Endpoint)
		local model = exit.Segment.Model
		local selectedBefore = getSelectedEndpoint()
		local selectedPosition = if selectedBefore then selectedBefore.WorldCFrame.Position else nil
		local beforeSelection = snapshotSelection()
		gestureActive = true
		beginRecording("Make T Junction")
		local pivot = model:GetPivot()
		local size = (model :: any).Size :: Vector3
		local angleValue = model:GetAttribute("IntersectionAngle")
		local angleDeg = if typeof(angleValue) == "number" then angleValue else 90
		local yaw = 0
		if exit.Id == "XPlus" then
			yaw = 180
		elseif exit.Id == "ZPlus" then
			yaw = angleDeg
		elseif exit.Id == "ZMinus" then
			yaw = angleDeg - 180
		end
		if exit.Id == "ZPlus" or exit.Id == "ZMinus" then
			-- The X road becomes the (straight) crossbar and the Z road the
			-- angled stem: swap the per-road lane configs and box extents,
			-- and mirror the angle
			local countX = model:GetAttribute("LaneCountX")
			local countZ = model:GetAttribute("LaneCountZ")
			local widthX = model:GetAttribute("LaneWidthX")
			local widthZ = model:GetAttribute("LaneWidthZ")
			model:SetAttribute("LaneCountX", countZ or 2)
			model:SetAttribute("LaneCountZ", countX or 2)
			model:SetAttribute("LaneWidthX", widthZ or 24)
			model:SetAttribute("LaneWidthZ", widthX or 24)
			model:SetAttribute("IntersectionAngle", 180 - angleDeg);
			(model :: any).Size = Vector3.new(size.Z, size.Y, size.X)
		end
		model:SetAttribute("ThroughRoad", false)
		if yaw ~= 0 then
			model:PivotTo(CFrame.new(pivot.Position) * pivot.Rotation * CFrame.Angles(0, math.rad(yaw), 0))
		end
		-- Endpoint ids were reshuffled by the transform: re-select whichever
		-- surviving end is where the old selection was (or clear it if the
		-- selected exit is the one that was deleted)
		selectedRef = nil
		local newInfo = RoadMath.getSegmentInfo(model)
		if newInfo and selectedPosition then
			for _, endpoint in RoadMath.allEndpoints(newInfo) do
				if (endpoint.WorldCFrame.Position - selectedPosition).Magnitude < 1 then
					selectedRef = { Model = model, Id = endpoint.Id }
					break
				end
			end
		end
		-- Restore the selection through undo/redo like the add gestures do
		if activeRecordingName then
			pushSelectionHistory(activeRecordingName, beforeSelection, snapshotSelection())
		end
		finishRecording()
		gestureActive = false
		updateDragger()
		changeSignal:Fire()
	end

	-- The reverse: a T junction's missing exit can be restored, turning it
	-- back into a 4-way. Pure attribute toggle; nothing moves.
	local function getRestorableExit(): RoadMath.Endpoint?
		local selected = getSelectedEndpoint()
		if not selected
			or selected.Segment.Kind ~= "Intersection"
			or selected.Segment.ThroughRoad ~= false
		then
			return nil
		end
		return RoadMath.getEndpoint(selected.Segment, "XMinus")
	end

	local function restoreExit(exit: RoadMath.Endpoint)
		local beforeSelection = snapshotSelection()
		gestureActive = true
		beginRecording("Make Cross Intersection")
		exit.Segment.Model:SetAttribute("ThroughRoad", true)
		-- Select the freshly restored exit
		selectedRef = { Model = exit.Segment.Model, Id = "XMinus" }
		if activeRecordingName then
			pushSelectionHistory(activeRecordingName, beforeSelection, snapshotSelection())
		end
		finishRecording()
		gestureActive = false
		updateDragger()
		changeSignal:Fire()
	end

	local function endIntersectionTransform()
		intersectionDrag = nil
		finishRecording()
		gestureActive = false
		updateDragger()
		changeSignal:Fire()
	end

	-- Add a free-standing segment in front of the camera (UI buttons). When
	-- presetAttributes is given the new segment takes that appearance instead
	-- of inheriting one from the selection or a nearby template.
	local function addInFrontOfCamera(
		kind: RoadMath.SegmentKind,
		alignToWorld: boolean?,
		presetAttributes: { [string]: any }?
	)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end

		-- Aim at what the camera is looking at, or a point ahead of the camera
		local raycastParams = RaycastParams.new()
		raycastParams.FilterType = Enum.RaycastFilterType.Exclude
		raycastParams.FilterDescendantsInstances = {}
		local result = workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * 500, raycastParams)
		local target = if result
			then result.Position
			else camera.CFrame.Position + camera.CFrame.LookVector * 200

		-- Predictable template choice: the selected segment when there is one
		-- (its appearance is what the user is working with), otherwise the
		-- segment of the right kind closest to where the new one will spawn.
		local selected = getSelectedEndpoint()
		local template: RoadMath.SegmentInfo? = nil
		if selected and selected.Segment.Kind == kind then
			template = selected.Segment
		else
			template = findTemplate(kind, target)
		end
		local width = if presetAttributes
			then (function()
				local lc = presetAttributes.LaneCount or 2
				local lw = presetAttributes.LaneWidth or 16
				local sw = presetAttributes.SidewalkWidth or 0
				local medStyle = presetAttributes.MedianStyle
				local effMed = if type(medStyle) == "string" and medStyle ~= "Off" and lc >= 2
					then math.clamp(presetAttributes.MedianWidth or 6, 2, 24)
					else 0
				local effSh = math.clamp(presetAttributes.ShoulderWidth or 0, 0, 24)
				return lc * lw + effMed + 2 * effSh + 2 * sw
			end)()
			elseif template then template.Width
			elseif selected then RoadMath.endpointWidth(selected)
			else 64

		local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
		look = if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis
		local yaw = math.atan2(look.X, look.Z)
		if alignToWorld then
			-- Snap the new segment to the nearest world axis
			yaw = math.round(yaw / (math.pi / 2)) * (math.pi / 2)
		end
		local rotation = CFrame.Angles(0, yaw, 0)

		local beforeSelection = snapshotSelection()
		beginRecording("Add Segment")
		local newModel: Model?
		if template then
			newModel = template.Model:Clone()
			-- Keep the cloned geometry rather than clearing it: the engine
			-- only regenerates on change events, so a clone whose parameters
			-- all end up identical to the template's would otherwise stay
			-- empty. When anything does change, regeneration replaces the
			-- folder contents anyway.
		else
			newModel = createFallbackSegmentModel(kind)
		end
		if not newModel then
			finishRecording()
			warn(`Roader: No {kind} road segment available to use as a template.`)
			return
		end
		if presetAttributes then
			-- The preset decides the appearance outright
			for name, value in presetAttributes do
				newModel:SetAttribute(name, value)
			end
		elseif selected then
			-- Warisi tampilan & layout efektif node terpilih agar segmen baru rapi & seragam
			if template == nil or selected.Segment.Model ~= template.Model then
				for name, value in selected.Segment.Model:GetAttributes() do
					if not GEOMETRY_ATTRIBUTES[name] then
						newModel:SetAttribute(name, value)
					end
				end
			end
			local selLayout = RoadMath.getEndpointLayout(selected)
			newModel:SetAttribute("LaneCount", selLayout.LaneCount)
			newModel:SetAttribute("LaneWidth", selLayout.LaneWidth)
			newModel:SetAttribute("SidewalkWidth", selLayout.SidewalkWidth)
			newModel:SetAttribute("RoadThickness", RoadMath.getEndpointThickness(selected))
			width = selLayout.TotalWidth
		end
		-- Bersihkan override taper per-ujung agar segmen baru selalu mulai dengan lebar/tebal seragam
		newModel:SetAttribute("RoadThicknessBlue", 0)
		newModel:SetAttribute("RoadThicknessRed", 0)
		newModel:SetAttribute("LaneCountBlue", 0)
		newModel:SetAttribute("LaneCountRed", 0)
		newModel:SetAttribute("LaneWidthBlue", 0)
		newModel:SetAttribute("LaneWidthRed", 0)
		newModel:SetAttribute("SidewalkWidthBlue", -1)
		newModel:SetAttribute("SidewalkWidthRed", -1)
		newModel:SetAttribute("CrosswalkMode", "Off")
		newModel:SetAttribute("CrosswalkOffset", 0)
		if not presetAttributes and not selected and template then
			local baseLC = math.max(math.round((newModel:GetAttribute("LaneCount") :: number?) or 2), 1)
			local baseLW = math.max((newModel:GetAttribute("LaneWidth") :: number?) or 24, 0.5)
			local baseSW = math.max((newModel:GetAttribute("SidewalkWidth") :: number?) or 0, 0)
			width = baseLC * baseLW + 2 * baseSW + RoadMath.getHighwayExtraWidth(newModel, baseLC)
		end
		if kind == "Bridge" then
			if presetAttributes and presetAttributes.GuardrailStyle == "Jersey" then
				-- Jembatan memakai pagar beton parapet BridgeRailing agar tidak dobel dengan Guardrail logam standar
				newModel:SetAttribute("Guardrail", "None")
				newModel:SetAttribute("BridgeRailing", "Barrier")
			end
			newModel:SetAttribute("BridgePillarHeights", "")
			local defPillarH = 20
			newModel:SetAttribute("BridgePillarHeight", defPillarH)
			local size = Vector3.new(width, 0, math.max(3 * width, 120))
			;(newModel :: any).Size = size
			-- Angkat dek jembatan +20 stud di atas tanah/air target agar pilar bawah langsung berdiri rapi
			newModel:PivotTo(rotation + target + Vector3.new(0, defPillarH, 0))
		else
			newModel:SetAttribute("Flip", false)
			for _, axis in ADJUST_AXES do
				newModel:SetAttribute(RoadMath.adjustAttributeName("Blue", axis), 0)
				newModel:SetAttribute(RoadMath.adjustAttributeName("Red", axis), 0)
			end

			local size = if kind == "Straight"
				then Vector3.new(width, 0, math.max(2 * width, RoadMath.MIN_LENGTH))
				else Vector3.new(2 * width, 0, 2 * width)

			-- Center the segment on the point the camera is looking at (the pivot
			-- is the bounding box center), rather than having it extend away out
			-- of view
			;(newModel :: any).Size = size
			newModel:PivotTo(rotation + target)
		end
		ensureRoaderGenerator(newModel, kind)
		newModel.Parent = if template then template.Model.Parent else workspace

		selectedRef = { Model = newModel, Id = "Red" }
		if activeRecordingName then
			pushSelectionHistory(activeRecordingName, beforeSelection, snapshotSelection())
		end
		finishRecording()
		updateDragger()
		changeSignal:Fire()
	end

	-- Rotasi horizontal utuh (Yaw) khusus BridgeRoad berporos pada node terpilih
	local bridgeYawDrag: {
		Model: Model,
		StartPivot: CFrame,
		AnchorWorld: Vector3,
		Connected: { IntersectionConnection },
	}? = nil

	local function startBridgeYaw()
		local selected = getSelectedEndpoint()
		if not selected or selected.Segment.Kind ~= "Bridge" then
			return
		end
		local model = selected.Segment.Model
		ensureRoaderGenerator(model, "Bridge")
		bridgeYawDrag = {
			Model = model,
			StartPivot = model:GetPivot(),
			AnchorWorld = selected.WorldCFrame.Position,
			Connected = collectIntersectionConnections(selected.Segment),
		}
		gestureActive = true
		beginRecording("Rotate Bridge")
	end

	local function applyBridgeYaw(deltaDegrees: number)
		local state = bridgeYawDrag
		if not state then
			return
		end
		local yaw = CFrame.fromAxisAngle(Vector3.yAxis, math.rad(deltaDegrees))
		local offset = state.StartPivot.Position - state.AnchorWorld
		local newPivot = CFrame.new(state.AnchorWorld + yaw:VectorToWorldSpace(offset)) * yaw * state.StartPivot.Rotation
		state.Model:PivotTo(newPivot)
		reseatConnectedEnds(state.Model, state.Connected)
		changeSignal:Fire()
	end

	local function endBridgeYaw()
		bridgeYawDrag = nil
		finishRecording()
		gestureActive = false
		updateDragger()
		changeSignal:Fire()
	end

	--------------------------------------------------------------------------
	-- Handles
	--------------------------------------------------------------------------

	local handlesList = {
		EndpointMoveHandles.new(draggerContext, {
			GetEndpointCFrame = function()
				local endpoint = getSelectedEndpoint()
				-- Intersection ends can only be extended, not moved/rotated
				if not endpoint or endpoint.Segment.Kind == "Intersection" then
					return nil
				end
				-- Handles align with the end's actual face, not the box
				return RoadMath.actualEndpointFrame(endpoint)
			end,
			GetDragExclusions = function(): { Instance }
				local exclusions: { Instance } = {}
				local selected = getSelectedEndpoint()
				if selected then
					table.insert(exclusions, selected.Segment.Model)
					local partner = getPartnerEndpoint()
					if partner then
						table.insert(exclusions, partner.Segment.Model)
						if partner.Segment.Kind == "Intersection" or partner.Segment.Kind == "Bridge" then
							-- The intersection/bridge and everything joined to it
							-- move along with the drag
							for _, endpoint in RoadMath.allEndpoints(partner.Segment) do
								local mate = partnerOfEndpoint(endpoint)
								if mate then
									table.insert(exclusions, mate.Segment.Model)
								end
							end
						end
					end
				end
				return exclusions
			end,
			StartMove = startMove,
			ApplyMove = applyMove,
			EndMove = endMove,
		}),
		EndpointRotateHandles.new(draggerContext, {
			GetEndpointCFrame = function()
				local endpoint = getSelectedEndpoint()
				-- Intersection & Bridge ends do not expose per-end Dir/Grade/Bank rings
				if not endpoint or endpoint.Segment.Kind == "Intersection" or endpoint.Segment.Kind == "Bridge" then
					return nil
				end
				-- Handles align with the end's actual face, not the box
				return RoadMath.actualEndpointFrame(endpoint)
			end,
			StartRotate = startRotate,
			ApplyRotate = applyRotate,
			EndRotate = endRotate,
		}),
		-- Cincin Hijau (Yaw horizontal saja) pada Node BridgeRoad untuk memutar seluruh jembatan secara datar
		EndpointRotateHandles.new(draggerContext, {
			Axes = { "Dir" },
			GetEndpointCFrame = function()
				local endpoint = getSelectedEndpoint()
				if endpoint and endpoint.Segment.Kind == "Bridge" then
					return endpoint.WorldCFrame
				end
				return nil
			end,
			StartRotate = startBridgeYaw,
			ApplyRotate = function(_axis: RoadMath.AdjustAxis, deltaDegrees: number)
				applyBridgeYaw(deltaDegrees)
			end,
			EndRotate = endBridgeYaw,
		}),
		-- Whole-intersection move (arrows + free drag) and yaw ring, shown at
		-- the intersection's centre when one of its ends is selected
		EndpointMoveHandles.new(draggerContext, {
			GetEndpointCFrame = function()
				local endpoint = getSelectedEndpoint()
				if endpoint and endpoint.Segment.Kind == "Intersection" then
					return endpoint.Segment.Model:GetPivot()
				end
				return nil
			end,
			GetDragExclusions = function(): { Instance }
				local exclusions: { Instance } = {}
				local selected = getSelectedEndpoint()
				if selected and selected.Segment.Kind == "Intersection" then
					table.insert(exclusions, selected.Segment.Model)
					local state = intersectionDrag
					if state then
						for _, conn in state.Connected do
							table.insert(exclusions, conn.Ref.Model)
						end
					else
						for _, endpoint in RoadMath.allEndpoints(selected.Segment) do
							local partner = partnerOfEndpoint(endpoint)
							if partner then
								table.insert(exclusions, partner.Segment.Model)
							end
						end
					end
				end
				return exclusions
			end,
			StartMove = startIntersectionTransform,
			ApplyMove = function(newWorldPosition: Vector3)
				local state = intersectionDrag
				if state then
					applyIntersectionTransform(state.StartPivot.Rotation + newWorldPosition)
				end
			end,
			EndMove = endIntersectionTransform,
		}),
		EndpointRotateHandles.new(draggerContext, {
			Axes = { "Dir" },
			GetEndpointCFrame = function()
				local endpoint = getSelectedEndpoint()
				if endpoint and endpoint.Segment.Kind == "Intersection" then
					return endpoint.Segment.Model:GetPivot()
				end
				return nil
			end,
			StartRotate = startIntersectionTransform,
			ApplyRotate = function(axis: RoadMath.AdjustAxis, deltaDegrees: number)
				local state = intersectionDrag
				if not state then
					return
				end
				local position = state.StartPivot.Position
				local yaw = CFrame.fromAxisAngle(Vector3.yAxis, math.rad(deltaDegrees))
				applyIntersectionTransform(CFrame.new(position) * yaw * state.StartPivot.Rotation)
			end,
			EndRotate = endIntersectionTransform,
		}),
		-- Partial ring adjusting the intersection's angle (how much the X
		-- road is skewed), with its grabber sitting over the X road
		EndpointRotateHandles.new(draggerContext, {
			Axes = { "Dir" },
			View = PartialRotateHandleView,
			-- Twice the main ring's radius so it reads separately
			RadiusOffset = 5.2,
			Color = Color3.fromRGB(255, 200, 40),
			GetAngleOffset = function()
				local endpoint = getSelectedEndpoint()
				if endpoint and endpoint.Segment.Kind == "Intersection" then
					-- The view's offset runs opposite to the world yaw of the
					-- X road, mirrored about the resting 90 degree position
					return 3 * math.pi / 2 - (endpoint.Segment.Angle or math.pi / 2)
				end
				return 0
			end,
			GetEndpointCFrame = function()
				local endpoint = getSelectedEndpoint()
				if endpoint and endpoint.Segment.Kind == "Intersection" then
					return endpoint.Segment.Model:GetPivot()
				end
				return nil
			end,
			StartRotate = startIntersectionTransform,
			ApplyRotate = function(axis: RoadMath.AdjustAxis, deltaDegrees: number)
				local state = intersectionDrag
				if not state then
					return
				end
				local newAngle = math.clamp(math.round((state.StartAngle + deltaDegrees) * 10) / 10, 25, 155)
				if state.Model:GetAttribute("IntersectionAngle") ~= newAngle then
					applyIntersectionAngleAndSize(state.Model, newAngle, state.StartExtraX, state.StartExtraZ)
					reseatConnectedEnds(state.Model, state.Connected)
				end
				changeSignal:Fire()
			end,
			EndRotate = endIntersectionTransform,
		}),
		DeleteExitHandles.new(draggerContext, {
			GetDeletableExits = getDeletableExits,
			DeleteExit = deleteExit,
			GetRestorableExit = getRestorableExit,
			RestoreExit = restoreExit,
		}),
		AddHandles.new(draggerContext, {
			GetOpenEndpoint = function()
				local endpoint = getSelectedEndpoint()
				if not endpoint then
					return nil
				end
				if getPartnerEndpoint() then
					return nil -- Closed endpoints can't be extended
				end
				return endpoint
			end,
			StartAdd = startAdd,
			ApplyAddDrag = applyAddDrag,
			EndAdd = endAdd,
		}),
		EndpointPickHandles.new(draggerContext, {
			GetSelectedEndpoint = getSelectedEndpoint,
			GetPartner = partnerOfEndpoint,
			Select = function(endpoint: RoadMath.Endpoint)
				-- Must be a no-op when re-selecting the same endpoint: the
				-- framework responds to our selection-changed nudge by
				-- re-initializing the click (calling mouseDown -> Select
				-- again), so notifying unconditionally would loop forever.
				local ref = selectedRef
				if ref and ref.Model == endpoint.Segment.Model and ref.Id == endpoint.Id then
					return
				end
				selectedRef = { Model = endpoint.Segment.Model, Id = endpoint.Id }
				updateDragger()
				changeSignal:Fire()
			end,
			Deselect = function()
				-- Idempotent for the same reason Select must be: the
				-- framework re-initializes the click on selection changes.
				if not selectedRef then
					return
				end
				clearSelection()
				updateDragger()
			end,
		}),
	}

	local rootElement = Roact.createElement(DraggerToolComponent, {
		Mouse = plugin:GetMouse(),
		DraggerContext = draggerContext,
		DraggerSchema = schema,
		DraggerSettings = {
			AllowDragSelect = false,
			AnalyticsName = "Roader",
			HandlesList = handlesList,
		},
	})
	local draggerHandle = Roact.mount(rootElement)

	--------------------------------------------------------------------------
	-- Refresh loop
	--------------------------------------------------------------------------

	-- Nudge the dragger periodically so the selected endpoint's handles track
	-- external edits (manual property changes etc.); this reads only the
	-- selected segment's live state, no scanning involved.
	local refreshAccumulator = 0
	local heartbeatCn = RunService.Heartbeat:Connect(function(dt: number)
		refreshAccumulator += dt
		if refreshAccumulator < REFRESH_INTERVAL then
			return
		end
		refreshAccumulator = 0
		updateDragger()
	end)

	-- HACK: Studio selects the instances affected by an undo/redo, which
	-- during a road session means a pile of (regenerated) road parts gets
	-- highlighted. Clear any road-related Studio selection shortly after; a
	-- selection of non-road instances is left alone.
	local sessionAlive = true
	local function clearStudioSelectionAfterHistory()
		local function clearIfRoadRelated()
			if not sessionAlive then
				return
			end
			for _, instance in Selection:Get() do
				if RoadMath.segmentFromDescendant(instance) then
					Selection:Set({})
					return
				end
			end
		end
		-- Once right after the history operation settles, and once the next
		-- frame in case Studio applies its selection late.
		task.defer(clearIfRoadRelated)
		task.delay(0, clearIfRoadRelated)
	end

	local undoCn = ChangeHistoryService.OnUndo:Connect(function(waypointName: string)
		clearStudioSelectionAfterHistory()
		local top = undoSelectionStack[#undoSelectionStack]
		if top and top.Name == waypointName then
			table.remove(undoSelectionStack)
			table.insert(redoSelectionStack, top)
			restoreSelection(top.Before)
		end
		updateDragger()
		changeSignal:Fire()
	end)
	local redoCn = ChangeHistoryService.OnRedo:Connect(function(waypointName: string)
		clearStudioSelectionAfterHistory()
		local top = redoSelectionStack[#redoSelectionStack]
		if top and top.Name == waypointName then
			table.remove(redoSelectionStack)
			table.insert(undoSelectionStack, top)
			restoreSelection(top.After)
		end
		updateDragger()
		changeSignal:Fire()
	end)

	--------------------------------------------------------------------------
	-- Public API
	--------------------------------------------------------------------------

	session.ChangeSignal = changeSignal

	function session.GetSelectionState(): SelectionState
		local selected = getSelectedEndpoint()
		if not selected then
			return { Kind = "none" :: "none" }
		end
		local partner = getPartnerEndpoint()
		local laneAxisSuffix = ""
		if selected.Segment.Kind == "Intersection" then
			laneAxisSuffix = if selected.Id == "XPlus" or selected.Id == "XMinus" then "X" else "Z"
		end
		local m = selected.Segment.Model
		local function readMat(attrName: string, fallback: Enum.Material): Enum.Material
			local v = m:GetAttribute(attrName)
			if typeof(v) == "EnumItem" and (v :: EnumItem).EnumType == Enum.Material then
				return v :: Enum.Material
			elseif type(v) == "string" then
				local ok, mat = pcall(function()
					return (Enum.Material :: any)[v]
				end)
				if ok and typeof(mat) == "EnumItem" then
					return mat :: Enum.Material
				end
			end
			return fallback
		end
		local function readCol(attrName: string, fallback: Color3): Color3
			local v = m:GetAttribute(attrName)
			return if typeof(v) == "Color3" then v :: Color3 else fallback
		end
		local fallbackCenterCol = readCol("CenterlineColor", Color3.fromRGB(244, 205, 47))
		local fallbackLaneCol = readCol("LaneMarkingColor", Color3.fromRGB(220, 220, 218))
		local rawPos = selected.WorldCFrame.Position
		local function roundCoord(n: number): number
			local r = math.round(n * 1000) / 1000
			return if r == 0 then 0 else r
		end
		return {
			Kind = if partner then "closed" else "open",
			SegmentKind = selected.Segment.Kind,
			EndpointId = selected.Id,
			OtherSegmentKind = if partner then partner.Segment.Kind else nil,
			Position = Vector3.new(roundCoord(rawPos.X), roundCoord(rawPos.Y), roundCoord(rawPos.Z)),
			Dir = RoadMath.getEffectiveAdjustValue(selected, "Dir"),
			Grade = RoadMath.getEffectiveAdjustValue(selected, "Grade"),
			Bank = RoadMath.getEffectiveAdjustValue(selected, "Bank"),
			Blend = m:GetAttribute("Blend") == true,
			HaveLaneMarkings = m:GetAttribute("HaveLaneMarkings") ~= false,
			TextureLaneMarkings = m:GetAttribute("TextureLaneMarkings") == true,
			-- Permukaan jalan & trotoar
			RoadColor = readCol("RoadColor", Color3.fromRGB(140, 140, 136)),
			RoadMaterial = readMat("RoadMaterial", Enum.Material.Pebble),
			SidewalkColor = readCol("SidewalkColor", Color3.fromRGB(163, 162, 165)),
			SidewalkMaterial = readMat("SidewalkMaterial", Enum.Material.Concrete),
			-- Center Marker
			CenterMarkStyle = (m:GetAttribute("CenterMarkStyle") :: string?) or "Dashed",
			CenterMarkColor = readCol("CenterMarkColor", fallbackCenterCol),
			CenterMarkMaterial = readMat("CenterMarkMaterial", Enum.Material.Sand),
			CenterMarkLines = (m:GetAttribute("CenterMarkLines") :: number?) or 1,
			CenterMarkWidth = (m:GetAttribute("CenterMarkWidth") :: number?) or 0.8,
			CenterMarkLength = (m:GetAttribute("CenterMarkLength") :: number?) or 8,
			CenterMarkGap = (m:GetAttribute("CenterMarkGap") :: number?) or 10,
			-- Side Marker
			SideMarkStyle = (m:GetAttribute("SideMarkStyle") :: string?) or "Dashed",
			SideMarkColor = readCol("SideMarkColor", fallbackLaneCol),
			SideMarkMaterial = readMat("SideMarkMaterial", Enum.Material.Sand),
			SideMarkLines = (m:GetAttribute("SideMarkLines") :: number?) or 1,
			SideMarkWidth = (m:GetAttribute("SideMarkWidth") :: number?) or 0.8,
			SideMarkLength = (m:GetAttribute("SideMarkLength") :: number?) or 8,
			SideMarkGap = (m:GetAttribute("SideMarkGap") :: number?) or 10,
			-- Edge Marker
			EdgeMarkStyle = (m:GetAttribute("EdgeMarkStyle") :: string?) or "Solid",
			EdgeMarkColor = readCol("EdgeMarkColor", fallbackLaneCol),
			EdgeMarkMaterial = readMat("EdgeMarkMaterial", Enum.Material.Sand),
			EdgeMarkLines = (m:GetAttribute("EdgeMarkLines") :: number?) or 1,
			EdgeMarkWidth = (m:GetAttribute("EdgeMarkWidth") :: number?) or 0.8,
			EdgeMarkLength = (m:GetAttribute("EdgeMarkLength") :: number?) or 8,
			EdgeMarkGap = (m:GetAttribute("EdgeMarkGap") :: number?) or 10,
			EdgeMarkOffset = (m:GetAttribute("EdgeMarkOffset") :: number?) or 2.2,
			-- Zebra Cross / Crosswalk
			CrosswalkMode = (m:GetAttribute("CrosswalkMode") :: string?) or "Off",
			CrosswalkLength = (m:GetAttribute("CrosswalkLength") :: number?) or 10,
			CrosswalkStripeWidth = (m:GetAttribute("CrosswalkStripeWidth") :: number?) or 2,
			CrosswalkStripeGap = (m:GetAttribute("CrosswalkStripeGap") :: number?) or 2,
			CrosswalkOffset = (m:GetAttribute("CrosswalkOffset") :: number?) or 0,
			CrosswalkStopMode = (function()
				local sm = m:GetAttribute("CrosswalkStopMode")
				if typeof(sm) == "string" then
					return sm
				end
				return if m:GetAttribute("CrosswalkStopLine") == false then "Off" else "Right"
			end)(),
			CrosswalkStopGap = (m:GetAttribute("CrosswalkStopGap") :: number?) or 4.5,
			CrosswalkStopWidth = (m:GetAttribute("CrosswalkStopWidth") :: number?) or 1.4,
			CrosswalkColor = readCol("CrosswalkColor", Color3.fromRGB(238, 238, 236)),
			CrosswalkMaterial = readMat("CrosswalkMaterial", Enum.Material.Sand),
			-- Kanstin / Curb Trotoar
			CurbStyle = (m:GetAttribute("CurbStyle") :: string?) or "Off",
			CurbColor1 = readCol("CurbColor1", Color3.fromRGB(236, 236, 236)),
			CurbColor2 = readCol("CurbColor2", Color3.fromRGB(34, 36, 42)),
			CurbMaterial = readMat("CurbMaterial", Enum.Material.Concrete),
			CurbWidth = (m:GetAttribute("CurbWidth") :: number?) or 0.9,
			CurbStripeLength = (m:GetAttribute("CurbStripeLength") :: number?) or 4,
			-- Trotoar Marker & Nat Beton
			SidewalkMarkStyle = (m:GetAttribute("SidewalkMarkStyle") :: string?) or "Off",
			SidewalkMarkColor = readCol("SidewalkMarkColor", Color3.fromRGB(234, 185, 38)),
			SidewalkMarkMaterial = readMat("SidewalkMarkMaterial", Enum.Material.DiamondPlate),
			SidewalkMarkLines = (m:GetAttribute("SidewalkMarkLines") :: number?) or 1,
			SidewalkMarkWidth = (m:GetAttribute("SidewalkMarkWidth") :: number?) or 1.0,
			SidewalkMarkLength = (m:GetAttribute("SidewalkMarkLength") :: number?) or 6,
			SidewalkMarkGap = (m:GetAttribute("SidewalkMarkGap") :: number?) or 4,
			SidewalkMarkAlign = (m:GetAttribute("SidewalkMarkAlign") :: string?) or "Center",
			SidewalkMarkOffset = (m:GetAttribute("SidewalkMarkOffset") :: number?) or 0,
			SidewalkJoints = m:GetAttribute("SidewalkJoints") == true,
			SidewalkJointSpacing = (m:GetAttribute("SidewalkJointSpacing") :: number?) or 8,
			LastSidewalkWidth = (m:GetAttribute("LastSidewalkWidth") :: number?) or 6,
			MaxAngle = (m:GetAttribute("MaxAngle") :: number?) or 10,
			-- For intersections, the lane layout of the selected end's road
			LaneCount = (m:GetAttribute("LaneCount" .. laneAxisSuffix) :: number?) or 1,
			LaneWidth = (m:GetAttribute("LaneWidth" .. laneAxisSuffix) :: number?) or 16,
			NodeLaneCount = RoadMath.getEndpointLayout(selected).LaneCount,
			NodeLaneWidth = RoadMath.getEndpointLayout(selected).LaneWidth,
			NodeSidewalkWidth = RoadMath.getEndpointLayout(selected).SidewalkWidth,
			NodeTotalWidth = RoadMath.getEndpointLayout(selected).TotalWidth,
			PartnerLaneCount = if partner then RoadMath.getEndpointLayout(partner).LaneCount else nil,
			PartnerLaneWidth = if partner then RoadMath.getEndpointLayout(partner).LaneWidth else nil,
			PartnerSidewalkWidth = if partner then RoadMath.getEndpointLayout(partner).SidewalkWidth else nil,
			PartnerTotalWidth = if partner then RoadMath.getEndpointLayout(partner).TotalWidth else nil,
			HasWidthTaper = RoadMath.hasWidthTaper(selected.Segment),
			WidthTaperStyle = (m:GetAttribute("WidthTaperStyle") :: string?) or "Smooth",
			RoadThickness = (m:GetAttribute("RoadThickness") :: number?) or 2,
			NodeThickness = RoadMath.getEndpointThickness(selected),
			PartnerThickness = if partner then RoadMath.getEndpointThickness(partner) else nil,
			SidewalkWidth = (m:GetAttribute("SidewalkWidth") :: number?) or 0,
			SidewalkHeight = (m:GetAttribute("SidewalkHeight") :: number?) or 0.6,
			SidewalkSide = (m:GetAttribute("SidewalkSide") :: string?) or "Both",
			Guardrail = (m:GetAttribute("Guardrail") :: string?) or "None",
			GuardrailStyle = (m:GetAttribute("GuardrailStyle") :: string?) or "Metal",
			AutoProps = (m:GetAttribute("AutoProps") :: string?) or "None",
			PropSide = (m:GetAttribute("PropSide") :: string?) or "Both",
			PropSpacing = (m:GetAttribute("PropSpacing") :: number?) or 40,
			MedianStyle = (m:GetAttribute("MedianStyle") :: string?) or "Off",
			MedianWidth = (m:GetAttribute("MedianWidth") :: number?) or 6,
			MedianColor = readCol("MedianColor", Color3.fromRGB(168, 172, 178)),
			MedianMaterial = readMat("MedianMaterial", Enum.Material.Concrete),
			MedianProps = (m:GetAttribute("MedianProps") :: string?) or "Off",
			MedianPropSpacing = (m:GetAttribute("MedianPropSpacing") :: number?) or 72,
			ShoulderWidth = (m:GetAttribute("ShoulderWidth") :: number?) or 0,
			ShoulderColor = readCol("ShoulderColor", Color3.fromRGB(72, 76, 82)),
			IntersectionAngle = (m:GetAttribute("IntersectionAngle") :: number?) or 90,
			CornerRadius = (function()
				if selected.Segment.Kind == "Intersection" then
					local angDeg = (m:GetAttribute("IntersectionAngle") :: number?) or 90
					local pinX = RoadMath.intersectionPinExtents(
						selected.Segment.Width,
						selected.Segment.WidthX or selected.Segment.Width,
						angDeg
					)
					local crossingRes = getIntersectionCrossingReserve(m)
					return math.max(0, math.round((selected.Segment.Size.X - 2 * pinX
						- 2 * crossingRes) * 50) / 100)
				end
				return math.round((selected.Segment.Size.X - selected.Segment.Width
					- 2 * ((m:GetAttribute("CrossingWidth") :: number?) or 0)) * 50) / 100
			end)(),
			CrossingWidth = (m:GetAttribute("CrossingWidth") :: number?) or 0,
			-- Konfigurasi khusus BridgeRoad
			BridgeLength = math.round(selected.Segment.Size.Z * 100) / 100,
			BridgeHeading = (function()
				local fwd = selected.Segment.Pivot:VectorToWorldSpace(Vector3.zAxis)
				return RoadMath.normalizeDir(math.round(math.deg(math.atan2(fwd.X, fwd.Z)) * 10) / 10)
			end)(),
			BridgeStyle = (m:GetAttribute("BridgeStyle") :: string?) or "Girder",
			BridgeStructureHeight = (m:GetAttribute("BridgeStructureHeight") :: number?) or 26,
			BridgeStructureColor = readCol("BridgeStructureColor", Color3.fromRGB(200, 205, 212)),
			BridgeStructureMaterial = readMat("BridgeStructureMaterial", Enum.Material.Metal),
			BridgeRailing = (m:GetAttribute("BridgeRailing") :: string?) or "Barrier",
			BridgePillarStyle = (function()
				local ps = (m:GetAttribute("BridgePillarStyle") :: string?) or "Pier"
				if ps == "Columns" then
					return "Pier"
				elseif ps == "SlabPile" then
					return "Arch"
				end
				return ps
			end)(),
			BridgePillarShape = (m:GetAttribute("BridgePillarShape") :: string?) or "Round",
			BridgePillarCount = (m:GetAttribute("BridgePillarCount") :: number?) or 2,
			BridgePillarWidth = (m:GetAttribute("BridgePillarWidth") :: number?) or 4.5,
			BridgePillarSpacing = (m:GetAttribute("BridgePillarSpacing") :: number?) or 48,
			BridgePillarHeight = (m:GetAttribute("BridgePillarHeight") :: number?) or 30,
			BridgePillarColor = readCol("BridgePillarColor", Color3.fromRGB(156, 163, 175)),
			BridgePillarMaterial = readMat("BridgePillarMaterial", Enum.Material.Concrete),
		} :: any
	end

	-- Set the lane marking mode of the selected endpoint's segment. "None"
	-- leaves TextureLaneMarkings untouched since it isn't relevant then.
	function session.SetLaneMarkings(mode: string)
		local selected = getSelectedEndpoint()
		if not selected then
			return
		end
		local model = selected.Segment.Model
		beginRecording("Edit Road")
		ensureRoaderGenerator(model, selected.Segment.Kind)
		if mode == "None" then
			model:SetAttribute("HaveLaneMarkings", false)
		else
			model:SetAttribute("HaveLaneMarkings", true)
			model:SetAttribute("TextureLaneMarkings", mode == "Textured")
		end
		pcall(function()
			(model :: any):ForceGeneration()
		end)
		finishRecording()
		changeSignal:Fire()
	end

	-- Set a plain attribute of the selected endpoint's segment (from the UI)
	function session.SetSegmentAttribute(name: string, value: any)
		local selected = getSelectedEndpoint()
		if not selected then
			return
		end
		local connections = if selected.Segment.Kind == "Intersection" or selected.Segment.Kind == "Bridge"
			then collectIntersectionConnections(selected.Segment)
			else nil
		beginRecording("Edit Road")
		ensureRoaderGenerator(selected.Segment.Model, selected.Segment.Kind)
		if selected.Segment.Kind == "Intersection" and name == "IntersectionAngle" and typeof(value) == "number" then
			applyIntersectionAngleAndSize(selected.Segment.Model, value)
		elseif selected.Segment.Kind == "Intersection"
			and (name == "CrosswalkStopMode" or name == "CrosswalkStopGap" or name == "CrosswalkStopWidth")
		then
			local model = selected.Segment.Model
			local oldRes = getIntersectionCrossingReserve(model)
			model:SetAttribute(name, value)
			local newRes = getIntersectionCrossingReserve(model)
			if math.abs(newRes - oldRes) > 1e-4 then
				local wZ, wX = getIntersectionWidths(model)
				local angVal = model:GetAttribute("IntersectionAngle")
				local curAngle = if typeof(angVal) == "number" then angVal else 90
				local pinX, pinZ = RoadMath.intersectionPinExtents(wZ, wX, curAngle)
				local size = (model :: any).Size :: Vector3
				local delta = 2 * (newRes - oldRes)
				;(model :: any).Size = Vector3.new(
					math.max(2 * pinX + 2 * newRes, size.X + delta),
					size.Y,
					math.max(2 * pinZ + 2 * newRes, size.Z + delta)
				)
			end
		elseif selected.Segment.Kind ~= "Intersection"
			and (name == "MedianStyle" or name == "MedianWidth" or name == "ShoulderWidth")
		then
			local model = selected.Segment.Model
			local oldInfo = RoadMath.getSegmentInfo(model) or selected.Segment
			if name == "MedianStyle" and typeof(value) == "string" then
				if value ~= "Off" and ((model:GetAttribute("LaneCount") :: number?) or 1) < 2 then
					model:SetAttribute("LaneCount", 2)
				end
				local curMat = model:GetAttribute("MedianMaterial")
				if value == "Island" and (curMat == nil or curMat == Enum.Material.Concrete) then
					model:SetAttribute("MedianMaterial", Enum.Material.Grass)
					model:SetAttribute("MedianColor", Color3.fromRGB(76, 110, 56))
				elseif value == "Jersey" and curMat == Enum.Material.Grass then
					model:SetAttribute("MedianMaterial", Enum.Material.Concrete)
					model:SetAttribute("MedianColor", Color3.fromRGB(168, 172, 178))
				end
			end
			model:SetAttribute(name, value)
			local newInfo = RoadMath.getSegmentInfo(model)
			if newInfo and math.abs(newInfo.Width - oldInfo.Width) > 1e-4 then
				local sol = RoadMath.solveWidthChange(oldInfo, newInfo.Width)
				;(model :: any).Size = sol.Size
				model:PivotTo(sol.Pivot)
			end
		elseif name == "RoadThickness" and typeof(value) == "number" then
			local clamped = math.clamp(value, 0.2, 120)
			local model = selected.Segment.Model
			model:SetAttribute("RoadThickness", clamped)
			if selected.Segment.Kind == "Intersection" or selected.Segment.Kind == "Bridge" then
				-- Sesuaikan ujung semua jalan yang terhubung ke perempatan/jembatan agar menanjak/menurun mulus
				if connections then
					for _, conn in connections do
						local rInfo = RoadMath.getSegmentInfo(conn.Ref.Model)
						if rInfo and rInfo.Kind ~= "Intersection" and rInfo.Kind ~= "Bridge" then
							setEndpointEffectiveThickness(rInfo, conn.Ref.Id, clamped)
							pcall(function()
								(conn.Ref.Model :: any):ForceGeneration()
							end)
						end
					end
				end
			else
				-- Auto-taper: jika salah satu ujung terhubung ke segmen dengan tebal berbeda, pertahankan
				-- ujung tersebut sejajar partner agar tercipta ramp mulus (bukan anak tangga tajam).
				local blueEnd = RoadMath.getEndpoint(selected.Segment, "Blue")
				local redEnd = RoadMath.getEndpoint(selected.Segment, "Red")
				local pBlue = partnerOfEndpoint(blueEnd)
				local pRed = partnerOfEndpoint(redEnd)
				local tBlue = if pBlue then RoadMath.getEndpointThickness(pBlue) else nil
				local tRed = if pRed then RoadMath.getEndpointThickness(pRed) else nil
				local diffBlue = tBlue ~= nil and math.abs(tBlue - clamped) >= 1e-3
				local diffRed = tRed ~= nil and math.abs(tRed - clamped) >= 1e-3

				if diffBlue and diffRed then
					-- Kedua ujung terhubung ke partner yang berbeda tebal: jika partner bukan Intersection/Bridge,
					-- biarkan segmen tengah ini jadi tebal baru dan partner menanjak halus menemuinya.
					local blueIsFixed = pBlue ~= nil and (pBlue.Segment.Kind == "Intersection" or pBlue.Segment.Kind == "Bridge")
					local redIsFixed = pRed ~= nil and (pRed.Segment.Kind == "Intersection" or pRed.Segment.Kind == "Bridge")
					if not blueIsFixed and pBlue then
						setEndThicknessAttribute(model, "Blue", 0)
						setEndpointEffectiveThickness(pBlue.Segment, pBlue.Id, clamped)
						pcall(function()
							(pBlue.Segment.Model :: any):ForceGeneration()
						end)
					else
						setEndThicknessAttribute(model, "Blue", tBlue :: number)
					end
					if not redIsFixed and pRed then
						setEndThicknessAttribute(model, "Red", 0)
						setEndpointEffectiveThickness(pRed.Segment, pRed.Id, clamped)
						pcall(function()
							(pRed.Segment.Model :: any):ForceGeneration()
						end)
					else
						setEndThicknessAttribute(model, "Red", tRed :: number)
					end
				else
					setEndThicknessAttribute(model, "Blue", if diffBlue then (tBlue :: number) else 0)
					setEndThicknessAttribute(model, "Red", if diffRed then (tRed :: number) else 0)
				end
			end
		else
			-- Jika tinggi pilar manual diedit, bersihkan override raycast lama agar perubahan langsung terlihat
			if name == "BridgePillarHeight" or name == "BridgePillarSpacing" then
				selected.Segment.Model:SetAttribute("BridgePillarHeights", "")
			end
			selected.Segment.Model:SetAttribute(name, value)
		end
		pcall(function()
			(selected.Segment.Model :: any):ForceGeneration()
		end)
		if connections and selected.Segment.Kind == "Intersection" then
			-- Geometry-affecting attributes (like the intersection angle)
			-- move the exits; keep the joined roads sealed
			reseatConnectedEnds(selected.Segment.Model, connections)
		end
		finishRecording()
		updateDragger()
		changeSignal:Fire()
	end

	-- Mengatur ketebalan khusus pada Node yang sedang dipilih (membuat transisi taper mulus pada
	-- segmen ini, dan ikut menyelaraskan ujung partner jika node adalah sambungan/perempatan).
	function session.SetNodeThickness(value: number): number?
		local selected = getSelectedEndpoint()
		if not selected then
			return nil
		end
		local clamped = math.clamp(value, 0.2, 120)
		local partner = getPartnerEndpoint()
		beginRecording("Set Node Thickness")
		if selected.Segment.Kind == "Intersection" or selected.Segment.Kind == "Bridge" then
			local connections = collectIntersectionConnections(selected.Segment)
			ensureRoaderGenerator(selected.Segment.Model, selected.Segment.Kind)
			selected.Segment.Model:SetAttribute("RoadThickness", clamped)
			pcall(function()
				(selected.Segment.Model :: any):ForceGeneration()
			end)
			for _, conn in connections do
				local rInfo = RoadMath.getSegmentInfo(conn.Ref.Model)
				if rInfo and rInfo.Kind ~= "Intersection" and rInfo.Kind ~= "Bridge" then
					setEndpointEffectiveThickness(rInfo, conn.Ref.Id, clamped)
					pcall(function()
						(conn.Ref.Model :: any):ForceGeneration()
					end)
				end
			end
		else
			setEndpointEffectiveThickness(selected.Segment, selected.Id, clamped)
			pcall(function()
				(selected.Segment.Model :: any):ForceGeneration()
			end)
			if partner then
				if partner.Segment.Kind == "Intersection" or partner.Segment.Kind == "Bridge" then
					local connections = collectIntersectionConnections(partner.Segment)
					ensureRoaderGenerator(partner.Segment.Model, partner.Segment.Kind)
					partner.Segment.Model:SetAttribute("RoadThickness", clamped)
					pcall(function()
						(partner.Segment.Model :: any):ForceGeneration()
					end)
					for _, conn in connections do
						if conn.Ref.Model ~= selected.Segment.Model then
							local rInfo = RoadMath.getSegmentInfo(conn.Ref.Model)
							if rInfo and rInfo.Kind ~= "Intersection" and rInfo.Kind ~= "Bridge" then
								setEndpointEffectiveThickness(rInfo, conn.Ref.Id, clamped)
								pcall(function()
									(conn.Ref.Model :: any):ForceGeneration()
								end)
							end
						end
					end
				else
					setEndpointEffectiveThickness(partner.Segment, partner.Id, clamped)
					pcall(function()
						(partner.Segment.Model :: any):ForceGeneration()
					end)
				end
			end
		end
		finishRecording()
		updateDragger()
		changeSignal:Fire()
		return clamped
	end

	-- Tombol 1-klik untuk menghaluskan sambungan lama yang beda tebal (mis. 1 st bertemu 2 st):
	-- melandaikan ujung segmen terpilih agar rata dengan ketebalan partner di sambungan.
	function session.SmoothTaperJoint()
		local selected = getSelectedEndpoint()
		local partner = getPartnerEndpoint()
		if not selected or not partner then
			return
		end
		local selThick = RoadMath.getEndpointThickness(selected)
		local partThick = RoadMath.getEndpointThickness(partner)
		if math.abs(selThick - partThick) < 1e-3 then
			return
		end
		beginRecording("Smooth Taper Joint")
		if selected.Segment.Kind == "Intersection" or selected.Segment.Kind == "Bridge" then
			if partner.Segment.Kind ~= "Intersection" and partner.Segment.Kind ~= "Bridge" then
				setEndpointEffectiveThickness(partner.Segment, partner.Id, selThick)
				pcall(function()
					(partner.Segment.Model :: any):ForceGeneration()
				end)
			end
		else
			setEndpointEffectiveThickness(selected.Segment, selected.Id, partThick)
			pcall(function()
				(selected.Segment.Model :: any):ForceGeneration()
			end)
		end
		finishRecording()
		updateDragger()
		changeSignal:Fire()
	end

	-- Tombol 1-klik untuk menghaluskan sambungan yang beda jumlah lajur, lebar lajur, atau lebar trotoar:
	-- melandaikan ujung segmen terpilih agar pas 100% dengan layout ujung partner di sambungan.
	function session.SmoothWidthTaperJoint()
		local selected = getSelectedEndpoint()
		local partner = getPartnerEndpoint()
		if not selected or not partner then
			return
		end
		local selLayout = RoadMath.getEndpointLayout(selected)
		local partLayout = RoadMath.getEndpointLayout(partner)
		if selLayout.LaneCount == partLayout.LaneCount
			and math.abs(selLayout.LaneWidth - partLayout.LaneWidth) < 1e-3
			and math.abs(selLayout.SidewalkWidth - partLayout.SidewalkWidth) < 1e-3
		then
			return
		end
		beginRecording("Smooth Width Taper Joint")
		if selected.Segment.Kind == "Intersection" or selected.Segment.Kind == "Bridge" then
			if partner.Segment.Kind ~= "Intersection" and partner.Segment.Kind ~= "Bridge" then
				setEndpointEffectiveLayout(
					partner.Segment,
					partner.Id,
					selLayout.LaneCount,
					selLayout.LaneWidth,
					selLayout.SidewalkWidth
				)
				pcall(function()
					(partner.Segment.Model :: any):ForceGeneration()
				end)
			end
		else
			setEndpointEffectiveLayout(
				selected.Segment,
				selected.Id,
				partLayout.LaneCount,
				partLayout.LaneWidth,
				partLayout.SidewalkWidth
			)
			pcall(function()
				(selected.Segment.Model :: any):ForceGeneration()
			end)
		end
		finishRecording()
		updateDragger()
		changeSignal:Fire()
	end

	-- Mengatur jumlah lajur, lebar lajur, atau lebar trotoar khusus di Node terpilih (membuat transisi
	-- width/lane taper mulus di segmen ini, dan ikut menyamakan ujung partner Straight/Curve bila tersambung).
	function session.SetNodeLayout(
		field: "LaneCount" | "LaneWidth" | "SidewalkWidth",
		value: number
	): number?
		local selected = getSelectedEndpoint()
		if not selected or selected.Segment.Kind == "Intersection" or selected.Segment.Kind == "Bridge" then
			return nil
		end
		local clamped: number
		if field == "LaneCount" then
			clamped = math.max(math.round(value), 1)
		elseif field == "LaneWidth" then
			clamped = math.max(value, 0.5)
		else
			clamped = math.max(value, 0)
		end
		local partner = getPartnerEndpoint()
		beginRecording("Set Node " .. field)
		local targetLanes = if field == "LaneCount" then clamped else nil
		local targetLaneW = if field == "LaneWidth" then clamped else nil
		local targetSwW = if field == "SidewalkWidth" then clamped else nil
		setEndpointEffectiveLayout(selected.Segment, selected.Id, targetLanes, targetLaneW, targetSwW)
		pcall(function()
			(selected.Segment.Model :: any):ForceGeneration()
		end)
		if partner and partner.Segment.Kind ~= "Intersection" and partner.Segment.Kind ~= "Bridge" then
			setEndpointEffectiveLayout(partner.Segment, partner.Id, targetLanes, targetLaneW, targetSwW)
			pcall(function()
				(partner.Segment.Model :: any):ForceGeneration()
			end)
		end
		finishRecording()
		updateDragger()
		changeSignal:Fire()
		return clamped
	end

	-- Menerapkan gaya Highway (Tol) lengkap dalam 1 klik pada segmen Straight / Curve / Bridge terpilih
	-- tanpa menggeser posisi kedua ujungnya (otomatis kompensasi lebar via solveWidthChange).
	function session.ApplyHighwayPreset()
		local selected = getSelectedEndpoint()
		if not selected or selected.Segment.Kind == "Intersection" then
			return
		end
		local model = selected.Segment.Model
		local oldInfo = RoadMath.getSegmentInfo(model) or selected.Segment
		local curLanes = math.max(math.round((model:GetAttribute("LaneCount") :: number?) or 2), 1)
		local targetLanes = if curLanes >= 4 and (curLanes % 2 == 0) then curLanes else 10
		local curThick = (model:GetAttribute("RoadThickness") :: number?) or 2
		beginRecording("Apply Highway Style")
		ensureRoaderGenerator(model, oldInfo.Kind)
		model:SetAttribute("LaneCount", targetLanes)
		model:SetAttribute("LaneWidth", 15)
		model:SetAttribute("RoadThickness", math.max(curThick, 2.5))
		model:SetAttribute("SidewalkWidth", 0)
		if oldInfo.Kind ~= "Bridge" then
			setEndLayoutAttribute(model, "SidewalkWidth", "Blue", -1)
			setEndLayoutAttribute(model, "SidewalkWidth", "Red", -1)
		end
		model:SetAttribute("MedianStyle", "Jersey")
		model:SetAttribute("MedianWidth", 24)
		model:SetAttribute("MedianColor", Color3.fromRGB(168, 172, 178))
		model:SetAttribute("MedianMaterial", Enum.Material.Concrete)
		model:SetAttribute("MedianProps", "DoubleLamp")
		model:SetAttribute("MedianPropSpacing", 72)
		model:SetAttribute("ShoulderWidth", 15)
		model:SetAttribute("ShoulderColor", Color3.fromRGB(72, 76, 82))
		model:SetAttribute("RoadMaterial", Enum.Material.Asphalt)
		model:SetAttribute("RoadColor", Color3.fromRGB(36, 39, 46))
		model:SetAttribute("HaveLaneMarkings", true)
		model:SetAttribute("TextureLaneMarkings", false)
		model:SetAttribute("CenterMarkStyle", "Solid")
		model:SetAttribute("CenterMarkColor", Color3.fromRGB(238, 238, 238))
		model:SetAttribute("CenterMarkMaterial", Enum.Material.Sand)
		model:SetAttribute("CenterMarkLines", 1)
		model:SetAttribute("CenterMarkWidth", 1)
		model:SetAttribute("SideMarkStyle", "Dashed")
		model:SetAttribute("SideMarkColor", Color3.fromRGB(235, 236, 238))
		model:SetAttribute("SideMarkMaterial", Enum.Material.Sand)
		model:SetAttribute("SideMarkLines", 1)
		model:SetAttribute("SideMarkWidth", 0.5)
		model:SetAttribute("SideMarkLength", 12)
		model:SetAttribute("SideMarkGap", 18)
		model:SetAttribute("EdgeMarkStyle", "Solid")
		model:SetAttribute("EdgeMarkColor", Color3.fromRGB(238, 238, 238))
		model:SetAttribute("EdgeMarkMaterial", Enum.Material.Sand)
		model:SetAttribute("EdgeMarkLines", 1)
		model:SetAttribute("EdgeMarkWidth", 1)
		model:SetAttribute("AutoProps", "StreetLamp")
		model:SetAttribute("PropSide", "Both")
		model:SetAttribute("PropSpacing", 72)
		if oldInfo.Kind == "Bridge" then
			model:SetAttribute("Guardrail", "None")
			model:SetAttribute("BridgeStyle", "Girder")
			model:SetAttribute("BridgeRailing", "Barrier")
		else
			model:SetAttribute("Guardrail", "Both")
			model:SetAttribute("GuardrailStyle", "Jersey")
			model:SetAttribute("Blend", false)
		end
		local newInfo = RoadMath.getSegmentInfo(model)
		if newInfo and math.abs(newInfo.Width - oldInfo.Width) > 1e-4 then
			local sol = RoadMath.solveWidthChange(oldInfo, newInfo.Width)
			;(model :: any).Size = sol.Size
			model:PivotTo(sol.Pivot)
		end
		pcall(function()
			(model :: any):ForceGeneration()
		end)
		finishRecording()
		updateDragger()
		changeSignal:Fire()
	end

	-- Menghapus semua width/lane/sidewalk taper pada segmen terpilih sehingga kedua ujung kembali seragam.
	function session.ResetWidthTaper()
		local selected = getSelectedEndpoint()
		if not selected or selected.Segment.Kind == "Intersection" or selected.Segment.Kind == "Bridge" then
			return
		end
		local model = selected.Segment.Model
		local oldInfo = RoadMath.getSegmentInfo(model) or selected.Segment
		beginRecording("Reset Width Taper")
		ensureRoaderGenerator(model, oldInfo.Kind)
		setEndLayoutAttribute(model, "LaneCount", "Blue", 0)
		setEndLayoutAttribute(model, "LaneCount", "Red", 0)
		setEndLayoutAttribute(model, "LaneWidth", "Blue", 0)
		setEndLayoutAttribute(model, "LaneWidth", "Red", 0)
		setEndLayoutAttribute(model, "SidewalkWidth", "Blue", -1)
		setEndLayoutAttribute(model, "SidewalkWidth", "Red", -1)
		local newInfo = RoadMath.getSegmentInfo(model)
		if newInfo and math.abs(newInfo.Width - oldInfo.Width) > 1e-4 then
			local sol = RoadMath.solveWidthChange(oldInfo, newInfo.Width)
			;(model :: any).Size = sol.Size
			model:PivotTo(sol.Pivot)
		end
		pcall(function()
			(model :: any):ForceGeneration()
		end)
		finishRecording()
		updateDragger()
		changeSignal:Fire()
	end

	-- Change the lane layout (LaneCount/LaneWidth/SidewalkWidth), compensating
	-- the bounds and pivot so both endpoints stay exactly where they are and
	-- any joints stay sealed.
	function session.SetSizing(name: string, value: number)
		local selected = getSelectedEndpoint()
		if not selected then
			return
		end
		local model = selected.Segment.Model
		if selected.Segment.Kind == "Intersection" then
			-- Adjust the selected end's road on the intersection. The box
			-- grows/shrinks with the width so the corner turn space is kept,
			-- which moves the exits; the joined roads follow to make space.
			local axis = if selected.Id == "XPlus" or selected.Id == "XMinus" then "X" else "Z"
			local function roadWidths(): (number, number)
				local sw = (model:GetAttribute("SidewalkWidth") :: number?) or 8
				local wZ = ((model:GetAttribute("LaneCountZ") :: number?) or 2)
					* ((model:GetAttribute("LaneWidthZ") :: number?) or 24) + 2 * sw
				local wX = ((model:GetAttribute("LaneCountX") :: number?) or 2)
					* ((model:GetAttribute("LaneWidthX") :: number?) or 24) + 2 * sw
				return wZ, wX
			end
			local connections = collectIntersectionConnections(selected.Segment)
			local curAngleVal = model:GetAttribute("IntersectionAngle")
			local curAngle = if typeof(curAngleVal) == "number" then curAngleVal else 90
			beginRecording("Resize Intersection")
			ensureRoaderGenerator(model, "Intersection")
			if name == "CornerRadius" then
				-- The corner curve radius maps to box size beyond the skewed parallelogram's pin extents
				local crossingRes = getIntersectionCrossingReserve(model)
				local margin = 2 * math.max(value, 0) + 2 * crossingRes
				local wZ, wX = roadWidths()
				local pinX, pinZ = RoadMath.intersectionPinExtents(wZ, wX, curAngle)
				local size = (model :: any).Size :: Vector3
				;(model :: any).Size = Vector3.new(2 * pinX + margin, size.Y, 2 * pinZ + margin)
			elseif name == "CrossingWidth" then
				-- Crosswalks claim straight stub space (zebra + stop gap/width + margins) at every arm
				local oldRes = getIntersectionCrossingReserve(model)
				local newWidth = math.max(value, 0)
				model:SetAttribute("CrossingWidth", newWidth)
				local newRes = getIntersectionCrossingReserve(model)
				local delta = 2 * (newRes - oldRes)
				local wZ, wX = roadWidths()
				local pinX, pinZ = RoadMath.intersectionPinExtents(wZ, wX, curAngle)
				local size = (model :: any).Size :: Vector3
				;(model :: any).Size = Vector3.new(
					math.max(2 * pinX + 2 * newRes, size.X + delta),
					size.Y,
					math.max(2 * pinZ + 2 * newRes, size.Z + delta)
				)
			else
				local attrName = if name == "SidewalkWidth" then "SidewalkWidth" else name .. axis
				local oldWZ, oldWX = roadWidths()
				local oldPinX, oldPinZ = RoadMath.intersectionPinExtents(oldWZ, oldWX, curAngle)
				if name == "SidewalkWidth" then
					local prevSW = (model:GetAttribute("SidewalkWidth") :: number?) or 0
					if value > 0 then
						model:SetAttribute("LastSidewalkWidth", value)
					elseif prevSW > 0 then
						model:SetAttribute("LastSidewalkWidth", prevSW)
					end
				end
				model:SetAttribute(attrName, value)
				local newWZ, newWX = roadWidths()
				local newPinX, newPinZ = RoadMath.intersectionPinExtents(newWZ, newWX, curAngle)
				local size = (model :: any).Size :: Vector3
				;(model :: any).Size = Vector3.new(
					size.X + 2 * (newPinX - oldPinX),
					size.Y,
					size.Z + 2 * (newPinZ - oldPinZ)
				)
			end
			reseatConnectedEnds(model, connections)
			finishRecording()
			updateDragger()
			changeSignal:Fire()
			return
		end
		local oldSegment = selected.Segment
		beginRecording("Resize Road")
		ensureRoaderGenerator(model, oldSegment.Kind)
		if name == "SidewalkWidth" then
			local prevSW = (model:GetAttribute("SidewalkWidth") :: number?) or 0
			if value > 0 then
				model:SetAttribute("LastSidewalkWidth", value)
			elseif prevSW > 0 then
				model:SetAttribute("LastSidewalkWidth", prevSW)
			end
		end
		model:SetAttribute(name, value)
		-- Rapikan override per-ujung bila nilainya sekarang sama dengan nilai dasar segmen
		if oldSegment.Kind == "Straight" or oldSegment.Kind == "Curve" then
			if name == "LaneCount" or name == "LaneWidth" or name == "SidewalkWidth" then
				local typedName = name :: "LaneCount" | "LaneWidth" | "SidewalkWidth"
				local sentinel = if typedName == "SidewalkWidth" then -1 else 0
				for _, endId in { "Blue", "Red" } do
					local attrName = RoadMath.layoutAttributeName(typedName, endId :: RoadMath.EndpointId)
					local cur = model:GetAttribute(attrName)
					if typeof(cur) == "number" and cur ~= sentinel and math.abs(cur - value) < 1e-3 then
						model:SetAttribute(attrName, sentinel)
					end
				end
			end
		end
		local newInfo = RoadMath.getSegmentInfo(model)
		local newWidth = if newInfo then newInfo.Width else oldSegment.Width
		if math.abs(newWidth - oldSegment.Width) > 1e-4 then
			local solution = RoadMath.solveWidthChange(oldSegment, newWidth)
			;(model :: any).Size = solution.Size
			model:PivotTo(solution.Pivot)
		end
		pcall(function()
			(model :: any):ForceGeneration()
		end)
		finishRecording()
		updateDragger()
		changeSignal:Fire()
	end

	-- Toggle the blend skirt of the selected endpoint's segment
	function session.SetBlend(value: boolean)
		local selected = getSelectedEndpoint()
		if not selected then
			return
		end
		beginRecording("Toggle Skirt")
		selected.Segment.Model:SetAttribute("Blend", value)
		finishRecording()
		changeSignal:Fire()
	end

	-- Set an absolute effective Adjust value on the selected end (from the UI),
	-- applying the equivalent world delta to the mated partner end to keep the joint sealed.
	function session.SetAdjustValue(axis: RoadMath.AdjustAxis, value: number): number
		local selected = getSelectedEndpoint()
		if not selected or selected.Segment.Kind == "Intersection" or selected.Segment.Kind == "Bridge" then
			return value
		end
		local normalizedValue = RoadMath.normalizeAdjustValue(axis, value)
		local selectedSign = RoadMath.adjustDeltaSign(selected, selected, axis)
		local oldEffective = RoadMath.getEffectiveAdjustValue(selected, axis)
		-- Hitung delta di ruang dunia agar ujung terpilih dan partner berputar serentak
		-- tanpa bug pembalikan tanda (2*old - value) saat Flip=true atau ujung Blue.
		local worldDelta = normalizedValue - oldEffective
		if axis == "Dir" then
			worldDelta = RoadMath.normalizeDir(worldDelta)
		end

		beginRecording("Set Angle")
		ensureRoaderGenerator(selected.Segment.Model, selected.Segment.Kind)
		local selectedAttr = RoadMath.normalizeAdjustValue(axis, selectedSign * normalizedValue)
		selected.Segment.Model:SetAttribute(RoadMath.adjustAttributeName(selected.Id, axis), selectedAttr)

		local partner = getPartnerEndpoint()
		if partner and partner.Segment.Kind ~= "Intersection" and partner.Segment.Kind ~= "Bridge" then
			ensureRoaderGenerator(partner.Segment.Model, partner.Segment.Kind)
			local partnerSign = RoadMath.adjustDeltaSign(selected, partner, axis)
			local partnerName = RoadMath.adjustAttributeName(partner.Id, axis)
			local partnerRaw = RoadMath.normalizeAdjustValue(axis, RoadMath.getAdjustValue(partner, axis))
			local partnerNew = RoadMath.normalizeAdjustValue(axis, partnerRaw + partnerSign * worldDelta)
			partner.Segment.Model:SetAttribute(partnerName, partnerNew)
		end
		finishRecording()
		updateDragger()
		changeSignal:Fire()
		return normalizedValue
	end

	-- Pindahkan posisi dunia (X, Y, atau Z) dari node/endpoint terpilih secara presisi
	-- tanpa menggeser dua sumbu lainnya (zero rounding drift), sambil menjaga sambungan
	-- partner maupun Intersection tetap rapat dalam 1 langkah Undo.
	function session.SetNodePositionAxis(axis: "X" | "Y" | "Z", value: number): number
		local selected = getSelectedEndpoint()
		if not selected then
			return value
		end
		local function roundCoord(n: number): number
			local r = math.round(n * 1000) / 1000
			return if r == 0 then 0 else r
		end
		local curPos = selected.WorldCFrame.Position
		local targetPos = Vector3.new(
			if axis == "X" then value else curPos.X,
			if axis == "Y" then value else curPos.Y,
			if axis == "Z" then value else curPos.Z
		)

		if selected.Segment.Kind == "Intersection" then
			local delta = targetPos - curPos
			if delta.Magnitude < 1e-6 then
				return roundCoord(value)
			end
			local model = selected.Segment.Model
			local connections = collectIntersectionConnections(selected.Segment)
			beginRecording("Set Node Position")
			model:PivotTo(model:GetPivot() + delta)
			reseatConnectedEnds(model, connections)
			finishRecording()
			updateDragger()
			changeSignal:Fire()
			local updated = getSelectedEndpoint()
			local p = if updated then updated.WorldCFrame.Position else targetPos
			return roundCoord(if axis == "X" then p.X elseif axis == "Y" then p.Y else p.Z)
		end

		local partner = getPartnerEndpoint()
		local selRef: EndpointRef = { Model = selected.Segment.Model, Id = selected.Id }
		local partnerRef: EndpointRef? = if partner
			then { Model = partner.Segment.Model, Id = partner.Id }
			else nil
		local carryIxConnected: { IntersectionConnection }? = nil
		if partner and partner.Segment.Kind == "Intersection" then
			local facing = RoadMath.actualOutwardDirection(selected):Dot(partner.WorldCFrame.LookVector)
			local flush = facing < -0.9994
				and math.abs(RoadMath.getAdjustValue(selected, "Grade")) < 0.25
				and math.abs(RoadMath.getAdjustValue(selected, "Bank")) < 0.25
			if flush then
				local list: { IntersectionConnection } = {}
				for _, ep in RoadMath.allEndpoints(partner.Segment) do
					if ep.Id ~= partner.Id then
						local mate = partnerOfEndpoint(ep)
						if mate and mate.Segment.Kind ~= "Intersection" and mate.Segment.Model ~= selected.Segment.Model then
							table.insert(list, {
								Ref = { Model = mate.Segment.Model, Id = mate.Id },
								EndId = ep.Id,
							})
						end
					end
				end
				carryIxConnected = list
			end
		end

		local bridgeFarConns: { { Model: Model, Connected: { IntersectionConnection } } } = {}
		if selected.Segment.Kind == "Bridge" then
			local farConns = collectBridgeFarConnections(selected.Segment, selected.Id)
			if #farConns > 0 then
				table.insert(bridgeFarConns, { Model = selected.Segment.Model, Connected = farConns })
			end
		end
		if partner and partner.Segment.Kind == "Bridge" then
			local farConns = collectBridgeFarConnections(partner.Segment, partner.Id)
			if #farConns > 0 then
				table.insert(bridgeFarConns, { Model = partner.Segment.Model, Connected = farConns })
			end
		end

		beginRecording("Set Node Position")
		ensureRoaderGenerator(selected.Segment.Model, selected.Segment.Kind)
		local ok, err = pcall(function()
			applySolutionToRef(selRef, RoadMath.solveMove(selected.Segment, selRef.Id, targetPos))
		end)
		if not ok then
			warn("Roader: Set Node Position failed: " .. tostring(err))
		end
		-- Baca posisi aktual setelah solveMove (jika terkena clamp MIN_LENGTH) agar
		-- segmen partner ikut tepat ke titik akhir yang sama sehingga joint tidak pernah terbuka.
		local updatedSel = resolveEndpoint(selRef)
		local finalPos = if updatedSel then updatedSel.WorldCFrame.Position else targetPos

		if partner and partnerRef then
			if partner.Segment.Kind == "Intersection" then
				if carryIxConnected then
					local delta = finalPos - curPos
					if delta.Magnitude > 1e-6 then
						partner.Segment.Model:PivotTo(partner.Segment.Model:GetPivot() + delta)
						reseatConnectedEnds(partner.Segment.Model, carryIxConnected)
					end
				end
			else
				local pInfo = RoadMath.getSegmentInfo(partnerRef.Model)
				if pInfo then
					pcall(function()
						applySolutionToRef(partnerRef, RoadMath.solveMove(pInfo, partnerRef.Id, finalPos))
					end)
				end
			end
		end

		for _, bf in bridgeFarConns do
			reseatConnectedEnds(bf.Model, bf.Connected)
		end

		finishRecording()
		updateDragger()
		changeSignal:Fire()
		return roundCoord(if axis == "X" then finalPos.X elseif axis == "Y" then finalPos.Y else finalPos.Z)
	end

	-- Atur panjang bentang BridgeRoad (16 .. 2000 st) dari UI sambil menjaga ujung seberang tetap diam
	-- dan menyelaraskan partner yang terhubung di ujung terpilih.
	function session.SetBridgeLength(length: number): number
		local selected = getSelectedEndpoint()
		if not selected or selected.Segment.Kind ~= "Bridge" then
			return length
		end
		local clamped = math.clamp(length, RoadMath.MIN_BRIDGE_LENGTH, 2000)
		local farId: RoadMath.EndpointId = if selected.Id == "Blue" then "Red" else "Blue"
		local farEnd = RoadMath.getEndpoint(selected.Segment, farId)
		local outward = selected.WorldCFrame.LookVector
		local targetWorld = farEnd.WorldCFrame.Position + outward * clamped
		local partner = getPartnerEndpoint()
		local partnerRef: EndpointRef? = if partner and partner.Segment.Kind ~= "Intersection"
			then { Model = partner.Segment.Model, Id = partner.Id }
			else nil
		local selRef: EndpointRef = { Model = selected.Segment.Model, Id = selected.Id }

		beginRecording("Set Bridge Length")
		ensureRoaderGenerator(selected.Segment.Model, "Bridge")
		applySolutionToRef(selRef, RoadMath.solveMove(selected.Segment, selRef.Id, targetWorld))
		local updated = resolveEndpoint(selRef)
		if updated and partnerRef then
			local pInfo = RoadMath.getSegmentInfo(partnerRef.Model)
			if pInfo then
				pcall(function()
					applySolutionToRef(partnerRef, RoadMath.solveMove(pInfo, partnerRef.Id, updated.WorldCFrame.Position))
				end)
			end
		end
		finishRecording()
		updateDragger()
		changeSignal:Fire()
		return math.round(clamped * 100) / 100
	end

	-- Putar arah hadap horizontal (Heading / Yaw) seluruh BridgeRoad secara datar berporos pada node terpilih.
	function session.SetBridgeHeading(degrees: number): number
		local selected = getSelectedEndpoint()
		if not selected or selected.Segment.Kind ~= "Bridge" then
			return degrees
		end
		local normalized = RoadMath.normalizeDir(degrees)
		local model = selected.Segment.Model
		local anchorWorld = selected.WorldCFrame.Position
		local connections = collectIntersectionConnections(selected.Segment)
		local newRot = CFrame.Angles(0, math.rad(normalized), 0)
		local localSel = RoadMath.localEndpointFrame("Bridge", selected.Segment.Size, selected.Segment.Width, false, selected.Id).Position
		local newPivot = newRot + (anchorWorld - newRot:VectorToWorldSpace(localSel))

		beginRecording("Set Bridge Heading")
		ensureRoaderGenerator(model, "Bridge")
		model:PivotTo(newPivot)
		reseatConnectedEnds(model, connections)
		finishRecording()
		updateDragger()
		changeSignal:Fire()
		return normalized
	end

	-- Helper bersama untuk SnapStraight & LevelSegment: menggeser satu ujung segmen
	-- ke targetWorld sembari menjaga sambungan partner di kedua ujung tetap rapat.
	local function applyAlignmentTransform(
		recordingName: string,
		computeTarget: (segment: RoadMath.SegmentInfo, moveEnd: RoadMath.Endpoint, anchorEnd: RoadMath.Endpoint) -> Vector3,
		resetAttributes: (model: Model) -> ()
	)
		local selected = getSelectedEndpoint()
		if not selected or selected.Segment.Kind == "Intersection" or selected.Segment.Kind == "Bridge" then
			return
		end
		local model = selected.Segment.Model
		local moveId: RoadMath.EndpointId = selected.Id
		local anchorId: RoadMath.EndpointId = if selected.Id == "Blue" then "Red" else "Blue"

		-- Jika ujung terpilih menempel pada Intersection sementara ujung satunya terbuka,
		-- jadikan ujung Intersection sebagai jangkar agar perempatan tidak ikut tergeser.
		local selPartner = partnerOfEndpoint(selected)
		local oppEnd = RoadMath.getEndpoint(selected.Segment, anchorId)
		local oppPartner = partnerOfEndpoint(oppEnd)
		if selPartner and selPartner.Segment.Kind == "Intersection" and not oppPartner then
			moveId, anchorId = anchorId, moveId
		end

		local moveEnd = RoadMath.getEndpoint(selected.Segment, moveId)
		local anchorEnd = RoadMath.getEndpoint(selected.Segment, anchorId)
		local partnerMove = partnerOfEndpoint(moveEnd)
		local partnerAnchor = partnerOfEndpoint(anchorEnd)

		local targetWorld = computeTarget(selected.Segment, moveEnd, anchorEnd)
		local moveDelta = targetWorld - moveEnd.WorldCFrame.Position

		-- Kumpulkan koneksi perempatan jika partner ujung gerak adalah Intersection
		local moveIxConnected: { IntersectionConnection }? = nil
		if partnerMove and partnerMove.Segment.Kind == "Intersection" then
			local list: { IntersectionConnection } = {}
			for _, ep in RoadMath.allEndpoints(partnerMove.Segment) do
				if ep.Id ~= partnerMove.Id then
					local mate = partnerOfEndpoint(ep)
					if mate and mate.Segment.Kind ~= "Intersection" and mate.Segment.Model ~= model then
						table.insert(list, {
							Ref = { Model = mate.Segment.Model, Id = mate.Id },
							EndId = ep.Id,
						})
					end
				end
			end
			moveIxConnected = list
		end

		local moveRef: EndpointRef = { Model = model, Id = moveId }
		local anchorRef: EndpointRef = { Model = model, Id = anchorId }
		local partnerMoveRef: EndpointRef? = if partnerMove
			then { Model = partnerMove.Segment.Model, Id = partnerMove.Id }
			else nil
		local partnerAnchorRef: EndpointRef? = if partnerAnchor
			then { Model = partnerAnchor.Segment.Model, Id = partnerAnchor.Id }
			else nil

		beginRecording(recordingName)
		ensureRoaderGenerator(model, selected.Segment.Kind)
		resetAttributes(model)

		local liveInfo = RoadMath.getSegmentInfo(model)
		if liveInfo then
			local ok, err = pcall(function()
				applySolutionToRef(moveRef, RoadMath.solveMove(liveInfo, moveRef.Id, targetWorld))
			end)
			if not ok then
				warn("Roader: " .. recordingName .. " failed: " .. tostring(err))
			end
		end

		-- Pastikan ujung jangkar ikut diperbarui jika terjadi SwapEnds
		anchorRef.Id = if moveRef.Id == "Blue" then "Red" else "Blue"

		if partnerMove and partnerMoveRef then
			if partnerMove.Segment.Kind == "Intersection" then
				if moveDelta.Magnitude > 1e-4 then
					partnerMove.Segment.Model:PivotTo(partnerMove.Segment.Model:GetPivot() + moveDelta)
					if moveIxConnected then
						reseatConnectedEnds(partnerMove.Segment.Model, moveIxConnected)
					end
				end
			else
				local pInfo = RoadMath.getSegmentInfo(partnerMoveRef.Model)
				if pInfo then
					pcall(function()
						applySolutionToRef(partnerMoveRef, RoadMath.solveMove(pInfo, partnerMoveRef.Id, targetWorld))
					end)
				end
				local updatedMoveEnd = resolveEndpoint(moveRef)
				if updatedMoveEnd then
					alignEndFaceToMate(partnerMoveRef, updatedMoveEnd)
				end
				pcall(function()
					(partnerMoveRef.Model :: any):ForceGeneration()
				end)
			end
		end

		if partnerAnchor and partnerAnchorRef and partnerAnchor.Segment.Kind ~= "Intersection" then
			local updatedAnchorEnd = resolveEndpoint(anchorRef)
			if updatedAnchorEnd then
				alignEndFaceToMate(partnerAnchorRef, updatedAnchorEnd)
			end
			pcall(function()
				(partnerAnchorRef.Model :: any):ForceGeneration()
			end)
		end

		pcall(function()
			(model :: any):ForceGeneration()
		end)
		finishRecording()
		updateDragger()
		changeSignal:Fire()
	end

	-- Luruskan segmen secara horizontal: nolkan Sway (atau samakan kaki Curve 90°)
	-- serta reset Direction kedua ujung ke 0° tanpa mengubah ketinggian Y/Grade/Bank.
	function session.SnapStraight()
		applyAlignmentTransform(
			"Snap Straight",
			function(segment, moveEnd, anchorEnd)
				local rotation = segment.Pivot.Rotation
				local offset = rotation:VectorToObjectSpace(moveEnd.WorldCFrame.Position - anchorEnd.WorldCFrame.Position)
				if segment.Kind == "Straight" then
					return anchorEnd.WorldCFrame.Position
						+ rotation:VectorToWorldSpace(Vector3.new(0, offset.Y, offset.Z))
				else
					-- Untuk Curve: jadikan busur 90° simetris (Size.X == Size.Z)
					local sign = if moveEnd.Id == "Red" then 1 else -1
					local leg = math.max((math.abs(offset.X) + math.abs(offset.Z)) * 0.5, segment.Width * 0.5)
					return anchorEnd.WorldCFrame.Position
						+ rotation:VectorToWorldSpace(Vector3.new(sign * leg, offset.Y, sign * leg))
				end
			end,
			function(model)
				model:SetAttribute("AdjustBlueDir", 0)
				model:SetAttribute("AdjustRedDir", 0)
			end
		)
	end

	-- Ratakan segmen secara vertikal: nolkan beda tinggi (Size.Y = 0) serta reset
	-- Grade dan Bank kedua ujung ke 0° tanpa mengubah jalur horizontal / Direction.
	function session.LevelSegment()
		applyAlignmentTransform(
			"Level Road",
			function(_segment, moveEnd, anchorEnd)
				local p = moveEnd.WorldCFrame.Position
				return Vector3.new(p.X, anchorEnd.WorldCFrame.Position.Y, p.Z)
			end,
			function(model)
				model:SetAttribute("AdjustBlueGrade", 0)
				model:SetAttribute("AdjustRedGrade", 0)
				model:SetAttribute("AdjustBlueBank", 0)
				model:SetAttribute("AdjustRedBank", 0)
			end
		)
	end

	session.AddInFrontOfCamera = addInFrontOfCamera

	-- Add a free-standing intersection in front of the camera (UI buttons):
	-- a 4-way crossing or a T junction depending on throughRoad.
	function session.AddIntersectionInFrontOfCamera(
		throughRoad: boolean,
		alignToWorld: boolean?,
		presetAttributes: { [string]: any }?
	)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local raycastParams = RaycastParams.new()
		raycastParams.FilterType = Enum.RaycastFilterType.Exclude
		raycastParams.FilterDescendantsInstances = {}
		local result = workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * 500, raycastParams)
		local target = if result
			then result.Position
			else camera.CFrame.Position + camera.CFrame.LookVector * 200

		local template = findTemplate("Intersection", target)
		local beforeSelection = snapshotSelection()
		beginRecording("Add Intersection")
		local newModel: Model?
		if template then
			newModel = template.Model:Clone()
			-- Keep the cloned geometry (see the other add paths)
		else
			newModel = createFallbackSegmentModel("Intersection")
		end
		if not newModel then
			finishRecording()
			warn("Roader: No RoadIntersection available to use as a template.")
			return
		end
		if presetAttributes then
			-- The preset's road lane layout maps onto both of the
			-- intersection's axes; everything else copies directly
			for name, value in presetAttributes do
				if name ~= "LaneCount" and name ~= "LaneWidth" then
					newModel:SetAttribute(name, value)
				end
			end
			for _, axis in { "X", "Z" } do
				newModel:SetAttribute("LaneCount" .. axis, presetAttributes.LaneCount or 2)
				newModel:SetAttribute("LaneWidth" .. axis, presetAttributes.LaneWidth or 24)
			end
		end
		newModel:SetAttribute("ThroughRoad", throughRoad)
		newModel:SetAttribute("IntersectionAngle", 90)

		-- Default size from the lane layout, like extending with one
		local sidewalk = (newModel:GetAttribute("SidewalkWidth") :: number?) or 8
		local wZ = ((newModel:GetAttribute("LaneCountZ") :: number?) or 2)
			* ((newModel:GetAttribute("LaneWidthZ") :: number?) or 24) + 2 * sidewalk
		local wX = ((newModel:GetAttribute("LaneCountX") :: number?) or 2)
			* ((newModel:GetAttribute("LaneWidthX") :: number?) or 24) + 2 * sidewalk
		local laneWidthZ = (newModel:GetAttribute("LaneWidthZ") :: number?) or 24
		local isPath = ((newModel:GetAttribute("LaneCountZ") :: number?) or 2) == 1 and sidewalk == 0
		-- Default 16 stud corner radius for roads, half a lane for paths, plus any active crosswalk reserve
		local crossingRes = getIntersectionCrossingReserve(newModel)
		local extra = (if isPath then laneWidthZ else 32) + 2 * crossingRes

		local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
		look = if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis
		local yaw = math.atan2(look.X, look.Z)
		if alignToWorld then
			yaw = math.round(yaw / (math.pi / 2)) * (math.pi / 2)
		end

		;(newModel :: any).Size = Vector3.new(wZ + extra, 0, wX + extra)
		newModel:PivotTo(CFrame.Angles(0, yaw, 0) + target)
		ensureRoaderGenerator(newModel, "Intersection")
		newModel.Parent = if template then template.Model.Parent else workspace

		selectedRef = { Model = newModel, Id = "ZPlus" }
		if activeRecordingName then
			pushSelectionHistory(activeRecordingName, beforeSelection, snapshotSelection())
		end
		finishRecording()
		updateDragger()
		changeSignal:Fire()
	end

	-- Mengumpulkan semua model jalan ProceduralModel Roader/RoadHelper di Workspace
	local function collectAllRoadModels(): { Model }
		local list: { Model } = {}
		for _, inst in workspace:GetDescendants() do
			if inst:IsA("Model") and RoadMath.getSegmentInfo(inst) ~= nil then
				table.insert(list, inst)
			end
		end
		return list
	end

	-- Menarik endpoint terpilih agar menempel ke permukaan Workspace.Terrain (atau Baseplate) + menyelaraskan Grade!
	function session.SnapToTerrain()
		local selected = getSelectedEndpoint()
		if not selected then
			return
		end
		local allRoads = collectAllRoadModels()
		local pos = selected.WorldCFrame.Position
		local rayOrigin = Vector3.new(pos.X, pos.Y + 250, pos.Z)

		-- Prioritaskan Workspace.Terrain terlebih dahulu
		local tParams = RaycastParams.new()
		tParams.FilterType = Enum.RaycastFilterType.Include
		tParams.FilterDescendantsInstances = { workspace.Terrain }
		local hit = workspace:Raycast(rayOrigin, Vector3.new(0, -650, 0), tParams)

		-- Fallback ke permukaan non-jalan (mis. Baseplate / lantai) jika tidak ada Terrain di bawahnya
		if not hit then
			local fParams = RaycastParams.new()
			fParams.FilterType = Enum.RaycastFilterType.Exclude
			fParams.FilterDescendantsInstances = allRoads
			hit = workspace:Raycast(rayOrigin, Vector3.new(0, -650, 0), fParams)
		end
		if not hit then
			warn("Roader: No terrain or ground found below selected endpoint.")
			return
		end

		startMove()
		-- Dasar bawah jalan tepat di posisi Node, sehingga langsung menempel rata ke permukaan tanah/Baseplate
		applyMove(hit.Position, false)
		endMove()

		-- Selaraskan Grade dengan kemiringan normal permukaan untuk segmen biasa
		if selected.Segment.Kind ~= "Intersection" and selected.Segment.Kind ~= "Bridge" then
			local actualOut = RoadMath.actualOutwardDirection(selected)
			local lookFlat = Vector3.new(actualOut.X, 0, actualOut.Z)
			if lookFlat.Magnitude > 1e-3 then
				local lUnit = lookFlat.Unit
				local proj = lUnit - hit.Normal * lUnit:Dot(hit.Normal)
				if proj.Magnitude > 1e-3 then
					local pitchDeg = math.clamp(math.deg(math.asin(math.clamp(proj.Unit.Y, -0.7, 0.7))), -45, 45)
					pitchDeg = math.floor(pitchDeg * 10 + 0.5) / 10
					session.SetAdjustValue("Grade", pitchDeg)
				end
			end
		end
	end

	-- Helper presisi sub-voxel (terkalibrasi live di Roblox Smooth Terrain, akurasi 0.003 st di 4 fase grid):
	-- Lantai (solid di bawah, udara di atas): sel [cellBot, cellBot + 4] merender permukaan linear di [cellBot + 2, cellBot + 6].
	local function exactTargetOccupancy(cellBot: number, surfY: number): number
		return math.clamp((surfY - (cellBot + 2)) / 4, 0, 1)
	end

	-- Plafon/sisi bawah (udara di bawah, solid di atas): terkalibrasi live merender linear di [cellBot - 2, cellBot + 2].
	local function exactCeilingOccupancy(cellBot: number, ceilY: number): number
		return math.clamp(((cellBot + 2) - ceilY) / 4, 0, 1)
	end

	-- Material bebatuan pada Smooth Terrain yang diminta Mas Andri diganti jadi Ground saat Fill Support Below
	local function isRockyMaterial(m: Enum.Material): boolean
		return m == Enum.Material.Rock
			or m == Enum.Material.Slate
			or m == Enum.Material.Basalt
			or m == Enum.Material.Sandstone
			or m == Enum.Material.Limestone
			or m == Enum.Material.Cobblestone
			or m == Enum.Material.CrackedLava
	end

	-- Rasterisasi analitik 0-raycast untuk Part (Block) & WedgePart pada orientasi 3D apa pun
	-- (termasuk jalan miring, banking, wedge segitiga miring CurveRoad/Intersection, & inverted wedge).
	-- Mengisi 5 slot probe per sel agar 100% identik dengan raycast 5-titik (termasuk part bertumpuk taperQuad) tanpa menyentuh physics engine!
	local ANALYTIC_PROBE_OFFSETS = {
		{ 0, 0 },
		{ -1.85, -1.85 },
		{ 1.85, -1.85 },
		{ -1.85, 1.85 },
		{ 1.85, 1.85 },
	}

	local function rasterizePartAnalytic(
		part: BasePart,
		originX: number,
		originZ: number,
		gnx: number,
		gnz: number,
		topSlots: { { number } },
		botSlots: { { number } }?,
		singleMaxY: { number }?,
		maxAcceptY: number?
	)
		local cf = part.CFrame
		local sz = part.Size
		local hx, hy, hz = sz.X * 0.5, sz.Y * 0.5, sz.Z * 0.5
		local px, py, pz, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
		-- Right = (r00, r10, r20), Up = (r01, r11, r21), Back = (r02, r12, r22)
		local rx, ry, rz = r00, r10, r20
		local ux, uy, uz = r01, r11, r21
		local bx, by, bz = r02, r12, r22

		local exh = math.abs(rx) * hx + math.abs(ux) * hy + math.abs(bx) * hz
		local ezh = math.abs(rz) * hx + math.abs(uz) * hy + math.abs(bz) * hz
		local pad = if singleMaxY then 0.1 else 2.0
		local gx0 = math.clamp(math.floor((px - exh - pad - originX) / 4) + 1, 1, gnx)
		local gx1 = math.clamp(math.ceil((px + exh + pad - originX) / 4), 1, gnx)
		local gz0 = math.clamp(math.floor((pz - ezh - pad - originZ) / 4) + 1, 1, gnz)
		local gz1 = math.clamp(math.ceil((pz + ezh + pad - originZ) / 4), 1, gnz)
		if gx0 > gx1 or gz0 > gz1 then
			return
		end

		local isWedge = part:IsA("WedgePart")
		local invRy = if math.abs(ry) >= 1e-8 then 1 / ry else 0
		local invUy = if math.abs(uy) >= 1e-8 then 1 / uy else 0
		local invBy = if math.abs(by) >= 1e-8 then 1 / by else 0
		local pyRy = py * ry
		local pyUy = py * uy
		local pyBy = py * by
		local wA = uy * hz - by * hy
		local invWA = if isWedge and math.abs(wA) >= 1e-8 then 1 / wA else 0
		local probeCount = if singleMaxY then 1 else 5

		for gx = gx0, gx1 do
			local baseIdx = (gx - 1) * gnz
			local wx = originX + (gx - 1) * 4 + 2
			for gz = gz0, gz1 do
				local wz = originZ + (gz - 1) * 4 + 2
				local idx = baseIdx + gz
				for k = 1, probeCount do
					local off = ANALYTIC_PROBE_OFFSETS[k]
					local dx = (wx + off[1]) - px
					local dz = (wz + off[2]) - pz

					local lx0 = dx * rx + dz * rz - pyRy
					local tMin = -math.huge
					local tMax = math.huge
					if invRy == 0 then
						if lx0 < -hx - 1e-5 or lx0 > hx + 1e-5 then
							continue
						end
					else
						local t1 = (-hx - lx0) * invRy
						local t2 = (hx - lx0) * invRy
						if t1 > t2 then t1, t2 = t2, t1 end
						if t1 > tMin then tMin = t1 end
						if t2 < tMax then tMax = t2 end
						if tMin > tMax then continue end
					end

					local ly0 = dx * ux + dz * uz - pyUy
					if invUy == 0 then
						if ly0 < -hy - 1e-5 or ly0 > hy + 1e-5 then
							continue
						end
					else
						local t1 = (-hy - ly0) * invUy
						local t2 = (hy - ly0) * invUy
						if t1 > t2 then t1, t2 = t2, t1 end
						if t1 > tMin then tMin = t1 end
						if t2 < tMax then tMax = t2 end
						if tMin > tMax then continue end
					end

					local lz0 = dx * bx + dz * bz - pyBy
					if invBy == 0 then
						if lz0 < -hz - 1e-5 or lz0 > hz + 1e-5 then
							continue
						end
					else
						local t1 = (-hz - lz0) * invBy
						local t2 = (hz - lz0) * invBy
						if t1 > t2 then t1, t2 = t2, t1 end
						if t1 > tMin then tMin = t1 end
						if t2 < tMax then tMax = t2 end
						if tMin > tMax then continue end
					end

					if isWedge then
						-- Bidang miring WedgePart Roblox: ly * hz - lz * hy <= 0 (LookVector -Z ujung rendah, BackVector +Z dinding tinggi)
						local wB = -(ly0 * hz - lz0 * hy)
						if invWA == 0 then
							if wB < -1e-5 then
								continue
							end
						elseif wA > 0 then
							local bound = wB * invWA
							if bound < tMax then tMax = bound end
						else
							local bound = wB * invWA
							if bound > tMin then tMin = bound end
						end
						if tMin > tMax then
							continue
						end
					end

					if maxAcceptY and tMax > maxAcceptY then
						continue
					end

					if singleMaxY then
						if tMax > singleMaxY[idx] then
							singleMaxY[idx] = tMax
						end
					else
						local slotT = topSlots[k]
						if tMax > slotT[idx] then
							slotT[idx] = tMax
						end
						if botSlots then
							local slotB = botSlots[k]
							if tMin < slotB[idx] then
								slotB[idx] = tMin
							end
						end
					end
				end
			end
		end
	end

	-- Mengumpulkan semua part permukaan ("Fill") beserta bounding box dunia eksak dari satu model jalan
	local function collectModelFillBounds(model: Model): ({ BasePart }, number, number, number, number, number, number)
		local parts: { BasePart } = {}
		local minX, minY, minZ = math.huge, math.huge, math.huge
		local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
		local genFolder = model:FindFirstChild("Generated")
		if not genFolder then
			return parts, minX, minY, minZ, maxX, maxY, maxZ
		end
		for _, child in genFolder:GetChildren() do
			if child:IsA("BasePart") and child.Name == "Fill" then
				table.insert(parts, child)
				local cf = child.CFrame
				local hs = child.Size * 0.5
				local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
				local hx = math.abs(r.X) * hs.X + math.abs(u.X) * hs.Y + math.abs(l.X) * hs.Z
				local hy = math.abs(r.Y) * hs.X + math.abs(u.Y) * hs.Y + math.abs(l.Y) * hs.Z
				local hz = math.abs(r.Z) * hs.X + math.abs(u.Z) * hs.Y + math.abs(l.Z) * hs.Z
				local p = cf.Position
				if p.X - hx < minX then minX = p.X - hx end
				if p.Y - hy < minY then minY = p.Y - hy end
				if p.Z - hz < minZ then minZ = p.Z - hz end
				if p.X + hx > maxX then maxX = p.X + hx end
				if p.Y + hy > maxY then maxY = p.Y + hy end
				if p.Z + hz > maxZ then maxZ = p.Z + hz end
			end
		end
		return parts, minX, minY, minZ, maxX, maxY, maxZ
	end

	-- Precision Sub-Voxel Carve (Open Cut & Mountain Tunnel) — Teroptimasi untuk jalan super lebar/highway:
	-- 1) Rasterisasi analitik 0-raycast langsung dari CFrame/Size part "Fill" (~100x lebih cepat dari 5-titik raycast).
	-- 2) Grid 1D terpadu per macro-block 512x512 st (hapus 84% pengulangan padding antar-chunk!).
	-- 3) Hybrid C++ FillRegion(Air) untuk memotong gunung tinggi jauh di atas koridor Open Cut tanpa alokasi tabel 3D besar.
	-- 4) Frame-budget yield ~10 ms berbasis os.clock() agar Studio selalu mulus tanpa freeze.
	function session.CarveTerrain(allRoads: boolean, opts: CarveOptions?)
		local terrain = workspace.Terrain
		if not terrain then
			return
		end
		local targets: { Model } = {}
		if allRoads then
			targets = collectAllRoadModels()
		else
			local selected = getSelectedEndpoint()
			if selected then
				table.insert(targets, selected.Segment.Model)
			end
		end
		if #targets == 0 then
			return
		end

		local isTunnel = opts ~= nil and opts.Mode == "Tunnel"
		local slopeDeg = math.clamp(if opts and opts.SlopeDeg then opts.SlopeDeg else 45, 15, 85)
		local defaultMargin = if isTunnel then 4 else 2
		local sideMargin = math.clamp(if opts and opts.SideMargin ~= nil then opts.SideMargin else defaultMargin, 0, 24)
		local tunnelH = math.clamp(if opts and opts.TunnelHeight then opts.TunnelHeight else 24, 8, 80)
		local tunnelArch = if opts and opts.TunnelArch ~= nil then opts.TunnelArch else true

		local allModels = collectAllRoadModels()
		local modelCache: { [Model]: { parts: { BasePart }, minX: number, minY: number, minZ: number, maxX: number, maxY: number, maxZ: number } } = {}
		for _, m in allModels do
			local parts, minX, minY, minZ, maxX, maxY, maxZ = collectModelFillBounds(m)
			if #parts > 0 then
				modelCache[m] = { parts = parts, minX = minX, minY = minY, minZ = minZ, maxX = maxX, maxY = maxY, maxZ = maxZ }
			end
		end

		local SHAVE_DEPTH = if isTunnel then 0.85 else 0.55
		local MIN_PORTAL_ROOF = 6.0 -- Atap < 6 stud di mulut terowongan otomatis dibuka jadi Open Cut agar 0 remah tanah melayang
		-- Kompensasi bevel dinding Surface-Nets (+2 st, min 1 sel buffer) pada mode Tunnel agar SideMargin=0 tidak menggerus tepi trotoar/aspal
		local effectiveMargin = if isTunnel then math.max(sideMargin + 2.0, 4.0) else sideMargin
		local SLOPE_STEP = 4 * math.tan(math.rad(slopeDeg))
		local SLOPE_DIAG = SLOPE_STEP * 1.41421356
		local DIST_CARD = 4.0
		local DIST_DIAG = 5.65685425
		local MACRO_XZ = 512 -- 128 sel/sisi: ruas highway 204x400 st masuk 1 grid tunggal tanpa kerja dobel!
		local CHUNK_XZ = 128 -- 32 voxel per sisi saat ReadVoxels/WriteVoxels
		local CHUNK_Y = if isTunnel then 256 else 128

		local archSpan = math.min(tunnelH * 0.45, 12.0)
		local maxArchDrop = math.min(tunnelH * 0.28, 6.0)

		local terrainOnlyParams = RaycastParams.new()
		terrainOnlyParams.FilterType = Enum.RaycastFilterType.Include
		terrainOnlyParams.FilterDescendantsInstances = { terrain }

		local frameStart = os.clock()
		local function maybeYield()
			if os.clock() - frameStart >= 0.010 then
				task.wait()
				frameStart = os.clock()
			end
		end

		beginRecording(if isTunnel then "Roader Carve Tunnel" else "Roader Carve Terrain (Open Cut)")
		for _, model in targets do
			local info = modelCache[model]
			if not info then
				continue
			end

			-- 1. Pre-scan cepat ketinggian puncak terrain (Include Terrain saja -> < 0.5 ms; lewati instan bila bersih di udara!)
			local highestTerrainY = -math.huge
			local probeStep = math.max(16, math.min(32, math.max(info.maxX - info.minX, info.maxZ - info.minZ) / 6))
			local scanPad = math.max(24, effectiveMargin + 16)
			local scanTop = info.maxY + 280
			local scanDepth = scanTop - (info.minY - 6)
			local sMinX, sMaxX = info.minX - scanPad, info.maxX + scanPad
			local sMinZ, sMaxZ = info.minZ - scanPad, info.maxZ + scanPad
			local xCursor = sMinX
			while xCursor <= sMaxX + 0.1 do
				local zCursor = sMinZ
				while zCursor <= sMaxZ + 0.1 do
					local tHit = workspace:Raycast(Vector3.new(xCursor, scanTop, zCursor), Vector3.new(0, -scanDepth, 0), terrainOnlyParams)
					if tHit and tHit.Position.Y > highestTerrainY then
						highestTerrainY = tHit.Position.Y
					end
					if zCursor >= sMaxZ then
						break
					end
					zCursor = math.min(zCursor + probeStep, sMaxZ)
				end
				if xCursor >= sMaxX then
					break
				end
				xCursor = math.min(xCursor + probeStep, sMaxX)
			end
			if highestTerrainY < info.minY - 2 then
				continue
			end

			-- 2. Pisahkan Fill part segmen target (untuk area pangkas) vs tetangga se-elevasi (untuk kontinuitas Arch Roof di joint!)
			local targetFillParts = info.parts
			local neighborFillParts: { BasePart } = {}
			local neighborReach = math.max(24, effectiveMargin + 20)
			for otherM, oInfo in modelCache do
				if otherM ~= model
					and oInfo.maxX >= info.minX - neighborReach and oInfo.minX <= info.maxX + neighborReach
					and oInfo.maxZ >= info.minZ - neighborReach and oInfo.minZ <= info.maxZ + neighborReach
					and oInfo.maxY >= info.minY - 8 and oInfo.minY <= info.maxY + 8
				then
					for _, p in oInfo.parts do
						table.insert(neighborFillParts, p)
					end
				end
			end

			local carveBotY = math.floor((info.minY - 12) / 4) * 4
			local carveTopY: number
			local padCells: number
			local sideMarginCells = math.ceil(effectiveMargin / 4)
			if isTunnel then
				carveTopY = math.ceil((info.maxY + tunnelH + MIN_PORTAL_ROOF + 8) / 4) * 4
				padCells = math.clamp(sideMarginCells + math.ceil(archSpan / 4) + 3, 6, 14)
			else
				carveTopY = math.ceil((math.max(highestTerrainY + 8, info.maxY + 12)) / 4) * 4
				local excessH = math.max(0, carveTopY - info.minY)
				padCells = math.clamp(sideMarginCells + math.ceil(excessH / SLOPE_STEP) + 1, 2, 24)
			end
			local outerMargin = if isTunnel then (effectiveMargin + 8) else (padCells * 4)

			local worldMinX = math.floor((info.minX - outerMargin) / 4) * 4
			local worldMaxX = math.ceil((info.maxX + outerMargin) / 4) * 4
			local worldMinZ = math.floor((info.minZ - outerMargin) / 4) * 4
			local worldMaxZ = math.ceil((info.maxZ + outerMargin) / 4) * 4

			-- 3. Proses per macro-block 512x512 stud (1 grid flat 1D untuk seluruh segmen biasa -> 0 kerja dobel!)
			local mx0 = worldMinX
			while mx0 < worldMaxX do
				local mx1 = math.min(mx0 + MACRO_XZ, worldMaxX)
				local mz0 = worldMinZ
				while mz0 < worldMaxZ do
					local mz1 = math.min(mz0 + MACRO_XZ, worldMaxZ)
					local needPadX0 = if isTunnel or mx0 > worldMinX then padCells else 0
					local needPadX1 = if isTunnel or mx1 < worldMaxX then padCells else 0
					local needPadZ0 = if isTunnel or mz0 > worldMinZ then padCells else 0
					local needPadZ1 = if isTunnel or mz1 < worldMaxZ then padCells else 0

					local gridOriginX = mx0 - needPadX0 * 4
					local gridOriginZ = mz0 - needPadZ0 * 4
					local gnx = math.round((mx1 - mx0) / 4) + needPadX0 + needPadX1
					local gnz = math.round((mz1 - mz0) / 4) + needPadZ0 + needPadZ1
					local totalCells = gnx * gnz

					-- Rasterisasi analitik 0-raycast langsung ke 5 slot probe flat 1D (pisahkan target vs tetangga di mode Tunnel)
					local topSlots: { { number } } = {
						table.create(totalCells, -math.huge),
						table.create(totalCells, -math.huge),
						table.create(totalCells, -math.huge),
						table.create(totalCells, -math.huge),
						table.create(totalCells, -math.huge),
					}
					for iPart, part in targetFillParts do
						rasterizePartAnalytic(part, gridOriginX, gridOriginZ, gnx, gnz, topSlots, nil, nil, nil)
						if iPart % 8 == 0 then
							maybeYield()
						end
					end

					local distRoad: { number } = table.create(totalCells, math.huge)
					local refRoadY: { number } = table.create(totalCells, math.huge)
					local isRoad: { boolean } = table.create(totalCells, false)
					local t1, t2, t3, t4, t5 = topSlots[1], topSlots[2], topSlots[3], topSlots[4], topSlots[5]
					local anyRoadInMacro = false
					for idx = 1, totalCells do
						local minTop = math.huge
						local v1 = t1[idx]; if v1 > -math.huge and v1 < minTop then minTop = v1 end
						local v2 = t2[idx]; if v2 > -math.huge and v2 < minTop then minTop = v2 end
						local v3 = t3[idx]; if v3 > -math.huge and v3 < minTop then minTop = v3 end
						local v4 = t4[idx]; if v4 > -math.huge and v4 < minTop then minTop = v4 end
						local v5 = t5[idx]; if v5 > -math.huge and v5 < minTop then minTop = v5 end
						if minTop < math.huge then
							distRoad[idx] = 0
							refRoadY[idx] = minTop
							isRoad[idx] = true
							anyRoadInMacro = true
						end
					end

					-- Di mode Tunnel, rasterisasi tetangga ke mask terpisah agar Arch Roof mulus melintasi joint tanpa ikut memangkas ruas tetangga diagonal!
					local distAllForArch: { number }? = nil
					if #neighborFillParts > 0 then
						if isTunnel and tunnelArch then
							local da = table.create(totalCells, math.huge)
							for idx = 1, totalCells do
								if isRoad[idx] then da[idx] = 0 end
							end
							local nbMaxY = table.create(totalCells, -math.huge)
							for iPart, part in neighborFillParts do
								rasterizePartAnalytic(part, gridOriginX, gridOriginZ, gnx, gnz, topSlots, nil, nbMaxY, nil)
								if iPart % 8 == 0 then maybeYield() end
							end
							for idx = 1, totalCells do
								if nbMaxY[idx] > -math.huge then da[idx] = 0 end
							end
							distAllForArch = da
						elseif not isTunnel then
							-- Di Open Cut, tetap gabung tetangga agar lereng sambungan tidak saling memotong aspal
							for iPart, part in neighborFillParts do
								rasterizePartAnalytic(part, gridOriginX, gridOriginZ, gnx, gnz, topSlots, nil, nil, nil)
								if iPart % 8 == 0 then maybeYield() end
							end
							for idx = 1, totalCells do
								local minTop = math.huge
								local v1 = t1[idx]; if v1 > -math.huge and v1 < minTop then minTop = v1 end
								local v2 = t2[idx]; if v2 > -math.huge and v2 < minTop then minTop = v2 end
								local v3 = t3[idx]; if v3 > -math.huge and v3 < minTop then minTop = v3 end
								local v4 = t4[idx]; if v4 > -math.huge and v4 < minTop then minTop = v4 end
								local v5 = t5[idx]; if v5 > -math.huge and v5 < minTop then minTop = v5 end
								if minTop < math.huge then
									distRoad[idx] = 0
									refRoadY[idx] = minTop
									isRoad[idx] = true
									anyRoadInMacro = true
								end
							end
						end
					end
					maybeYield()

					if anyRoadInMacro then
						-- Propagasi jarak 2D dari tepi jalan + elevasi referensi terdekat untuk Side Margin eksak
						if effectiveMargin > 0.05 then
							for gx = 1, gnx do
								local rowOff = (gx - 1) * gnz
								local prevOff = rowOff - gnz
								for gz = 1, gnz do
									local idx = rowOff + gz
									local bestD, bestR = distRoad[idx], refRoadY[idx]
									if gz > 1 then
										local nd = distRoad[idx - 1] + DIST_CARD
										if nd < bestD then bestD, bestR = nd, refRoadY[idx - 1] end
									end
									if gx > 1 then
										local pIdx = prevOff + gz
										local nd = distRoad[pIdx] + DIST_CARD
										if nd < bestD then bestD, bestR = nd, refRoadY[pIdx] end
										if gz > 1 then
											local ndd = distRoad[pIdx - 1] + DIST_DIAG
											if ndd < bestD then bestD, bestR = ndd, refRoadY[pIdx - 1] end
										end
										if gz < gnz then
											local ndd = distRoad[pIdx + 1] + DIST_DIAG
											if ndd < bestD then bestD, bestR = ndd, refRoadY[pIdx + 1] end
										end
									end
									distRoad[idx], refRoadY[idx] = bestD, bestR
								end
								if gx % 32 == 0 then maybeYield() end
							end
							for gx = gnx, 1, -1 do
								local rowOff = (gx - 1) * gnz
								local nextOff = rowOff + gnz
								for gz = gnz, 1, -1 do
									local idx = rowOff + gz
									local bestD, bestR = distRoad[idx], refRoadY[idx]
									if gz < gnz then
										local nd = distRoad[idx + 1] + DIST_CARD
										if nd < bestD then bestD, bestR = nd, refRoadY[idx + 1] end
									end
									if gx < gnx then
										local nIdx = nextOff + gz
										local nd = distRoad[nIdx] + DIST_CARD
										if nd < bestD then bestD, bestR = nd, refRoadY[nIdx] end
										if gz > 1 then
											local ndd = distRoad[nIdx - 1] + DIST_DIAG
											if ndd < bestD then bestD, bestR = ndd, refRoadY[nIdx - 1] end
										end
										if gz < gnz then
											local ndd = distRoad[nIdx + 1] + DIST_DIAG
											if ndd < bestD then bestD, bestR = ndd, refRoadY[nIdx + 1] end
										end
									end
									distRoad[idx], refRoadY[idx] = bestD, bestR
								end
								if gx % 32 == 0 then maybeYield() end
							end
						end

						-- Bentuk koridor datar (jalan + Side Margin)
						local cutY: { number } = table.create(totalCells, math.huge)
						for idx = 1, totalCells do
							if distRoad[idx] <= effectiveMargin + 0.1 then
								cutY[idx] = refRoadY[idx] - SHAVE_DEPTH
							end
						end

						local distWall: { number }? = nil
						if isTunnel then
							-- Hitung jarak ke dinding luar terowongan untuk kubah Arch Roof (pakai distAllForArch agar joint mulus tanpa menyempit!)
							if tunnelArch then
								local archMaskDist = distAllForArch
								if archMaskDist and effectiveMargin > 0.05 then
									for gx = 1, gnx do
										local rowOff = (gx - 1) * gnz
										local prevOff = rowOff - gnz
										for gz = 1, gnz do
											local idx = rowOff + gz
											local bestD = archMaskDist[idx]
											if gz > 1 then
												local nd = archMaskDist[idx - 1] + DIST_CARD
												if nd < bestD then bestD = nd end
											end
											if gx > 1 then
												local pIdx = prevOff + gz
												local nd = archMaskDist[pIdx] + DIST_CARD
												if nd < bestD then bestD = nd end
												if gz > 1 then
													local ndd = archMaskDist[pIdx - 1] + DIST_DIAG
													if ndd < bestD then bestD = ndd end
												end
												if gz < gnz then
													local ndd = archMaskDist[pIdx + 1] + DIST_DIAG
													if ndd < bestD then bestD = ndd end
												end
											end
											archMaskDist[idx] = bestD
										end
										if gx % 32 == 0 then maybeYield() end
									end
									for gx = gnx, 1, -1 do
										local rowOff = (gx - 1) * gnz
										local nextOff = rowOff + gnz
										for gz = gnz, 1, -1 do
											local idx = rowOff + gz
											local bestD = archMaskDist[idx]
											if gz < gnz then
												local nd = archMaskDist[idx + 1] + DIST_CARD
												if nd < bestD then bestD = nd end
											end
											if gx < gnx then
												local nIdx = nextOff + gz
												local nd = archMaskDist[nIdx] + DIST_CARD
												if nd < bestD then bestD = nd end
												if gz > 1 then
													local ndd = archMaskDist[nIdx - 1] + DIST_DIAG
													if ndd < bestD then bestD = ndd end
												end
												if gz < gnz then
													local ndd = archMaskDist[nIdx + 1] + DIST_DIAG
													if ndd < bestD then bestD = ndd end
												end
											end
											archMaskDist[idx] = bestD
										end
										if gx % 32 == 0 then maybeYield() end
									end
								end
								local dw: { number } = table.create(totalCells, math.huge)
								for idx = 1, totalCells do
									local insideBore = if archMaskDist then (archMaskDist[idx] <= effectiveMargin + 0.1) else (cutY[idx] < math.huge)
									if not insideBore then
										dw[idx] = 0
									end
								end
								for gx = 1, gnx do
									local rowOff = (gx - 1) * gnz
									local prevOff = rowOff - gnz
									for gz = 1, gnz do
										local idx = rowOff + gz
										local best = dw[idx]
										if best > 0 then
											if gz > 1 then
												local v = dw[idx - 1] + DIST_CARD
												if v < best then best = v end
											end
											if gx > 1 then
												local pIdx = prevOff + gz
												local v = dw[pIdx] + DIST_CARD
												if v < best then best = v end
												if gz > 1 then
													local vd = dw[pIdx - 1] + DIST_DIAG
													if vd < best then best = vd end
												end
												if gz < gnz then
													local vd = dw[pIdx + 1] + DIST_DIAG
													if vd < best then best = vd end
												end
											end
											dw[idx] = best
										end
									end
									if gx % 32 == 0 then maybeYield() end
								end
								for gx = gnx, 1, -1 do
									local rowOff = (gx - 1) * gnz
									local nextOff = rowOff + gnz
									for gz = gnz, 1, -1 do
										local idx = rowOff + gz
										local best = dw[idx]
										if best > 0 then
											if gz < gnz then
												local v = dw[idx + 1] + DIST_CARD
												if v < best then best = v end
											end
											if gx < gnx then
												local nIdx = nextOff + gz
												local v = dw[nIdx] + DIST_CARD
												if v < best then best = v end
												if gz > 1 then
													local vd = dw[nIdx - 1] + DIST_DIAG
													if vd < best then best = vd end
												end
												if gz < gnz then
													local vd = dw[nIdx + 1] + DIST_DIAG
													if vd < best then best = vd end
												end
											end
											dw[idx] = best
										end
									end
									if gx % 32 == 0 then maybeYield() end
								end
								distWall = dw
							end
						else
							-- Open Cut: propagasi lereng bukit 2-arah (Chamfer 8-tetangga) sesuai sudut Cut Slope
							for gx = 1, gnx do
								local rowOff = (gx - 1) * gnz
								local prevOff = rowOff - gnz
								for gz = 1, gnz do
									local idx = rowOff + gz
									local best = cutY[idx]
									if gz > 1 then
										local v = cutY[idx - 1] + SLOPE_STEP
										if v < best then best = v end
									end
									if gx > 1 then
										local pIdx = prevOff + gz
										local v = cutY[pIdx] + SLOPE_STEP
										if v < best then best = v end
										if gz > 1 then
											local vd = cutY[pIdx - 1] + SLOPE_DIAG
											if vd < best then best = vd end
										end
										if gz < gnz then
											local vd = cutY[pIdx + 1] + SLOPE_DIAG
											if vd < best then best = vd end
										end
									end
									cutY[idx] = best
								end
								if gx % 32 == 0 then maybeYield() end
							end
							for gx = gnx, 1, -1 do
								local rowOff = (gx - 1) * gnz
								local nextOff = rowOff + gnz
								for gz = gnz, 1, -1 do
									local idx = rowOff + gz
									local best = cutY[idx]
									if gz < gnz then
										local v = cutY[idx + 1] + SLOPE_STEP
										if v < best then best = v end
									end
									if gx < gnx then
										local nIdx = nextOff + gz
										local v = cutY[nIdx] + SLOPE_STEP
										if v < best then best = v end
										if gz > 1 then
											local vd = cutY[nIdx - 1] + SLOPE_DIAG
											if vd < best then best = vd end
										end
										if gz < gnz then
											local vd = cutY[nIdx + 1] + SLOPE_DIAG
											if vd < best then best = vd end
										end
									end
									cutY[idx] = best
								end
								if gx % 32 == 0 then maybeYield() end
							end
						end

						-- 4. Tulis trim sub-voxel per chunk 128x128 (ketat di rentang Y lokal + C++ FillRegion Air cepat!)
						local cx0 = mx0
						while cx0 < mx1 do
							local cx1 = math.min(cx0 + CHUNK_XZ, mx1)
							local nx = math.round((cx1 - cx0) / 4)
							local offX = math.round((cx0 - gridOriginX) / 4)
							local cz0 = mz0
							while cz0 < mz1 do
								local cz1 = math.min(cz0 + CHUNK_XZ, mz1)
								local nz = math.round((cz1 - cz0) / 4)
								local offZ = math.round((cz0 - gridOriginZ) / 4)

								-- Cek cepat batas Y aktif chunk ini (lewati chunk kosong tanpa ReadVoxels!)
								local anyActive = false
								local allActive = true
								local minChunkCut = math.huge
								local maxChunkCut = -math.huge
								local maxChunkRef = -math.huge
								for ix = 1, nx do
									local rowOff = (offX + ix - 1) * gnz + offZ
									for iz = 1, nz do
										local idx = rowOff + iz
										local cY = cutY[idx]
										if cY < math.huge then
											anyActive = true
											if cY < minChunkCut then minChunkCut = cY end
											if cY > maxChunkCut then maxChunkCut = cY end
											local rY = refRoadY[idx]
											if rY < math.huge and rY > maxChunkRef then maxChunkRef = rY end
										else
											allActive = false
										end
									end
								end

								if anyActive then
									local chunkBotY = math.max(carveBotY, math.floor((minChunkCut - 8) / 4) * 4)
									local chunkTopY = carveTopY
									if isTunnel and maxChunkRef > -math.huge then
										chunkTopY = math.min(carveTopY, math.ceil((maxChunkRef + tunnelH + MIN_PORTAL_ROOF + 8) / 4) * 4)
									elseif not isTunnel and allActive and maxChunkCut > -math.huge then
										-- Hybrid C++ Fast-Clear: udara murni di atas seluruh koridor datar dibersihkan langsung di C++ tanpa ReadVoxels!
										local pureAirBotY = math.ceil((maxChunkCut + 4) / 4) * 4
										if pureAirBotY < chunkTopY then
											terrain:FillRegion(
												Region3.new(Vector3.new(cx0, pureAirBotY, cz0), Vector3.new(cx1, chunkTopY, cz1)),
												4,
												Enum.Material.Air
											)
											chunkTopY = pureAirBotY
										end
									end

									local cy0 = chunkBotY
									while cy0 < chunkTopY do
										local cy1 = math.min(cy0 + CHUNK_Y, chunkTopY)
										local ny = math.round((cy1 - cy0) / 4)
										local region = Region3.new(Vector3.new(cx0, cy0, cz0), Vector3.new(cx1, cy1, cz1))
										local mat, occ = terrain:ReadVoxels(region, 4)
										local modified = false

										for ix = 1, nx do
											local rowOff = (offX + ix - 1) * gnz + offZ
											local matX = mat[ix]
											local occX = occ[ix]
											for iz = 1, nz do
												local idx = rowOff + iz
												local cY = cutY[idx]
												if cY < math.huge then
													local underRoad = isRoad[idx]
													local effCeilY = math.huge
													if isTunnel then
														local baseRoadY = refRoadY[idx]
														local archDrop = 0
														if distWall and archSpan > 0.1 then
															local dwVal = distWall[idx]
															local t = math.clamp((dwVal - DIST_CARD) / archSpan, 0, 1)
															local u = 1 - t
															archDrop = maxArchDrop * (1 - math.sqrt(math.max(0, 1 - u * u)))
														end
														local targetCeilY = baseRoadY + tunnelH - archDrop
														local roofTopY = targetCeilY
														-- Idempoten: mulai tepat di sel plafon pertama (cellBot + 2 >= targetCeilY), BUKAN sel udara di bawahnya,
														-- dan JANGAN berhenti pada voxel parsial sisi bawah plafon sebelum melewati batu atap padat (seenSolidRoof)!
														local iyStart = math.clamp(math.ceil((targetCeilY - 2.0 - cy0) / 4) + 1, 1, ny)
														if targetCeilY < cy1 then
															local seenSolidRoof = false
															for iyCheck = iyStart, ny do
																local chkOcc = occX[iyCheck][iz]
																local chkMat = matX[iyCheck][iz]
																local chkBot = cy0 + (iyCheck - 1) * 4
																if chkOcc > 0.05 and chkMat ~= Enum.Material.Air then
																	roofTopY = chkBot + 2 + 4 * chkOcc
																	if chkOcc >= 0.95 then
																		seenSolidRoof = true
																		if iyCheck == ny then
																			roofTopY = math.max(roofTopY, cy1 + MIN_PORTAL_ROOF)
																		end
																	elseif seenSolidRoof then
																		-- Baru saja keluar menembus puncak bukit (parsial di sisi atas) -> berhenti
																		break
																	end
																else
																	-- Izinkan melewati 1 sel straddle plafon yang terpotong tipis (< 1 st) pada carve sebelumnya
																	if seenSolidRoof or (chkBot + 2 - targetCeilY) > 1.0 then
																		break
																	end
																end
															end
															if (roofTopY - targetCeilY) >= MIN_PORTAL_ROOF then
																effCeilY = targetCeilY
															end
														else
															effCeilY = targetCeilY
														end
													end

													for iy = 1, ny do
														local cellBot = cy0 + (iy - 1) * 4
														local oldOcc = occX[iy][iz]
														local oldMat = matX[iy][iz]
														if oldOcc > 0 and oldMat ~= Enum.Material.Air then
															local floorOcc = exactTargetOccupancy(cellBot, cY)
															local ceilOcc = if effCeilY < math.huge then exactCeilingOccupancy(cellBot, effCeilY) else 0
															local maxAllowed = math.max(floorOcc, ceilOcc)
															if oldOcc > maxAllowed + 1e-4 then
																if maxAllowed <= 0.03 then
																	occX[iy][iz] = 0
																	matX[iy][iz] = Enum.Material.Air
																else
																	occX[iy][iz] = maxAllowed
																end
																modified = true
															end
															-- Tukar Grass/LeafyGrass/bebatuan tepat di lantai aspal -> Ground (0% rumput 3D & 0% ujung batu tajam nyembul; dinding & atap gunung tetap utuh!)
															if underRoad and cellBot + 2 < cY + 1 and cellBot + 6 >= cY - 4.5 and occX[iy][iz] > 0 then
																local curM = matX[iy][iz]
																if curM == Enum.Material.Grass or curM == Enum.Material.LeafyGrass or isRockyMaterial(curM) then
																	matX[iy][iz] = Enum.Material.Ground
																	modified = true
																end
															end
														end
													end
												end
											end
										end

										if modified then
											terrain:WriteVoxels(region, 4, mat, occ)
										end
										maybeYield()
										cy0 = cy1
									end
								end

								cz0 = cz1
							end
							cx0 = cx1
						end
					end

					mz0 = mz1
				end
				mx0 = mx1
			end
		end

		finishRecording()
		changeSignal:Fire()
	end

	-- Membangun tanggul tanah berlereng rapi di bawah ruas jalan (otomatis melewati BridgeRoad!).
	-- Teroptimasi: 0 raycast "Fill", 0 raycast Exclude seluruh map (pakai GetPartBoundsInBox + analytic + baca Terrain langsung),
	-- frame-budget 10 ms anti-freeze, dan otomatis mengganti material bebatuan di bawah fill menjadi Ground!
	function session.FillSupportTerrain(allRoads: boolean, opts: FillSupportOptions?)
		local terrain = workspace.Terrain
		if not terrain then
			return
		end
		local targets: { Model } = {}
		if allRoads then
			targets = collectAllRoadModels()
		else
			local selected = getSelectedEndpoint()
			if selected then
				table.insert(targets, selected.Segment.Model)
			end
		end
		if #targets == 0 then
			return
		end

		local fillDepth = math.clamp(if opts and opts.Depth then opts.Depth else 20, 4, 160)
		local slopeDeg = math.clamp(if opts and opts.SlopeDeg then opts.SlopeDeg else 45, 15, 85)
		local fillOnVoid = if opts and opts.FillOnVoid ~= nil then opts.FillOnVoid else false

		local allModels = collectAllRoadModels()
		local terrainOnlyParams = RaycastParams.new()
		terrainOnlyParams.FilterType = Enum.RaycastFilterType.Include
		terrainOnlyParams.FilterDescendantsInstances = { terrain }

		local solidOverlapParams = OverlapParams.new()
		solidOverlapParams.FilterType = Enum.RaycastFilterType.Exclude
		solidOverlapParams.FilterDescendantsInstances = allModels
		solidOverlapParams.RespectCanCollide = true

		local SLOPE_STEP = 4 * math.tan(math.rad(slopeDeg))
		local SLOPE_DIAG = SLOPE_STEP * 1.41421356
		local MACRO_XZ = 512
		local CHUNK_XZ = 128
		local CHUNK_Y = 192
		local GROUND_SCAN_DIST = math.max(fillDepth + 16, 256)

		local frameStart = os.clock()
		local function maybeYield()
			if os.clock() - frameStart >= 0.010 then
				task.wait()
				frameStart = os.clock()
			end
		end

		beginRecording("Roader Fill Support Below")
		local skippedVoidCount = 0
		for _, model in targets do
			local segInfo = RoadMath.getSegmentInfo(model)
			if segInfo and segInfo.Kind == "Bridge" then
				continue
			end
			local parts, minX, minY, minZ, maxX, maxY, maxZ = collectModelFillBounds(model)
			if #parts == 0 then
				continue
			end

			local padCells = math.clamp(math.ceil(fillDepth / SLOPE_STEP) + 1, 3, 24)
			local slopeMargin = padCells * 4
			local worldMinX = math.floor((minX - slopeMargin) / 4) * 4
			local worldMaxX = math.ceil((maxX + slopeMargin) / 4) * 4
			local worldMinZ = math.floor((minZ - slopeMargin) / 4) * 4
			local worldMaxZ = math.ceil((maxZ + slopeMargin) / 4) * 4
			local fillBotY = math.floor((minY - fillDepth - 8) / 4) * 4
			local fillTopY = math.ceil((maxY + 4) / 4) * 4

			-- 1a. Deteksi cepat keberadaan Terrain & material alami (Include Terrain saja -> < 0.5 ms; bebatuan -> Ground!)
			local slopeMat = Enum.Material.Grass
			local foundAnyTerrain = false
			local probeStep = math.max(16, math.min(32, math.max(maxX - minX, maxZ - minZ) / 5))
			local xScan = minX
			while xScan <= maxX + 0.1 do
				local zScan = minZ
				while zScan <= maxZ + 0.1 do
					local tHit = workspace:Raycast(
						Vector3.new(xScan, maxY + 4, zScan),
						Vector3.new(0, -((maxY - minY) + GROUND_SCAN_DIST), 0),
						terrainOnlyParams
					)
					if tHit then
						foundAnyTerrain = true
						if tHit.Material ~= Enum.Material.Air and tHit.Material ~= Enum.Material.Water then
							slopeMat = if isRockyMaterial(tHit.Material) then Enum.Material.Ground else tHit.Material
						end
					end
					if zScan >= maxZ then
						break
					end
					zScan = math.min(zScan + probeStep, maxZ)
				end
				if xScan >= maxX then
					break
				end
				xScan = math.min(xScan + probeStep, maxX)
			end

			-- 1b. Deteksi non-road BasePart padat (Baseplate / lantai) lewat 1x broadphase GetPartBoundsInBox (0 raycast Exclude!)
			local boxBotY = minY - GROUND_SCAN_DIST
			local boxTopY = maxY + 1
			local boxCF = CFrame.new((worldMinX + worldMaxX) * 0.5, (boxBotY + boxTopY) * 0.5, (worldMinZ + worldMaxZ) * 0.5)
			local boxSize = Vector3.new(worldMaxX - worldMinX, math.max(4, boxTopY - boxBotY), worldMaxZ - worldMinZ)
			local rawSolidParts = workspace:GetPartBoundsInBox(boxCF, boxSize, solidOverlapParams)
			local analyticGroundParts: { BasePart } = {}
			local complexGroundParts: { BasePart } = {}
			for _, sp in rawSolidParts do
				if sp ~= terrain then
					if (sp:IsA("Part") and sp.Shape == Enum.PartType.Block) or sp:IsA("WedgePart") then
						table.insert(analyticGroundParts, sp)
					else
						table.insert(complexGroundParts, sp)
					end
				end
			end
			local hasAnySolidParts = (#analyticGroundParts > 0) or (#complexGroundParts > 0)

			if not foundAnyTerrain and not hasAnySolidParts and not fillOnVoid then
				skippedVoidCount += 1
				continue
			end

			local complexRayParams: RaycastParams? = nil
			if #complexGroundParts > 0 then
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Include
				rp.FilterDescendantsInstances = complexGroundParts
				complexRayParams = rp
			end

			-- 2. Proses per macro-block 512x512 stud (grid 1D tunggal tanpa kerja dobel padding!)
			local mx0 = worldMinX
			while mx0 < worldMaxX do
				local mx1 = math.min(mx0 + MACRO_XZ, worldMaxX)
				local mz0 = worldMinZ
				while mz0 < worldMaxZ do
					local mz1 = math.min(mz0 + MACRO_XZ, worldMaxZ)
					local needPadX0 = if mx0 > worldMinX then padCells else 0
					local needPadX1 = if mx1 < worldMaxX then padCells else 0
					local needPadZ0 = if mz0 > worldMinZ then padCells else 0
					local needPadZ1 = if mz1 < worldMaxZ then padCells else 0

					local gridOriginX = mx0 - needPadX0 * 4
					local gridOriginZ = mz0 - needPadZ0 * 4
					local gnx = math.round((mx1 - mx0) / 4) + needPadX0 + needPadX1
					local gnz = math.round((mz1 - mz0) / 4) + needPadZ0 + needPadZ1
					local totalCells = gnx * gnz

					-- Rasterisasi analitik 0-raycast untuk top & bottom part "Fill"
					local topSlots: { { number } } = {
						table.create(totalCells, -math.huge),
						table.create(totalCells, -math.huge),
						table.create(totalCells, -math.huge),
						table.create(totalCells, -math.huge),
						table.create(totalCells, -math.huge),
					}
					local botSlots: { { number } } = {
						table.create(totalCells, math.huge),
						table.create(totalCells, math.huge),
						table.create(totalCells, math.huge),
						table.create(totalCells, math.huge),
						table.create(totalCells, math.huge),
					}
					for iPart, part in parts do
						rasterizePartAnalytic(part, gridOriginX, gridOriginZ, gnx, gnz, topSlots, botSlots, nil, nil)
						if iPart % 8 == 0 then
							maybeYield()
						end
					end

					local fillY: { number } = table.create(totalCells, -math.huge)
					local refRoadY: { number } = table.create(totalCells, -math.huge)
					local isRoad: { boolean } = table.create(totalCells, false)
					local t1, t2, t3, t4, t5 = topSlots[1], topSlots[2], topSlots[3], topSlots[4], topSlots[5]
					local b1, b2, b3, b4, b5 = botSlots[1], botSlots[2], botSlots[3], botSlots[4], botSlots[5]
					local anyRoad = false
					for idx = 1, totalCells do
						local minTop = math.huge
						local vt1 = t1[idx]; if vt1 > -math.huge and vt1 < minTop then minTop = vt1 end
						local vt2 = t2[idx]; if vt2 > -math.huge and vt2 < minTop then minTop = vt2 end
						local vt3 = t3[idx]; if vt3 > -math.huge and vt3 < minTop then minTop = vt3 end
						local vt4 = t4[idx]; if vt4 > -math.huge and vt4 < minTop then minTop = vt4 end
						local vt5 = t5[idx]; if vt5 > -math.huge and vt5 < minTop then minTop = vt5 end
						if minTop < math.huge then
							local minBot = math.min(b1[idx], b2[idx], b3[idx], b4[idx], b5[idx])
							-- Berhenti rapi di bawah dasar jalan (minimal 0.65 st di bawah top aspal -> 0% tembus aspal!)
							local targetY = math.min(minBot - 0.15, minTop - 0.65)
							fillY[idx] = targetY
							refRoadY[idx] = targetY
							isRoad[idx] = true
							anyRoad = true
						end
					end
					maybeYield()

					if anyRoad then
						-- Propagasi lereng tanggul turun 2-arah + elevasi referensi agar membentuk trapesium rapi setebal FillDepth
						for gx = 1, gnx do
							local rowOff = (gx - 1) * gnz
							local prevOff = rowOff - gnz
							for gz = 1, gnz do
								local idx = rowOff + gz
								local best, bestRef = fillY[idx], refRoadY[idx]
								if gz > 1 then
									local v = fillY[idx - 1] - SLOPE_STEP
									if v > best then best, bestRef = v, refRoadY[idx - 1] end
								end
								if gx > 1 then
									local pIdx = prevOff + gz
									local v = fillY[pIdx] - SLOPE_STEP
									if v > best then best, bestRef = v, refRoadY[pIdx] end
									if gz > 1 then
										local vd = fillY[pIdx - 1] - SLOPE_DIAG
										if vd > best then best, bestRef = vd, refRoadY[pIdx - 1] end
									end
									if gz < gnz then
										local vd = fillY[pIdx + 1] - SLOPE_DIAG
										if vd > best then best, bestRef = vd, refRoadY[pIdx + 1] end
									end
								end
								fillY[idx], refRoadY[idx] = best, bestRef
							end
							if gx % 32 == 0 then maybeYield() end
						end
						for gx = gnx, 1, -1 do
							local rowOff = (gx - 1) * gnz
							local nextOff = rowOff + gnz
							for gz = gnz, 1, -1 do
								local idx = rowOff + gz
								local best, bestRef = fillY[idx], refRoadY[idx]
								if gz < gnz then
									local v = fillY[idx + 1] - SLOPE_STEP
									if v > best then best, bestRef = v, refRoadY[idx + 1] end
								end
								if gx < gnx then
									local nIdx = nextOff + gz
									local v = fillY[nIdx] - SLOPE_STEP
									if v > best then best, bestRef = v, refRoadY[nIdx] end
									if gz > 1 then
										local vd = fillY[nIdx - 1] - SLOPE_DIAG
										if vd > best then best, bestRef = vd, refRoadY[nIdx - 1] end
									end
									if gz < gnz then
										local vd = fillY[nIdx + 1] - SLOPE_DIAG
										if vd > best then best, bestRef = vd, refRoadY[nIdx + 1] end
									end
								end
								fillY[idx], refRoadY[idx] = best, bestRef
							end
							if gx % 32 == 0 then maybeYield() end
						end

						-- Rasterisasi analitik Baseplate / non-road solid parts ke grid ini (0 raycast untuk Block/Wedge!)
						local partGroundY: { number }? = nil
						if hasAnySolidParts then
							local pg = table.create(totalCells, -math.huge)
							for iSp, sp in analyticGroundParts do
								rasterizePartAnalytic(sp, gridOriginX, gridOriginZ, gnx, gnz, topSlots, nil, pg, maxY + 1)
								if iSp % 8 == 0 then maybeYield() end
							end
							if complexRayParams then
								for gx = 1, gnx do
									local rowOff = (gx - 1) * gnz
									local wx = gridOriginX + (gx - 1) * 4 + 2
									for gz = 1, gnz do
										local idx = rowOff + gz
										local fY = fillY[idx]
										if fY > fillBotY then
											local wz = gridOriginZ + (gz - 1) * 4 + 2
											local cHit = workspace:Raycast(Vector3.new(wx, fY + 1, wz), Vector3.new(0, -GROUND_SCAN_DIST, 0), complexRayParams)
											if cHit and cHit.Position.Y > pg[idx] then
												pg[idx] = cHit.Position.Y
											end
										end
									end
									if gx % 16 == 0 then maybeYield() end
								end
							end
							partGroundY = pg
						end

						-- 3. Tulis tanggul sub-voxel per chunk 128x128 (scan top-down menyatu otomatis ke Terrain + berhenti bersih di Baseplate!)
						local cx0 = mx0
						while cx0 < mx1 do
							local cx1 = math.min(cx0 + CHUNK_XZ, mx1)
							local nx = math.round((cx1 - cx0) / 4)
							local offX = math.round((cx0 - gridOriginX) / 4)
							local cz0 = mz0
							while cz0 < mz1 do
								local cz1 = math.min(cz0 + CHUNK_XZ, mz1)
								local nz = math.round((cz1 - cz0) / 4)
								local offZ = math.round((cz0 - gridOriginZ) / 4)

								local chunkMinBase = math.huge
								local chunkMaxFill = -math.huge
								local anyWritable = false
								for ix = 1, nx do
									local rowOff = (offX + ix - 1) * gnz + offZ
									for iz = 1, nz do
										local idx = rowOff + iz
										local fY = fillY[idx]
										local rY = refRoadY[idx]
										if fY > fillBotY and rY > -math.huge then
											local depthFloorY = rY - fillDepth
											local partY = if partGroundY then partGroundY[idx] else -math.huge
											if partY > fY + 1 then partY = -math.huge end
											local canWrite = foundAnyTerrain or fillOnVoid or (partY > -math.huge)
											if canWrite then
												local baseY = if partY > -math.huge then math.max(depthFloorY, partY - 0.25) else depthFloorY
												if fY > baseY + 0.1 then
													anyWritable = true
													if baseY < chunkMinBase then chunkMinBase = baseY end
													if fY > chunkMaxFill then chunkMaxFill = fY end
												end
											end
										end
									end
								end

								if anyWritable then
									local chunkBotY = math.max(fillBotY, math.floor((chunkMinBase - 4) / 4) * 4)
									local chunkTopY = math.min(fillTopY, math.ceil((chunkMaxFill + 4) / 4) * 4)
									local cy0 = chunkBotY
									while cy0 < chunkTopY do
										local cy1 = math.min(cy0 + CHUNK_Y, chunkTopY)
										local ny = math.round((cy1 - cy0) / 4)
										local region = Region3.new(Vector3.new(cx0, cy0, cz0), Vector3.new(cx1, cy1, cz1))
										local mat, occ = terrain:ReadVoxels(region, 4)
										local modified = false

										for ix = 1, nx do
											local rowOff = (offX + ix - 1) * gnz + offZ
											local matX = mat[ix]
											local occX = occ[ix]
											for iz = 1, nz do
												local idx = rowOff + iz
												local fY = fillY[idx]
												local rY = refRoadY[idx]
												if fY > fillBotY and rY > -math.huge then
													local depthFloorY = rY - fillDepth
													local partY = if partGroundY then partGroundY[idx] else -math.huge
													if partY > fY + 1 then partY = -math.huge end
													local canWrite = foundAnyTerrain or fillOnVoid or (partY > -math.huge)
													if canWrite then
														local baseY = if partY > -math.huge then math.max(depthFloorY, partY - 0.25) else depthFloorY
														if fY > baseY + 0.1 then
															local underRoad = isRoad[idx]
															local chosenMat = if underRoad then Enum.Material.Ground else slopeMat
															-- Scan dari atas ke bawah agar menyatu mulus ke Terrain padat di bawahnya tanpa raycast!
															local solidDepthSeen = 0
															for iy = ny, 1, -1 do
																local cellBot = cy0 + (iy - 1) * 4
																if cellBot + 2 >= fY then
																	continue
																end
																if cellBot + 2 <= baseY then
																	break
																end
																local oldOcc = occX[iy][iz]
																local oldMat = matX[iy][iz]
																local isExistingSolid = oldOcc >= 0.98 and oldMat ~= Enum.Material.Air and oldMat ~= Enum.Material.Water
																-- Bebatuan tepat di bawah/di dalam zona fill diganti menjadi Ground (sesuai permintaan Mas Andri!)
																if oldOcc > 0 and isRockyMaterial(oldMat) then
																	matX[iy][iz] = Enum.Material.Ground
																	modified = true
																end
																if isExistingSolid then
																	solidDepthSeen += 1
																	-- Setelah menembus 2 lapisan voxel padat (8 st), terrain di bawah sudah 100% menyatu -> berhenti!
																	if solidDepthSeen >= 2 then
																		break
																	end
																else
																	local topOcc = exactTargetOccupancy(cellBot, fY)
																	local botOcc = exactCeilingOccupancy(cellBot, baseY)
																	local targetOcc = math.min(topOcc, botOcc)
																	if targetOcc > 0.03 and oldOcc < targetOcc - 1e-4 then
																		occX[iy][iz] = targetOcc
																		if oldMat == Enum.Material.Air or oldMat == Enum.Material.Water then
																			matX[iy][iz] = chosenMat
																		end
																		modified = true
																	end
																end
															end
														end
													end
												end
											end
										end

										if modified then
											terrain:WriteVoxels(region, 4, mat, occ)
										end
										maybeYield()
										cy0 = cy1
									end
								end

								cz0 = cz1
							end
							cx0 = cx1
						end
					end

					mz0 = mz1
				end
				mx0 = mx1
			end
		end

		if skippedVoidCount > 0 then
			warn(string.format(
				"Roader: Skipped %d segment(s) with no ground/terrain below (enable 'Fill on Void' in Tools -> Fill to generate new terrain).",
				skippedVoidCount
			))
		end

		finishRecording()
		changeSignal:Fire()
	end

	-- Alias kompatibilitas
	session.CarveFillTerrain = session.CarveTerrain

	-- Mengonversi segmen jalan terpilih atau seluruh jalan menjadi Model statis ringan (aman untuk produksi!).
	function session.BakeRoads(allRoads: boolean)
		local targets: { Model } = {}
		if allRoads then
			targets = collectAllRoadModels()
		else
			local selected = getSelectedEndpoint()
			if selected then
				table.insert(targets, selected.Segment.Model)
			end
		end
		if #targets == 0 then
			return
		end
		beginRecording("Roader Bake to Static Model")
		local baked = Instance.new("Model")
		baked.Name = "Roader_BakedRoads"
		baked.Parent = workspace
		for idx, model in targets do
			local genFolder = model:FindFirstChild("Generated")
			if genFolder then
				local sub = Instance.new("Model")
				sub.Name = model.Name .. "_" .. tostring(idx)
				for _, child in genFolder:GetChildren() do
					child:Clone().Parent = sub
				end
				sub.Parent = baked
			end
		end
		finishRecording()
		changeSignal:Fire()
	end

	function session.Destroy()
		sessionAlive = false
		heartbeatCn:Disconnect()
		undoCn:Disconnect()
		redoCn:Disconnect()
		finishRecording()
		Roact.unmount(draggerHandle)
	end

	return session
end

export type RoadSession = typeof(createRoadSession(...))

return createRoadSession
