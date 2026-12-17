class_name MeshMerge
extends RefCounted
## Fügt viele kleine Netze zu einem zusammen (eine Fläche pro Material).
## Leistung: Ein MeshInstance3D mit wenigen Flächen kostet viel weniger
## Zeichenbefehle als ein MeshInstance3D pro Teil. Benutzt von den Sumo-Figuren
## und den Hindernissen.


## parts: [[Material, Mesh, Transform3D], ...] -> ein Netz, Flächen in der
## Reihenfolge, in der die Materialien zuerst vorkommen. Material bleibt im Netz
## gespeichert (surface_set_material), Hindernisse brauchen keine Overrides.
static func build(parts: Array) -> ArrayMesh:
	var materials: Array[Material] = []
	var groups := {}
	for part: Array in parts:
		if not groups.has(part[0]):
			groups[part[0]] = []
			materials.append(part[0])
		groups[part[0]].append([part[1], part[2]])
	var mesh := ArrayMesh.new()
	for material in materials:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merge_arrays(groups[material]))
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh


## Hängt mehrere Netze (je mit eigener Lage) zu einem zusammen.
## Normalen werden wie im Shader mit der inversen transponierten Matrix gedreht,
## damit das Licht genau wie bei Einzelteilen fällt.
## Wie build(), aber alle Teile landen in EINER Fläche: Statt eines Materials pro
## Farbe bekommt jedes Teil seine Farbe als Vertex-Farbe. parts: [[Color, Mesh,
## Transform3D], ...]. Ein Zeichenbefehl pro Objekt, egal wie bunt.
static func build_colored(parts: Array, roughness := 0.8) -> ArrayMesh:
	var arrays := merge_arrays(parts.map(func(part: Array) -> Array: return [part[1], part[2]]))
	var colors := PackedColorArray()
	for part: Array in parts:
		var count: int = ((part[1] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for i in count:
			colors.append(part[0])
	arrays[Mesh.ARRAY_COLOR] = colors
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


static func merge_arrays(parts: Array) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for part: Array in parts:
		var arrays := (part[0] as Mesh).surface_get_arrays(0)
		var xform: Transform3D = part[1]
		var normal_basis := xform.basis.inverse().transposed()
		var base := vertices.size()
		for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			vertices.append(xform * vertex)
		for normal: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
			normals.append((normal_basis * normal).normalized())
		var part_tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		for i in range(0, part_tangents.size(), 4):
			var tangent := (xform.basis * Vector3(part_tangents[i], part_tangents[i + 1], part_tangents[i + 2])).normalized()
			tangents.append_array([tangent.x, tangent.y, tangent.z, part_tangents[i + 3]])
		uvs.append_array(arrays[Mesh.ARRAY_TEX_UV])
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			indices.append(base + index)
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = vertices
	result[Mesh.ARRAY_NORMAL] = normals
	result[Mesh.ARRAY_TANGENT] = tangents
	result[Mesh.ARRAY_TEX_UV] = uvs
	result[Mesh.ARRAY_INDEX] = indices
	return result
