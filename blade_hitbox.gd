extends RefCounted

const SAMPLE_SPACING := 0.12

static func sweeps_capsule(previous: Array[Vector3], current: Array[Vector3], capsule_base: Vector3, capsule_tip: Vector3, radius: float) -> bool:
	var travel := maxf(previous[0].distance_to(current[0]), previous[1].distance_to(current[1]))
	var samples := maxi(1, ceili(travel / SAMPLE_SPACING))
	for i in range(samples + 1):
		var weight := float(i) / samples
		var base := previous[0].lerp(current[0], weight)
		var tip := previous[1].lerp(current[1], weight)
		var closest := Geometry3D.get_closest_points_between_segments(base, tip, capsule_base, capsule_tip)
		if closest[0].distance_squared_to(closest[1]) <= radius * radius:
			return true
	return false
