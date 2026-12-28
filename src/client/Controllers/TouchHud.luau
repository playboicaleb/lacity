--!strict
-- En el celular el joystick ocupa abajo a la izquierda (Caleb, 2026-12-28: el minimapa, la velocidad y
-- la música estaban a su altura y no dejaban manejar). Ahí todo va en una columna alineada con el joystick
-- (que sigue abajo donde siempre): encima del joystick el minimapa, encima del minimapa la velocidad,
-- y el botón de música a la derecha del minimapa, alineado con su borde de abajo. En PC y consola no cambia nada.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local TouchHud = {}

TouchHud.TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
TouchHud.JOYSTICK_H = 158 -- alto que se deja libre abajo a la izquierda para el joystick
TouchHud.JOYSTICK_X = 24 -- borde izquierdo de la columna, alineado con el aro del joystick

-- primera fila libre bajo la barra de Roblox (en una ScreenGui con IgnoreGuiInset)
function TouchHud.top(): number
	local inset = GuiService.TopbarInset
	return (if inset.Height > 0 then inset.Max.Y else 58) + 8
end

function TouchHud.onTopChanged(callback: () -> ())
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(callback)
	callback()
end

-- Coloca un elemento de otra ScreenGui junto al minimapa: "encima" (pegado a su borde de arriba,
-- alineado a la izquierda) o "derecha" (a su derecha, alineado con su borde de abajo). Las ScreenGui
-- tienen márgenes distintos: se pasa por las posiciones absolutas.
function TouchHud.nextToMiniMap(object: GuiObject, where: "encima" | "derecha")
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
			local mp, ms = map.AbsolutePosition, map.AbsoluteSize
			if where == "encima" then
				object.AnchorPoint = Vector2.new(0, 1)
				object.Position = UDim2.fromOffset(mp.X - origin.X, mp.Y - 6 - origin.Y)
			else
				object.AnchorPoint = Vector2.new(0, 1)
				object.Position = UDim2.fromOffset(mp.X + ms.X + 10 - origin.X, mp.Y + ms.Y - origin.Y)
			end
		end
		map:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
		map:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
		gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
		place()
	end)
end

return TouchHud
