-- Os 10 temas visuais (docs/equipe1-pista.md, seção 3.3). Cada mapa escolhe um e pode
-- sobrescrever campos. `kill.kind = "Void"` não cria peça Kill: só vale a altura KillY.

local roblox = require("@lune/roblox")
local Color3 = roblox.Color3
local Enum = roblox.Enum

local function hex(value: string): any
	return Color3.fromHex(value)
end

local themes = {}

themes.Pier = {
	track = hex("#C9A26B"),
	trackAlt = hex("#A97F4F"),
	edge = hex("#7A5A36"),
	checkpoint = hex("#F2C94C"),
	finish = hex("#4CAF50"),
	start = hex("#F2C94C"),
	hazard = hex("#D9382B"),
	accent = hex("#FF8C42"),
	decor = hex("#8A6A45"),
	trackMaterial = Enum.Material.WoodPlanks,
	decorMaterial = Enum.Material.Wood,
	kill = {
		kind = "Water",
		color = hex("#2FB5B5"),
		material = Enum.Material.Glass,
		transparency = 0.25,
		top = -8,
	},
	lighting = {
		ClockTime = 13,
		Brightness = 3,
		Ambient = hex("#8FA3A8"),
		OutdoorAmbient = hex("#9DB8BC"),
		ColorShift_Top = hex("#FFF4D6"),
	},
	atmosphere = { Density = 0.25, Offset = 0, Color = hex("#C8E6EA"), Decay = hex("#E3F3F5"), Glare = 0, Haze = 1 },
}

themes.Factory = {
	track = hex("#6E7479"),
	trackAlt = hex("#53595E"),
	edge = hex("#F2C300"),
	checkpoint = hex("#F2C300"),
	finish = hex("#4CAF50"),
	start = hex("#F2C300"),
	hazard = hex("#D9382B"),
	accent = hex("#FF9F1C"),
	decor = hex("#3C4044"),
	trackMaterial = Enum.Material.DiamondPlate,
	decorMaterial = Enum.Material.Metal,
	kill = { kind = "Goo", color = hex("#1B1B1F"), material = Enum.Material.Glass, transparency = 0.1, top = -8 },
	lighting = {
		ClockTime = 17,
		Brightness = 2,
		Ambient = hex("#7A5A3C"),
		OutdoorAmbient = hex("#6B5240"),
		ColorShift_Top = hex("#FFB066"),
	},
	atmosphere = { Density = 0.35, Offset = 0, Color = hex("#8A6A4A"), Decay = hex("#5C4632"), Glare = 0, Haze = 2 },
}

themes.Volcano = {
	track = hex("#3B3636"),
	trackAlt = hex("#2A2626"),
	edge = hex("#FF5A1F"),
	checkpoint = hex("#FFB02E"),
	finish = hex("#4CAF50"),
	start = hex("#FFB02E"),
	hazard = hex("#FF3B1F"),
	accent = hex("#FF6A2B"),
	decor = hex("#221E1E"),
	trackMaterial = Enum.Material.Basalt,
	decorMaterial = Enum.Material.Slate,
	kill = { kind = "Lava", color = hex("#FF4A12"), material = Enum.Material.Neon, transparency = 0, top = -8 },
	lighting = {
		ClockTime = 17.5,
		Brightness = 2,
		Ambient = hex("#6B2E22"),
		OutdoorAmbient = hex("#7A3626"),
		ColorShift_Top = hex("#FF7A3D"),
	},
	atmosphere = { Density = 0.4, Offset = 0.1, Color = hex("#C0452B"), Decay = hex("#7A1F12"), Glare = 0.3, Haze = 2.5 },
}

themes.Glacier = {
	track = hex("#BFE3F5"),
	trackAlt = hex("#8EC9E8"),
	edge = hex("#FFFFFF"),
	checkpoint = hex("#FFD166"),
	finish = hex("#4CAF50"),
	start = hex("#FFD166"),
	hazard = hex("#2E6FD1"),
	accent = hex("#9FDFF7"),
	decor = hex("#DDEFF7"),
	trackMaterial = Enum.Material.Ice,
	decorMaterial = Enum.Material.Snow,
	kill = { kind = "Water", color = hex("#1F6F9C"), material = Enum.Material.Glass, transparency = 0.2, top = -8 },
	lighting = {
		ClockTime = 11,
		Brightness = 2.5,
		Ambient = hex("#A6B8C4"),
		OutdoorAmbient = hex("#B5C8D4"),
		ColorShift_Top = hex("#E6F4FF"),
	},
	atmosphere = { Density = 0.5, Offset = 0, Color = hex("#E8F2F7"), Decay = hex("#CFE3EE"), Glare = 0, Haze = 3 },
}

themes.Temple = {
	track = hex("#7C8566"),
	trackAlt = hex("#5E6650"),
	edge = hex("#C9A227"),
	checkpoint = hex("#C9A227"),
	finish = hex("#4CAF50"),
	start = hex("#C9A227"),
	hazard = hex("#A33B20"),
	accent = hex("#D9B84A"),
	decor = hex("#4A5340"),
	trackMaterial = Enum.Material.Cobblestone,
	decorMaterial = Enum.Material.Slate,
	kill = { kind = "Goo", color = hex("#3E5A2A"), material = Enum.Material.Glass, transparency = 0.15, top = -8 },
	lighting = {
		ClockTime = 15,
		Brightness = 2,
		Ambient = hex("#566B4A"),
		OutdoorAmbient = hex("#60765A"),
		ColorShift_Top = hex("#D9F0B8"),
	},
	atmosphere = { Density = 0.4, Offset = 0, Color = hex("#9DBE98"), Decay = hex("#5F7F5A"), Glare = 0, Haze = 2 },
}

themes.Sky = {
	track = hex("#F4F1FA"),
	trackAlt = hex("#CFE8F6"),
	edge = hex("#FFC8DD"),
	checkpoint = hex("#FFE082"),
	finish = hex("#8BD99A"),
	start = hex("#FFE082"),
	hazard = hex("#FF8FA3"),
	accent = hex("#B8A1F0"),
	decor = hex("#FFFFFF"),
	trackMaterial = Enum.Material.SmoothPlastic,
	decorMaterial = Enum.Material.Marble,
	kill = { kind = "Void", color = hex("#FFFFFF"), material = Enum.Material.SmoothPlastic, transparency = 1, top = -8 },
	lighting = {
		ClockTime = 12,
		Brightness = 3.5,
		Ambient = hex("#B8C4E0"),
		OutdoorAmbient = hex("#C4D0EA"),
		ColorShift_Top = hex("#FFFFFF"),
	},
	atmosphere = { Density = 0.2, Offset = 0, Color = hex("#DCE8FA"), Decay = hex("#F4E6FA"), Glare = 0, Haze = 0.5 },
}

themes.Carnival = {
	track = hex("#F2F2F2"),
	trackAlt = hex("#D62839"),
	edge = hex("#D62839"),
	checkpoint = hex("#FFD23F"),
	finish = hex("#3DDC97"),
	start = hex("#FFD23F"),
	hazard = hex("#FF2E88"),
	accent = hex("#00E5FF"),
	decor = hex("#8E2DE2"),
	trackMaterial = Enum.Material.Plastic,
	decorMaterial = Enum.Material.Neon,
	kill = { kind = "Water", color = hex("#B517E6"), material = Enum.Material.Glass, transparency = 0.2, top = -8 },
	lighting = {
		ClockTime = 0,
		Brightness = 1.5,
		Ambient = hex("#46285F"),
		OutdoorAmbient = hex("#3A2A55"),
		ColorShift_Top = hex("#FF6AD5"),
	},
	atmosphere = { Density = 0.3, Offset = 0, Color = hex("#4B2A6B"), Decay = hex("#241438"), Glare = 0, Haze = 1.5 },
}

themes.Station = {
	track = hex("#E4E8EC"),
	trackAlt = hex("#B7C0C8"),
	edge = hex("#00E5FF"),
	checkpoint = hex("#00E5FF"),
	finish = hex("#3DDC97"),
	start = hex("#00E5FF"),
	hazard = hex("#FF2E5F"),
	accent = hex("#18FFFF"),
	decor = hex("#9AA5AE"),
	trackMaterial = Enum.Material.Metal,
	decorMaterial = Enum.Material.SmoothPlastic,
	kill = { kind = "Void", color = hex("#000000"), material = Enum.Material.SmoothPlastic, transparency = 1, top = -8 },
	lighting = {
		ClockTime = 0,
		Brightness = 1,
		Ambient = hex("#1B2A38"),
		OutdoorAmbient = hex("#16222E"),
		ColorShift_Top = hex("#7FEFFF"),
	},
	atmosphere = { Density = 0.15, Offset = 0, Color = hex("#0B1520"), Decay = hex("#05080C"), Glare = 0, Haze = 0.5 },
}

themes.Castle = {
	track = hex("#8D8F94"),
	trackAlt = hex("#6B6D72"),
	edge = hex("#6A3FA0"),
	checkpoint = hex("#B88CF0"),
	finish = hex("#4CAF50"),
	start = hex("#B88CF0"),
	hazard = hex("#B3261E"),
	accent = hex("#7B4FC4"),
	decor = hex("#55575C"),
	trackMaterial = Enum.Material.Cobblestone,
	decorMaterial = Enum.Material.Brick,
	kill = { kind = "Water", color = hex("#1A2630"), material = Enum.Material.Glass, transparency = 0.1, top = -8 },
	lighting = {
		ClockTime = 18,
		Brightness = 1.8,
		Ambient = hex("#5A5468"),
		OutdoorAmbient = hex("#625C70"),
		ColorShift_Top = hex("#FFB98A"),
	},
	atmosphere = { Density = 0.4, Offset = 0, Color = hex("#8A7F96"), Decay = hex("#5A4A5E"), Glare = 0, Haze = 2 },
}

themes.Finale = {
	track = hex("#FAFAF5"),
	trackAlt = hex("#E8D9A0"),
	edge = hex("#D4AF37"),
	checkpoint = hex("#D4AF37"),
	finish = hex("#D4AF37"),
	start = hex("#D4AF37"),
	hazard = hex("#E53935"),
	accent = hex("#3F8CFF"),
	decor = hex("#FFFFFF"),
	trackMaterial = Enum.Material.Marble,
	decorMaterial = Enum.Material.Neon,
	kill = { kind = "Water", color = hex("#3F8CFF"), material = Enum.Material.Glass, transparency = 0.25, top = -8 },
	lighting = {
		ClockTime = 14,
		Brightness = 3,
		Ambient = hex("#B0B8C8"),
		OutdoorAmbient = hex("#BCC4D4"),
		ColorShift_Top = hex("#FFF8E0"),
	},
	atmosphere = { Density = 0.2, Offset = 0, Color = hex("#E6ECF8"), Decay = hex("#F8F0E0"), Glare = 0, Haze = 0.6 },
}

return themes
