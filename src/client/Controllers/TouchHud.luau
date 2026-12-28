--!strict
-- En el celular el joystick ocupa abajo a la izquierda (Caleb, 2026-12-28: el minimapa, la velocidad y
-- la música estaban a su altura y no dejaban manejar). Ahí el minimapa va a la izquierda, justo encima
-- del joystick (que sigue abajo), y la velocidad y el botón de música a su derecha. En PC y consola no cambia nada.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local TouchHud = {}

TouchHud.TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
TouchHud.JOYSTICK_H = 150 -- alto que se deja libre abajo a la izquierda para el joystick

-- primera fila libre bajo la barra de Roblox (en una ScreenGui con IgnoreGuiInset)
function TouchHud.top(): number
	local inset = GuiService.TopbarInset
	return (if inset.Height > 0 then inset.Max.Y else 58) + 8
end

function TouchHud.onTopChanged(callback: () -> ())
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(callback)
	callback()
end

-- Coloca un elemento de otra ScreenGui a la derecha del minimapa, `dy` píxeles por debajo de su
-- borde de arriba. Las ScreenGui tienen márgenes distintos: se pasa por las posiciones absolutas.
function TouchHud.besideMiniMap(object: GuiObject, dy: number)
	task.spawn(function()
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		local hud = playerGui:WaitForChild("Hud", 60)
		local map = hud and hud:WaitForChild("MiniMap", 60)
		local gui = object:FindFirstAncestorWhichIsA("ScreenGui")
		if not map or not map:IsA("GuiObject") or not gui then
			return
		end
		local function place()
			local origin = gui.AbsolutePosition
			object.AnchorPoint = Vector2.zero
			object.Position = UDim2.fromOffset(
				map.AbsolutePosition.X + map.AbsoluteSize.X + 8 - origin.X,
				map.AbsolutePosition.Y + dy - origin.Y
			)
		end
		map:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
		map:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
		gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
		place()
	end)
end

return TouchHud
