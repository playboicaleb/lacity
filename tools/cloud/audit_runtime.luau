-- Auditoría en un servidor real del juego publicado: qué assets NO cargan.
local InsertService = game:GetService("InsertService")
local LogService = game:GetService("LogService")
local AssetLoader = require(game:GetService("ServerScriptService"):FindFirstChild("AssetLoader", true))
task.wait(60) -- deja arrancar los servicios del juego
local models = string.split("__MODELS__", ",")
local sounds = string.split("__SOUNDS__", ",")
local bad = {}
for _, id in models do
	local n = tonumber(id)
	if n then
		local ok, err = AssetLoader.load(n)
		if not ok then
			table.insert(bad, "MODEL " .. id .. " " .. tostring(err):sub(1, 90))
		end
	end
end
local pending = {}
for _, id in sounds do
	if id ~= "" then
		local s = Instance.new("Sound")
		s.SoundId = "rbxassetid://" .. id
		s.Parent = workspace
		pending[id] = s
	end
end
task.wait(20)
for id, s in pending do
	if not s.IsLoaded then
		table.insert(bad, "AUDIO " .. id)
	end
	s:Destroy()
end
local seen = {}
for _, m in LogService:GetLogHistory() do
	if m.messageType == Enum.MessageType.MessageError or m.messageType == Enum.MessageType.MessageWarning then
		local k = m.message:sub(1, 160)
		if not seen[k] then
			seen[k] = true
			print("LOG " .. k)
		end
	end
end
for _, b in bad do
	print("FALLA " .. b)
end
print("RESUMEN " .. #bad .. " fallos de " .. #models + #sounds)
