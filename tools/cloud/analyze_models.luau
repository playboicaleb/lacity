-- Prueba: escribir vóxeles con ranuras de material (Expanded Terrain)
local _ = 14
local _inv = { __IDS__ }
local T = workspace.Terrain
require(game.ServerScriptService.Server.Services.LibraryService).load()
local ok, e = pcall(function()
	T:SetMaterialSlot(2, Enum.Material.Grass, "LaCity Grass", Color3.new(1, 1, 1))
	T:SetMaterialSlot(3, Enum.Material.Grass, "Grass 1", Color3.new(1, 1, 1))
end)
print("SLOTS", ok, e)
for i = 0, 4 do
	print("GET", i, pcall(function()
		return T:GetMaterialSlot(i)
	end))
end
local region = Region3.new(Vector3.new(0, 0, 0), Vector3.new(16, 8, 16))
for _, chan in { "SolidMaterialIndex", "SolidMaterial" } do
	local n = 4 * 2 * 4
	local function arr(v)
		local a = {}
		for x = 1, 4 do
			a[x] = {}
			for y = 1, 2 do
				a[x][y] = {}
				for z = 1, 4 do
					a[x][y][z] = v
				end
			end
		end
		return a
	end
	local w = pcall(function()
		T:WriteVoxelChannels(region, 4, { [chan] = arr(if chan == "SolidMaterial" then Enum.Material.Grass else 2), SolidOccupancy = arr(1), LiquidOccupancy = arr(0) })
	end)
	local okr, r = pcall(function()
		return T:ReadVoxelChannels(region, 4, { "SolidMaterial", "SolidMaterialIndex", "SolidOccupancy" })
	end)
	local desc = "?"
	if okr then
		local parts = {}
		for k, v in r do
			if type(v) == "table" then
				table.insert(parts, k .. "=" .. tostring(v[1][1][1]))
			end
		end
		desc = table.concat(parts, " ")
	else
		desc = tostring(r)
	end
	print("WRITE", chan, w, "READ", desc, n)
end
local okw, ew = pcall(function()
	T:WriteVoxelChannels(region, 4, { SolidMaterialIndex = 3 })
end)
print("WRITE_ONLY_INDEX", okw, ew)
print("FIN")
