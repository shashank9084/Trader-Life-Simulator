class_name QEMSimplifier
extends RefCounted

## Quadric Error Metric decimation (Garland & Heckbert).
## simplify_data() is pure math and thread-safe.
## build_mesh() creates the ArrayMesh and must run on the main thread.

const DEFAULT_RATIO := 0.2
const MIN_TRIANGLES := 4
const WELD_SCALE := 100000.0     # 1e-5 unit weld tolerance
const MIN_NORMAL_COS := 0.2      # reject collapses that fold a face past ~78 degrees
const EPS := 1e-12


# ------------------------------------------------------------------
# PUBLIC API
# ------------------------------------------------------------------

## Synchronous. Blocks the caller, so don't call it per frame. Cache the result.
static func simplify(mesh: ArrayMesh, ratio: float = DEFAULT_RATIO, surface: int = 0) -> ArrayMesh:
	var src := extract(mesh, surface)
	if src.is_empty():
		return null
	var data := simplify_data(src.vertices, src.indices, ratio)
	return build_mesh(data, mesh.surface_get_material(surface))


## Non-blocking. Decimates on a WorkerThreadPool task, then calls
## on_done(ArrayMesh_or_null) on the main thread.
static func bake_async(mesh: ArrayMesh, ratio: float, on_done: Callable, surface: int = 0) -> void:
	var src := extract(mesh, surface)
	if src.is_empty():
		on_done.call_deferred(null)
		return
	var mat := mesh.surface_get_material(surface)
	WorkerThreadPool.add_task(func() -> void:
		var data := simplify_data(src.vertices, src.indices, ratio)
		Callable(QEMSimplifier, "_finish_bake").call_deferred(data, mat, on_done)
	)


## Main thread only. Reads vertex and index data from a mesh surface.
static func extract(mesh: ArrayMesh, surface: int = 0) -> Dictionary:
	if mesh == null or surface < 0 or surface >= mesh.get_surface_count():
		return {}
	if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
		push_error("QEMSimplifier: only triangle meshes are supported.")
		return {}
	var arrays := mesh.surface_get_arrays(surface)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx_v = arrays[Mesh.ARRAY_INDEX]  # null for non-indexed meshes
	var idx: PackedInt32Array = idx_v if idx_v != null else PackedInt32Array()
	if verts.is_empty():
		return {}
	return {"vertices": verts, "indices": idx}


## Thread-safe decimation. Returns {"vertices", "indices"}, which may be empty.
static func simplify_data(vertices: PackedVector3Array, indices: PackedInt32Array, ratio: float = DEFAULT_RATIO) -> Dictionary:
	ratio = clampf(ratio, 0.01, 1.0)
	if vertices.is_empty():
		return _empty()

	var idx := indices
	if idx.is_empty():
		idx = PackedInt32Array(range(vertices.size()))  # non-indexed triangle soup

	# 1. Weld duplicate positions so seams don't block collapses.
	var pos := PackedVector3Array()
	var lookup := {}
	var remap := PackedInt32Array()
	remap.resize(vertices.size())
	for i in vertices.size():
		var p := vertices[i]
		var key := Vector3i(roundi(p.x * WELD_SCALE), roundi(p.y * WELD_SCALE), roundi(p.z * WELD_SCALE))
		if not lookup.has(key):
			lookup[key] = pos.size()
			pos.append(p)
		remap[i] = lookup[key]

	# 2. Build triangles, dropping index-degenerate ones.
	var tv := PackedInt32Array()
	for t in range(0, idx.size() - 2, 3):
		var a := remap[idx[t]]
		var b := remap[idx[t + 1]]
		var c := remap[idx[t + 2]]
		if a == b or b == c or c == a:
			continue
		tv.append(a)
		tv.append(b)
		tv.append(c)

	var tcount := tv.size() / 3
	if tcount == 0:
		return _empty()

	var target := maxi(MIN_TRIANGLES, ceili(tcount * ratio))
	var alive := PackedByteArray()
	alive.resize(tcount)
	alive.fill(1)
	if tcount <= target:
		return _compact(pos, tv, alive)

	# 3. Per-vertex quadrics, area-weighted, flattened (10 floats per vertex).
	var vcount := pos.size()
	var quad := PackedFloat64Array()
	quad.resize(vcount * 10)
	quad.fill(0.0)
	for t in tcount:
		var k := t * 3
		var p0 := pos[tv[k]]
		var p1 := pos[tv[k + 1]]
		var p2 := pos[tv[k + 2]]
		var cr := (p1 - p0).cross(p2 - p0)
		var area2 := cr.length()
		if area2 < EPS:
			continue
		var n := cr / area2
		var d := -n.dot(p0)
		for j in 3:
			_add_plane(quad, tv[k + j] * 10, n, d, area2)

	# 4. Vertex -> incident triangle lists, plus per-vertex version stamps.
	var vert_tris: Array = []
	vert_tris.resize(vcount)
	for v in vcount:
		vert_tris[v] = PackedInt32Array()
	for t in tcount:
		for j in 3:
			var v: int = tv[t * 3 + j]
			var l: PackedInt32Array = vert_tris[v]
			l.append(t)
			vert_tris[v] = l

	var valive := PackedByteArray()
	valive.resize(vcount)
	valive.fill(1)
	var vstamp := PackedInt32Array()
	vstamp.resize(vcount)
	vstamp.fill(0)

	# 5. Seed the heap with every unique edge once.
	var heap: Array = []
	var seen := {}
	for t in tcount:
		for j in 3:
			var a: int = tv[t * 3 + j]
			var b: int = tv[t * 3 + (j + 1) % 3]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if seen.has(key):
				continue
			seen[key] = true
			_push_edge(heap, quad, pos, vstamp, a, b)

	# 6. Greedy collapse until the target triangle count is reached.
	var remaining := tcount
	while remaining > target and not heap.is_empty():
		var e: Array = _heap_pop(heap)
		var a: int = e[1]
		var b: int = e[2]
		if valive[a] == 0 or valive[b] == 0:
			continue
		if vstamp[a] != e[3] or vstamp[b] != e[4]:
			continue  # stale entry
		var v: Vector3 = e[5]
		if not _flip_safe(pos, tv, alive, vert_tris, a, b, v):
			continue

		# Commit: b merges into a at position v.
		pos[a] = v
		for k in 10:
			quad[a * 10 + k] += quad[b * 10 + k]
		valive[b] = 0
		vstamp[a] += 1

		var bl: PackedInt32Array = vert_tris[b]
		var al: PackedInt32Array = vert_tris[a]
		for t in bl:
			if alive[t] == 0:
				continue
			var k := t * 3
			for j in 3:
				if tv[k + j] == b:
					tv[k + j] = a
			if tv[k] == tv[k + 1] or tv[k + 1] == tv[k + 2] or tv[k + 2] == tv[k]:
				alive[t] = 0
				remaining -= 1
			else:
				al.append(t)

		var kept := PackedInt32Array()
		for t in al:
			if alive[t] != 0:
				kept.append(t)
		vert_tris[a] = kept
		vert_tris[b] = PackedInt32Array()

		# Only edges touching a changed, so only those need re-pushing.
		var seen_n := {}
		for t in kept:
			for j in 3:
				var nb: int = tv[t * 3 + j]
				if nb == a or seen_n.has(nb):
					continue
				seen_n[nb] = true
				_push_edge(heap, quad, pos, vstamp, a, nb)

	return _compact(pos, tv, alive)


## Main thread only. Creates the ArrayMesh from decimated data.
static func build_mesh(data: Dictionary, material: Material = null) -> ArrayMesh:
	var verts: PackedVector3Array = data.get("vertices", PackedVector3Array())
	var idx: PackedInt32Array = data.get("indices", PackedInt32Array())
	if verts.is_empty() or idx.is_empty():
		return null

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = _calculate_normals(verts, idx)
	arrays[Mesh.ARRAY_INDEX] = idx

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh


# ------------------------------------------------------------------
# ASYNC CALLBACK
# ------------------------------------------------------------------

static func _finish_bake(data: Dictionary, mat: Material, on_done: Callable) -> void:
	on_done.call(build_mesh(data, mat))


# ------------------------------------------------------------------
# QUADRICS AND ERROR
# ------------------------------------------------------------------

static func _add_plane(q: PackedFloat64Array, o: int, n: Vector3, d: float, w: float) -> void:
	var x := n.x
	var y := n.y
	var z := n.z
	q[o] += w * x * x
	q[o + 1] += w * x * y
	q[o + 2] += w * x * z
	q[o + 3] += w * x * d
	q[o + 4] += w * y * y
	q[o + 5] += w * y * z
	q[o + 6] += w * y * d
	q[o + 7] += w * z * z
	q[o + 8] += w * z * d
	q[o + 9] += w * d * d


static func _quad_error(q: PackedFloat64Array, v: Vector3) -> float:
	var x := v.x
	var y := v.y
	var z := v.z
	return (
		q[0] * x * x + 2.0 * q[1] * x * y + 2.0 * q[2] * x * z + 2.0 * q[3] * x
		+ q[4] * y * y + 2.0 * q[5] * y * z + 2.0 * q[6] * y
		+ q[7] * z * z + 2.0 * q[8] * z
		+ q[9]
	)


## Closed-form minimizer via adjugate. Returns null for singular systems
## (flat regions are common), so the caller falls back to endpoints.
static func _optimal_point(q: PackedFloat64Array) -> Variant:
	var a00 := q[0]
	var a01 := q[1]
	var a02 := q[2]
	var a11 := q[4]
	var a12 := q[5]
	var a22 := q[7]
	var det := a00 * (a11 * a22 - a12 * a12) - a01 * (a01 * a22 - a12 * a02) + a02 * (a01 * a12 - a11 * a02)
	if absf(det) < EPS:
		return null
	var r := Vector3(q[3], q[6], q[8])
	var c00 := a11 * a22 - a12 * a12
	var c01 := a02 * a12 - a01 * a22
	var c02 := a01 * a12 - a11 * a02
	var c11 := a00 * a22 - a02 * a02
	var c12 := a01 * a02 - a00 * a12
	var c22 := a00 * a11 - a01 * a01
	var inv := 1.0 / det
	return Vector3(
		-(c00 * r.x + c01 * r.y + c02 * r.z) * inv,
		-(c01 * r.x + c11 * r.y + c12 * r.z) * inv,
		-(c02 * r.x + c12 * r.y + c22 * r.z) * inv
	)


## Returns [cost, position] for the best of: optimal point, both endpoints, midpoint.
static func _best_position(q: PackedFloat64Array, pa: Vector3, pb: Vector3) -> Array:
	var best_p := pa
	var best_c := _quad_error(q, pa)
	var c := _quad_error(q, pb)
	if c < best_c:
		best_c = c
		best_p = pb
	var mid := (pa + pb) * 0.5
	c = _quad_error(q, mid)
	if c < best_c:
		best_c = c
		best_p = mid
	var opt = _optimal_point(q)
	if opt != null:
		c = _quad_error(q, opt)
		if c < best_c:
			best_c = c
			best_p = opt
	return [best_c, best_p]


# ------------------------------------------------------------------
# COLLAPSE VALIDITY
# ------------------------------------------------------------------

static func _push_edge(heap: Array, quad: PackedFloat64Array, pos: PackedVector3Array,
		vstamp: PackedInt32Array, keep: int, other: int) -> void:
	var q := PackedFloat64Array()
	q.resize(10)
	var ko := keep * 10
	var oo := other * 10
	for k in 10:
		q[k] = quad[ko + k] + quad[oo + k]
	var best := _best_position(q, pos[keep], pos[other])
	# Item: [cost, keep, other, stamp_keep, stamp_other, position]
	_heap_push(heap, [best[0], keep, other, vstamp[keep], vstamp[other], best[1]])


## Rejects a collapse that would flip or fold any surviving neighboring face.
static func _flip_safe(pos: PackedVector3Array, tv: PackedInt32Array, alive: PackedByteArray,
		vert_tris: Array, a: int, b: int, v: Vector3) -> bool:
	for owner in [a, b]:
		var list: PackedInt32Array = vert_tris[owner]
		for t in list:
			if alive[t] == 0:
				continue
			var k := t * 3
			var i0 := tv[k]
			var i1 := tv[k + 1]
			var i2 := tv[k + 2]
			var has_a := i0 == a or i1 == a or i2 == a
			var has_b := i0 == b or i1 == b or i2 == b
			if has_a and has_b:
				continue  # this face collapses away
			var old_n := (pos[i1] - pos[i0]).cross(pos[i2] - pos[i0])
			var p0 := v if (i0 == a or i0 == b) else pos[i0]
			var p1 := v if (i1 == a or i1 == b) else pos[i1]
			var p2 := v if (i2 == a or i2 == b) else pos[i2]
			var new_n := (p1 - p0).cross(p2 - p0)
			var ol := old_n.length_squared()
			var nl := new_n.length_squared()
			if ol < EPS or nl < EPS:
				continue
			if old_n.dot(new_n) / sqrt(ol * nl) < MIN_NORMAL_COS:
				return false
	return true


# ------------------------------------------------------------------
# HEAP (binary min-heap on item[0])
# ------------------------------------------------------------------

static func _heap_push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var parent := (i - 1) >> 1
		if heap[parent][0] <= item[0]:
			break
		heap[i] = heap[parent]
		i = parent
	heap[i] = item


static func _heap_pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	var n := heap.size()
	if n == 0:
		return top
	var i := 0
	while true:
		var l := i * 2 + 1
		if l >= n:
			break
		var r := l + 1
		var c := r if (r < n and heap[r][0] < heap[l][0]) else l
		if heap[c][0] >= last[0]:
			break
		heap[i] = heap[c]
		i = c
	heap[i] = last
	return top


# ------------------------------------------------------------------
# OUTPUT HELPERS
# ------------------------------------------------------------------

static func _empty() -> Dictionary:
	return {"vertices": PackedVector3Array(), "indices": PackedInt32Array()}


## Drops dead triangles and unused vertices, and remaps indices.
static func _compact(pos: PackedVector3Array, tv: PackedInt32Array, alive: PackedByteArray) -> Dictionary:
	var remap := PackedInt32Array()
	remap.resize(pos.size())
	remap.fill(-1)
	var out_v := PackedVector3Array()
	var out_i := PackedInt32Array()
	for t in alive.size():
		if alive[t] == 0:
			continue
		for j in 3:
			var old: int = tv[t * 3 + j]
			if remap[old] < 0:
				remap[old] = out_v.size()
				out_v.append(pos[old])
			out_i.append(remap[old])
	return {"vertices": out_v, "indices": out_i}


static func _calculate_normals(vertices: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.ZERO)
	for i in range(0, indices.size() - 2, 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var n := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
		normals[a] += n
		normals[b] += n
		normals[c] += n
	for i in normals.size():
		var l2 := normals[i].length_squared()
		normals[i] = normals[i] / sqrt(l2) if l2 > EPS else Vector3.UP
	return normals
