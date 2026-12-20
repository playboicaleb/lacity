-- Carga cada modelo subido y dice si conserva el PBR (SurfaceAppearance)
local InsertService = game:GetService("InsertService")
for _, pair in { __PAIRS__ } do
	local ok, m = pcall(InsertService.LoadAsset, InsertService, pair[2])
	print("== " .. pair[1] .. " " .. pair[2] .. " ok=" .. tostring(ok))
	if not ok then
		print(m)
		continue
	end
	for _, d in m:GetDescendants() do
		if d:IsA("MeshPart") then
			print(
				("MeshPart %s size=%s mesh=%s tex=%s"):format(d.Name, tostring(d.Size), d.MeshId, d.TextureID)
			)
		elseif d:IsA("SurfaceAppearance") then
			local function g(p)
				local s, v = pcall(function()
					return d[p]
				end)
				return s and tostring(v) or "-"
			end
			print(
				("  SurfaceAppearance color=%s normal=%s rough=%s metal=%s"):format(
					g("ColorMap"),
					g("NormalMap"),
					g("RoughnessMap"),
					g("MetalnessMap")
				)
			)
			print(
				("  content color=%s normal=%s rough=%s metal=%s"):format(
					g("ColorMapContent"),
					g("NormalMapContent"),
					g("RoughnessMapContent"),
					g("MetalnessMapContent")
				)
			)
		elseif not d:IsA("Model") then
			print("  " .. d.ClassName .. " " .. d.Name)
		end
	end
end
