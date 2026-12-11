--!strict
-- Todos los números de la economía en un solo lugar.
-- Cambia precios y pagos aquí, nunca dentro del código de gameplay.

local Economy = {
	CurrencyName = "$", -- nombre provisional: elígelo tú
	StartingMoney = 500, -- efectivo al empezar
	StartingBank = 0, -- dinero en el banco al empezar
	MaxMoney = 1_000_000_000,

	Jobs = {
		Taxi = {
			PayPerStud = 0.15, -- pago por unidad de distancia recorrida
			MinPay = 40,
			MaxPay = 400,
			MinSecondsPerStud = 0.01, -- más rápido que esto se considera trampa
		},
	},
}

return Economy
