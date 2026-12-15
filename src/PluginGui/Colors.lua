--!strict
-- Palet warna Obsidian Studio untuk plugin Roader: gelap elegan, kontras nyaman di mata, tanpa stroke nyetrik.
local Colors = {}

-- Permukaan (Surface Hierarchy)
Colors.SURFACE_BG = Color3.fromRGB(22, 24, 29)
Colors.SURFACE_HEADER = Color3.fromRGB(28, 31, 38)
Colors.SURFACE_CARD = Color3.fromRGB(30, 34, 42)
Colors.SURFACE_CARD_HOVER = Color3.fromRGB(37, 42, 52)
Colors.SURFACE_WELL = Color3.fromRGB(18, 20, 25)
Colors.SURFACE_BUTTON = Color3.fromRGB(43, 50, 64)
Colors.SURFACE_BUTTON_HOVER = Color3.fromRGB(54, 63, 80)

-- Garis / Border Halus (Menyatu dengan background)
Colors.BORDER_WINDOW = Color3.fromRGB(50, 56, 70)
Colors.BORDER_SUBTLE = Color3.fromRGB(44, 49, 61)
Colors.BORDER_INPUT = Color3.fromRGB(52, 59, 74)
Colors.BORDER_HOVER = Color3.fromRGB(74, 86, 110)
Colors.DIVIDER = Color3.fromRGB(40, 45, 56)

-- Tipografi
Colors.TEXT_PRIMARY = Color3.fromRGB(236, 239, 245)
Colors.TEXT_SECONDARY = Color3.fromRGB(184, 193, 209)
Colors.TEXT_MUTED = Color3.fromRGB(126, 137, 158)

-- Aksen Semantik (Tenang & Profesional)
Colors.ACCENT_BLUE = Color3.fromRGB(59, 120, 231)
Colors.ACCENT_BLUE_HOVER = Color3.fromRGB(76, 136, 242)
Colors.ACCENT_GREEN = Color3.fromRGB(38, 134, 96)
Colors.ACCENT_GREEN_HOVER = Color3.fromRGB(48, 154, 112)
Colors.ACCENT_AMBER = Color3.fromRGB(217, 155, 56)
Colors.DANGER_BG = Color3.fromRGB(56, 28, 33)
Colors.DANGER_BG_HOVER = Color3.fromRGB(76, 35, 42)
Colors.DANGER_BORDER = Color3.fromRGB(118, 48, 58)
Colors.DANGER_TEXT = Color3.fromRGB(242, 136, 144)

-- Alias kompatibilitas untuk komponen lama
Colors.BLACK = Colors.SURFACE_BG
Colors.GREY = Colors.SURFACE_WELL
Colors.DISABLED_GREY = Color3.fromRGB(68, 74, 88)
Colors.WHITE = Colors.TEXT_PRIMARY
Colors.OFFWHITE = Colors.TEXT_MUTED
Colors.DARK_RED = Colors.DANGER_BG
Colors.ACTION_BLUE = Colors.ACCENT_BLUE
Colors.WARNING_YELLOW = Colors.ACCENT_AMBER

return Colors
