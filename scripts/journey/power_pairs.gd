extends RefCounted

# Build complementary pairs first. Pick two unpaired decoys from different
# columns, so neither can accidentally become a third working circuit.
static func make(seed_value: int, advanced: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ (0x4a17 if advanced else 0x2b39)
	var target := rng.randi_range(17,26) if advanced else rng.randi_range(11,18)
	var lo := maxi(3,target-19) if advanced else maxi(2,target-12)
	var hi := target-lo
	var low := rng.randi_range(lo,(target-1)/2)
	var high := rng.randi_range(target/2+1,hi)
	var spare := range(lo,hi+1)
	spare.erase(low)
	spare.erase(high)
	var volts := [[low,high],[target-low,target-high]]
	var heat := [[0,0],[0,0]]
	if advanced:
		for j in 2:
			var power := rng.randi_range(1,3)
			heat[0][j] = power
			heat[1][j] = rng.randi_range(1,4-power)
		var hot: int = spare.pop_at(rng.randi_range(0,spare.size()-1))
		volts[0].append(hot)
		volts[1].append(target-hot)
		var hotter := rng.randi_range(0,1)
		heat[hotter].append(3)
		heat[1-hotter].append(rng.randi_range(2,3))
	for side in 2:
		var decoy: int = spare.pop_at(rng.randi_range(0,spare.size()-1))
		volts[side].append(decoy if side==0 else target-decoy)
		heat[side].append(rng.randi_range(1,3) if advanced else 0)
		for i in range(volts[side].size()-1,0,-1):
			var j := rng.randi_range(0,i)
			_swap(volts[side],heat[side],i,j)
	var board := {"target":target, "limit":4 if advanced else 0, "volts":volts, "heat":heat}
	if Vector2i.ZERO in solutions(board): _swap(volts[0],heat[0],0,1)
	return board

static func _swap(volts: Array, heat: Array, i: int, j: int) -> void:
	var old: int = volts[i]
	volts[i] = volts[j]
	volts[j] = old
	old = heat[i]
	heat[i] = heat[j]
	heat[j] = old

static func solutions(board: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for i in board.volts[0].size():
		for j in board.volts[1].size():
			if board.volts[0][i] + board.volts[1][j] == board.target and board.heat[0][i] + board.heat[1][j] <= board.limit:
				result.append(Vector2i(i, j))
	return result

