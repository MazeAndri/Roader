--!strict
--[[
	RoadMath: Pure math for working with procedural road segments.

	A road segment is a ProceduralModel with a StraightRoadGenerator or
	CurveRoadGenerator ModuleScript child. Each segment has two endpoints:
	"Blue" (the start/entry end, matching the AdjustBlue* attributes) and
	"Red" (the end/exit end, matching AdjustRed*).

	Endpoint frames are the segments' *nominal* snap frames: positioned at the
	end edge centre (which is invariant under all the Adjust angle attributes),
	with LookVector pointing outward along the un-adjusted travel direction and
	UpVector equal to the model's up.

	Conventions used throughout (matching the generators):
	- width = LaneCount*LaneWidth + 2*SidewalkWidth
	- Straight: blue at local (-fs*sway, -Y/2, -Z/2) facing -Z, red at
	  (fs*sway, +Y/2, +Z/2) facing +Z, fs = Flip and -1 or 1,
	  sway = max((X - width)/2, 0). The road always climbs blue -> red.
	- Curve: blue at (-X/2 + w, blueY, -Z/2) facing -Z, red at
	  (X/2, redY, Z/2 - w) facing +X, w = width/2. Flip swaps which end is
	  at the top of the box vertically (blue is the top when Flip).
	- AdjustDir attributes are clockwise-positive in plan view, which matches
	  right-handed rotation about +Y with Roblox's CFrame.Angles.
]]

local RoadMath = {}

export type SegmentKind = "Straight" | "Curve" | "Intersection" | "Bridge"
-- Roads have a Blue and a Red end; intersections have one id per stub
export type EndpointId = "Blue" | "Red" | "ZPlus" | "ZMinus" | "XPlus" | "XMinus"

export type SegmentInfo = {
	Model: Model, -- Actually a ProceduralModel
	Kind: SegmentKind,
	Width: number,
	-- Lebar aktual masing-masing ujung untuk Straight/Curve yang memiliki width taper
	WidthBlue: number?,
	WidthRed: number?,
	Size: Vector3,
	Pivot: CFrame,
	Flip: boolean,
	-- Intersection-only fields: the X road's width, its angle from the Z
	-- road (radians), and whether the -X stub exists
	WidthX: number?,
	Angle: number?,
	ThroughRoad: boolean?,
}

export type EndpointLayout = {
	LaneCount: number,
	LaneWidth: number,
	SidewalkWidth: number,
	MedianWidth: number,
	ShoulderWidth: number,
	RoadWidth: number,
	TotalWidth: number,
}

export type Endpoint = {
	Segment: SegmentInfo,
	Id: EndpointId,
	WorldCFrame: CFrame,
}

export type MoveSolution = {
	Size: Vector3,
	Pivot: CFrame,
	Flip: boolean,
	-- True when the segment was rotated 180 degrees so its blue/red ends
	-- swap geographic places. The caller must also swap the segment's
	-- AdjustBlue*/AdjustRed* attributes (negating grades and banks) and
	-- re-color any endpoint references it holds.
	SwapEnds: boolean,
}

-- Shortest allowed segment (along the travel direction for straights)
RoadMath.MIN_LENGTH = 8
RoadMath.MIN_BRIDGE_LENGTH = 16

-- How close two endpoint centres must be to be considered joined
RoadMath.JOINT_TOLERANCE = 1

local GENERATOR_KINDS: { [string]: SegmentKind } = {
	StraightRoadGenerator = "Straight",
	CurveRoadGenerator = "Curve",
	RoadIntersectionGenerator = "Intersection",
	BridgeRoadGenerator = "Bridge",
}

--------------------------------------------------------------------------------
-- Segment discovery
--------------------------------------------------------------------------------

local function getNumberAttribute(model: Instance, name: string, default: number): number
	local value = model:GetAttribute(name)
	if typeof(value) == "number" then
		return value
	end
	return default
end

-- Lebar ekstra dari pembatas tengah (Center Median) + bahu jalan luar (Hard Shoulder)
-- untuk segmen Straight / Curve / Bridge. Wajib sinkron dengan ketiga generator!
function RoadMath.getHighwayExtraWidth(model: Instance, minLaneCount: number): (number, number)
	local medStyle = model:GetAttribute("MedianStyle")
	local effMedW = if typeof(medStyle) == "string" and medStyle ~= "Off" and minLaneCount >= 2
		then math.clamp(getNumberAttribute(model, "MedianWidth", 6), 2, 24)
		else 0
	local effShW = math.clamp(getNumberAttribute(model, "ShoulderWidth", 0), 0, 24)
	return effMedW, effShW
end

function RoadMath.getSegmentInfo(instance: Instance): SegmentInfo?
	if instance.ClassName ~= "ProceduralModel" then
		return nil
	end
	local kind: SegmentKind? = nil
	for _, child in instance:GetChildren() do
		local foundKind = GENERATOR_KINDS[child.Name]
		if foundKind and child:IsA("ModuleScript") then
			kind = foundKind
			break
		end
	end
	if not kind then
		return nil
	end
	local model = instance :: Model
	local sidewalkWidth = getNumberAttribute(model, "SidewalkWidth", 8)
	if kind == "Intersection" then
		return {
			Model = model,
			Kind = kind,
			Width = getNumberAttribute(model, "LaneCountZ", 2) * getNumberAttribute(model, "LaneWidthZ", 24)
				+ 2 * sidewalkWidth,
			WidthX = getNumberAttribute(model, "LaneCountX", 2) * getNumberAttribute(model, "LaneWidthX", 24)
				+ 2 * sidewalkWidth,
			Angle = math.rad(math.clamp(getNumberAttribute(model, "IntersectionAngle", 90), 25, 155)),
			ThroughRoad = model:GetAttribute("ThroughRoad") ~= false,
			Size = (model :: any).Size :: Vector3,
			Pivot = model:GetPivot(),
			Flip = false,
		}
	end
	local laneWidth = math.max(getNumberAttribute(model, "LaneWidth", 24), 0.1)
	local laneCount = math.max(math.round(getNumberAttribute(model, "LaneCount", 2)), 1)
	local baseSw = math.max(sidewalkWidth, 0)
	if kind == "Straight" or kind == "Curve" then
		local rawLanesB = getNumberAttribute(model, "LaneCountBlue", 0)
		local rawLanesR = getNumberAttribute(model, "LaneCountRed", 0)
		local rawLaneWB = getNumberAttribute(model, "LaneWidthBlue", 0)
		local rawLaneWR = getNumberAttribute(model, "LaneWidthRed", 0)
		local rawSwB = getNumberAttribute(model, "SidewalkWidthBlue", -1)
		local rawSwR = getNumberAttribute(model, "SidewalkWidthRed", -1)

		local lanesB = if rawLanesB >= 1 then math.round(rawLanesB) else laneCount
		local lanesR = if rawLanesR >= 1 then math.round(rawLanesR) else laneCount
		local laneWB = if rawLaneWB > 0 then rawLaneWB else laneWidth
		local laneWR = if rawLaneWR > 0 then rawLaneWR else laneWidth
		local swB = if rawSwB >= 0 then rawSwB else baseSw
		local swR = if rawSwR >= 0 then rawSwR else baseSw
		local effMedW, effShW = RoadMath.getHighwayExtraWidth(model, math.min(lanesB, lanesR))

		local widthBlue = lanesB * laneWB + effMedW + 2 * effShW + 2 * swB
		local widthRed = lanesR * laneWR + effMedW + 2 * effShW + 2 * swR
		return {
			Model = model,
			Kind = kind,
			-- Bounding box reference memakai lebar terbesar agar kedua ujung selalu berada
			-- tepat pada titik jangkar localEndpointFrame dan tidak menembus batas model.
			Width = math.max(widthBlue, widthRed),
			WidthBlue = widthBlue,
			WidthRed = widthRed,
			Size = (model :: any).Size :: Vector3,
			Pivot = model:GetPivot(),
			Flip = model:GetAttribute("Flip") == true,
		}
	end
	local effMedW, effShW = RoadMath.getHighwayExtraWidth(model, laneCount)
	return {
		Model = model,
		Kind = kind,
		Width = laneCount * laneWidth + effMedW + 2 * effShW + 2 * baseSw,
		Size = (model :: any).Size :: Vector3,
		Pivot = model:GetPivot(),
		Flip = model:GetAttribute("Flip") == true,
	}
end

-- Walk up from (typically) a generated road part to the segment it belongs to
function RoadMath.segmentFromDescendant(instance: Instance?): SegmentInfo?
	local current = instance
	while current and current ~= workspace and current ~= game do
		local info = RoadMath.getSegmentInfo(current)
		if info then
			return info
		end
		current = current.Parent
	end
	return nil
end

function RoadMath.findSegments(root: Instance): { SegmentInfo }
	local segments = {}
	-- Recurse manually so we can prune: segments never contain other segments
	-- (their contents are just the generator and generated geometry), and
	-- BaseParts never contain them either. This keeps rescans cheap even in
	-- places with a lot of generated road geometry.
	local function visit(container: Instance)
		for _, child in container:GetChildren() do
			local info = RoadMath.getSegmentInfo(child)
			if info then
				table.insert(segments, info)
			elseif not child:IsA("BasePart") then
				visit(child)
			end
		end
	end
	visit(root)
	return segments
end

--------------------------------------------------------------------------------
-- Endpoint frames
--------------------------------------------------------------------------------

-- Endpoint frame in the segment's local (pivot) space
function RoadMath.localEndpointFrame(kind: SegmentKind, size: Vector3, width: number, flip: boolean, id: EndpointId): CFrame
	local halfY = size.Y / 2
	local halfZ = size.Z / 2
	if kind == "Bridge" then
		-- Jembatan selalu lurus dan datar (sway = 0, Y = 0, tidak pernah Flip)
		if id == "Blue" then
			return CFrame.lookAlong(Vector3.new(0, 0, -halfZ), -Vector3.zAxis)
		else
			return CFrame.lookAlong(Vector3.new(0, 0, halfZ), Vector3.zAxis)
		end
	elseif kind == "Straight" then
		local sway = math.max((size.X - width) / 2, 0)
		local fs = if flip then -1 else 1
		if id == "Blue" then
			return CFrame.lookAlong(Vector3.new(-fs * sway, -halfY, -halfZ), -Vector3.zAxis)
		else
			return CFrame.lookAlong(Vector3.new(fs * sway, halfY, halfZ), Vector3.zAxis)
		end
	else
		local w = width / 2
		local halfX = size.X / 2
		if id == "Blue" then
			local y = if flip then halfY else -halfY
			return CFrame.lookAlong(Vector3.new(-halfX + w, y, -halfZ), -Vector3.zAxis)
		else
			local y = if flip then -halfY else halfY
			return CFrame.lookAlong(Vector3.new(halfX, y, halfZ - w), Vector3.xAxis)
		end
	end
end

-- An intersection's ends sit at the box bottom: the Z road's ends centred on
-- the ±Z faces, and the (possibly angled) X road's squared ends at halfX
-- along its own direction
local function intersectionEndpointFrame(segment: SegmentInfo, id: EndpointId): CFrame
	local size = segment.Size
	local halfY = size.Y / 2
	if id == "ZPlus" then
		return CFrame.lookAlong(Vector3.new(0, -halfY, size.Z / 2), Vector3.zAxis)
	elseif id == "ZMinus" then
		return CFrame.lookAlong(Vector3.new(0, -halfY, -size.Z / 2), -Vector3.zAxis)
	end
	local angle = segment.Angle or math.pi / 2
	local uX = Vector3.new(math.sin(angle), 0, math.cos(angle))
	local s = if id == "XPlus" then 1 else -1
	local p = uX * (s * size.X / 2)
	return CFrame.lookAlong(Vector3.new(p.X, -halfY, p.Z), uX * s)
end

function RoadMath.getEndpoint(segment: SegmentInfo, id: EndpointId): Endpoint
	local localFrame
	if segment.Kind == "Intersection" then
		localFrame = intersectionEndpointFrame(segment, id)
	else
		localFrame = RoadMath.localEndpointFrame(segment.Kind, segment.Size, segment.Width, segment.Flip, id)
	end
	return {
		Segment = segment,
		Id = id,
		WorldCFrame = segment.Pivot * localFrame,
	}
end

function RoadMath.getEndpoints(segment: SegmentInfo): (Endpoint, Endpoint)
	return RoadMath.getEndpoint(segment, "Blue"), RoadMath.getEndpoint(segment, "Red")
end

-- Jarak terjauh titik sudut jajar genjang pusat persimpangan sepanjang sumbu X (uX)
-- dan sumbu Z (uZ) untuk sudut persimpangan tertentu. Dipakai untuk menjamin kotak
-- persimpangan selalu lebih besar dari jajar genjangnya sehingga kedua jalan tidak
-- pernah saling tabrakan/menyilang saat IntersectionAngle dibuat lancip (mis. 45° / 25°).
function RoadMath.intersectionPinExtents(wZ: number, wX: number, angleDeg: number): (number, number)
	local rad = math.rad(math.clamp(angleDeg, 25, 155))
	local sinA = math.sin(rad)
	local absCosA = math.abs(math.cos(rad))
	local pinX = (wZ * 0.5 + wX * 0.5 * absCosA) / sinA
	local pinZ = (wX * 0.5 + wZ * 0.5 * absCosA) / sinA
	return pinX, pinZ
end

-- Ketebalan aktual (stud) pada sebuah endpoint: mendukung transisi mulus
-- per-ujung (RoadThicknessBlue / RoadThicknessRed) dengan fallback ke RoadThickness.
function RoadMath.thicknessAttributeName(id: EndpointId): string
	return "RoadThickness" .. (if id == "Blue" then "Blue" else "Red")
end

function RoadMath.getEndpointThickness(endpoint: Endpoint): number
	local base = math.clamp(getNumberAttribute(endpoint.Segment.Model, "RoadThickness", 2), 0.2, 120)
	if endpoint.Segment.Kind == "Intersection" or endpoint.Segment.Kind == "Bridge" then
		return base
	end
	local perEnd = getNumberAttribute(endpoint.Segment.Model, RoadMath.thicknessAttributeName(endpoint.Id), 0)
	if perEnd > 0 then
		return math.clamp(perEnd, 0.2, 120)
	end
	return base
end

-- The endpoint ids a segment has
function RoadMath.endpointIds(segment: SegmentInfo): { EndpointId }
	if segment.Kind == "Intersection" then
		local ids: { EndpointId } = { "ZPlus", "ZMinus", "XPlus" }
		if segment.ThroughRoad then
			table.insert(ids, "XMinus")
		end
		return ids
	end
	return { "Blue", "Red" }
end

function RoadMath.allEndpoints(segment: SegmentInfo): { Endpoint }
	local endpoints = {}
	for _, id in RoadMath.endpointIds(segment) do
		table.insert(endpoints, RoadMath.getEndpoint(segment, id))
	end
	return endpoints
end

-- Nama atribut layout per-ujung (LaneCountBlue/Red, LaneWidthBlue/Red, SidewalkWidthBlue/Red)
function RoadMath.layoutAttributeName(
	baseName: "LaneCount" | "LaneWidth" | "SidewalkWidth",
	id: EndpointId
): string
	return baseName .. (if id == "Blue" then "Blue" else "Red")
end

-- Layout aktual (jumlah lajur, lebar per lajur, lebar trotoar, lebar aspal & total) pada sebuah endpoint.
function RoadMath.getEndpointLayout(endpoint: Endpoint): EndpointLayout
	local model = endpoint.Segment.Model
	if endpoint.Segment.Kind == "Intersection" then
		local axis = if endpoint.Id == "XPlus" or endpoint.Id == "XMinus" then "X" else "Z"
		local lanes = math.max(math.round(getNumberAttribute(model, "LaneCount" .. axis, 2)), 1)
		local laneW = math.max(getNumberAttribute(model, "LaneWidth" .. axis, 24), 0.1)
		local swW = math.max(getNumberAttribute(model, "SidewalkWidth", 8), 0)
		local roadW = lanes * laneW
		return {
			LaneCount = lanes,
			LaneWidth = laneW,
			SidewalkWidth = swW,
			MedianWidth = 0,
			ShoulderWidth = 0,
			RoadWidth = roadW,
			TotalWidth = roadW + 2 * swW,
		}
	end
	local baseLanes = math.max(math.round(getNumberAttribute(model, "LaneCount", 2)), 1)
	local baseLaneW = math.max(getNumberAttribute(model, "LaneWidth", 24), 0.1)
	local baseSwW = math.max(getNumberAttribute(model, "SidewalkWidth", 8), 0)
	if endpoint.Segment.Kind == "Bridge" then
		local effMedW, effShW = RoadMath.getHighwayExtraWidth(model, baseLanes)
		local roadW = baseLanes * baseLaneW + effMedW + 2 * effShW
		return {
			LaneCount = baseLanes,
			LaneWidth = baseLaneW,
			SidewalkWidth = baseSwW,
			MedianWidth = effMedW,
			ShoulderWidth = effShW,
			RoadWidth = roadW,
			TotalWidth = roadW + 2 * baseSwW,
		}
	end
	local rawLanesB = getNumberAttribute(model, "LaneCountBlue", 0)
	local rawLanesR = getNumberAttribute(model, "LaneCountRed", 0)
	local lanesB = if rawLanesB >= 1 then math.round(rawLanesB) else baseLanes
	local lanesR = if rawLanesR >= 1 then math.round(rawLanesR) else baseLanes
	local effMedW, effShW = RoadMath.getHighwayExtraWidth(model, math.min(lanesB, lanesR))
	local suffix = if endpoint.Id == "Blue" then "Blue" else "Red"
	local rawLaneW = getNumberAttribute(model, "LaneWidth" .. suffix, 0)
	local rawSwW = getNumberAttribute(model, "SidewalkWidth" .. suffix, -1)
	local lanes = if endpoint.Id == "Blue" then lanesB else lanesR
	local laneW = if rawLaneW > 0 then rawLaneW else baseLaneW
	local swW = if rawSwW >= 0 then rawSwW else baseSwW
	local roadW = lanes * laneW + effMedW + 2 * effShW
	return {
		LaneCount = lanes,
		LaneWidth = laneW,
		SidewalkWidth = swW,
		MedianWidth = effMedW,
		ShoulderWidth = effShW,
		RoadWidth = roadW,
		TotalWidth = roadW + 2 * swW,
	}
end

-- True bila segmen Straight/Curve memiliki perbedaan jumlah lajur, lebar lajur, atau trotoar antar ujungnya.
function RoadMath.hasWidthTaper(segment: SegmentInfo): boolean
	if segment.Kind ~= "Straight" and segment.Kind ~= "Curve" then
		return false
	end
	local blue = RoadMath.getEndpointLayout(RoadMath.getEndpoint(segment, "Blue"))
	local red = RoadMath.getEndpointLayout(RoadMath.getEndpoint(segment, "Red"))
	return blue.LaneCount ~= red.LaneCount
		or math.abs(blue.LaneWidth - red.LaneWidth) > 1e-3
		or math.abs(blue.SidewalkWidth - red.SidewalkWidth) > 1e-3
end

-- The road width at an endpoint (an intersection's X road can be a
-- different width than its Z road, and tapered roads have distinct end widths)
function RoadMath.endpointWidth(endpoint: Endpoint): number
	if endpoint.Id == "XPlus" or endpoint.Id == "XMinus" then
		return endpoint.Segment.WidthX or endpoint.Segment.Width
	elseif endpoint.Id == "Blue" and endpoint.Segment.WidthBlue ~= nil then
		return endpoint.Segment.WidthBlue
	elseif endpoint.Id == "Red" and endpoint.Segment.WidthRed ~= nil then
		return endpoint.Segment.WidthRed
	end
	return endpoint.Segment.Width
end

-- The endpoint frame rotated to the end's *actual* face: the effective Dir
-- yaw applied about the frame's up axis, position unchanged. Used to align
-- handles and hover UX with the face rather than the bounding box.
function RoadMath.actualEndpointFrame(endpoint: Endpoint): CFrame
	local frame = endpoint.WorldCFrame
	if endpoint.Segment.Kind == "Intersection" or endpoint.Segment.Kind == "Bridge" then
		return frame
	end
	local dirName = if endpoint.Id == "Blue" then "AdjustBlueDir" else "AdjustRedDir"
	local dirAngle = math.rad(getNumberAttribute(endpoint.Segment.Model, dirName, 0))
	dirAngle *= RoadMath.flipFactor(endpoint.Segment, "Dir")
	if dirAngle == 0 then
		return frame
	end
	return CFrame.fromAxisAngle(frame.UpVector, dirAngle) * (frame - frame.Position) + frame.Position
end

-- The outward direction of the end's *actual* (Adjust-angle rotated) face, in
-- world space, horizontal component only. Used for placing new segments off an
-- open end so they align with the face rather than the nominal frame.
function RoadMath.actualOutwardDirection(endpoint: Endpoint): Vector3
	local nominalOutward = endpoint.WorldCFrame.LookVector
	if endpoint.Segment.Kind == "Intersection" or endpoint.Segment.Kind == "Bridge" then
		return nominalOutward
	end
	local dirName = if endpoint.Id == "Blue" then "AdjustBlueDir" else "AdjustRedDir"
	local dirAngle = math.rad(getNumberAttribute(endpoint.Segment.Model, dirName, 0))
	dirAngle *= RoadMath.flipFactor(endpoint.Segment, "Dir")
	local up = endpoint.WorldCFrame.UpVector
	return CFrame.fromAxisAngle(up, dirAngle):VectorToWorldSpace(nominalOutward)
end

--------------------------------------------------------------------------------
-- Joints
--------------------------------------------------------------------------------

-- Find the endpoint of another segment which is joined to this one (a "closed"
-- endpoint), or nil if the endpoint is open.
function RoadMath.findJoint(endpoint: Endpoint, segments: { SegmentInfo }): Endpoint?
	local position = endpoint.WorldCFrame.Position
	-- Bandingkan arah wajah aktual (bukan hanya bounding box nominal) agar sambungan
	-- dengan sudut Dir besar (mis. 90°) tetap dikenali sebagai joint tertutup.
	local outward = RoadMath.actualOutwardDirection(endpoint)
	local bestEndpoint: Endpoint? = nil
	local bestDistance = RoadMath.JOINT_TOLERANCE
	for _, segment in segments do
		if segment.Model == endpoint.Segment.Model then
			continue
		end
		for _, id in RoadMath.endpointIds(segment) do
			local other = RoadMath.getEndpoint(segment, id)
			local distance = (other.WorldCFrame.Position - position).Magnitude
			-- Faces must roughly oppose to count as a joint
			if distance <= bestDistance and RoadMath.actualOutwardDirection(other):Dot(outward) < -0.5 then
				bestDistance = distance
				bestEndpoint = other
			end
		end
	end
	return bestEndpoint
end

--------------------------------------------------------------------------------
-- Moving endpoints
--------------------------------------------------------------------------------

-- Solve the new Size / Pivot / Flip for a segment when one of its endpoints is
-- moved to a new world position while its other endpoint stays fixed. The
-- segment's rotation is unchanged. Clamps keep the segment valid, so the moved
-- endpoint may not exactly reach the requested position.
function RoadMath.solveMove(segment: SegmentInfo, movedId: EndpointId, newWorldPosition: Vector3): MoveSolution
	local fixedId: EndpointId = if movedId == "Blue" then "Red" else "Blue"
	local fixedWorld = RoadMath.getEndpoint(segment, fixedId).WorldCFrame.Position
	local rotation = segment.Pivot.Rotation

	-- Delta from the blue endpoint to the red endpoint, in local space
	local rawDelta = rotation:VectorToObjectSpace(newWorldPosition - fixedWorld)
	local delta = if movedId == "Blue" then -rawDelta else rawDelta

	if segment.Kind == "Bridge" then
		-- Jembatan terkunci datar & lurus:
		-- delta.Z mengubah panjang bentang, sedangkan rawDelta.X & rawDelta.Y menggeser
		-- seluruh jembatan secara sejajar/vertikal tanpa pernah membuat dek miring atau bengkok.
		local width = segment.Width
		local newLen = math.max(delta.Z, RoadMath.MIN_BRIDGE_LENGTH)
		local newSize = Vector3.new(width, 0, newLen)
		local shiftX = if math.abs(rawDelta.X) < 1e-4 then 0 else rawDelta.X
		local shiftY = if math.abs(rawDelta.Y) < 1e-4 then 0 else rawDelta.Y
		local shiftedFixed = fixedWorld + rotation:VectorToWorldSpace(Vector3.new(shiftX, shiftY, 0))
		local newLocalFixed = RoadMath.localEndpointFrame("Bridge", newSize, width, false, fixedId)
		local pivotPosition = shiftedFixed - rotation:VectorToWorldSpace(newLocalFixed.Position)
		return {
			Size = newSize,
			Pivot = rotation + pivotPosition,
			Flip = false,
			SwapEnds = false,
		}
	end

	local swapEnds = false
	if segment.Kind == "Straight" and delta.Y < 0 then
		-- Straight roads always climb blue -> red. To pull this end below the
		-- other one, rotate the segment 180 degrees about vertical so the ends
		-- swap roles: the S-bend has 180-degree rotational symmetry, so the
		-- worldly shape (and the sway and Flip values) are preserved, and the
		-- dragged geographic end becomes the (bottom) blue end.
		swapEnds = true
		rotation = rotation * CFrame.Angles(0, math.pi, 0)
		movedId, fixedId = fixedId, movedId
		-- blue->red delta in the rotated frame: X and Z negate twice (once
		-- from reversing the ends, once from the 180 rotation), Y negates once
		delta = Vector3.new(delta.X, -delta.Y, delta.Z)
	end

	local width = segment.Width
	local newSize: Vector3
	local newFlip: boolean
	if segment.Kind == "Straight" then
		-- Bersihkan residu floating-point mikro (< 1e-4) agar jalan lurus/datar tidak
		-- berubah menjadi ratusan WedgePart "Fill" akibat Sway/Y 0.00001 stud.
		local dx = if math.abs(delta.X) < 1e-4 then 0 else delta.X
		local dy = if math.abs(delta.Y) < 1e-4 then 0 else delta.Y
		-- Lateral offset becomes sway (and its side selects Flip)
		newFlip = dx < 0
		newSize = Vector3.new(
			width + math.abs(dx),
			dy,
			math.max(delta.Z, RoadMath.MIN_LENGTH)
		)
	else
		-- The corner's entry/exit are on perpendicular faces; each in-plane
		-- delta axis maps to one size axis. Flip selects which end is the top.
		local dy = if math.abs(delta.Y) < 1e-4 then 0 else delta.Y
		newFlip = dy < 0
		local w = width / 2
		newSize = Vector3.new(
			math.max(delta.X, width - w) + w,
			math.abs(dy),
			math.max(delta.Z, width - w) + w
		)
	end

	-- Position the pivot so that the fixed endpoint stays where it was
	local newLocalFixed = RoadMath.localEndpointFrame(segment.Kind, newSize, width, newFlip, fixedId)
	local pivotPosition = fixedWorld - rotation:VectorToWorldSpace(newLocalFixed.Position)
	return {
		Size = newSize,
		Pivot = rotation + pivotPosition,
		Flip = newFlip,
		SwapEnds = swapEnds,
	}
end

-- Magnet Snap Straight saat menggeser endpoint: menarik posisi ujung terpilih agar
-- tepat jatuh ke garis sumbu lurus (sway = 0) dan/atau datar (delta.Y = 0) ketika
-- berada dalam radius toleransi, sehingga jalan tetap memakai Part kotak mulus.
RoadMath.SNAP_STRAIGHT_LATERAL_TOLERANCE = 1.5
RoadMath.SNAP_STRAIGHT_VERTICAL_TOLERANCE = 0.5

function RoadMath.snapMoveTarget(
	segment: SegmentInfo,
	movedId: EndpointId,
	worldPosition: Vector3,
	lateralTolerance: number?,
	verticalTolerance: number?
): Vector3
	if segment.Kind == "Intersection" or segment.Kind == "Bridge" then
		return worldPosition
	end
	local fixedId: EndpointId = if movedId == "Blue" then "Red" else "Blue"
	local fixedWorld = RoadMath.getEndpoint(segment, fixedId).WorldCFrame.Position
	local rotation = segment.Pivot.Rotation
	local offset = rotation:VectorToObjectSpace(worldPosition - fixedWorld)
	local latTol = lateralTolerance or RoadMath.SNAP_STRAIGHT_LATERAL_TOLERANCE
	local vertTol = verticalTolerance or RoadMath.SNAP_STRAIGHT_VERTICAL_TOLERANCE

	local snappedX = offset.X
	local snappedY = offset.Y
	local snappedZ = offset.Z

	-- Magnet vertikal (datar Y = 0) untuk Straight maupun Curve
	if math.abs(snappedY) <= vertTol then
		snappedY = 0
	end

	-- Magnet garis lurus horizontal khusus Straight
	if segment.Kind == "Straight" then
		local blueEff = RoadMath.getEffectiveAdjustValue(RoadMath.getEndpoint(segment, "Blue"), "Dir")
		local redEff = RoadMath.getEffectiveAdjustValue(RoadMath.getEndpoint(segment, "Red"), "Dir")
		if math.abs(blueEff - redEff) < 0.05 and math.abs(blueEff) <= 45 and math.abs(blueEff) > 0.01 then
			-- Jalan lurus diagonal dengan kedua ujung sejajar: proyeksikan ke garis arah aktual
			local rad = math.rad(blueEff)
			local dirX, dirZ = math.sin(rad), math.cos(rad)
			local perp = snappedX * dirZ - snappedZ * dirX
			if math.abs(perp) <= latTol then
				local along = snappedX * dirX + snappedZ * dirZ
				snappedX = dirX * along
				snappedZ = dirZ * along
			end
		elseif math.abs(snappedX) <= latTol then
			snappedX = 0
		end
	end

	return fixedWorld + rotation:VectorToWorldSpace(Vector3.new(snappedX, snappedY, snappedZ))
end

-- The attribute updates accompanying a SwapEnds solution: the blue and red
-- adjust values trade places, following their geographic ends. Dir carries
-- over unchanged (yaw angles are frame independent for upright models);
-- grade and bank negate because the travel direction through each geographic
-- end reverses, preserving each face's actual world geometry.
function RoadMath.swappedAdjustValues(get: (name: string) -> number?): { [string]: number }
	local function numOr(v: number?, fallback: number): number
		return if typeof(v) == "number" then v else fallback
	end
	return {
		AdjustBlueDir = numOr(get("AdjustRedDir"), 0),
		AdjustBlueGrade = -numOr(get("AdjustRedGrade"), 0),
		AdjustBlueBank = -numOr(get("AdjustRedBank"), 0),
		AdjustRedDir = numOr(get("AdjustBlueDir"), 0),
		AdjustRedGrade = -numOr(get("AdjustBlueGrade"), 0),
		AdjustRedBank = -numOr(get("AdjustBlueBank"), 0),
		RoadThicknessBlue = numOr(get("RoadThicknessRed"), 0),
		RoadThicknessRed = numOr(get("RoadThicknessBlue"), 0),
		LaneCountBlue = numOr(get("LaneCountRed"), 0),
		LaneCountRed = numOr(get("LaneCountBlue"), 0),
		LaneWidthBlue = numOr(get("LaneWidthRed"), 0),
		LaneWidthRed = numOr(get("LaneWidthBlue"), 0),
		SidewalkWidthBlue = numOr(get("SidewalkWidthRed"), -1),
		SidewalkWidthRed = numOr(get("SidewalkWidthBlue"), -1),
	}
end

--------------------------------------------------------------------------------
-- Adjust angle mapping
--------------------------------------------------------------------------------

export type AdjustAxis = "Dir" | "Grade" | "Bank"

RoadMath.MAX_GRADE_DEGREES = 80
RoadMath.MAX_BANK_DEGREES = 85

local function tidyAngle(degrees: number): number
	local rounded = math.round(degrees * 1000) / 1000
	if rounded == 0 then
		return 0 -- hindari -0 saat ditampilkan di UI
	end
	return rounded
end

-- Bungkus sudut Direction ke rentang (-180, 180] agar tidak menumpuk menjadi 450°, 810°, dst.
function RoadMath.normalizeDir(degrees: number): number
	local wrapped = ((degrees + 180) % 360) - 180
	if wrapped <= -180 then
		wrapped = 180
	end
	return tidyAngle(wrapped)
end

-- Batasi Grade agar tan(grade) di generator tidak pernah meledak ke tak hingga di ±90°.
function RoadMath.clampGrade(degrees: number): number
	return tidyAngle(math.clamp(degrees, -RoadMath.MAX_GRADE_DEGREES, RoadMath.MAX_GRADE_DEGREES))
end

-- Batasi Bank di bawah ±90° agar normal permukaan jalan tidak terbalik saat ekstrusi.
function RoadMath.clampBank(degrees: number): number
	return tidyAngle(math.clamp(degrees, -RoadMath.MAX_BANK_DEGREES, RoadMath.MAX_BANK_DEGREES))
end

function RoadMath.normalizeAdjustValue(axis: AdjustAxis, degrees: number): number
	if axis == "Dir" then
		return RoadMath.normalizeDir(degrees)
	elseif axis == "Grade" then
		return RoadMath.clampGrade(degrees)
	else
		return RoadMath.clampBank(degrees)
	end
end

function RoadMath.adjustAttributeName(id: EndpointId, axis: AdjustAxis): string
	return "Adjust" .. (if id == "Blue" then "Blue" else "Red") .. axis
end

function RoadMath.getAdjustValue(endpoint: Endpoint, axis: AdjustAxis): number
	return getNumberAttribute(endpoint.Segment.Model, RoadMath.adjustAttributeName(endpoint.Id, axis), 0)
end

-- Nilai Adjust efektif dalam kerangka luar (world/gizmo) di endpoint tersebut:
-- selalu konsisten dengan arah cincin rotasi dan invarian terhadap Flip / SwapEnds.
function RoadMath.getEffectiveAdjustValue(endpoint: Endpoint, axis: AdjustAxis): number
	if endpoint.Segment.Kind == "Intersection" or endpoint.Segment.Kind == "Bridge" then
		return 0
	end
	local sign = RoadMath.adjustDeltaSign(endpoint, endpoint, axis)
	return RoadMath.normalizeAdjustValue(axis, sign * RoadMath.getAdjustValue(endpoint, axis))
end

--[[
	Sign mapping for rotating a joint. The rotation gesture is measured at the
	*selected* endpoint's frame:
	- Dir: right-handed angle about the up axis
	- Grade: right-handed angle about the lateral (right) axis, so positive
	  tips the selected end's outward direction upward
	- Bank: right-handed angle about the selected end's outward axis

	For each end attached to the joint, the attribute delta is sign * angle:
	- Dir: +1 for every end (attribute yaw convention matches CFrame yaw for
	  upright models, and all mated faces rotate together about up)
	- Grade/Bank: colorSign * facingSign, where colorSign is +1 for Red and
	  -1 for Blue (Red's travel direction is outward, Blue's is inward), and
	  facingSign is +1 when the end faces the same way as the selected end
	  (i.e. it IS the selected end) and -1 for the mated partner.
]]
--[[
	How a segment's Flip attribute changes the *world* meaning of each Adjust
	attribute (mirroring the corresponding generator math):
	- Curve grades are multiplied by the climb sign, which Flip negates.
	- Straight Flip mirrors the path horizontally, negating the effective yaw
	  of the Dir attributes.
	- Banks (and the remaining combinations) are unaffected.
]]
function RoadMath.flipFactor(segment: SegmentInfo, axis: AdjustAxis): number
	if not segment.Flip then
		return 1
	end
	if axis == "Grade" and segment.Kind == "Curve" then
		return -1
	end
	if axis == "Dir" and segment.Kind == "Straight" then
		return -1
	end
	return 1
end

function RoadMath.adjustDeltaSign(selected: Endpoint, target: Endpoint, axis: AdjustAxis): number
	local flipFactor = RoadMath.flipFactor(target.Segment, axis)
	if axis == "Dir" then
		return flipFactor
	end
	local colorSign = if target.Id == "Red" then 1 else -1
	local facing = RoadMath.actualOutwardDirection(target):Dot(RoadMath.actualOutwardDirection(selected))
	local facingSign = if facing >= 0 then 1 else -1
	return colorSign * facingSign * flipFactor
end

-- The frame new segments are placed against. Normally the endpoint's
-- nominal frame, but:
-- 1. An intersection's angled X exits square their outward direction to the
--    intersection's own box axis (matchingAdjust takes up the skew).
-- 2. A road end whose effective Dir exceeds ±45° steps its placement frame by
--    90° increments so the new segment stays grid-aligned while keeping its
--    residual Dir within [-45°, 45°] (mencegah Straight baru terjepit di Size.Z=8
--    atau Curve baru mengalami singularitas denom=0 saat Dir=90°).
function RoadMath.placementFrame(endpoint: Endpoint): CFrame
	if endpoint.Segment.Kind == "Intersection" and (endpoint.Id == "XPlus" or endpoint.Id == "XMinus") then
		local s = if endpoint.Id == "XPlus" then 1 else -1
		local outward = endpoint.Segment.Pivot:VectorToWorldSpace(Vector3.new(s, 0, 0))
		return CFrame.lookAlong(endpoint.WorldCFrame.Position, outward)
	end
	if endpoint.Segment.Kind == "Bridge" then
		return endpoint.WorldCFrame
	end
	if endpoint.Segment.Kind ~= "Intersection" then
		local effectiveDir = RoadMath.normalizeDir(
			RoadMath.flipFactor(endpoint.Segment, "Dir") * RoadMath.getAdjustValue(endpoint, "Dir")
		)
		if math.abs(effectiveDir) > 45 then
			local stepYaw = math.rad(math.round(effectiveDir / 90) * 90)
			local frame = endpoint.WorldCFrame
			return CFrame.fromAxisAngle(frame.UpVector, stepYaw) * (frame - frame.Position) + frame.Position
		end
	end
	return endpoint.WorldCFrame
end

-- The Adjust values a newly added segment's joining end must have to mate
-- flush with the given open end. The new model is placed aligned with the
-- open end's placement frame, so the joining end takes the residual yaw
-- between that placement frame and the open end's actual face.
function RoadMath.matchingAdjust(openEnd: Endpoint, newEndId: EndpointId): { Dir: number, Grade: number, Bank: number }
	if openEnd.Segment.Kind == "Bridge" then
		return { Dir = 0, Grade = 0, Bank = 0 }
	end
	if openEnd.Segment.Kind == "Intersection" then
		-- Flat exits: no grade/bank. Dir takes up the yaw between the
		-- box-aligned placement frame and the actual exit direction (zero
		-- for the Z exits, the skew for angled X exits).
		local n = RoadMath.placementFrame(openEnd).LookVector
		local d = openEnd.WorldCFrame.LookVector
		local yaw = math.deg(math.atan2(n:Cross(d).Y, n:Dot(d)))
		return { Dir = RoadMath.normalizeDir(math.round(yaw * 100) / 100), Grade = 0, Bank = 0 }
	end
	local openColorSign = if openEnd.Id == "Red" then 1 else -1
	local newColorSign = if newEndId == "Red" then 1 else -1
	local k = -openColorSign * newColorSign
	-- Konversi Dir ke yaw dunia efektif lalu kurangi langkah rotasi 90° yang sudah
	-- diserap oleh placementFrame sehingga sambungan tetap rapat tanpa Dir ekstrem.
	local effectiveDir = RoadMath.normalizeDir(
		RoadMath.flipFactor(openEnd.Segment, "Dir") * RoadMath.getAdjustValue(openEnd, "Dir")
	)
	local stepDeg = if math.abs(effectiveDir) > 45 then math.round(effectiveDir / 90) * 90 else 0
	return {
		Dir = RoadMath.normalizeDir(effectiveDir - stepDeg),
		Grade = RoadMath.clampGrade(k * RoadMath.flipFactor(openEnd.Segment, "Grade") * RoadMath.getAdjustValue(openEnd, "Grade")),
		Bank = RoadMath.clampBank(k * RoadMath.getAdjustValue(openEnd, "Bank")),
	}
end

--------------------------------------------------------------------------------
-- New segment placement
--------------------------------------------------------------------------------

export type TurnDirection = "Left" | "Straight" | "Right" | "Intersection" | "Bridge"

-- Plan-view angle of a direction vector, matching the clockwise-positive
-- convention: angle(v) increases when v is rotated by CFrame.Angles(0, a, 0)
-- with positive a.
local function yawAngleOf(direction: Vector3): number
	return math.atan2(direction.X, direction.Z)
end

--[[
	Compute the placement for a new segment extending the given open end.
	Returns the segment kind, which end of the new segment joins the open end,
	the new segment's pivot CFrame, and its size.

	- Straight extends with a StraightRoad joined at its Blue end.
	- Right turns join a CurveRoad at its Blue (entry) end: entering the curve
	  and exiting +X is a right turn.
	- Left turns join a CurveRoad at its Red (exit) end, traversed backwards.
]]
function RoadMath.placeNewSegment(
	openEnd: Endpoint,
	turn: TurnDirection,
	width: number,
	sizeOverride: Vector3?
): (SegmentKind, EndpointId, CFrame, Vector3)
	local kind: SegmentKind = if turn == "Bridge"
		then "Bridge"
		elseif turn == "Straight" then "Straight"
		else "Curve"
	local joinId: EndpointId = if turn == "Left" then "Red" else "Blue"

	local size = sizeOverride
	if not size then
		if kind == "Bridge" then
			size = Vector3.new(width, 0, math.max(3 * width, 96))
		elseif kind == "Straight" then
			size = Vector3.new(width, 0, math.max(2 * width, RoadMath.MIN_LENGTH))
		else
			size = Vector3.new(2 * width, 0, 2 * width)
		end
	end
	assert(size)

	-- Yaw the new model so its joining end's nominal outward direction opposes
	-- the open end's PLACEMENT frame (untuk Bridge, ikuti arah wajah aktual datar
	-- agar jembatan langsung lurus keluar tanpa membutuhkan AdjustDir).
	local placement = RoadMath.placementFrame(openEnd)
	local outward = if kind == "Bridge" then RoadMath.actualOutwardDirection(openEnd) else placement.LookVector
	outward = Vector3.new(outward.X, 0, outward.Z)
	if outward.Magnitude < 1e-4 then
		outward = Vector3.zAxis
	else
		outward = outward.Unit
	end
	local joinLocal = RoadMath.localEndpointFrame(kind, size, width, false, joinId)
	local targetYaw = yawAngleOf(-outward)
	local nominalYaw = yawAngleOf(joinLocal.LookVector)
	local rotation = CFrame.Angles(0, targetYaw - nominalYaw, 0)

	local pivotPosition = placement.Position - rotation:VectorToWorldSpace(joinLocal.Position)
	return kind, joinId, rotation + pivotPosition, size
end

--------------------------------------------------------------------------------
-- Lane layout changes
--------------------------------------------------------------------------------

--[[
	Compensate the bounds (and pivot) for a road width change so that BOTH
	endpoint positions stay exactly where they are (keeping any joints sealed).

	Straight: endpoints sit at (±sway, ·, ±Z/2) with sway = (X - width)/2, so
	growing X by the width delta keeps sway (and both endpoints) unchanged.

	Curve: blue sits at (-X/2 + w/2, ·, -Z/2) and red at (X/2, ·, Z/2 - w/2)
	in pivot space. Solving both fixed under a delta d gives X' = X + d/2,
	Z' = Z + d/2, with the pivot (box centre) shifted by (-d/4, 0, d/4).
]]
function RoadMath.solveWidthChange(segment: SegmentInfo, newWidth: number): { Size: Vector3, Pivot: CFrame }
	local delta = newWidth - segment.Width
	local size = segment.Size
	if segment.Kind == "Bridge" then
		return {
			Size = Vector3.new(newWidth, 0, size.Z),
			Pivot = segment.Pivot,
		}
	elseif segment.Kind == "Straight" then
		return {
			Size = Vector3.new(math.max(size.X + delta, newWidth), size.Y, size.Z),
			Pivot = segment.Pivot,
		}
	else
		return {
			Size = Vector3.new(size.X + delta / 2, size.Y, size.Z + delta / 2),
			Pivot = segment.Pivot * CFrame.new(-delta / 4, 0, delta / 4),
		}
	end
end

-- Hitung posisi Z lokal yang simetris untuk setiap tiang pilar di sepanjang bentang jembatan.
-- Formula ini identik dengan computePillarLocalZs di BridgeRoadGenerator.lua agar raycast
-- dunia dari tombol "Snap Pillars to Ground" cocok 1-ke-1 dengan posisi pilar aktual.
function RoadMath.bridgePillarLocalZs(length: number, spacing: number): { number }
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
	local zs: { number } = {}
	local spanStart = -usable * 0.5
	local step = usable / (count - 1)
	for i = 0, count - 1 do
		table.insert(zs, spanStart + step * i)
	end
	return zs
end

return RoadMath
