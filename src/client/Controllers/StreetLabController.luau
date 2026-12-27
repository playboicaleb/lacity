--!strict
local player = game:GetService("Players").LocalPlayer
local Controller = {}
function Controller.start()
	task.spawn(function()
		while player:GetAttribute("SkyDev") ~= true do
			player:GetAttributeChangedSignal("SkyDev"):Wait()
		end
		local remote = game:GetService("ReplicatedStorage"):WaitForChild("StreetLab") :: RemoteEvent
		local gui = Instance.new("ScreenGui")
		gui.Name = "StreetLab"
		gui.ResetOnSpawn = false
		local button = Instance.new("TextButton")
		button.Size = UDim2.fromOffset(165, 40)
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -12, 0.41, 0)
		button.Font = Enum.Font.GothamMedium
		button.TextSize = 14
		button.BackgroundColor3 = Color3.fromRGB(20, 33, 42)
		button.TextColor3 = Color3.fromRGB(239, 248, 241)
		button.Parent = gui
		local corner = Instance.new("UICorner")
		corner.Parent = button
		-- segundo botón: comparar con las calles antiguas de OSM (la reforma es el mapa normal)
		local reforma = button:Clone()
		reforma.Position = UDim2.new(1, -12, 0.41, 48)
		reforma.BackgroundColor3 = Color3.fromRGB(46, 30, 20)
		reforma.Parent = gui
		local function update()
			button.Text = if remote:GetAttribute("Active")
				then "T1 · Volver a actual"
				else "T1 · Probar calles"
			reforma.Text = if remote:GetAttribute("Layout") == "reforma"
				then "Ver calles antiguas (OSM)"
				else "Volver a calles nuevas"
			gui.Enabled = player:GetAttribute("SkyDev") == true
		end
		update()
		player:GetAttributeChangedSignal("SkyDev"):Connect(update)
		remote:GetAttributeChangedSignal("Active"):Connect(update)
		remote:GetAttributeChangedSignal("Layout"):Connect(update)
		remote.OnClientEvent:Connect(function(message)
			local target = if string.find(message, "eforma")
					or string.find(message, "onstru")
					or string.find(message, "Volviendo")
				then reforma
				else button
			target.Text = message
			task.delay(2.5, update)
		end)
		reforma.Activated:Connect(function()
			remote:FireServer("reforma")
		end)
		button.Activated:Connect(function()
			remote:FireServer()
		end)
		gui.Parent = player:WaitForChild("PlayerGui")
	end)
end
return Controller
