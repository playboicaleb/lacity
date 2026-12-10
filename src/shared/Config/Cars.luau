--!strict
-- Modelos de coche (nombres provisionales: los elige Caleb).
-- Tamaños en studs (escala de avatar). Velocidades en studs/s (~2.9 studs = 1 m).

export type CarModel = {
	name: string,
	rarity: number, -- 1 Común ... 5 Legendario
	top: number, -- velocidad máxima
	acc: number, -- aceleración
	turn: number, -- giro (radianes/s a buena velocidad)
	price: number,
	size: Vector3, -- ancho, alto, largo
	color: Color3,
}

local Cars = {}

Cars.RARITY = { "Común", "Poco común", "Raro", "Épico", "Legendario" }

Cars.MODELS = {
	brisa = {
		name = "Brisa",
		rarity = 1,
		top = 115,
		acc = 45,
		turn = 2.3,
		price = 6000,
		size = Vector3.new(7, 4.6, 13),
		color = Color3.fromRGB(232, 226, 214),
	},
	coral = {
		name = "Coral",
		rarity = 1,
		top = 125,
		acc = 48,
		turn = 2.2,
		price = 12000,
		size = Vector3.new(7.6, 4.8, 15),
		color = Color3.fromRGB(255, 127, 102),
	},
	marea = {
		name = "Marea",
		rarity = 2,
		top = 130,
		acc = 50,
		turn = 2.0,
		price = 18000,
		size = Vector3.new(8, 5.8, 16),
		color = Color3.fromRGB(79, 143, 191),
	},
	faro = {
		name = "Faro GT",
		rarity = 3,
		top = 155,
		acc = 62,
		turn = 2.3,
		price = 60000,
		size = Vector3.new(7.6, 4.2, 15),
		color = Color3.fromRGB(44, 44, 52),
	},
	tempest = {
		name = "Tempest X",
		rarity = 4,
		top = 180,
		acc = 72,
		turn = 2.5,
		price = 150000,
		size = Vector3.new(8, 3.9, 15.6),
		color = Color3.fromRGB(179, 27, 42),
	},
	velero = {
		name = "Velero S",
		rarity = 5,
		top = 205,
		acc = 82,
		turn = 2.6,
		price = 400000,
		size = Vector3.new(8.3, 3.6, 16.2),
		color = Color3.fromRGB(242, 242, 242),
	},
} :: { [string]: CarModel }

Cars.STARTER = "brisa"

-- Coche de prueba de la tienda de Roblox (A-Chassis 1.7.2). Debe estar en el inventario del
-- dueño del juego para que InsertService pueda cargarlo. 0 = desactivado.
Cars.LIBRARY_CAR_ID = 13999609938

return Cars
