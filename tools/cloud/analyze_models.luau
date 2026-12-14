-- Prueba aislada de carga con la pista actual como control.
local _inv = { __IDS__ }
for _, id in {"112791021679473", "118939739460633"} do
    local sound = Instance.new("Sound")
    sound.SoundId = "rbxassetid://" .. id
    sound.Parent = game:GetService("SoundService")
    local ok, err = pcall(function()
        game:GetService("ContentProvider"):PreloadAsync({sound}, function(_, status)
            print("Candyland test", id, status.Name)
        end)
    end)
    print("Candyland result", id, sound.IsLoaded, sound.TimeLength, ok, err)
    sound:Destroy()
end
