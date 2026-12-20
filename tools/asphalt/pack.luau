-- Lune: imprime las MaterialVariant de un .rbxm (nombre, material base, texturas, escala)
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local model = roblox.deserializeModel(fs.readFile(process.args[1]))
for _, root in model do
	for _, d in root:GetDescendants() do
		if d.ClassName == "MaterialVariant" then
			local ok, color = pcall(function()
				return (d :: any).ColorMap
			end)
			local base = tostring((d :: any).BaseMaterial):gsub("Enum.Material.", "")
			if base == "Asphalt" or string.find(d.Name, "sphalt") then
				print(
					"VARIANT",
					(d.Name:gsub(" ", "_")),
					base,
					if ok then tostring(color) else "?",
					"spt=" .. tostring((d :: any).StudsPerTile)
				)
			else
				print("OTRA", d.Name, base)
			end
		end
	end
end
