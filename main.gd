extends Node2D

const T := 64
const HUD_H := 48
const BRZINA_IGRACA := 220.0
const BRZINA_NEPRIJATELJA := 140.0   # veći broj = teža igra
const ZIVOTI := 4
const CILJ := 20
const SMJEROVI: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var redci: PackedStringArray = []
var datoteka := ""
var svijet: Node2D
var sloj := CanvasLayer.new()
var hud: Label
var poruka: Label
var igrac := {}
var neprijatelji: Array = []
var novcici := {}          # polje -> AnimatedSprite2D
var izlaz := Vector2i(-1, -1)
var izlaz_sprite: Sprite2D
var zivoti := ZIVOTI
var skupljeno := 0
var potrebno := CILJ
var stanje := "izbornik"   # izbornik, igra, kraj
var cekanje := 0.0

func _ready() -> void:
	add_child(sloj)
	izbornik()

func tekst(t: String, y: float, velicina: int) -> Label:
	var l := Label.new()
	l.text = t
	l.position = Vector2(0, y)
	l.size = Vector2(1216, 60)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", velicina)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	sloj.add_child(l)
	return l

func ocisti() -> void:
	for c in sloj.get_children():
		c.queue_free()
	if svijet:
		svijet.queue_free()
		svijet = null

func izbornik(greska := "") -> void:
	ocisti()
	stanje = "izbornik"
	tekst("LABIRINT", 150, 56)
	tekst("Skupi 20 novčića i pronađi izlaz!", 240, 24)
	for i in [1, 2]:
		var b := Button.new()
		b.text = "Labirint %d" % i
		b.position = Vector2(458, 240 + i * 90)
		b.size = Vector2(300, 64)
		b.add_theme_font_size_override("font_size", 28)
		b.pressed.connect(pokreni.bind("res://labirinti/labirint%d.txt" % i))
		sloj.add_child(b)
		if i == 1:
			b.grab_focus()
	tekst("Kretanje: WASD ili strelice   |   Esc: izbornik", 540, 20)
	tekst(greska, 600, 22)

func slika(ime: String) -> Texture2D:
	return load("res://slike/%s.png" % ime)

func sprite(ime: String, polje: Vector2i) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = slika(ime)
	s.position = centar(polje)
	svijet.add_child(s)
	return s

func centar(p: Vector2i) -> Vector2:
	return Vector2(p * T) + Vector2(T, T) / 2.0

func lik(ime: String, polje: Vector2i) -> Dictionary:
	var s := sprite(ime, polje)
	s.z_index = 2
	return {"s": s, "polje": polje, "cilj": polje, "start": polje}

func pokreni(put: String) -> void:
	if not FileAccess.file_exists(put):
		izbornik("Ne postoji datoteka " + put)
		return
	ocisti()
	datoteka = put
	redci = FileAccess.get_file_as_string(put).replace("\r", "").strip_edges().to_upper().split("\n")
	svijet = Node2D.new()
	add_child(svijet)
	igrac = {}
	neprijatelji.clear()
	novcici.clear()
	izlaz = Vector2i(-1, -1)
	var animacija := SpriteFrames.new()
	animacija.set_animation_speed("default", 8)
	for i in range(1, 5):
		animacija.add_frame("default", slika("novcic%d" % i))
	var sirina := 1
	for y in redci.size():
		sirina = maxi(sirina, redci[y].length())
		for x in redci[y].length():
			var p := Vector2i(x, y)
			match redci[y][x]:
				"L": sprite("zid_lijevi", p)
				"S": sprite("zid_srednji", p)
				"D": sprite("zid_desni", p)
				"P": igrac = lik("igrac", p)
				"1", "2", "3":
					var n := lik("neprijatelj" + redci[y][x], p)
					n["vrsta"] = int(redci[y][x])
					neprijatelji.append(n)
				"N":
					var a := AnimatedSprite2D.new()
					a.sprite_frames = animacija
					a.position = centar(p)
					svijet.add_child(a)
					a.play()
					novcici[p] = a
				"X":
					izlaz = p
					izlaz_sprite = sprite("izlaz", p)
					izlaz_sprite.modulate = Color(0.35, 0.35, 0.35)
	if igrac.is_empty() or izlaz.x < 0:
		izbornik("U labirintu mora biti igrač (P) i izlaz (X).")
		return
	# prilagodi veličinu labirinta prozoru
	var dim := Vector2(sirina, redci.size()) * T
	var mjerilo := minf(1216.0 / dim.x, 704.0 / dim.y)
	svijet.scale = Vector2(mjerilo, mjerilo)
	svijet.position = Vector2((1216 - dim.x * mjerilo) / 2.0, HUD_H)
	zivoti = ZIVOTI
	skupljeno = 0
	potrebno = mini(CILJ, novcici.size())
	hud = tekst("", 6, 24)
	poruka = tekst("", 340, 40)
	stanje = "igra"
	cekanje = 1.0
	osvjezi_hud()

func osvjezi_hud() -> void:
	hud.text = "Životi: %d     Novčići: %d / %d" % [zivoti, skupljeno, potrebno]

func slobodno(p: Vector2i) -> bool:
	if p.y < 0 or p.y >= redci.size() or p.x < 0 or p.x >= redci[p.y].length():
		return false
	return not redci[p.y][p.x] in ["L", "S", "D"]

# pomiče lik prema sljedećem polju; vraća true kad stigne
func pomakni(l: Dictionary, brzina: float, delta: float) -> bool:
	var meta := centar(l["cilj"])
	l["s"].position = l["s"].position.move_toward(meta, brzina * delta)
	if l["s"].position.is_equal_approx(meta):
		l["polje"] = l["cilj"]
		return true
	return false

func tipka(a: Key, b: Key) -> bool:
	return Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b)

# udaljenosti od cilja do svih polja (pretraživanje u širinu)
func udaljenosti(od: Vector2i) -> Dictionary:
	var d := {od: 0}
	var red: Array[Vector2i] = [od]
	var i := 0
	while i < red.size():
		var p := red[i]
		i += 1
		for s in SMJEROVI:
			if slobodno(p + s) and not d.has(p + s):
				d[p + s] = d[p] + 1
				red.append(p + s)
	return d

func odaberi_polje(n: Dictionary) -> void:
	var moguca: Array[Vector2i] = []
	for s in SMJEROVI:
		if slobodno(n["polje"] + s):
			moguca.append(n["polje"] + s)
	if moguca.is_empty():
		return
	# 1 crveni: stalno lovi, 2 plavi: presreće, 3 zeleni: često luta
	var nasumicnost: float = [0.15, 0.25, 0.55][n["vrsta"] - 1]
	if randf() < nasumicnost:
		n["cilj"] = moguca.pick_random()
		return
	var meta: Vector2i = igrac["polje"]
	if n["vrsta"] == 2:
		var naprijed: Vector2i = meta + (igrac["cilj"] - igrac["polje"]) * 3
		if slobodno(naprijed) and naprijed != n["polje"]:
			meta = naprijed
	var d := udaljenosti(meta)
	var najbolje: Vector2i = moguca[0]
	for p in moguca:
		if d.get(p, 9999) < d.get(najbolje, 9999):
			najbolje = p
	n["cilj"] = najbolje

func _process(delta: float) -> void:
	if stanje != "igra":
		return
	if cekanje > 0:
		cekanje -= delta
		if cekanje <= 0:
			poruka.text = ""
		return
	if pomakni(igrac, BRZINA_IGRACA, delta):
		var s := Vector2i.ZERO
		if tipka(KEY_W, KEY_UP): s = Vector2i.UP
		elif tipka(KEY_S, KEY_DOWN): s = Vector2i.DOWN
		elif tipka(KEY_A, KEY_LEFT): s = Vector2i.LEFT
		elif tipka(KEY_D, KEY_RIGHT): s = Vector2i.RIGHT
		if s != Vector2i.ZERO and slobodno(igrac["polje"] + s):
			igrac["cilj"] = igrac["polje"] + s
		var p: Vector2i = igrac["polje"]
		if novcici.has(p):
			novcici[p].queue_free()
			novcici.erase(p)
			skupljeno += 1
			osvjezi_hud()
			if skupljeno >= potrebno:
				izlaz_sprite.modulate = Color.WHITE
		if p == izlaz and skupljeno >= potrebno:
			kraj("POBJEDA!")
			return
	for n in neprijatelji:
		if pomakni(n, BRZINA_NEPRIJATELJA, delta):
			odaberi_polje(n)
		if n["s"].position.distance_to(igrac["s"].position) < 44:
			uhvacen()
			return

func uhvacen() -> void:
	zivoti -= 1
	osvjezi_hud()
	if zivoti <= 0:
		kraj("KRAJ IGRE")
		return
	for l in neprijatelji + [igrac]:
		l["polje"] = l["start"]
		l["cilj"] = l["start"]
		l["s"].position = centar(l["start"])
	poruka.text = "Uhvaćen si!"
	cekanje = 1.5

func kraj(t: String) -> void:
	stanje = "kraj"
	poruka.text = t + "\nEnter: ponovno   Esc: izbornik"

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or stanje == "izbornik":
		return
	if event.keycode == KEY_ESCAPE:
		izbornik()
	elif stanje == "kraj" and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		pokreni(datoteka)
