-- Solo por MCP en Client durante una prueba local. Sustituir la vista o usar "Salir".
local vista = "Sector"
local vistas = {
	Sector = { -1825, 410, -2261, -1825, 100, -2261 },
	Conductor = { -1775, 107, -2288, -1702, 106, -2356 },
	Cruce = { -1545, 385, -1956, -1545, 100, -1956 },
	Detalle = { -1470, 238, -1850, -1470, 100, -1850 },
	Acceso = { -1565, 122, -1937, -1460, 100, -1840 },
}
local rs = game:GetService("RunService")
assert(rs:IsStudio() and rs:IsClient() and rs:IsRunning())
local c = workspace.CurrentCamera
local key = "LaCityInspect"
if vista == "Salir" then
	rs:UnbindFromRenderStep(key)
	return "Termina Play para restaurar la cámara de edición"
end
local v = assert(vistas[vista], "Vista desconocida")
local p = Vector3.new(v[1], v[2], v[3])
local t = Vector3.new(v[4], v[5], v[6])
local up = if p.X == t.X and p.Z == t.Z then -Vector3.zAxis else Vector3.yAxis
local cf = CFrame.lookAt(p, t, up)
rs:UnbindFromRenderStep(key)
rs:BindToRenderStep(key, 2001, function()
	c.CameraType = Enum.CameraType.Scriptable
	c.FieldOfView = 60
	c.CFrame = cf
	c.Focus = CFrame.new(t)
end)
return { vista, tostring(p), tostring(t), tostring(c.ViewportSize) }
