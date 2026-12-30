extends SceneTree
const Power = preload("res://scripts/journey/power_pairs.gd")
func _initialize() -> void:
	for advanced in [false, true]:
		for seed_value in range(-3000, 3001):
			var b: Dictionary = Power.make(seed_value, advanced)
			assert(b == Power.make(seed_value, advanced))
			var n := 4 if advanced else 3
			assert(b.target >= (17 if advanced else 11) and b.target <= (26 if advanced else 18))
			assert(b.limit == (4 if advanced else 0))
			for side in 2:
				assert(b.volts[side].size() == n and b.heat[side].size() == n)
				var seen := {}
				for i in n:
					var v: int = b.volts[side][i]
					assert(v >= (3 if advanced else 2) and v <= (19 if advanced else 12))
					assert(not seen.has(v))
					seen[v] = true
					assert(b.heat[side][i] >= (1 if advanced else 0) and b.heat[side][i] <= (3 if advanced else 0))
			var valid := Power.solutions(b)
			assert(valid.size() == 2 and Vector2i.ZERO not in valid)
			var voltage_count := 0
			var greater := 0
			var less := 0
			for i in n:
				for j in n:
					if b.volts[0][i] + b.volts[1][j] == b.target:
						voltage_count += 1
						if Vector2i(i, j) in valid:
							if b.volts[0][i] > b.volts[1][j]: greater += 1
							if b.volts[0][i] < b.volts[1][j]: less += 1
			assert(voltage_count == (3 if advanced else 2) and greater == 1 and less == 1)
	print("PASS power_pairs: 12002 boards")
	quit()
