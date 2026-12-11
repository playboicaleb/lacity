--!strict
-- Lista central de RemoteEvents. El servidor los crea; el cliente espera a que existan.
-- Regla: el cliente solo pide cosas ("quiero empezar un trabajo"); el servidor decide y valida.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EVENT_NAMES = {
	"JobStart", -- cliente -> servidor: (jobName: string)
	"JobArrive", -- cliente -> servidor: ()
	"JobUpdate", -- servidor -> cliente: (state: { active: boolean, target: Vector3?, reward: number? })
	"Notify", -- servidor -> cliente: (message: string)
	"CarSpawn", -- cliente -> servidor: () pide su coche al lado
	"AdminAction", -- cliente -> servidor: (action: string) solo admins; el servidor lo comprueba
}

local Net = {}

local folder: Folder
if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = "Net"
	for _, name in EVENT_NAMES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild("Net") :: Folder
end

function Net.get(name: string): RemoteEvent
	local remote = folder:WaitForChild(name, 10)
	assert(remote and remote:IsA("RemoteEvent"), "RemoteEvent desconocido: " .. name)
	return remote
end

return Net
