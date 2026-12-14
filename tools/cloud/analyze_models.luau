-- Prueba aislada de carga con la pista actual como control.
local _inv = { __IDS__ }
for _, id in {"92041593562967","94370401634465","71081898119547"} do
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
