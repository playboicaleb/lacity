-- Terreno propio con el modelo de Studio (89410574003701): comprueba variantes y overrides.
local services = game:GetService("ServerScriptService").Server.Services
require(services.LibraryService).load()
local MS = game:GetService("MaterialService")
for _, m in { "Sand", "Mud", "Grass", "LeafyGrass", "Ground" } do
	local name = MS:GetBaseMaterialOverride(Enum.Material[m])
	local v = MS:FindFirstChild(name, true)
	print(
		"[Terreno] override",
		m,
		name,
		v and v.ClassName,
		v and v:IsA("MaterialVariant") and v.BaseMaterial.Name
	)
end
local okb, err = pcall(require(services.MapService).build)
print("[Terreno] build", okb, err)
