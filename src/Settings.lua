local InitialPosition = Vector2.new(24, 24)
local kSettingsKey = "roaderState"

local PluginGuiTypes = require("./PluginGui/Types")

export type RoadHelperSettings = PluginGuiTypes.PluginGuiSettings & {
	AlignToWorld: boolean,
	SnapStraight: boolean,
	SelectedPreset: string,
	-- Konfigurasi Carve Terrain (Open Cut / Tunnel)
	CarveMode: "Open" | "Tunnel",
	CarveSlope: number,
	CarveSideMargin: number,
	TunnelHeight: number,
	TunnelSideMargin: number,
	TunnelArch: boolean,
	-- Konfigurasi Fill Support Below
	FillDepth: number,
	FillSlope: number,
	FillOnVoid: boolean,
}

local function loadSettings(plugin: Plugin): RoadHelperSettings
	local raw = plugin:GetSetting(kSettingsKey) or {}
	local carveMode: "Open" | "Tunnel" = if raw.CarveMode == "Tunnel" then "Tunnel" else "Open"
	return {
		WindowPosition = Vector2.new(
			raw.WindowPositionX or InitialPosition.X,
			raw.WindowPositionY or InitialPosition.Y
		),
		WindowAnchor = Vector2.new(
			raw.WindowAnchorX or 0,
			raw.WindowAnchorY or 0
		),
		WindowHeightDelta = if raw.WindowHeightDelta ~= nil then raw.WindowHeightDelta else 0,
		HaveHelp = if raw.HaveHelp ~= nil then raw.HaveHelp else true,
		DoneTutorial = if raw.DoneTutorial ~= nil then raw.DoneTutorial else false,
		AlignToWorld = if raw.AlignToWorld ~= nil then raw.AlignToWorld else true,
		SnapStraight = if raw.SnapStraight ~= nil then raw.SnapStraight else true,
		SelectedPreset = if raw.SelectedPreset ~= nil then raw.SelectedPreset else "Pebble",
		CarveMode = carveMode,
		CarveSlope = if type(raw.CarveSlope) == "number" then math.clamp(raw.CarveSlope, 15, 85) else 45,
		CarveSideMargin = if type(raw.CarveSideMargin) == "number" then math.clamp(raw.CarveSideMargin, 0, 24) else 2,
		TunnelHeight = if type(raw.TunnelHeight) == "number" then math.clamp(raw.TunnelHeight, 8, 80) else 24,
		TunnelSideMargin = if type(raw.TunnelSideMargin) == "number" then math.clamp(raw.TunnelSideMargin, 0, 24) else 4,
		TunnelArch = if raw.TunnelArch ~= nil then raw.TunnelArch else true,
		FillDepth = if type(raw.FillDepth) == "number" then math.clamp(raw.FillDepth, 4, 160) else 20,
		FillSlope = if type(raw.FillSlope) == "number" then math.clamp(raw.FillSlope, 15, 85) else 45,
		FillOnVoid = if raw.FillOnVoid ~= nil then raw.FillOnVoid else false,
	}
end

local function saveSettings(plugin: Plugin, settings: RoadHelperSettings)
	plugin:SetSetting(kSettingsKey, {
		WindowPositionX = settings.WindowPosition.X,
		WindowPositionY = settings.WindowPosition.Y,
		WindowAnchorX = settings.WindowAnchor.X,
		WindowAnchorY = settings.WindowAnchor.Y,
		WindowHeightDelta = settings.WindowHeightDelta,
		HaveHelp = settings.HaveHelp,
		DoneTutorial = settings.DoneTutorial,
		AlignToWorld = settings.AlignToWorld,
		SnapStraight = settings.SnapStraight,
		SelectedPreset = settings.SelectedPreset,
		CarveMode = settings.CarveMode,
		CarveSlope = settings.CarveSlope,
		CarveSideMargin = settings.CarveSideMargin,
		TunnelHeight = settings.TunnelHeight,
		TunnelSideMargin = settings.TunnelSideMargin,
		TunnelArch = settings.TunnelArch,
		FillDepth = settings.FillDepth,
		FillSlope = settings.FillSlope,
		FillOnVoid = settings.FillOnVoid,
	})
end

return {
	Load = loadSettings,
	Save = saveSettings,
}
