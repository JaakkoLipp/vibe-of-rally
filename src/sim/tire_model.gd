class_name TireModel
## Pacejka magic formula with combined slip and load sensitivity.

const REFERENCE_LOAD := 2500.0


static func friction(load_n: float, s: Surface) -> float:
	return s.grip * maxf(0.4, 1.0 - s.load_sensitivity * (load_n / REFERENCE_LOAD - 1.0))


## Tire force for a slip ratio and slip-angle tangent. x drives forward, y pushes along +slip_lat.
static func force(slip_long: float, slip_lat: float, load_n: float, s: Surface) -> Vector2:
	if load_n <= 0.0:
		return Vector2.ZERO
	var sx := slip_long / s.peak_slip_long
	var sy := slip_lat / s.peak_slip_lat
	var rho := sqrt(sx * sx + sy * sy)
	if rho < 1e-6:
		return Vector2.ZERO
	var x := s.stiffness() * rho
	var f := friction(load_n, s) * load_n * sin(s.shape * atan(x - s.curvature * (x - atan(x)))) / rho
	return Vector2(f * sx, f * sy)
