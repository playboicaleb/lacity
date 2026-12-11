-- Prueba: packs de vegetación y materiales que encontró Caleb (2026-12-11).
local _ = 4
local _inv = { __IDS__ }
local ids = {
	95016802576171, 10524735828, 10840661513, 6432306802, -- vegetación principal
	120300082035308, 86951662402458, 6562939616, 108853392140124, 13536410655,
	126729881933554, 17093163946, 8146353791, -- vegetación adicional
	10841357434, -- Material Variants Duvall Drive
	6377120469, 87377915371959, -- WindShake, SkinnedGrass
}
local IS = game:GetService("InsertService")
local AS = game:GetService("AssetService")

local function load(id)
	local ok, m = pcall(IS.LoadAsset, IS, id)
	if ok then
		return m, "InsertService"
	end
	local err = m
	local ok2, m2 = pcall(function()
		return (AS :: any):LoadAssetAsync(id)
	end)
	if ok2 then
		return m2, "AssetService"
	end
	return nil, tostring(err) .. " | AssetService: " .. tostring(m2)
end

for _, id in {} do
	local m, how = load(id)
	if not m then
		print("NO_CARGA", id, how)
		continue
	end
	local count, sa, mv, tex, scripts = {}, 0, 0, {}, {}
	local transp = 0
	for _, d in m:GetDescendants() do
		count[d.ClassName] = (count[d.ClassName] or 0) + 1
		if d:IsA("SurfaceAppearance") then
			sa += 1
			if (d :: any).AlphaMode == Enum.AlphaMode.Transparency then
				transp += 1
			end
		elseif d:IsA("MaterialVariant") then
			mv += 1
			if mv <= 80 then
				table.insert(tex, d.Name .. "(" .. d.BaseMaterial.Name .. "," .. d.StudsPerTile .. ")")
			end
		elseif d:IsA("LuaSourceContainer") then
			local ok, src = pcall(function()
				return (d :: any).Source
			end)
			local flag = ""
			if ok and type(src) == "string" then
				if src:find("require%s*%(%s*%d") then
					flag ..= " REQUIRE_REMOTO"
				end
				if src:find("getfenv") or src:find("loadstring") then
					flag ..= " GETFENV/LOADSTRING"
				end
				flag ..= " lineas=" .. select(2, src:gsub("\n", ""))
			else
				flag = " (fuente no legible)"
			end
			table.insert(scripts, d:GetFullName() .. flag)
		end
	end
	local parts = {}
	for k, v in count do
		table.insert(parts, k .. "=" .. v)
	end
	table.sort(parts)
	print("PACK", id, how, "SA=" .. sa, "SA_transp=" .. transp, "MV=" .. mv, table.concat(parts, " "))
	if #tex > 0 then
		print("  MATERIALES", id, table.concat(tex, " "))
	end
	for i, s in scripts do
		if i > 12 then
			print("  ...", #scripts, "scripts")
			break
		end
		print("  SCRIPT", id, s)
	end
	-- plantillas dentro del pack: nombre, tamaño, mallas, si llevan PBR
	local root = m
	while #root:GetChildren() == 1 and not root:GetChildren()[1]:IsA("BasePart") do
		root = root:GetChildren()[1]
	end
	local items = {}
	for _, c in root:GetChildren() do
		local size = if c:IsA("Model") then c:GetExtentsSize() elseif c:IsA("BasePart") then c.Size else nil
		local meshes, pbr = 0, 0
		for _, d in c:GetDescendants() do
			if d:IsA("MeshPart") then
				meshes += 1
			elseif d:IsA("SurfaceAppearance") then
				pbr += 1
			end
		end
		if c:IsA("MeshPart") then
			meshes += 1
		end
		if size then
			table.insert(items, ("%s[%.0fx%.0fx%.0f m%d p%d]"):format(c.Name, size.X, size.Y, size.Z, meshes, pbr))
		else
			table.insert(items, c.ClassName .. ":" .. c.Name)
		end
	end
	for i = 1, #items, 12 do
		print("  ITEMS", id, table.concat(items, " ", i, math.min(i + 11, #items)))
	end
end

-- APIs de terreno personalizado
local T = workspace.Terrain
for _, name in { "SetMaterialSlot", "GetMaterialSlot", "WriteVoxelChannels", "ReadVoxelChannels" } do
	local ok, v = pcall(function()
		return (T :: any)[name]
	end)
	print("API_TERRENO", name, if ok then typeof(v) else ("no: " .. tostring(v)))
end

-- detalle de las carpetas útiles del Landscaping Pack (Duvall Drive)
local ok, lp = pcall(IS.LoadAsset, IS, 10840661513)
if ok then
	local pack = lp:FindFirstChild("Landscaping Pack", true)
	for _, fname in { "Bushes", "Flowers", "Plants", "Ivy", "Dried_Herbs", "Gardens", "Rocks|Bricks", "Surfaces" } do
		local f = pack and pack:FindFirstChild(fname)
		if f then
			local items = {}
			for _, c in f:GetChildren() do
				local size = if c:IsA("Model") then c:GetExtentsSize() elseif c:IsA("BasePart") then c.Size else Vector3.zero
				local n, alpha = 0, 0
				for _, d in c:GetDescendants() do
					if d:IsA("MeshPart") then n += 1 end
					if d:IsA("SurfaceAppearance") and d.AlphaMode == Enum.AlphaMode.Transparency then alpha += 1 end
				end
				if c:IsA("MeshPart") then n += 1 end
				table.insert(items, ("%s[%.1fx%.1fx%.1f m%d a%d]"):format(c.Name, size.X, size.Y, size.Z, n, alpha))
			end
			for i = 1, #items, 10 do
				print("LANDSCAPING", fname, table.concat(items, " ", i, math.min(i + 9, #items)))
			end
		end
	end
end

-- ¿hace falta Expanded Terrain para usar ranuras?
for _, prop in { "ExpandedTerrain", "TerrainMaterialSlots", "UseExpandedTerrain" } do
	local okp, v = pcall(function() return (workspace :: any)[prop] end)
	print("WORKSPACE_PROP", prop, okp, v)
end
local okS, errS = pcall(function()
	(workspace.Terrain :: any):SetMaterialSlot(2, Enum.Material.Grass, "", Color3.new(0.5, 0.55, 0.3))
end)
print("SET_SLOT", okS, errS)
local okG, a, b, c = pcall(function() return (workspace.Terrain :: any):GetMaterialSlot(2) end)
print("GET_SLOT", okG, a, b, c)
print("GLOBALWIND", workspace.GlobalWind)
print("FIN")
