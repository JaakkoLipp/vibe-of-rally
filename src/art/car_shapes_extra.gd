class_name CarShapesExtra
## The noses, tails and bodywork of the unlockable cars. Names and shapes are spoofs: no real badges or liveries.
## Uses the small tools of CarShapes.


## What shows below the belt, which the driver never sees of their own car.
static func ends(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	match d.kind:
		&"wedge":
			_wedge_ends(b, d, livery)
		&"lionne":
			_lionne_ends(b, d, livery)
		&"pleiad":
			_pleiad_ends(b, d, livery)
		&"vierwerk":
			_vierwerk_ends(b, d, livery)


## Parts that stand above the belt, on the player's car too. Nothing here may reach the sight line to the road,
## and the player's car takes no part that would face into its cabin.
static func body_work(b: MeshBuilder, d: Dictionary, livery: int, is_player: bool) -> void:
	b.place(Vector3.ZERO)
	var paint := StringName("paint_%d" % livery)
	var accent := StringName("accent_%d" % livery)
	match d.kind:
		&"wedge":
			# Lids of the pop-up lamps, and slats over the engine behind the cabin.
			for side: float in [-1.0, 1.0]:
				var z: float = -d.L + 0.34
				b.paint(accent, 0.55)
				b.box(Vector3(0.3, 0.014, 0.2), Vector3(side * 0.42, CarShapes.top_y(d, z) + 0.012, z), 0.005)
			b.paint(&"black", 0.3)
			for k in 4:
				var z: float = d.rb + 0.14 + k * 0.17
				if z < d.L - 0.3:
					b.box(Vector3(d.W * 1.15, 0.02, 0.09), Vector3(0, CarShapes.top_y(d, z) + 0.03, z), 0.006)
			b.paint(accent, 0.7)
			b.box(Vector3(d.W * 1.75, 0.045, 0.14), Vector3(0, CarShapes.top_y(d, d.L - 0.1) + 0.04, d.L - 0.1), 0.012)
			if not is_player:
				b.paint(paint, 0.75)
				b.box(Vector3(d.tw * 1.95, 0.035, 0.16), Vector3(0, d.H - 0.03, d.rt + 0.03), 0.012)
		&"lionne":
			if not is_player:
				# A big roof spoiler.
				b.paint(accent, 0.6)
				b.box(Vector3(d.tw * 2.05, 0.035, 0.24), Vector3(0, d.H - 0.02, d.rt + 0.06), 0.012)
				b.paint(&"black", 0.5)
				for side: float in [-1.0, 1.0]:
					b.box(Vector3(0.025, 0.1, 0.22), Vector3(side * d.tw * 1.02, d.H - 0.06, d.rt + 0.05), 0.008)
		&"pleiad":
			# The bonnet scoop, low and wide in the middle.
			var z: float = d.sb - 0.3
			var y := CarShapes.top_y(d, z) + 0.022
			b.paint(paint, 0.7)
			b.box(Vector3(0.34, 0.035, 0.26), Vector3(0, y, z), 0.012)
			b.paint(&"black", 0.15)
			CarShapes._face_front(b, z - 0.132)
			CarShapes._plate(b, Vector3(0, y, 0), 0.27, 0.022, 0.0)
			# A wing on two posts over the boot.
			b.place(Vector3.ZERO)
			var tail: float = d.L - 0.17
			var deck := CarShapes.top_y(d, tail)
			var high: float = d.H - 0.3
			b.paint(paint, 0.75)
			b.box(Vector3(d.W * 1.7, 0.04, 0.2), Vector3(0, high, tail), 0.012)
			for side: float in [-1.0, 1.0]:
				b.paint(&"black", 0.5)
				b.box(Vector3(0.045, high - deck, 0.1), Vector3(side * d.W * 0.55, (high + deck) * 0.5, tail), 0.012)
				b.paint(paint, 0.55)
				b.box(Vector3(0.025, 0.11, 0.23), Vector3(side * d.W * 0.86, high, tail), 0.01)
		&"vierwerk":
			# Bonnet slats, flat: anything raised here would hide the road.
			b.paint(&"black", 0.2)
			for side: float in [-1.0, 1.0]:
				for k in 3:
					var at: float = -d.a - 0.04 + k * 0.11
					var x: float = side * 0.36
					var y0 := CarShapes.top_y(d, at) + 0.009
					var y1 := CarShapes.top_y(d, at + 0.06) + 0.009
					b.quad(Vector3(x - 0.12, y1, at + 0.06), Vector3(x + 0.12, y1, at + 0.06),
							Vector3(x + 0.12, y0, at), Vector3(x - 0.12, y0, at))
			# A second, higher blade over the tall wing.
			var z: float = d.L - 0.2
			b.paint(accent, 0.65)
			b.box(Vector3(d.W * 1.6, 0.028, 0.12), Vector3(0, d.H - 0.012, z), 0.008)
			b.paint(&"black", 0.5)
			for side: float in [-1.0, 1.0]:
				b.box(Vector3(0.025, 0.07, 0.08), Vector3(side * d.W * 0.74, d.H - 0.055, z), 0.006)
	b.place(Vector3.ZERO)


## What would be missed from the simple body when it takes over at a distance.
static func far_parts(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	b.place(Vector3.ZERO)
	match d.kind:
		&"wedge":
			b.paint(StringName("accent_%d" % livery), 0.7)
			b.box(Vector3(d.W * 1.75, 0.05, 0.14), Vector3(0, CarShapes.top_y(d, d.L - 0.1) + 0.04, d.L - 0.1))
			CarShapes._face_back(b, d.L - 0.015)
			b.paint(&"black", 0.25)
			CarShapes._plate(b, Vector3(0, 0.6, 0), d.W * 1.5, 0.18, 0.0)
		&"lionne":
			b.paint(StringName("accent_%d" % livery), 0.6)
			b.box(Vector3(d.tw * 2.05, 0.04, 0.24), Vector3(0, d.H - 0.02, d.rt + 0.06))
	b.place(Vector3.ZERO)


## The rear bumper sits higher on some, so that the exhaust and the tow ring stay in sight below it.
static func _bumpers(b: MeshBuilder, d: Dictionary, row: StringName, y: float, height: float, rear := 0.0) -> void:
	b.place(Vector3.ZERO)
	b.paint(row, 0.6)
	var front: float = CarShapes.side_x(d, -d.L + 0.03) - 0.045
	var back: float = CarShapes.side_x(d, d.L - 0.03) - 0.045
	b.box(Vector3(front * 2.0 + 0.1, height, 0.085), Vector3(0, y, -d.L + 0.028), 0.026)
	b.box(Vector3(back * 2.0 + 0.1, height, 0.085), Vector3(0, rear if rear > 0.0 else y, d.L - 0.028), 0.026)


static func _name_plate(b: MeshBuilder, d: Dictionary, name: String, y: float, plate: StringName, ink: StringName) -> void:
	CarShapes._face_back(b, d.L - 0.03 + 0.02)
	b.paint(plate, 0.8 if plate == &"gauge_ivory" else 0.3)
	CarShapes._plate(b, Vector3(0, y, 0), 0.4, 0.085, 0.006, 0.012)
	CarShapes._face_back(b, d.L - 0.03 + 0.024)
	b.paint(ink, 0.3 if ink == &"ink" else 0.85)
	b.text(name, Vector3(0, y, 0), 0.046)
	b.place(Vector3.ZERO)


## Low slim lamps under a pointed nose, four spot lamps on a bar, round tail lamps in a black panel.
static func _wedge_ends(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	var zf: float = -d.L + 0.03
	var w: float = CarShapes.side_x(d, zf) - 0.045
	for side: float in [-1.0, 1.0]:
		CarShapes._face_front(b, zf - 0.016)
		CarShapes._lamp(b, &"lamp_amber", 0.7, 0.35)
		CarShapes._plate(b, Vector3(side * (w - 0.11), 0.37, 0), 0.17, 0.045, 0.012)
		b.glow = 0.0
	for k in 4:
		var x: float = (k - 1.5) * 0.2
		CarShapes._face_front(b, zf - 0.035)
		b.paint(&"chrome", 0.7)
		CarShapes._round(b, Vector3(x, 0.36, 0), 0.07, 0.035, 10)
		CarShapes._face_front(b, zf - 0.04)
		CarShapes._lamp(b, &"lamp", 0.8, 0.6)
		CarShapes._round(b, Vector3(x, 0.36, 0), 0.052, 0.0, 10)
		b.glow = 0.0
	_bumpers(b, d, &"black", 0.265, 0.06, 0.37)
	var zb: float = d.L - 0.03
	var wb: float = CarShapes.side_x(d, zb) - 0.045
	CarShapes._face_back(b, zb + 0.008)
	b.paint(&"black", 0.25)
	CarShapes._plate(b, Vector3(0, 0.6, 0), wb * 2.0 - 0.06, 0.2, 0.012, 0.04)
	for side: float in [-1.0, 1.0]:
		for k in 2:
			CarShapes._face_back(b, zb + 0.024)
			CarShapes._lamp(b, &"lamp_red" if k == 0 else &"lamp_amber", 0.6, 0.45)
			CarShapes._round(b, Vector3(side * (wb - 0.14 - k * 0.15), 0.6, 0), 0.062, 0.012, 10)
			b.glow = 0.0
	_name_plate(b, d, "LANZA", 0.455, &"gauge_ivory", &"ink")


## Square lamps in a narrow grille, a dark scoop ahead of each rear wheel, upright tail lamps.
static func _lionne_ends(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	var zf: float = -d.L + 0.03
	var w: float = CarShapes.side_x(d, zf) - 0.045
	CarShapes._face_front(b, zf - 0.012)
	b.paint(&"black", 0.3)
	CarShapes._plate(b, Vector3(0, 0.49, 0), w * 2.0 - 0.04, 0.12, 0.012, 0.03)
	for side: float in [-1.0, 1.0]:
		CarShapes._face_front(b, zf - 0.026)
		CarShapes._lamp(b, &"lamp", 0.7, 0.6)
		CarShapes._plate(b, Vector3(side * (w - 0.13), 0.49, 0), 0.19, 0.085, 0.012, 0.026)
		b.glow = 0.0
		CarShapes._face_front(b, zf - 0.03)
		CarShapes._lamp(b, &"lamp", 0.9, 0.7)
		CarShapes._round(b, Vector3(side * 0.16, 0.41, 0), 0.048, 0.02, 8)
		b.glow = 0.0
		# The scoop that feeds the engine.
		var z: float = d.a - d.Ra - d.band - 0.062
		CarShapes._face_side(b, side, CarShapes.side_x(d, z) + 0.012)
		b.paint(&"black", 0.2)
		CarShapes._plate(b, Vector3(-side * z, 0.55, 0), 0.1, 0.2, 0.02, 0.03)
		b.paint(StringName("accent_%d" % livery), 0.6)
		CarShapes._face_side(b, side, CarShapes.side_x(d, z) + 0.016)
		for k in 3:
			CarShapes._plate(b, Vector3(-side * z, 0.49 + k * 0.06, 0), 0.085, 0.012, 0.0)
	_bumpers(b, d, &"black", 0.31, 0.1, 0.38)
	var zb: float = d.L - 0.03
	var wb: float = CarShapes.side_x(d, zb) - 0.045
	CarShapes._face_back(b, zb + 0.01)
	b.paint(&"black", 0.3)
	CarShapes._plate(b, Vector3(0, 0.62, 0), wb * 2.0 - 0.04, 0.19, 0.012, 0.02)
	for side: float in [-1.0, 1.0]:
		CarShapes._face_back(b, zb + 0.022)
		CarShapes._lamp(b, &"lamp_red", 0.6, 0.45)
		CarShapes._plate(b, Vector3(side * (wb - 0.11), 0.62, 0), 0.16, 0.14, 0.01, 0.015)
		b.glow = 0.0
	_name_plate(b, d, "LIONNE", 0.62, &"black", &"text")


## Big rounded lamps beside a split grille, round fog lamps low down, a three-box tail.
static func _pleiad_ends(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	var zf: float = -d.L + 0.03
	var w: float = CarShapes.side_x(d, zf) - 0.045
	for side: float in [-1.0, 1.0]:
		CarShapes._face_front(b, zf - 0.02)
		b.paint(&"chrome", 0.7)
		CarShapes._plate(b, Vector3(side * (w - 0.16), 0.51, 0), 0.26, 0.13, 0.02, 0.05)
		CarShapes._face_front(b, zf - 0.025)
		CarShapes._lamp(b, &"lamp", 0.8, 0.6)
		CarShapes._plate(b, Vector3(side * (w - 0.16), 0.51, 0), 0.22, 0.095, 0.0, 0.04)
		b.glow = 0.0
		CarShapes._face_front(b, zf - 0.035)
		CarShapes._lamp(b, &"lamp_amber", 0.8, 0.55)
		CarShapes._round(b, Vector3(side * (w - 0.14), 0.37, 0), 0.06, 0.025, 10)
		b.glow = 0.0
	CarShapes._face_front(b, zf - 0.014)
	b.paint(&"black", 0.2)
	CarShapes._plate(b, Vector3(0, 0.51, 0), 0.34, 0.085, 0.01, 0.02)
	CarShapes._plate(b, Vector3(0, 0.34, 0), 0.62, 0.13, 0.01, 0.04)
	_bumpers(b, d, StringName("paint_%d" % livery), 0.25, 0.09, 0.37)
	var zb: float = d.L - 0.03
	var wb: float = CarShapes.side_x(d, zb) - 0.045
	for side: float in [-1.0, 1.0]:
		# A dark surround, or red lamps vanish on red paint.
		CarShapes._face_back(b, zb + 0.012)
		b.paint(&"black", 0.3)
		CarShapes._plate(b, Vector3(side * (wb - 0.15), 0.64, 0), 0.29, 0.155, 0.006, 0.05)
		CarShapes._face_back(b, zb + 0.02)
		CarShapes._lamp(b, &"lamp_red", 0.65, 0.45)
		CarShapes._plate(b, Vector3(side * (wb - 0.15), 0.64, 0), 0.25, 0.12, 0.014, 0.04)
		CarShapes._face_back(b, zb + 0.023)
		CarShapes._lamp(b, &"lamp", 0.8, 0.4)
		CarShapes._round(b, Vector3(side * (wb - 0.13), 0.64, 0), 0.032, 0.0, 8)
		b.glow = 0.0
	_name_plate(b, d, "PLEIAD", 0.64, &"gauge_ivory", &"ink")


## A flat face with four square lamps, a deep splitter, a full-width tail band.
static func _vierwerk_ends(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	var accent := StringName("accent_%d" % livery)
	var zf: float = -d.L + 0.03
	var w: float = CarShapes.side_x(d, zf) - 0.045
	CarShapes._face_front(b, zf - 0.012)
	b.paint(&"black", 0.3)
	CarShapes._plate(b, Vector3(0, 0.52, 0), w * 2.0 - 0.02, 0.16, 0.014, 0.02)
	for side: float in [-1.0, 1.0]:
		for k in 2:
			CarShapes._face_front(b, zf - 0.024)
			CarShapes._lamp(b, &"lamp", 0.8 - 0.3 * k, 0.6)
			CarShapes._plate(b, Vector3(side * (w - 0.11 - k * 0.17), 0.52, 0), 0.15, 0.11, 0.01, 0.012)
			b.glow = 0.0
	# Splitter and its end plates.
	b.place(Vector3.ZERO)
	b.paint(accent, 0.55)
	b.box(Vector3(w * 2.0 + 0.16, 0.035, 0.14), Vector3(0, 0.19, -d.L + 0.06), 0.01)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(0.03, 0.17, 0.16), Vector3(side * (w + 0.06), 0.27, -d.L + 0.075), 0.01)
	_bumpers(b, d, &"black", 0.37, 0.11)
	var zb: float = d.L - 0.03
	var wb: float = CarShapes.side_x(d, zb) - 0.045
	CarShapes._face_back(b, zb + 0.006)
	b.paint(&"black", 0.3)
	CarShapes._plate(b, Vector3(0, 0.66, 0), wb * 2.0, 0.21, 0.006, 0.025)
	CarShapes._face_back(b, zb + 0.012)
	b.paint(&"lamp_red", 0.35)
	CarShapes._plate(b, Vector3(0, 0.66, 0), wb * 2.0 - 0.04, 0.17, 0.012, 0.02)
	for side: float in [-1.0, 1.0]:
		CarShapes._face_back(b, zb + 0.022)
		CarShapes._lamp(b, &"lamp_red", 0.7, 0.5)
		CarShapes._plate(b, Vector3(side * (wb - 0.14), 0.66, 0), 0.22, 0.12, 0.008, 0.012)
		b.glow = 0.0
	_name_plate(b, d, "VIERWERK", 0.66, &"black", &"text")
