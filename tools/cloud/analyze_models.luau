-- Prueba: código y mallas de SkinnedGrass, y detalle de Mediterranean Nature Assets.
local _ = 6
local _inv = { __IDS__ }
local IS = game:GetService("InsertService")

local sg = IS:LoadAsset(87377915371959)
for _, d in sg:GetDescendants() do
	if d:IsA("LuaSourceContainer") then
		print("SRC_BEGIN", d:GetFullName())
		for line in ((d :: any).Source .. "\n"):gmatch("(.-)\n") do
			print("SRC|" .. line)
		end
		print("SRC_END")
	elseif d:IsA("MeshPart") then
		local bones = 0
		for _, b in d:GetDescendants() do
			if b:IsA("Bone") then
				bones += 1
			end
		end
		print("SG_MESH", d:GetFullName(), d.MeshId, d.TextureID, d.Size, "bones=" .. bones, d.Transparency, d.CastShadow)
	elseif d:IsA("SurfaceAppearance") then
		print("SG_SA", d:GetFullName(), d.AlphaMode, d.Color)
	elseif d:IsA("Decal") then
		print("SG_DECAL", d:GetFullName(), d.Texture)
	end
end

local med = IS:LoadAsset(95016802576171)
for _, f in med:GetDescendants() do
	if f:IsA("Folder") then
		for _, c in f:GetChildren() do
			local size = if c:IsA("Model") then c:GetExtentsSize() elseif c:IsA("BasePart") then c.Size else Vector3.zero
			local cls = {}
			for _, d in c:GetDescendants() do
				cls[d.ClassName] = (cls[d.ClassName] or 0) + 1
			end
			local s = {}
			for k, v in cls do
				table.insert(s, k .. "=" .. v)
			end
			print("MED", f.Name, c.ClassName, c.Name, ("%.0fx%.0fx%.0f"):format(size.X, size.Y, size.Z), table.concat(s, " "))
		end
	end
end
print("FIN")
