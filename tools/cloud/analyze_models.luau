-- Prueba: ¿las variantes subidas como modelo traen paquete de texturas como las del pack?
local _ = 11
local _inv = { __IDS__ }
local IS = game:GetService("InsertService")
for _, id in { 116559965555249, 99479110531330 } do
	local ok, m = pcall(IS.LoadAsset, IS, id)
	print("CARGA", id, ok, if ok then "" else m)
	if ok then
		local n = 0
		for _, v in m:GetDescendants() do
			if v:IsA("MaterialVariant") then
				n += 1
				if n > 3 and id ~= 116559965555249 then
					break
				end
				local out = {}
				for _, p in { "TexturePack", "TexturePackContent", "ColorMap", "ColorMapContent" } do
					local ok2, val = pcall(function()
						return (v :: any)[p]
					end)
					table.insert(out, p .. "=" .. tostring(if ok2 then val else ("ERR " .. tostring(val))))
				end
				print("VAR", id, v.Name, table.concat(out, " | "))
			end
		end
	end
end
print("FIN")
