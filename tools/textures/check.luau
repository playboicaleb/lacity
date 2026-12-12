-- Prueba de texturas: construye el mapa y cuenta piezas por variante "LaCity ..."
local MS = game:GetService("MaterialService")
local SSS = game.ServerScriptService.Server.Services
require(SSS.LibraryService).load()
for _, base in { "Pavement", "Brick", "Pebble", "Cobblestone", "WoodPlanks", "Slate", "Sand" } do
	print("OVERRIDE", base, MS:GetBaseMaterialOverride((Enum.Material :: any)[base]))
end
local t0 = os.clock()
require(SSS.MapService).build()
print(("BUILD %.1f s"):format(os.clock() - t0))
local byVariant, concreteNames = {}, {}
for _, d in workspace:GetDescendants() do
	if d:IsA("BasePart") then
		local k = d.Material.Name .. " | " .. (d.MaterialVariant ~= "" and d.MaterialVariant or "(override)")
		byVariant[k] = (byVariant[k] or 0) + 1
		if d.Material == Enum.Material.Concrete and d.MaterialVariant == "" then
			local n = d.Name .. " < " .. (d.Parent and d.Parent.Name or "?")
			concreteNames[n] = (concreteNames[n] or 0) + 1
		end
	end
end
for k, n in byVariant do
	if n > 20 then
		print("USO", n, k)
	end
end
for _, d in MS:GetChildren() do
	if d:IsA("MaterialVariant") and d.Name:find("LaCity") then
		print("VARIANTE", d.Name, d.BaseMaterial.Name, d.StudsPerTile)
	end
end
for k, n in concreteNames do
	if n > 200 then
		print("HORMIGON", n, k)
	end
end
print("FAROLAS", #game:GetService("CollectionService"):GetTagged("StreetLamp"))
