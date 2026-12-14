-- Prueba aislada de carga con la pista actual como control.
local _inv = { __IDS__ }
for _, id in {"111531789034719", "79451196298919"} do
    local sound = Instance.new("Sound")
    sound.SoundId = "rbxassetid://" .. id
    sound.Parent = game:GetService("SoundService")
    local ok, err = pcall(function()
        game:GetService("ContentProvider"):PreloadAsync({sound}, function(_, status)
            print("Audio test", id, status.Name)
        end)
    end)
    print("Audio result", id, sound.IsLoaded, sound.TimeLength, ok, err)
    sound:Destroy()
end
