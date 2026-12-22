class_name Car
extends RigidBody3D
## The driving model. Forward is -Z, the origin is on the ground in the middle of the wheelbase.
## Each physics tick runs SUBSTEPS tire steps on a local copy of the velocities, then writes them back.

signal gear_changed(gear: int)
signal gear_ground
signal stalled

const SUBSTEPS := 4
const GRAVITY := 9.81
const RPM := 60.0 / TAU
const AIR := 1.2
const FL := 0
const FR := 1
const RL := 2
const RR := 3
## Rev mismatch a gear accepts without the clutch.
const MESH_RPM := 450.0

@export var spec: CarSpec

var input := CarInput.new()
var ground := Ground.new()
var engine := EngineModel.new()
var wheels: Array[WheelState] = []
var com := Vector3.ZERO

var gear := 0
var engine_omega := 0.0
## 1 = clutch closed.
var engagement := 0.0
var steer_angle := 0.0
var steer_speed := 0.0
## Torque the tires put on the steering wheel, Nm.
var steer_torque := 0.0
## Lock to lock, radians.
var steer_range := deg_to_rad(540.0)
## Velocity in the car frame. x right, y up, z back.
var local_velocity := Vector3.ZERO
var acceleration := Vector3.ZERO
var grinding := false
var starting := 0.0
## Race control holds the car on the grid.
var frozen := false

var _shift_clock := 0.0
var _shift_goal := 0
var _hit := GroundHit.new()
var _rack := 0.0
var _peak_torque := 0.0

var rpm: float:
	get: return engine_omega * RPM
var speed: float:
	get: return -local_velocity.z
var kmh: float:
	get: return local_velocity.length() * 3.6


func _ready() -> void:
	setup(spec)


func setup(s: CarSpec) -> void:
	spec = s
	mass = s.mass
	com = Vector3(0.0, s.com_height, s.wheelbase * (0.5 - s.front_weight))
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = com
	inertia = s.inertia
	can_sleep = false
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	# _drive() adds gravity itself, together with the tire forces.
	gravity_scale = 0.0
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	var skin := PhysicsMaterial.new()
	skin.friction = 0.25
	skin.bounce = 0.1
	physics_material_override = skin
	_build_hull()
	engine.setup(s)
	_peak_torque = 0.0
	for p in s.torque_curve:
		_peak_torque = maxf(_peak_torque, p.y)
	engine_omega = s.idle_rpm / RPM
	wheels.clear()
	for i in 4:
		var w := WheelState.new()
		w.front = i < 2
		w.side = -1.0 if i % 2 == 0 else 1.0
		w.spring = s.spring_front if w.front else s.spring_rear
		var share := s.front_weight if w.front else 1.0 - s.front_weight
		var sag := s.mass * share * 0.5 * GRAVITY / w.spring
		w.compression = sag
		w.mount = Vector3(
				w.side * (s.track_front if w.front else s.track_rear) * 0.5,
				s.wheel_radius + s.travel - sag,
				-s.wheelbase * 0.5 if w.front else s.wheelbase * 0.5)
		w.brake_max = s.brake_torque * (s.brake_front if w.front else 1.0 - s.brake_front) * 0.5
		w.handbrake_max = 0.0 if w.front else s.handbrake_torque * 0.5
		match s.drive:
			CarSpec.Drive.REAR: w.driven_share = 0.0 if w.front else 0.5
			CarSpec.Drive.FRONT: w.driven_share = 0.5 if w.front else 0.0
			CarSpec.Drive.ALL: w.driven_share = (s.front_torque if w.front else 1.0 - s.front_torque) * 0.5
		w.surface = ground.surface
		wheels.append(w)


func _build_hull() -> void:
	for c in get_children():
		if c is CollisionShape3D:
			c.free()
	var size := spec.body_size
	var clearance := 0.2
	var belt := size.y * 0.62
	_add_box(Vector3(size.x, belt - clearance, size.z), Vector3(0.0, (belt + clearance) * 0.5, 0.0))
	_add_box(Vector3(size.x * 0.76, size.y - belt, size.z * 0.42), Vector3(0.0, (size.y + belt) * 0.5, size.z * 0.06))


func _add_box(size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	add_child(node)


## Puts the car down at rest with the engine idling.
func reset_to(xform: Transform3D) -> void:
	global_transform = xform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	local_velocity = Vector3.ZERO
	acceleration = Vector3.ZERO
	engine.running = true
	engine.boost = 0.0
	engine_omega = spec.idle_rpm / RPM
	steer_angle = 0.0
	steer_speed = 0.0
	_shift_clock = 0.0
	gear = 0
	for w in wheels:
		w.omega = 0.0
		w.slip_long = 0.0
		w.slip_lat = 0.0
		w.compression = spec.mass * GRAVITY * 0.25 / w.spring
	if is_inside_tree():
		reset_physics_interpolation()


## Shaft speed at the clutch, seen from the wheels, in rpm.
func gearbox_rpm(for_gear: int) -> float:
	var sum := 0.0
	for w in wheels:
		sum += w.omega * w.driven_share
	return sum * spec.ratio(for_gear) * RPM


## True when the gear slides in now: clutch open, or revs matched.
func can_engage(g: int) -> bool:
	if g == 0 or g == gear or input.auto_clutch:
		return true
	if g < 0 and speed > 1.5:
		return false
	if engagement < 0.3 or not engine.running and engine_omega < 1.0:
		return true
	if spec.lever == CarSpec.Lever.SEQUENTIAL and gear != 0:
		return true
	return absf(gearbox_rpm(g) - rpm) < MESH_RPM


func _physics_process(dt: float) -> void:
	if frozen:
		# The engine still revs on the grid, everything else holds.
		input.handbrake = 1.0
	_steer(dt)
	_shift(dt)
	_clutch(dt)
	_drive(dt)


func _steer(dt: float) -> void:
	var lock := steer_range * 0.5
	if input.steer_held:
		var goal := clampf(input.steer_target, -lock, lock)
		var next := move_toward(steer_angle, goal, 22.0 * dt)
		steer_speed = (next - steer_angle) / dt
		steer_angle = next
	else:
		steer_speed += steer_torque / 0.075 * dt
		steer_speed *= exp(-3.2 * dt)
		steer_speed = move_toward(steer_speed, 0.0, 1.6 * dt)
		steer_speed = clampf(steer_speed, -18.0, 18.0)
		steer_angle += steer_speed * dt
		if absf(steer_angle) > lock:
			steer_angle = clampf(steer_angle, -lock, lock)
			steer_speed = 0.0
	_rack = steer_angle / lock * deg_to_rad(spec.max_steer_deg)
	wheels[FL].steer = _rack * (1.0 + 0.16 * _rack)
	wheels[FR].steer = _rack * (1.0 - 0.16 * _rack)


func _shift(dt: float) -> void:
	grinding = false
	var want := clampi(input.gear_request, -1, spec.top_gear())
	if input.auto_clutch:
		if _shift_clock > 0.0:
			_shift_clock -= dt
			if _shift_clock <= spec.shift_time * 0.45 and gear != _shift_goal:
				_set_gear(_shift_goal)
		elif want != gear and not (want < 0 and speed > 1.5):
			_shift_goal = want
			_shift_clock = spec.shift_time
		return
	_shift_clock = 0.0
	if want == gear:
		return
	if can_engage(want):
		_set_gear(want)
	else:
		grinding = true
		gear_ground.emit()


func _set_gear(g: int) -> void:
	gear = g
	gear_changed.emit(g)


func _clutch(dt: float) -> void:
	var goal := 0.0
	if input.auto_clutch:
		# Road speed, not wheel speed: spinning wheels must not snap the clutch shut.
		var road := absf(speed) / spec.wheel_radius * absf(spec.ratio(gear)) * RPM
		if _shift_clock > 0.0 and gear != _shift_goal or input.quick_handbrake or input.handbrake > 0.3:
			engagement = move_toward(engagement, 0.0, dt * 16.0)
		elif rpm < spec.idle_rpm * 1.2 and input.brake > 0.1 and input.throttle < 0.1:
			# Locked wheels at speed would drag the engine down with them. Open at once, stay open until the brake is off.
			engagement = 0.0
		elif road > spec.idle_rpm * 1.9:
			engagement = move_toward(engagement, 1.0, dt * 8.0)
		else:
			# Launch: slip the clutch so the engine holds its launch revs while the car catches up.
			var hold := lerpf(spec.idle_rpm + 150.0, spec.launch_rpm, input.throttle)
			goal = clampf((rpm - hold * 0.8) / (hold * 0.35), 0.0, 1.0) if input.throttle > 0.02 else 0.0
			goal *= 1.05 / spec.clutch_capacity
			engagement = move_toward(engagement, goal, dt * (12.0 if goal < engagement else 2.5))
	else:
		# A wide, soft bite so a thumbstick can feather it.
		goal = 0.0 if input.quick_handbrake or frozen else pow(clampf((0.92 - input.clutch) / 0.72, 0.0, 1.0), 2.5)
		engagement = move_toward(engagement, goal, dt * 25.0)
	if not engine.running:
		var free := input.auto_clutch or gear == 0 or engagement < 0.15
		starting = starting + dt if free else 0.0
		if starting > 0.5:
			engine.running = true
			engine_omega = maxf(engine_omega, spec.idle_rpm * 0.9 / RPM)
			starting = 0.0
	else:
		starting = 0.0


func _drive(dt: float) -> void:
	var s := spec
	var xf := global_transform
	var basis_now := xf.basis
	var up := basis_now.y
	var h := dt / SUBSTEPS
	var v := linear_velocity
	var w := angular_velocity
	var v_start := v
	var com_world := xf * com
	var radius := s.wheel_radius

	for wheel in wheels:
		var top := xf * wheel.mount
		ground.sample(top.x, top.z, _hit)
		var n := _hit.normal
		var facing := n.dot(up)
		wheel.surface = _hit.surface
		wheel.normal = n
		wheel.bump_speed = 0.0
		var reach := (top.y - _hit.height) * n.y / facing if facing > 0.25 else INF
		var squeeze := s.travel + radius - reach
		wheel.grounded = squeeze > 0.0 and squeeze < 0.9
		if not wheel.grounded:
			wheel.compression = maxf(0.0, wheel.compression - 3.0 * dt)
			wheel.load_n = 0.0
			wheel.slip_long = 0.0
			wheel.slip_lat = 0.0
			wheel.force_lat = 0.0
			wheel.slide = 0.0
			wheel.slip_norm = 0.0
			continue
		wheel.compression = squeeze
		var forward := (-basis_now.z).rotated(up, wheel.steer)
		wheel.fwd = (forward - n * forward.dot(n)).normalized()
		wheel.right = wheel.fwd.cross(n)
		wheel.contact = top - up * reach
		wheel.arm = wheel.contact - com_world

	var ratio := s.ratio(gear)
	var throttle := input.throttle
	if input.auto_clutch and _shift_clock > 0.0 and gear != 0:
		throttle *= 0.15
	var brake := input.brake
	var hand := 1.0 if input.quick_handbrake else input.handbrake
	var clutch_max := engagement * s.clutch_capacity * _peak_torque
	var share_sum := 0.0
	for wheel in wheels:
		share_sum += wheel.driven_share * wheel.driven_share / s.wheel_inertia
	var inv_engine := 1.0 / s.engine_inertia
	var inv_shaft := ratio * ratio * share_sum
	var inv_i := Vector3(1.0 / s.inertia.x, 1.0 / s.inertia.y, 1.0 / s.inertia.z)
	var basis_inv := basis_now.transposed()
	var h_i := h / s.wheel_inertia
	var aligning := 0.0
	var a := wheels[FL]
	var b := wheels[FR]
	var c := wheels[RL]
	var d := wheels[RR]

	for step in SUBSTEPS:
		var air := v.length()
		var force := v * (-0.5 * AIR * s.drag_area * air)
		if s.downforce_area > 0.0:
			force -= up * (0.5 * AIR * s.downforce_area * air * air)
		var torque := Vector3.ZERO
		var roll_front := (a.compression - b.compression) * s.arb_front if a.grounded or b.grounded else 0.0
		var roll_rear := (c.compression - d.compression) * s.arb_rear if c.grounded or d.grounded else 0.0

		for wheel in wheels:
			if not wheel.grounded:
				continue
			var surface := wheel.surface
			var vp := v + w.cross(wheel.arm)
			var vn := vp.dot(wheel.normal)
			var vx := vp.dot(wheel.fwd)
			var vy := vp.dot(wheel.right)
			wheel.compression -= vn * h
			wheel.bump_speed = maxf(wheel.bump_speed, absf(vn))
			var roll := roll_front if wheel.front else roll_rear
			var fz := wheel.spring * wheel.compression - vn * (s.damp_bump if vn < 0.0 else s.damp_rebound) \
					- roll * wheel.side
			var over := wheel.compression - s.travel
			if over > 0.0:
				fz += over * 220000.0
			fz = clampf(fz, 0.0, 40000.0)
			if wheel.compression <= 0.0:
				fz = 0.0
			wheel.load_n = fz

			# Slip builds over the relaxation length. This also gives a tire that can stand still.
			var ax := absf(vx)
			var slide_x := wheel.omega * radius - vx
			var k := h / surface.relaxation
			var fade := 1.0 / (1.0 + ax * k)
			var sx := (wheel.slip_long + slide_x * k) * fade
			var sy := (wheel.slip_lat - vy * k) * fade
			var nx := sx / surface.peak_slip_long
			var ny := sy / surface.peak_slip_lat
			var rho := sqrt(nx * nx + ny * ny)
			var limit := lerpf(1.6, 12.0, minf(1.0, ax * 0.2))
			if rho > limit:
				sx *= limit / rho
				sy *= limit / rho
				rho = limit
			wheel.slip_long = sx
			wheel.slip_lat = sy
			wheel.slip_norm = rho
			var calm := maxf(0.0, 1.0 - ax * 0.3)
			if calm > 0.0:
				sx += slide_x * 0.05 * calm
				sy -= vy * 0.12 * calm
			var f := TireModel.force(sx, sy, fz, surface) * s.tire_grip
			wheel.slide = sqrt(slide_x * slide_x + vy * vy)
			wheel.force_lat = f.y
			if surface.plough > 0.0:
				f.x -= surface.plough * vx
				f.y -= surface.plough * vy
			if wheel.front:
				aligning += f.y * (0.022 + 0.032 * maxf(0.0, 1.0 - rho * 0.7))
			var total := wheel.fwd * f.x + wheel.right * f.y + wheel.normal * fz
			force += total
			torque += wheel.arm.cross(total)
			wheel.omega -= f.x * radius * h_i

		# Engine, clutch and gearbox. The clutch torque is solved so it can never overshoot.
		engine_omega += engine.torque(engine_omega * RPM, throttle, h) * inv_engine * h
		if ratio != 0.0:
			var shaft := 0.0
			for wheel in wheels:
				shaft += wheel.omega * wheel.driven_share
			shaft *= ratio
			var grab := clampf((engine_omega - shaft) / (h * (inv_engine + inv_shaft)), -clutch_max, clutch_max)
			engine_omega -= grab * inv_engine * h
			var out := grab * ratio * (s.efficiency if grab > 0.0 else 1.0)
			for wheel in wheels:
				wheel.omega += out * wheel.driven_share * h_i
			if s.drive != CarSpec.Drive.REAR:
				_lock(a, b, s.diff_preload + s.diff_lock * absf(out) * (a.driven_share * 2.0), h_i)
			if s.drive != CarSpec.Drive.FRONT:
				_lock(c, d, s.diff_preload + s.diff_lock * absf(out) * (c.driven_share * 2.0), h_i)
			if s.drive == CarSpec.Drive.ALL and hand < 0.3:
				_lock_axles(s.diff_preload + s.centre_lock * absf(out), h_i)
		engine_omega = maxf(engine_omega, 0.0)

		for wheel in wheels:
			var hold := brake * wheel.brake_max + hand * wheel.handbrake_max
			if wheel.grounded:
				hold += wheel.surface.rolling_resistance * wheel.load_n * radius
			wheel.omega = move_toward(wheel.omega, 0.0, hold * h_i)

		v += (force / s.mass + Vector3(0.0, -GRAVITY, 0.0)) * h
		w += basis_now * ((basis_inv * torque) * inv_i) * h

	for wheel in wheels:
		wheel.spin = fposmod(wheel.spin + wheel.omega * dt, TAU)
	steer_torque = aligning / SUBSTEPS * deg_to_rad(s.max_steer_deg) / (steer_range * 0.5)

	if engine.running and engine_omega * RPM < 380.0:
		engine.running = false
		stalled.emit()

	acceleration = acceleration.lerp((v - v_start) / dt * basis_now, 0.12)
	local_velocity = v * basis_now
	linear_velocity = v
	angular_velocity = w


## Limited slip between two wheels: pulls their speeds together up to a torque limit.
func _lock(p: WheelState, q: WheelState, limit: float, h_i: float) -> void:
	var t := clampf((p.omega - q.omega) * 0.5 / h_i, -limit, limit)
	p.omega -= t * h_i
	q.omega += t * h_i


func _lock_axles(limit: float, h_i: float) -> void:
	var diff := (wheels[0].omega + wheels[1].omega - wheels[2].omega - wheels[3].omega) * 0.5
	var t := clampf(diff * 0.5 / h_i, -limit * 0.5, limit * 0.5)
	wheels[0].omega -= t * h_i
	wheels[1].omega -= t * h_i
	wheels[2].omega += t * h_i
	wheels[3].omega += t * h_i
