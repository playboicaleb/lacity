-- Prueba aislada de carga con la pista actual como control.
local _inv = { __IDS__ }
for _, id in {"1283332302", "387164177", "1369092045", "279206904", "1949839048", "2389193148", "166562385", "4662452515", "696511585", "515669032", "143666548", "1000388087", "1214465121", "142376088", "16078879099", "98731177955758", "5410086218", "1846368080", "294997736", "348208939", "177080835", "3180460921", "2153793917"} do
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
