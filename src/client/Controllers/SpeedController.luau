--!strict
-- Oculta los relojes del A-Chassis: en coche solo se ve el minimapa (MinimapController).

local Players = game:GetService("Players")

local player = Players.LocalPlayer

local SpeedController = {}

local HIDE = { "gauge", "speedo", "tach", "boost", "rpm", "gear", "psi" }

local function shouldHide(gui: GuiObject): boolean
	local name = gui.Name:lower()
	for _, word in HIDE do
		if name:find(word, 1, true) then
			return true
		end
	end
	return gui:IsA("TextButton") and gui.Text == "Controls"
end

local function hide(gui: Instance)
	if gui:IsA("GuiObject") and shouldHide(gui) then
		gui.Visible = false
		gui:GetPropertyChangedSignal("Visible"):Connect(function()
			if gui.Visible then
				gui.Visible = false
			end
		end)
	end
end

function SpeedController.start()
	local playerGui = player:WaitForChild("PlayerGui")
	playerGui.DescendantAdded:Connect(hide)
	for _, d in playerGui:GetDescendants() do
		hide(d)
	end
	-- para ajustar: lista en /console (Client) las interfaces que aparecen
	playerGui.ChildAdded:Connect(function(child)
		if child:IsA("ScreenGui") and child.Name ~= "Hud" and child.Name ~= "Minimap" then
			local names = {}
			for _, c in child:GetChildren() do
				table.insert(names, c.Name)
			end
			print(("[Speed] Interfaz '%s': %s"):format(child.Name, table.concat(names, ", ")))
		end
	end)
end

return SpeedController
