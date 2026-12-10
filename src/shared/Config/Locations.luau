--!strict
-- Puntos de destino de prueba para los trabajos.
-- Solo cuenta la posición X/Z (la altura la pone el relieve). Para paradas reales,
-- coloca Parts con el tag "TaxiStop" en el mapa y estas se ignoran.

return {
	TaxiStops = {
		Vector3.new(0, 5, 0),
		Vector3.new(400, 5, 120),
		Vector3.new(-350, 5, 300),
		Vector3.new(200, 5, -450),
	},
}
