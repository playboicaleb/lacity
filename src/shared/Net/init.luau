--!strict
-- Lista central de RemoteEvents. El servidor los crea; el cliente espera a que existan.
-- Regla: el cliente solo pide cosas ("quiero empezar un trabajo"); el servidor decide y valida.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EVENT_NAMES = {
	"Sprint", -- cliente -> servidor: (personaje actual, correr: boolean, órbita: boolean)
	"JobStart", -- cliente -> servidor: (jobName: string)
	"JobArrive", -- cliente -> servidor: ()
	"JobUpdate", -- servidor -> cliente: (state: { active: boolean, target: Vector3?, reward: number? })
	"Notify", -- servidor -> cliente: (message: string)
	"CarSpawn", -- cliente -> servidor: () pide su coche al lado
	"CarRecover", -- aviso de atasco o solicitud de recuperación, sin posición ni id
	"Ragdoll", -- servidor -> cliente: (on: boolean, impulse: Vector3?)
	"RagdollRequest", -- cliente -> servidor: (reason: string, impulse: Vector3?) atropello o caída propia
	"CarRadio", -- cliente -> servidor: (station: number) emisora del coche; solo el conductor, 0 = apagada
	"Taller", -- cliente -> servidor: (action: string, value: any) taller del juego (solo desarrolladores)
	"SkyDev", -- cliente -> servidor: (action: string, value: any) panel de pruebas del cielo (solo desarrolladores)
	"Mision", -- cliente -> servidor: (accion: "iniciar" | "salir" | "estado", id: string?)
	"MisionEstado", -- servidor -> cliente: estado de misiones (completadas, XP, activa, objetivo)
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
