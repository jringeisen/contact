class_name KeyPoses
extends RefCounted
## Movement laid out as a few poses in time. Passes through each without stopping there.

## `keys` is [[time, Vector3, Vector3, ...], ...] in order of time. Returns the vectors at `t`.
static func at(keys: Array, t: float) -> Array:
	var last := keys.size() - 1
	if t <= keys[0][0]:
		return keys[0].slice(1)
	if t >= keys[last][0]:
		return keys[last].slice(1)
	var i := 0
	while t >= keys[i + 1][0]:
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var before: Array = keys[maxi(i - 1, 0)]
	var after: Array = keys[mini(i + 2, last)]
	var span: float = b[0] - a[0]
	var out := []
	for k in range(1, a.size()):
		# At either end there is nothing to pass through, so it sets off and stops gently.
		var leave: Vector3 = (b[k] - before[k]) / (b[0] - before[0]) if i > 0 else Vector3.ZERO
		var arrive: Vector3 = (after[k] - a[k]) / (after[0] - a[0]) if i + 2 <= last else Vector3.ZERO
		var u: float = (t - a[0]) / span
		out.append((a[k] as Vector3) * ((1 + 2 * u) * (1 - u) * (1 - u)) + leave * (span * u * (1 - u) * (1 - u))
				+ (b[k] as Vector3) * (u * u * (3 - 2 * u)) + arrive * (span * u * u * (u - 1)))
	return out
