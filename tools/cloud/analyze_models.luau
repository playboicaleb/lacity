-- Prueba aislada de carga con la pista actual como control.
local _inv = { __IDS__ }
for _, id in {"1848354536","1283332302","279206904","80068856419698","1836894438","142376088"} do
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
