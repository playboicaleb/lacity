-- Medida: piezas por celda de streaming (rama de medición, no fusionar)
local _inv = { __IDS__ }
local SSS = game.ServerScriptService.Server.Services
require(SSS.LibraryService).load()
local t0 = os.clock()
require(SSS.MapService).build()
print(("BUILD %.1f s"):format(os.clock() - t0))
task.wait()
local city = workspace:FindFirstChild("City")
local sizes, outside, total = {}, 0, 0
for _, child in city:GetChildren() do
	local n = 0
	for _, d in child:GetDescendants() do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	total += n
	if child.Name:sub(1, 5) == "Cell_" then
		table.insert(sizes, n)
	else
		outside += n
		print("FUERA", child.Name, child.ClassName, n)
	end
end
table.sort(sizes)
local function pct(p)
	return sizes[math.max(1, math.ceil(#sizes * p))]
end
print(("CELDAS %d  piezas %d (fuera de celdas %d)"):format(#sizes, total, outside))
print(("POR CELDA mediana %d  p90 %d  p99 %d  max %d"):format(pct(0.5), pct(0.9), pct(0.99), sizes[#sizes]))
