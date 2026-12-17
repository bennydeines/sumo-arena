class_name PowerUp
extends Area3D
## Ein Power-up zum Einsammeln: schwebt über der Plattform und dreht sich.
## Wer hineinrollt, bekommt die Wirkung (siehe SumoPlayer.apply_power_up und
## die Schockwelle in main.gd).

signal collected(power_up: PowerUp, player: SumoPlayer)

enum Kind { NONE, HEAVY, GIANT, TURBO, SHOCKWAVE }

## Name, Farbe und Wirkungsdauer in Sekunden (0 = wirkt sofort) je Sorte.
const INFO := {
	Kind.HEAVY: {"name": "Schwergewicht", "color": Color(0.7, 0.66, 0.85), "duration": 8.0},
	Kind.GIANT: {"name": "Riesenwuchs", "color": Color(1.0, 0.55, 0.15), "duration": 8.0},
	Kind.TURBO: {"name": "Turbo", "color": Color(0.2, 0.9, 1.0), "duration": 6.0},
	Kind.SHOCKWAVE: {"name": "Schockwelle", "color": Color(1.0, 0.9, 0.2), "duration": 0.0},
}
## Aus diesen Sorten wird zufällig gewählt. Eine Sorte doppelt eintragen = häufiger.
const SPAWN_POOL: Array[int] = [Kind.HEAVY, Kind.GIANT, Kind.TURBO, Kind.SHOCKWAVE]

## Größe der schwebenden Form.
const VISUAL_SCALE := 1.4

var kind := Kind.TURBO
## Sekunden seit dem Erscheinen.
var age := 0.0

var _visual: Node3D
var _taken := false


static func create(power_kind: Kind) -> PowerUp:
	var power_up := PowerUp.new()
	power_up.kind = power_kind
	return power_up


static func kind_name(power_kind: Kind) -> String:
	return INFO[power_kind]["name"] if INFO.has(power_kind) else ""


static func kind_color(power_kind: Kind) -> Color:
	return INFO[power_kind]["color"] if INFO.has(power_kind) else Color.WHITE


static func kind_duration(power_kind: Kind) -> float:
	return INFO[power_kind]["duration"] if INFO.has(power_kind) else 0.0


func _ready() -> void:
	monitorable = false
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.1
	collision.shape = sphere
	add_child(collision)
	body_entered.connect(_on_body_entered)

	_visual = Node3D.new()
	add_child(_visual)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = _make_mesh()
	_visual.add_child(mesh_instance)

	var label := Label3D.new()
	label.text = kind_name(kind)
	label.modulate = kind_color(kind)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.012
	label.font_size = 56
	label.outline_size = 14
	label.position = Vector3.UP * 1.5
	add_child(label)

	# Erscheinen mit kleinem Federn.
	_visual.scale = Vector3.ONE * 0.01
	create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT) \
		.tween_property(_visual, "scale", Vector3.ONE * VISUAL_SCALE, 0.4)


func _process(delta: float) -> void:
	age += delta
	_visual.rotation.y += 2.0 * delta
	_visual.position.y = sin(age * 3.0) * 0.2


func _on_body_entered(body: Node) -> void:
	var player := body as SumoPlayer
	if _taken or player == null or not player.alive:
		return
	_taken = true
	collected.emit(self, player)
	queue_free()


## Jede Sorte hat eine eigene Form, damit man sie auch ohne Farbe unterscheidet.
func _make_mesh() -> Mesh:
	var mesh: PrimitiveMesh
	match kind:
		Kind.HEAVY: # Gewichtsblock
			var box := BoxMesh.new()
			box.size = Vector3(0.8, 0.6, 0.8)
			mesh = box
		Kind.GIANT: # dicke Kugel
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			mesh = sphere
		Kind.TURBO: # Pfeilspitze
			var prism := PrismMesh.new()
			prism.size = Vector3(0.8, 0.9, 0.35)
			mesh = prism
		_: # Schockwelle: Ring
			var torus := TorusMesh.new()
			torus.inner_radius = 0.3
			torus.outer_radius = 0.55
			mesh = torus
	var material := StandardMaterial3D.new()
	material.albedo_color = kind_color(kind)
	material.emission_enabled = true
	material.emission = kind_color(kind)
	material.emission_energy_multiplier = 0.8
	material.metallic = 0.3
	material.roughness = 0.3
	mesh.material = material
	return mesh
