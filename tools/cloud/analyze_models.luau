-- Prueba: los materiales LaCity (modelo guardado desde Studio) sustituyen al césped y la tierra
local _inv = { __IDS__ }
local SSS = game.ServerScriptService.Server.Services
require(SSS.LibraryService).load()
local MS = game:GetService("MaterialService")
for _, m in { "Grass", "LeafyGrass", "Ground", "Sand" } do
	print("OVERRIDE", m, MS:GetBaseMaterialOverride((Enum.Material :: any)[m]))
end
for _, d in MS:GetChildren() do
	if d.Name:sub(1, 6) == "LaCity" then
		print("MV", d.Name, d.BaseMaterial)
	end
end
print("FIN")
