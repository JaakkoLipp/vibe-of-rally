class_name Palette
## One small texture holds every colour in the game. Each named row is a gradient from dark (left) to
## light (right). Meshes point their UVs at a row and a shade. Seasons swap the texture, not the meshes.
## Built in code so the colours stay editable here. A look (one per track) swaps the rows that differ.

const WIDTH := 16

## name: [summer dark, summer light, winter dark, winter light]. Two entries = same in both seasons.
const ROWS := {
	# Ground
	tarmac = ["4a4357", "7a7088", "8f97b8", "d5dcec"],
	tarmac_worn = ["5a5166", "8f8499", "a3abc8", "e2e8f4"],
	gravel = ["a9744f", "dfb083", "b3bcd8", "f2f5fb"],
	gravel_rut = ["8d5c41", "bd8a63", "93a0c4", "cfd8ea"],
	verge = ["97713f", "cda15a", "b9c3dd", "f4f7fc"],
	grass = ["6f7a37", "b9b056", "c3cce3", "fafcff"],
	grass_dry = ["a8853a", "e3bd62", "cdd5e8", "ffffff"],
	earth = ["70503f", "a47c5c", "7d7f9c", "b4b9d2"],
	hill = ["5c6b4a", "a39d5e", "aab6d6", "eef2fa"],
	hill_far = ["8a7f86", "c9a291", "9dabd0", "cdd7ec"],
	rock = ["6d6470", "b4a6a6", "6f7896", "c0c8dd"],
	line_white = ["d9cfc6", "fff6e8", "ccd3e6", "ffffff"],
	curb_red = ["a3342f", "e0584a", "9c3d4d", "dd6b73"],
	# Plants
	trunk = ["4f3530", "8a6250", "453e55", "7d748c"],
	pine = ["1f4a48", "4c8470", "2a4a5e", "7fa3b0"],
	pine_tip = ["33685c", "7aa883", "a8bcd2", "ffffff"],
	leaf_gold = ["b8722a", "f2b04a", "8a86a8", "dcd9ea"],
	leaf_rust = ["9c3f2c", "e57a4b", "7d7198", "cfc6dc"],
	leaf_olive = ["56683a", "9fa656", "8fa0ba", "d9e2ee"],
	birch = ["b7aaa2", "f6ece0", "a9adc4", "f3f5fb"],
	# Sky and light
	sky_low = ["f0b48c", "f9d3a8", "cfd0ea", "f0e4ee"],
	sky_high = ["7fa7b5", "c4c9bb", "7f9dcb", "b9c8e6"],
	sun = ["ffe2a8", "fff8e0", "ffe9d8", "fffaf4"],
	# Trackside
	wood = ["7c5138", "c08c5f"],
	metal = ["6a7079", "bcc4c9"],
	tyre_stack = ["2b2a33", "4e4c59"],
	banner_teal = ["1f6f73", "46aba5"],
	banner_sand = ["cf9a55", "f6d597"],
	banner_red = ["a8342f", "e65b48"],
	banner_navy = ["26304f", "4a5b86"],
	tent = ["d8cbb8", "fbf3e4"],
	hay = ["b98a35", "ecc668"],
	spray_dust = ["c08e66", "efcba2", "dfe5f3", "ffffff"],
	# Paint, one pair of rows per livery
	paint_0 = ["b4382c", "ec6a4c"],
	accent_0 = ["efe3cf", "fff8ea"],
	paint_1 = ["1d6a74", "3fa6a6"],
	accent_1 = ["e98a35", "ffb765"],
	paint_2 = ["e0b23a", "ffdf7a"],
	accent_2 = ["2f3550", "56608a"],
	paint_3 = ["ddd6cb", "fffaf0"],
	accent_3 = ["2e6bb0", "63a2dd"],
	paint_4 = ["2c3357", "5465a0"],
	accent_4 = ["e35d6a", "ff96a0"],
	paint_5 = ["4d7a3e", "8db866"],
	accent_5 = ["f3e9d2", "fffaf0"],
	# Car parts
	glass = ["1b2430", "4a6274"],
	black = ["17171c", "3d3d47"],
	rubber = ["1a191e", "35343c"],
	chrome = ["8f979e", "f0f3f2"],
	rim_white = ["c9c4ba", "fdf8ee"],
	rim_gold = ["a47a2e", "e9c063"],
	rim_dark = ["33343c", "6a6c77"],
	lamp = ["f3e3b5", "fffdf0"],
	lamp_red = ["a31f22", "ff5a4d"],
	lamp_amber = ["d47a1b", "ffc05a"],
	mud = ["7b5640", "a88263"],
	# Cockpit
	dash = ["22232b", "4a4c58"],
	dash_warm = ["4b3529", "8d6a50"],
	dash_grey = ["4c505a", "8b919c"],
	fabric = ["3a3440", "6f6675"],
	fabric_red = ["7e2627", "bd4a43"],
	fabric_blue = ["27405f", "4e739b"],
	leather = ["33231d", "6e4c3b"],
	alu = ["80868c", "d9dee0"],
	bolt = ["585d64", "c9ced2"],
	gauge_face = ["101116", "2a2b33"],
	gauge_ivory = ["d8ccb2", "f8efd8"],
	ink = ["15161b", "24252c"],
	text = ["d8d2c4", "fffbee"],
	needle = ["d4472f", "ff7a52"],
	switch_red = ["9f2521", "ea5a45"],
	switch_green = ["2f7a4a", "6fc98a"],
	switch_amber = ["b06f1a", "f7b84a"],
	cage = ["c5bfb3", "f7f2e6"],
	carbon = ["1c1d22", "33353d"],
	wood_rim = ["6b3f22", "b57a46"],
	glove = ["8a5a34", "d59a5e"],
	glove_cuff = ["2c2c36", "5a5a69"],
	screen = ["0c1a1c", "173335"],
	screen_ink = ["6fe0c0", "c9fff0"],
	# Sea and shore
	sea_shallow = ["3db4a8", "7fe0c6", "5f98a8", "9cc8d0"],
	sea_mid = ["1f8290", "43a9ac", "43758f", "6f9fb2"],
	sea_deep = ["17627c", "2d879a", "31597a", "527d9a"],
	foam = ["d6ede6", "ffffff", "d5e2ee", "ffffff"],
	beach = ["c4a679", "eed9aa", "c4cce0", "eef2fb"],
	# Layered rock
	rock_a = ["8a3233", "c4563f", "6e3f5a", "a96a78"],
	rock_b = ["b4532f", "ec8a4b", "8e5566", "c98d8c"],
	rock_c = ["bf7c58", "eeab7a", "b79aaa", "ead2d0"],
	rock_top = ["b5643f", "e6975f", "cdd3e8", "ffffff"],
}

## What a look changes. Same layout as ROWS.
const LOOKS := {
	&"coast": {
		tarmac = ["3b4560", "68738f", "8b98b8", "d2dded"],
		tarmac_worn = ["4a5672", "808aa3", "9fadc8", "e0e8f4"],
		gravel = ["ad8a64", "e6ca9a", "b4c0d8", "f1f6fb"],
		gravel_rut = ["91704e", "c6a57a", "a8b8d2", "dce6f2"],
		verge = ["b39862", "ead59a", "b7c6dc", "f4f8fc"],
		grass = ["6d9444", "bdd36c", "c2d2e4", "fbfdff"],
		grass_dry = ["99a44e", "e2da84", "cddae8", "ffffff"],
		earth = ["8a6a55", "c19c7a", "7b879e", "b6c2d6"],
		hill = ["4c7d66", "9fbf7a", "9fbad0", "e6f0f8"],
		hill_far = ["5f8a9e", "a4c4cc", "8faac8", "c8dcea"],
		rock = ["77707e", "d0bcae", "6b7a90", "bfccda"],
		curb_red = ["b4443c", "f0705c", "a2434f", "e06f74"],
		trunk = ["573a33", "976851", "46425a", "7f7890"],
		pine = ["1b504f", "418b72", "24505c", "6f9ca6"],
		pine_tip = ["2c6b60", "6cac7b", "a6c4d2", "ffffff"],
		leaf_gold = ["46804a", "a2c75c", "88a4b0", "d8e8ea"],
		leaf_rust = ["c2525a", "f7937a", "a06a80", "e0b0bc"],
		leaf_olive = ["3b6c46", "8ab25e", "86a4ae", "d4e6e8"],
		sky_low = ["b9e0dd", "eaf3e4", "c4dbe6", "f0ece8"],
		sky_high = ["3b8db4", "8ac8d4", "6f9cc4", "abc8e0"],
		sun = ["fff0c8", "fffdf2", "fff0e0", "fffaf4"],
		banner_teal = ["136f78", "2fb3ad"],
		banner_sand = ["e0b473", "fbe2ae"],
		banner_red = ["c2473e", "f67a64"],
		banner_navy = ["164a60", "2a718a"],
		spray_dust = ["c9a87c", "f2dcb4", "dfe8f3", "ffffff"],
	},
	&"canyon": {
		tarmac = ["6c5668", "a48a96", "9a90ba", "d9d4ea"],
		tarmac_worn = ["7d6474", "b89aa2", "ada3c8", "e6e0f2"],
		gravel = ["b88c76", "eec4a0", "bcb0d0", "f6eef8"],
		gravel_rut = ["8c6260", "c4948a", "9c8fb8", "d6cae2"],
		verge = ["8c4436", "c26c48", "bdaaca", "f6ecf4"],
		grass = ["b0503a", "e07c50", "c9b6d0", "fbf2f6"],
		grass_dry = ["c4662f", "f4a45c", "d8c6da", "fff8fa"],
		earth = ["6c2c31", "a84e40", "755276", "b08aa6"],
		hill = ["86363a", "cb6446", "876090", "cfa6bc"],
		hill_far = ["80506f", "c67f89", "8c74a8", "c4a8c6"],
		rock = ["7a393c", "c76c54", "6f5478", "b894ac"],
		trunk = ["46303a", "7d5b58", "46374e", "80687c"],
		birch = ["7b646a", "c3a89c", "8c7c94", "cdbfd0"],
		leaf_gold = ["5f7050", "b0b87c", "77789a", "d2cbdc"],
		leaf_rust = ["94532f", "d89650", "8d6a82", "dcc0cc"],
		leaf_olive = ["8d7750", "d2b878", "968aa6", "e4dae8"],
		sky_low = ["e79488", "f8bfa0", "cdaacb", "f4d6da"],
		sky_high = ["544f86", "a283a4", "6c6aaa", "a8a0d0"],
		sun = ["ffbf74", "ffe4b4", "ffd8bc", "fff2e6"],
		banner_teal = ["1f6a72", "4ab0a6"],
		banner_sand = ["d9a25c", "fbd596"],
		banner_red = ["9a2c33", "d84a45"],
		banner_navy = ["38264c", "63457a"],
		tent = ["d9c3a4", "faebd0"],
		spray_dust = ["bb6f50", "eeb488", "e0d8ee", "ffffff"],
	},
}

static var _index := {}
static var _textures := {}


static func row(name: StringName) -> int:
	if _index.is_empty():
		var i := 0
		for key in ROWS:
			_index[StringName(key)] = i
			i += 1
	assert(_index.has(name), "no palette row " + name)
	return _index.get(name, 0)


## UV for a colour. shade: 0 = dark end, 1 = light end.
static func uv(name: StringName, shade := 0.6) -> Vector2:
	return Vector2(lerpf(0.5 / WIDTH, 1.0 - 0.5 / WIDTH, clampf(shade, 0.0, 1.0)), (row(name) + 0.5) / ROWS.size())


static func colour(name: StringName, shade := 0.6, winter := false, look := &"autumn") -> Color:
	var c: Array = LOOKS.get(look, {}).get(String(name), ROWS[String(name)])
	var o := 2 if winter and c.size() > 2 else 0
	return Color.html(c[o]).lerp(Color.html(c[o + 1]), shade)


static func texture(winter: bool, look := &"autumn") -> ImageTexture:
	var id := [look, winter]
	if not _textures.has(id):
		var image := Image.create_empty(WIDTH, ROWS.size(), false, Image.FORMAT_RGB8)
		var y := 0
		for key in ROWS:
			for x in WIDTH:
				image.set_pixel(x, y, colour(key, x / (WIDTH - 1.0), winter, look))
			y += 1
		_textures[id] = ImageTexture.create_from_image(image)
	return _textures[id]
