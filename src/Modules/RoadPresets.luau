--!strict
-- RoadPresets.luau
-- Daftar template dasar jalan untuk plugin Roader.
-- v1 dimulai dari 1 template inti (Pebble Path) sesuai arahan, namun modular agar mudah ditambah preset baru nanti.

export type RoadPreset = {
	Id: string,
	DisplayName: string,
	Description: string,
	PreviewColor: Color3,
	AccentColor: Color3,
	RoadMaterial: Enum.Material,
	RoadColor: Color3,
	SidePathMaterial: Enum.Material,
	SidePathColor: Color3,
	CurbColor: Color3,
	MarkingColor: Color3,
	CenterMarkingColor: Color3,
	DefaultAttributes: {
		Lanes: number,
		LaneWidth: number,
		RoadThickness: number,
		SidePathWidth: number,
		SidePathHeight: number,
		SidePathSide: string,
		LaneMarkings: string,
		Guardrail: string,
		AutoProps: string,
		PropSpacing: number,
	},
}

local RoadPresets = {}

-- Urutan tampil di panel UI (mulai 1 preset dasar: Pebble Path)
RoadPresets.Order = {
	"PebblePath",
}

RoadPresets.ById = {
	PebblePath = {
		Id = "PebblePath",
		DisplayName = "Pebble Path",
		Description = "Natural stone pebble pathway with solid downward thickness and optional raised side paths.",
		PreviewColor = Color3.fromRGB(168, 166, 162),
		AccentColor = Color3.fromRGB(122, 128, 138),
		RoadMaterial = Enum.Material.Pebble,
		RoadColor = Color3.fromRGB(166, 164, 160),
		SidePathMaterial = Enum.Material.Concrete,
		SidePathColor = Color3.fromRGB(134, 132, 128),
		CurbColor = Color3.fromRGB(115, 114, 110),
		MarkingColor = Color3.fromRGB(236, 236, 232),
		CenterMarkingColor = Color3.fromRGB(228, 188, 68),
		DefaultAttributes = {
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
		},
	},
} :: { [string]: RoadPreset }

function RoadPresets.Get(presetId: string?): RoadPreset
	if presetId and RoadPresets.ById[presetId] then
		return RoadPresets.ById[presetId]
	end
	return RoadPresets.ById.PebblePath
end

return RoadPresets
