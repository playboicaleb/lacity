-- Pegar UNA vez en la barra de comandos de Roblox Studio (View > Command Bar), con el juego
-- nuevo abierto. Mete en ServerStorage un Model "AssetBundle" con todos los modelos que usa
-- el juego, cada uno dentro de un Model con su id. Después: clic derecho en AssetBundle >
-- Save to Roblox, dueño = el grupo, y pasar el id que salga. Lista sacada con audit.sh.
local ids = {
	100504395083322,
	103581471748300,
	10524735828,
	10840661513,
	10969289501,
	110410834247851,
	1152409030,
	1233400281,
	130595135180135,
	13441086000,
	13536410655,
	14421783553,
	15823512019,
	16050465137,
	16079857823,
	16269680253,
	16842657534,
	17559322538,
	18909128992,
	3983327488,
	4477106901,
	4586726395,
	471214939,
	4941806084,
	5008213023,
	5644807063,
	6020696518,
	6432306802,
	6741042683,
	733589460,
	74590192521815,
	74919957547128,
	77982604047581,
	8017292304,
	84178602199680,
	8453800032,
	8616533377,
	87377915371959,
	8916801819,
	901242730,
	9178923490,
	93115987040579,
	95016802576171,
	9656847184,
	98144700747458,
	9821363498,
	99479110531330,
	99542307508813,
}
local bundle = Instance.new("Model")
bundle.Name = "AssetBundle"
local fallan = {}
for _, id in ids do
	local ok, objs = pcall(function()
		return game:GetObjects("rbxassetid://" .. id)
	end)
	if ok and #objs > 0 then
		local holder = Instance.new("Model")
		holder.Name = tostring(id)
		for _, o in objs do
			o.Parent = holder
		end
		holder.Parent = bundle
	else
		table.insert(fallan, id)
	end
end
bundle.Parent = game:GetService("ServerStorage")
print(("[AssetBundle] %d de %d modelos dentro"):format(#bundle:GetChildren(), #ids))
if #fallan > 0 then
	print("[AssetBundle] no cargaron: " .. table.concat(fallan, ", "))
end
