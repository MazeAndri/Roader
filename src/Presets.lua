--!strict
--[[
	Appearance presets for newly added road segments in Roader.
	Dimulai dengan 1 template dasar (Pebble Path) sesuai arahan; mudah ditambah preset baru nanti.
]]

export type Preset = {
	Key: string,
	Name: string,
	Image: string,
	ImageTint: Color3?,
	PlaceholderColor: Color3,
	Attributes: { [string]: any },
}

local List: { Preset } = {
	{
		Key = "Pebble",
		Name = "Pebble Path",
		Image = "rbxassetid://119185543748250",
		PlaceholderColor = Color3.fromRGB(140, 140, 136),
		Attributes = {
			LaneWidth = 16,
			LaneCount = 1,
			RoadThickness = 2,
			SidewalkWidth = 0,
			SidewalkHeight = 0.6,
			SidewalkSide = "Both",
			Guardrail = "None",
			AutoProps = "None",
			PropSpacing = 40,
			TextureLaneMarkings = false,
			HaveLaneMarkings = false,
			-- 3 zona marka independen (Center, Side, Edge)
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
			-- Kanstin / Curb trotoar
			CurbStyle = "Off",
			CurbColor1 = Color3.fromRGB(236, 236, 236),
			CurbColor2 = Color3.fromRGB(34, 36, 42),
			CurbMaterial = Enum.Material.Concrete,
			CurbWidth = 0.9,
			CurbStripeLength = 4,
			-- Trotoar Marker & Nat Beton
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
			-- Permukaan jalan & trotoar
			RoadMaterial = Enum.Material.Pebble,
			SidewalkMaterial = Enum.Material.Concrete,
			RoadColor = Color3.fromRGB(140, 140, 136),
			SidewalkColor = Color3.fromRGB(130, 128, 124),
			CenterlineColor = Color3.fromRGB(244, 205, 47),
			LaneMarkingColor = Color3.fromRGB(220, 220, 218),
		},
	},
}

local ByKey: { [string]: Preset } = {}
for _, preset in List do
	ByKey[preset.Key] = preset
end

return {
	List = List,
	ByKey = ByKey,
}
