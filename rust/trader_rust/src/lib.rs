use godot::builtin::VarArray;
use godot::classes::mesh::{ArrayType, PrimitiveType};
use godot::classes::ArrayMesh;
use godot::prelude::*;
use std::cmp::Ordering;
use std::collections::{BinaryHeap, HashMap};
use std::hash::{BuildHasherDefault, Hasher};
use std::ops::{Add, Mul, Sub};

// ------------------------------------------------------------------
// Constants
// ------------------------------------------------------------------

const MIN_TRIANGLES: usize = 4;
const WELD_SCALE: f64 = 100_000.0; // 1e-5 unit weld tolerance
const MIN_NORMAL_COS: f64 = 0.2; // reject collapses that fold a face past ~78 degrees
const EPS: f64 = 1e-12;
const NONE_U32: u32 = u32::MAX;

// ------------------------------------------------------------------
// Small f64 vector (GDScript math is f64, so keep that precision)
// ------------------------------------------------------------------

#[derive(Clone, Copy, Debug, Default)]
struct V3 {
    x: f64,
    y: f64,
    z: f64,
}

impl V3 {
    #[inline]
    fn from_f32(p: &[f32; 3]) -> Self {
        Self {
            x: p[0] as f64,
            y: p[1] as f64,
            z: p[2] as f64,
        }
    }

    #[inline]
    fn to_f32(self) -> [f32; 3] {
        [self.x as f32, self.y as f32, self.z as f32]
    }

    #[inline]
    fn dot(self, o: V3) -> f64 {
        self.x * o.x + self.y * o.y + self.z * o.z
    }

    #[inline]
    fn cross(self, o: V3) -> V3 {
        V3 {
            x: self.y * o.z - self.z * o.y,
            y: self.z * o.x - self.x * o.z,
            z: self.x * o.y - self.y * o.x,
        }
    }

    #[inline]
    fn len_sq(self) -> f64 {
        self.dot(self)
    }
}

impl Add for V3 {
    type Output = V3;
    #[inline]
    fn add(self, o: V3) -> V3 {
        V3 {
            x: self.x + o.x,
            y: self.y + o.y,
            z: self.z + o.z,
        }
    }
}

impl Sub for V3 {
    type Output = V3;
    #[inline]
    fn sub(self, o: V3) -> V3 {
        V3 {
            x: self.x - o.x,
            y: self.y - o.y,
            z: self.z - o.z,
        }
    }
}

impl Mul<f64> for V3 {
    type Output = V3;
    #[inline]
    fn mul(self, s: f64) -> V3 {
        V3 {
            x: self.x * s,
            y: self.y * s,
            z: self.z * s,
        }
    }
}

// ------------------------------------------------------------------
// Fast hasher for the weld map
// ------------------------------------------------------------------

#[derive(Default)]
struct Fx(u64);

impl Fx {
    #[inline]
    fn add(&mut self, w: u64) {
        self.0 = (self.0.rotate_left(5) ^ w).wrapping_mul(0x517c_c1b7_2722_0a95);
    }
}

impl Hasher for Fx {
    #[inline]
    fn finish(&self) -> u64 {
        self.0
    }

    #[inline]
    fn write(&mut self, bytes: &[u8]) {
        for c in bytes.chunks(8) {
            let mut w = [0u8; 8];
            w[..c.len()].copy_from_slice(c);
            self.add(u64::from_le_bytes(w));
        }
    }

    #[inline]
    fn write_i64(&mut self, i: i64) {
        self.add(i as u64);
    }

    #[inline]
    fn write_usize(&mut self, i: usize) {
        self.add(i as u64);
    }
}

type FxBuild = BuildHasherDefault<Fx>;

// ------------------------------------------------------------------
// Heap entry: min-heap on cost via reversed Ord
// ------------------------------------------------------------------

#[derive(Clone, Copy)]
struct Entry {
    cost: f64,
    a: u32,
    b: u32,
    sa: u32,
    sb: u32,
    pos: V3,
}

impl PartialEq for Entry {
    fn eq(&self, o: &Self) -> bool {
        self.cost.total_cmp(&o.cost) == Ordering::Equal
    }
}

impl Eq for Entry {}

impl PartialOrd for Entry {
    fn partial_cmp(&self, o: &Self) -> Option<Ordering> {
        Some(self.cmp(o))
    }
}

impl Ord for Entry {
    #[inline]
    fn cmp(&self, o: &Self) -> Ordering {
        o.cost.total_cmp(&self.cost)
    }
}

// ------------------------------------------------------------------
// Quadrics: [xx, xy, xz, xd, yy, yz, yd, zz, zd, dd]
// ------------------------------------------------------------------

type Quad = [f64; 10];

#[inline]
fn add_plane(q: &mut Quad, n: V3, d: f64, w: f64) {
    let (x, y, z) = (n.x, n.y, n.z);
    q[0] += w * x * x;
    q[1] += w * x * y;
    q[2] += w * x * z;
    q[3] += w * x * d;
    q[4] += w * y * y;
    q[5] += w * y * z;
    q[6] += w * y * d;
    q[7] += w * z * z;
    q[8] += w * z * d;
    q[9] += w * d * d;
}

#[inline]
fn quad_error(q: &Quad, v: V3) -> f64 {
    let (x, y, z) = (v.x, v.y, v.z);
    q[0] * x * x
        + 2.0 * q[1] * x * y
        + 2.0 * q[2] * x * z
        + 2.0 * q[3] * x
        + q[4] * y * y
        + 2.0 * q[5] * y * z
        + 2.0 * q[6] * y
        + q[7] * z * z
        + 2.0 * q[8] * z
        + q[9]
}

/// Closed-form minimizer via adjugate. None for singular systems.
#[inline]
fn optimal_point(q: &Quad) -> Option<V3> {
    let (a00, a01, a02) = (q[0], q[1], q[2]);
    let (a11, a12) = (q[4], q[5]);
    let a22 = q[7];
    let det = a00 * (a11 * a22 - a12 * a12) - a01 * (a01 * a22 - a12 * a02)
        + a02 * (a01 * a12 - a11 * a02);
    if det.abs() < EPS {
        return None;
    }
    let r = V3 {
        x: q[3],
        y: q[6],
        z: q[8],
    };
    let c00 = a11 * a22 - a12 * a12;
    let c01 = a02 * a12 - a01 * a22;
    let c02 = a01 * a12 - a11 * a02;
    let c11 = a00 * a22 - a02 * a02;
    let c12 = a01 * a02 - a00 * a12;
    let c22 = a00 * a11 - a01 * a01;
    let inv = 1.0 / det;
    Some(V3 {
        x: -(c00 * r.x + c01 * r.y + c02 * r.z) * inv,
        y: -(c01 * r.x + c11 * r.y + c12 * r.z) * inv,
        z: -(c02 * r.x + c12 * r.y + c22 * r.z) * inv,
    })
}

/// Best of: endpoint a, endpoint b, midpoint, optimal point.
#[inline]
fn best_position(q: &Quad, pa: V3, pb: V3) -> (f64, V3) {
    let mut best_p = pa;
    let mut best_c = quad_error(q, pa);

    let c = quad_error(q, pb);
    if c < best_c {
        best_c = c;
        best_p = pb;
    }

    let mid = (pa + pb) * 0.5;
    let c = quad_error(q, mid);
    if c < best_c {
        best_c = c;
        best_p = mid;
    }

    if let Some(opt) = optimal_point(q) {
        let c = quad_error(q, opt);
        if c < best_c {
            best_c = c;
            best_p = opt;
        }
    }

    (best_c, best_p)
}

#[inline]
fn make_entry(quad: &[Quad], pos: &[V3], vstamp: &[u32], keep: u32, other: u32) -> Entry {
    let (k, o) = (keep as usize, other as usize);
    let mut q = [0.0f64; 10];
    for i in 0..10 {
        q[i] = quad[k][i] + quad[o][i];
    }
    let (cost, p) = best_position(&q, pos[k], pos[o]);
    Entry {
        cost,
        a: keep,
        b: other,
        sa: vstamp[k],
        sb: vstamp[o],
        pos: p,
    }
}

// ------------------------------------------------------------------
// Collapse validity
// ------------------------------------------------------------------

/// Rejects a collapse that would flip or fold any surviving neighboring face.
#[inline]
fn flip_safe(
    pos: &[V3],
    tv: &[u32],
    alive: &[bool],
    vert_tris: &[Vec<u32>],
    a: u32,
    b: u32,
    v: V3,
) -> bool {
    for &owner in &[a, b] {
        for &t in &vert_tris[owner as usize] {
            let t = t as usize;
            if !alive[t] {
                continue;
            }
            let k = 3 * t;
            let (i0, i1, i2) = (tv[k], tv[k + 1], tv[k + 2]);
            let has_a = i0 == a || i1 == a || i2 == a;
            let has_b = i0 == b || i1 == b || i2 == b;
            if has_a && has_b {
                continue; // this face collapses away
            }

            let (p0, p1, p2) = (pos[i0 as usize], pos[i1 as usize], pos[i2 as usize]);
            let old_n = (p1 - p0).cross(p2 - p0);

            let q0 = if i0 == a || i0 == b { v } else { p0 };
            let q1 = if i1 == a || i1 == b { v } else { p1 };
            let q2 = if i2 == a || i2 == b { v } else { p2 };
            let new_n = (q1 - q0).cross(q2 - q0);

            let ol = old_n.len_sq();
            let nl = new_n.len_sq();
            if ol < EPS || nl < EPS {
                continue;
            }
            if old_n.dot(new_n) / (ol * nl).sqrt() < MIN_NORMAL_COS {
                return false;
            }
        }
    }
    true
}

// ------------------------------------------------------------------
// Core decimation (pure Rust, no Godot types)
// ------------------------------------------------------------------

pub fn simplify_core(verts: &[[f32; 3]], indices: &[u32], ratio: f32) -> (Vec<[f32; 3]>, Vec<u32>) {
    if verts.is_empty() {
        return (Vec::new(), Vec::new());
    }
    let ratio = ratio.clamp(0.01, 1.0) as f64;

    let identity: Vec<u32>;
    let idx: &[u32] = if indices.is_empty() {
        identity = (0..verts.len() as u32).collect();
        &identity
    } else {
        indices
    };

    // 1. Weld duplicate positions.
    let mut lookup: HashMap<[i64; 3], u32, FxBuild> =
        HashMap::with_capacity_and_hasher(verts.len(), FxBuild::default());
    let mut pos: Vec<V3> = Vec::with_capacity(verts.len());
    let mut remap: Vec<u32> = Vec::with_capacity(verts.len());
    for p in verts {
        let key = [
            (p[0] as f64 * WELD_SCALE).round() as i64,
            (p[1] as f64 * WELD_SCALE).round() as i64,
            (p[2] as f64 * WELD_SCALE).round() as i64,
        ];
        let id = *lookup.entry(key).or_insert_with(|| {
            pos.push(V3::from_f32(p));
            (pos.len() - 1) as u32
        });
        remap.push(id);
    }

    // 2. Build triangles, dropping index-degenerate ones.
    let mut tv: Vec<u32> = Vec::with_capacity(idx.len());
    for t in idx.chunks_exact(3) {
        let a = remap[t[0] as usize];
        let b = remap[t[1] as usize];
        let c = remap[t[2] as usize];
        if a == b || b == c || c == a {
            continue;
        }
        tv.extend_from_slice(&[a, b, c]);
    }

    let tcount = tv.len() / 3;
    if tcount == 0 {
        return (Vec::new(), Vec::new());
    }
    let target = MIN_TRIANGLES.max((tcount as f64 * ratio).ceil() as usize);
    let mut alive = vec![true; tcount];
    if tcount <= target {
        return compact(&pos, &tv, &alive);
    }

    // 3. Per-vertex area-weighted quadrics.
    let vcount = pos.len();
    let mut quad: Vec<Quad> = vec![[0.0; 10]; vcount];
    for t in 0..tcount {
        let (i0, i1, i2) = (
            tv[3 * t] as usize,
            tv[3 * t + 1] as usize,
            tv[3 * t + 2] as usize,
        );
        let (p0, p1, p2) = (pos[i0], pos[i1], pos[i2]);
        let cr = (p1 - p0).cross(p2 - p0);
        let area2 = cr.len_sq().sqrt();
        if area2 < EPS {
            continue;
        }
        let n = cr * (1.0 / area2);
        let d = -n.dot(p0);
        add_plane(&mut quad[i0], n, d, area2);
        add_plane(&mut quad[i1], n, d, area2);
        add_plane(&mut quad[i2], n, d, area2);
    }

    // 4. Vertex -> incident triangles.
    let mut vert_tris: Vec<Vec<u32>> = vec![Vec::new(); vcount];
    for t in 0..tcount {
        for j in 0..3 {
            vert_tris[tv[3 * t + j] as usize].push(t as u32);
        }
    }

    let mut valive = vec![true; vcount];
    let mut vstamp = vec![0u32; vcount];

    // 5. Seed heap with each unique edge once.
    let mut edges: Vec<u64> = Vec::with_capacity(tcount * 3);
    for t in 0..tcount {
        for j in 0..3 {
            let a = tv[3 * t + j];
            let b = tv[3 * t + (j + 1) % 3];
            let (lo, hi) = (a.min(b), a.max(b));
            edges.push(((lo as u64) << 32) | hi as u64);
        }
    }
    edges.sort_unstable();
    edges.dedup();

    let seeds: Vec<Entry> = edges
        .iter()
        .map(|&e| make_entry(&quad, &pos, &vstamp, (e >> 32) as u32, e as u32))
        .collect();
    let mut heap = BinaryHeap::from(seeds);

    // 6. Greedy collapse until target reached.
    let mut remaining = tcount;
    while remaining > target {
        let Some(e) = heap.pop() else { break };
        let (ai, bi) = (e.a as usize, e.b as usize);
        if !valive[ai] || !valive[bi] {
            continue;
        }
        if vstamp[ai] != e.sa || vstamp[bi] != e.sb {
            continue; // stale entry
        }
        if !flip_safe(&pos, &tv, &alive, &vert_tris, e.a, e.b, e.pos) {
            continue;
        }

        // Commit: b merges into a at position v.
        pos[ai] = e.pos;
        let qb = quad[bi];
        for i in 0..10 {
            quad[ai][i] += qb[i];
        }
        valive[bi] = false;
        vstamp[ai] += 1;

        let bl = std::mem::take(&mut vert_tris[bi]);
        let mut al = std::mem::take(&mut vert_tris[ai]);
        for &t in &bl {
            let t = t as usize;
            if !alive[t] {
                continue;
            }
            let k = 3 * t;
            for j in 0..3 {
                if tv[k + j] == e.b {
                    tv[k + j] = e.a;
                }
            }
            let (i0, i1, i2) = (tv[k], tv[k + 1], tv[k + 2]);
            if i0 == i1 || i1 == i2 || i2 == i0 {
                alive[t] = false;
                remaining -= 1;
            } else {
                al.push(t as u32);
            }
        }
        al.retain(|&t| alive[t as usize]);
        vert_tris[ai] = al;

        // Re-push only edges touching the merged vertex.
        let mut seen: Vec<u32> = Vec::with_capacity(16);
        for &t in &vert_tris[ai] {
            let k = 3 * t as usize;
            for j in 0..3 {
                let nb = tv[k + j];
                if nb == e.a || seen.contains(&nb) {
                    continue;
                }
                seen.push(nb);
                heap.push(make_entry(&quad, &pos, &vstamp, e.a, nb));
            }
        }
    }

    compact(&pos, &tv, &alive)
}

/// Drops dead triangles and unused vertices, remaps indices.
fn compact(pos: &[V3], tv: &[u32], alive: &[bool]) -> (Vec<[f32; 3]>, Vec<u32>) {
    let mut remap = vec![NONE_U32; pos.len()];
    let mut out_v: Vec<[f32; 3]> = Vec::new();
    let mut out_i: Vec<u32> = Vec::new();
    for (t, &ok) in alive.iter().enumerate() {
        if !ok {
            continue;
        }
        for j in 0..3 {
            let old = tv[3 * t + j] as usize;
            if remap[old] == NONE_U32 {
                remap[old] = out_v.len() as u32;
                out_v.push(pos[old].to_f32());
            }
            out_i.push(remap[old]);
        }
    }
    (out_v, out_i)
}

/// Area-weighted vertex normals.
pub fn calculate_normals(verts: &[[f32; 3]], indices: &[u32]) -> Vec<[f32; 3]> {
    let mut acc = vec![V3::default(); verts.len()];
    for t in indices.chunks_exact(3) {
        let (a, b, c) = (t[0] as usize, t[1] as usize, t[2] as usize);
        let pa = V3::from_f32(&verts[a]);
        let pb = V3::from_f32(&verts[b]);
        let pc = V3::from_f32(&verts[c]);
        let n = (pb - pa).cross(pc - pa);
        acc[a] = acc[a] + n;
        acc[b] = acc[b] + n;
        acc[c] = acc[c] + n;
    }
    acc.iter()
        .map(|n| {
            let l2 = n.len_sq();
            if l2 > EPS {
                (*n * (1.0 / l2.sqrt())).to_f32()
            } else {
                [0.0, 1.0, 0.0] // Vector3.UP fallback
            }
        })
        .collect()
}

// ------------------------------------------------------------------
// Godot conversion helpers
// ------------------------------------------------------------------

fn packed_to_verts(v: &PackedVector3Array) -> Vec<[f32; 3]> {
    v.as_slice().iter().map(|p| [p.x, p.y, p.z]).collect()
}

fn packed_to_indices(i: &PackedInt32Array) -> Vec<u32> {
    i.as_slice().iter().map(|&x| x.max(0) as u32).collect()
}

fn verts_to_packed(v: &[[f32; 3]]) -> PackedVector3Array {
    let tmp: Vec<Vector3> = v.iter().map(|p| Vector3::new(p[0], p[1], p[2])).collect();
    PackedVector3Array::from(tmp.as_slice())
}

fn indices_to_packed(i: &[u32]) -> PackedInt32Array {
    let tmp: Vec<i32> = i.iter().map(|&x| x as i32).collect();
    PackedInt32Array::from(tmp.as_slice())
}

// ------------------------------------------------------------------
// Godot class
// ------------------------------------------------------------------

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct QEMSimplifierNative {
    base: Base<RefCounted>,
}

#[godot_api]
impl QEMSimplifierNative {
    /// Synchronous, main thread only.
    /// Decimates surface 0 of `mesh` by `ratio` (0.01 to 1.0) and returns a new ArrayMesh.
    /// Returns an empty ArrayMesh if the input has nothing to simplify.
    #[func]
    pub fn simplify(&self, mesh: Gd<ArrayMesh>, ratio: f32) -> Gd<ArrayMesh> {
        let mut out = ArrayMesh::new_gd();

        if mesh.get_surface_count() == 0 {
            return out;
        }
        if mesh.surface_get_primitive_type(0) != PrimitiveType::TRIANGLES {
            godot_error!("QEMSimplifier: only triangle meshes are supported.");
            return out;
        }

        let arrays = mesh.surface_get_arrays(0);
        let verts_v = arrays
            .at(ArrayType::VERTEX.ord() as usize)
            .to::<PackedVector3Array>();
        if verts_v.is_empty() {
            return out;
        }

        let idx_var = arrays.at(ArrayType::INDEX.ord() as usize);
        let indices = if idx_var.is_nil() {
            Vec::new() // non-indexed triangle soup
        } else {
            packed_to_indices(&idx_var.to::<PackedInt32Array>())
        };

        let verts = packed_to_verts(&verts_v);
        let (v, i) = simplify_core(&verts, &indices, ratio);
        if i.is_empty() {
            return out;
        }
        let normals = calculate_normals(&v, &i);

        let mut out_arrays = VarArray::new();
        out_arrays.resize(ArrayType::MAX.ord() as usize);
        out_arrays.set(
            ArrayType::VERTEX.ord() as usize,
            verts_to_packed(&v).to_variant(),
        );
        out_arrays.set(
            ArrayType::NORMAL.ord() as usize,
            verts_to_packed(&normals).to_variant(),
        );
        out_arrays.set(
            ArrayType::INDEX.ord() as usize,
            indices_to_packed(&i).to_variant(),
        );

        out.add_surface_from_arrays(PrimitiveType::TRIANGLES, &out_arrays);
        if let Some(mat) = mesh.surface_get_material(0) {
            out.surface_set_material(0, &mat);
        }
        out
    }
}

// ------------------------------------------------------------------
// Extension entry point
// ------------------------------------------------------------------

struct QemExtension;

#[gdextension]
unsafe impl ExtensionLibrary for QemExtension {}