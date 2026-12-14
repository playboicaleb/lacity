--!strict
-- Ágil y Paseo de Vista, PR 44. Alturas medidas desde la calzada.
return {
	Walk = 12,
	Sprint = 28,
	Acceleration = 44,
	Brake = 75,
	Start = 5,
	Reverse = 7,
	Effort = 18,
	Delay = 0.65,
	Resume = 0.35,
	Chase = { ahead = 3.5, height = 4.25, mobileExtra = 1 },
	Views = {
		{ name = "Paseo", height = 9, back = 25, fov = 59 },
		{ name = "Cerca", height = 8, back = 23, fov = 50 },
		{ name = "Panorama", height = 15, back = 36, fov = 60 },
		{ name = "Conductor", height = 4.35, back = -0.9, fov = 65 },
	},
}
