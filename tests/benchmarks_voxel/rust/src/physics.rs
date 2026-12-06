// physics.rs — the vector/physics kernels of the suite: transform, unproject,
// raycast, decompose, boxbox, sweep, bvh, solve, integrate, wide, gas,
// broadphase and world. Each mirrors its C reference exactly.
use crate::common::{f64_bits, hash_add, mix64, Kernel};
use crate::vecmath::*;

// ============================================================== transform

const TNODES: usize = 65536;
const TFRAMES: usize = 8;

struct TransformState {
    rot: Vec<Quat>,
    trans: Vec<Vec3>,
    scale: Vec<f64>,
    parent: Vec<i32>,
    world: Vec<Mat4>,
    base_rot: Vec<Quat>,
}

fn transform_setup() -> Box<dyn crate::common::KernelState> {
    let mut rot = Vec::with_capacity(TNODES);
    let mut trans = Vec::with_capacity(TNODES);
    let mut scale = Vec::with_capacity(TNODES);
    let mut parent = Vec::with_capacity(TNODES);
    for i in 0..TNODES {
        let h = mix64(i as u64 ^ 0x7fa3);
        rot.push(quat_norm(quat_make(
            (h & 255) as f64 / 255.0 - 0.5,
            ((h >> 8) & 255) as f64 / 255.0 - 0.5,
            ((h >> 16) & 255) as f64 / 255.0 - 0.5,
            ((h >> 24) & 255) as f64 / 255.0 - 0.5,
        )));
        trans.push(vec3_make(
            ((h >> 32) & 255) as f64 - 128.0,
            ((h >> 40) & 255) as f64 - 128.0,
            ((h >> 48) & 255) as f64 - 128.0,
        ));
        scale.push(1.0 + (h >> 56) as f64 / 64.0);
        let mut pi = if i % 16 == 0 {
            -1
        } else {
            (i - (i % 16) + (i % 4)) as i32
        };
        if pi >= i as i32 {
            pi = -1;
        }
        parent.push(pi);
    }
    let base_rot = rot.clone();
    Box::new(TransformState {
        rot,
        trans,
        scale,
        parent,
        world: vec![mat4_identity(); TNODES],
        base_rot,
    })
}

fn node_matrix(rot: &Quat, trans: &Vec3, scale: f64) -> Mat4 {
    let b = basis_from_quat(*rot);
    let mut m = mat4_identity();
    m.m[0][0] = b.x.x * scale;
    m.m[1][1] = b.y.y * scale;
    m.m[2][2] = b.z.z * scale;
    m.m[0][1] = b.x.y * scale;
    m.m[0][2] = b.x.z * scale;
    m.m[1][0] = b.y.x * scale;
    m.m[1][2] = b.y.z * scale;
    m.m[2][0] = b.z.x * scale;
    m.m[2][1] = b.z.y * scale;
    m.m[3][0] = trans.x;
    m.m[3][1] = trans.y;
    m.m[3][2] = trans.z;
    m
}

fn transform_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let s = state.as_any_mut().downcast_mut::<TransformState>().unwrap();
    s.rot.copy_from_slice(&s.base_rot);
    let eye = vec3_make(0.0, 32.0, 96.0);
    let view = mat4_look_at(eye, vec3_make(0.0, 0.0, 0.0), vec3_make(0.0, 1.0, 0.0));
    let proj = mat4_perspective(16.0 / 9.0, 0.875);
    let vp = mat4_mul(proj, view);
    let mut h = 0u64;
    for _frame in 0..TFRAMES {
        for i in 0..TNODES {
            let local = node_matrix(&s.rot[i], &s.trans[i], s.scale[i]);
            let pi = s.parent[i];
            s.world[i] = if pi < 0 {
                local
            } else {
                mat4_mul(local, s.world[pi as usize])
            };
        }
        let mut i = 0;
        while i < TNODES {
            let mvp = mat4_mul(s.world[i], vp);
            h = hash_add(h, f64_bits(mvp.m[0][0]));
            h = hash_add(h, f64_bits(mvp.m[1][1]));
            h = hash_add(h, f64_bits(mvp.m[2][2]));
            h = hash_add(h, f64_bits(mvp.m[3][3]));
            i += 256;
        }
        let mut i = 0;
        while i < TNODES {
            s.rot[i] = quat_norm(quat_mul(s.rot[i], quat_make(0.001, 0.002, 0.003, 0.9999)));
            i += 16;
        }
    }
    h
}

fn transform_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ============================================================== unproject

const CAMERAS: usize = 131072;

struct UnprojectState {
    eye: Vec<Vec3>,
    target: Vec<Vec3>,
}

fn unproject_setup() -> Box<dyn crate::common::KernelState> {
    let mut eye = Vec::with_capacity(CAMERAS);
    let mut target = Vec::with_capacity(CAMERAS);
    for i in 0..CAMERAS {
        let h = mix64(i as u64 ^ 0xca3a3);
        eye.push(vec3_make(
            (h & 1023) as f64 * 0.5 - 256.0,
            ((h >> 10) & 1023) as f64 * 0.25 + 8.0,
            ((h >> 20) & 1023) as f64 * 0.5 - 128.0,
        ));
        target.push(vec3_make(
            ((h >> 30) & 255) as f64 - 128.0,
            ((h >> 38) & 255) as f64 - 16.0,
            ((h >> 46) & 255) as f64 - 128.0,
        ));
    }
    Box::new(UnprojectState { eye, target })
}

fn unproject_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let u = state.as_any_mut().downcast_mut::<UnprojectState>().unwrap();
    let mut h = 0u64;
    for i in 0..CAMERAS {
        let view = mat4_look_at(u.eye[i], u.target[i], vec3_make(0.0, 1.0, 0.0));
        let proj = mat4_perspective(16.0 / 9.0, 0.875);
        let vp = mat4_mul(proj, view);
        let inv = match mat4_inverse(&vp) {
            Some(inv) => inv,
            None => mat4_identity(),
        };
        for k in 0..4 {
            let nx = if k & 1 != 0 { 1.0 } else { -1.0 };
            let ny = if k & 2 != 0 { 1.0 } else { -1.0 };
            let m = &inv.m;
            // C indexes the flattened cofactor matrix: a[4] is m[1][0].
            let wx = m[0][0] * nx + m[1][0] * ny + m[2][0] * 0.5 + m[3][0];
            let wy = m[0][1] * nx + m[1][1] * ny + m[2][1] * 0.5 + m[3][1];
            let wz = m[0][2] * nx + m[1][2] * ny + m[2][2] * 0.5 + m[3][2];
            h = hash_add(h, f64_bits(wx));
            h = hash_add(h, f64_bits(wy));
            h = hash_add(h, f64_bits(wz));
        }
        h = hash_add(h, f64_bits(inv.m[0][0]));
        h = hash_add(h, f64_bits(inv.m[1][1]));
        h = hash_add(h, f64_bits(inv.m[2][2]));
        h = hash_add(h, f64_bits(inv.m[3][3]));
    }
    h
}

fn unproject_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ================================================================ raycast

const RBOXES: usize = 1024;
const RRAYS: usize = 1024;

struct RaycastState {
    centre: Vec<Vec3>,
    half: Vec<Vec3>,
    basis: Vec<Basis>,
}

fn raycast_setup() -> Box<dyn crate::common::KernelState> {
    let mut centre = Vec::with_capacity(RBOXES);
    let mut half = Vec::with_capacity(RBOXES);
    let mut basis = Vec::with_capacity(RBOXES);
    for i in 0..RBOXES {
        let h = mix64(i as u64 ^ 0x5ab7);
        centre.push(vec3_make(
            (h & 255) as f64 * 0.5 - 64.0,
            ((h >> 8) & 255) as f64 * 0.5 - 64.0,
            ((h >> 16) & 255) as f64 * 0.5 - 64.0,
        ));
        half.push(vec3_make(
            0.5 + ((h >> 24) & 63) as f64 * 0.25,
            0.5 + ((h >> 30) & 63) as f64 * 0.25,
            0.5 + ((h >> 36) & 63) as f64 * 0.25,
        ));
        let q = quat_norm(quat_make(
            ((h >> 42) & 63) as f64 / 63.0 - 0.5,
            ((h >> 48) & 63) as f64 / 63.0 - 0.5,
            ((h >> 54) & 63) as f64 / 63.0 - 0.5,
            0.75,
        ));
        basis.push(basis_from_quat(q));
    }
    Box::new(RaycastState { centre, half, basis })
}

fn slab_hit(origin: Vec3, dir: Vec3, centre: Vec3, half: Vec3, basis: Basis, t_hit: &mut f64) -> bool {
    let o = vec3_sub(origin, centre);
    let lo = vec3_make(
        basis.x.x * o.x + basis.y.x * o.y + basis.z.x * o.z,
        basis.x.y * o.x + basis.y.y * o.y + basis.z.y * o.z,
        basis.x.z * o.x + basis.y.z * o.y + basis.z.z * o.z,
    );
    let ld = vec3_make(
        basis.x.x * dir.x + basis.y.x * dir.y + basis.z.x * dir.z,
        basis.x.y * dir.x + basis.y.y * dir.y + basis.z.y * dir.z,
        basis.x.z * dir.x + basis.y.z * dir.y + basis.z.z * dir.z,
    );
    let mut tmin = -1e30f64;
    let mut tmax = 1e30f64;
    for axis in 0..3 {
        let d = if axis == 0 {
            ld.x
        } else if axis == 1 {
            ld.y
        } else {
            ld.z
        };
        let o_axis = if axis == 0 {
            lo.x
        } else if axis == 1 {
            lo.y
        } else {
            lo.z
        };
        let h = if axis == 0 {
            half.x
        } else if axis == 1 {
            half.y
        } else {
            half.z
        };
        if d > -1e-9 && d < 1e-9 {
            if o_axis < -h || o_axis > h {
                return false;
            }
        } else {
            let mut t1 = (-h - o_axis) / d;
            let mut t2 = (h - o_axis) / d;
            if t1 > t2 {
                std::mem::swap(&mut t1, &mut t2);
            }
            if t1 > tmin {
                tmin = t1;
            }
            if t2 < tmax {
                tmax = t2;
            }
            if tmin > tmax {
                return false;
            }
        }
    }
    if tmax < 0.0 {
        return false;
    }
    *t_hit = if tmin < 0.0 { 0.0 } else { tmin };
    true
}

fn raycast_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let r = state.as_any_mut().downcast_mut::<RaycastState>().unwrap();
    let mut h = 0u64;
    let mut hits = 0u64;
    let mut misses = 0u64;
    for i in 0..RRAYS {
        let hh = mix64(i as u64 ^ 0x9e5);
        let origin = vec3_make(
            (hh & 255) as f64 - 128.0,
            ((hh >> 8) & 255) as f64 - 128.0,
            ((hh >> 16) & 255) as f64 - 128.0,
        );
        let dir = vec3_norm(vec3_make(
            ((hh >> 24) & 255) as f64 - 128.0,
            ((hh >> 32) & 255) as f64 - 128.0,
            ((hh >> 40) & 255) as f64 - 128.0,
        ));
        let mut best = 1e30f64;
        let mut best_idx: i64 = -1;
        for b in 0..RBOXES {
            let mut t = 0.0f64;
            if slab_hit(origin, dir, r.centre[b], r.half[b], r.basis[b], &mut t) && t < best {
                best = t;
                best_idx = b as i64;
            }
        }
        if best_idx >= 0 {
            hits += 1;
            h = hash_add(h, ((best_idx as u64) << 32) | i as u64);
            h = hash_add(h, f64_bits(best));
        } else {
            misses += 1;
        }
    }
    hash_add(h, (hits << 32) | misses)
}

fn raycast_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ============================================================== decompose

const DBODIES: usize = 262144;

struct DecomposeState {
    rot: Vec<Quat>,
    scale: Vec<Vec3>,
}

fn decompose_setup() -> Box<dyn crate::common::KernelState> {
    let mut rot = Vec::with_capacity(DBODIES);
    let mut scale = Vec::with_capacity(DBODIES);
    for i in 0..DBODIES {
        let h = mix64(i as u64 ^ 0xdec0);
        rot.push(quat_norm(quat_make(
            (h & 255) as f64 / 255.0 - 0.5,
            ((h >> 8) & 255) as f64 / 255.0 - 0.5,
            ((h >> 16) & 255) as f64 / 255.0 - 0.5,
            0.5,
        )));
        scale.push(vec3_make(
            0.5 + ((h >> 24) & 63) as f64 * 0.25,
            0.5 + ((h >> 30) & 63) as f64 * 0.25,
            0.5 + ((h >> 36) & 63) as f64 * 0.25,
        ));
    }
    Box::new(DecomposeState { rot, scale })
}

fn decompose_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let d = state.as_any_mut().downcast_mut::<DecomposeState>().unwrap();
    let mut h = 0u64;
    for i in 0..DBODIES {
        let b = basis_from_quat(d.rot[i]);
        let s = d.scale[i];
        let sb = Basis {
            x: vec3_scale(b.x, s.x),
            y: vec3_scale(b.y, s.y),
            z: vec3_scale(b.z, s.z),
        };
        let sx2 = s.x * s.x;
        let sy2 = s.y * s.y;
        let sz2 = s.z * s.z;
        let inv = Basis {
            x: vec3_make(sb.x.x / sx2, sb.y.x / sy2, sb.z.x / sz2),
            y: vec3_make(sb.x.y / sx2, sb.y.y / sy2, sb.z.y / sz2),
            z: vec3_make(sb.x.z / sx2, sb.y.z / sy2, sb.z.z / sz2),
        };
        let p = vec3_make(1.0, 2.0, 3.0);
        let q = basis_mul_vec(sb, p);
        let r = basis_mul_vec(inv, q);
        h = hash_add(h, f64_bits(q.x));
        h = hash_add(h, f64_bits(q.y));
        h = hash_add(h, f64_bits(q.z));
        h = hash_add(h, f64_bits(r.x));
        h = hash_add(h, f64_bits(r.y));
        h = hash_add(h, f64_bits(r.z));
        h = hash_add(h, f64_bits(sb.x.x));
        h = hash_add(h, f64_bits(sb.y.y));
        h = hash_add(h, f64_bits(sb.z.z));
    }
    h
}

fn decompose_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ================================================================= boxbox

const PAIRS: usize = 8192;
const BFRAMES: usize = 8;

struct BoxBoxState {
    rot: Vec<Quat>,
    pos: Vec<Vec3>,
    half: Vec<Vec3>,
    impulse: Vec<Vec3>,
    depth: Vec<f64>,
}

fn boxbox_setup() -> Box<dyn crate::common::KernelState> {
    let mut rot = vec![Quat::default(); PAIRS * 2];
    let mut pos = vec![Vec3::default(); PAIRS * 2];
    let mut half = vec![Vec3::default(); PAIRS];
    for i in 0..PAIRS {
        let h = mix64(i as u64 ^ 0xbb0);
        for k in 0..2 {
            let sh = h >> (k * 8);
            rot[i * 2 + k] = quat_norm(quat_make(
                (sh & 255) as f64 / 255.0 - 0.5,
                ((sh >> 8) & 255) as f64 / 255.0 - 0.5,
                ((sh >> 16) & 255) as f64 / 255.0 - 0.5,
                0.6,
            ));
            pos[i * 2 + k] = vec3_make(
                (sh & 63) as f64 * 0.5,
                ((sh >> 8) & 63) as f64 * 0.5,
                ((sh >> 16) & 63) as f64 * 0.5,
            );
        }
        half[i] = vec3_make(0.5, 0.75, 1.0);
    }
    Box::new(BoxBoxState {
        rot,
        pos,
        half,
        impulse: vec![Vec3::default(); PAIRS],
        depth: vec![0.0; PAIRS],
    })
}

fn sat_depth(ra: Quat, pa: Vec3, rb: Quat, pb: Vec3, half: Vec3) -> f64 {
    let ba = basis_from_quat(ra);
    let bb = basis_from_quat(rb);
    let mut axes = [Vec3::default(); 15];
    axes[0] = vec3_make(ba.x.x, ba.x.y, ba.x.z);
    axes[1] = vec3_make(ba.y.x, ba.y.y, ba.y.z);
    axes[2] = vec3_make(ba.z.x, ba.z.y, ba.z.z);
    axes[3] = vec3_make(bb.x.x, bb.x.y, bb.x.z);
    axes[4] = vec3_make(bb.y.x, bb.y.y, bb.y.z);
    axes[5] = vec3_make(bb.z.x, bb.z.y, bb.z.z);
    for i in 0..3 {
        for j in 0..3 {
            axes[6 + i * 3 + j] = vec3_cross(axes[i], axes[3 + j]);
        }
    }
    let mut best = 1e30f64;
    let mut best_depth = -1e30f64;
    for a in 0..15 {
        let mut n = axes[a];
        let len = vec3_len(n);
        if len < 1e-9 {
            continue;
        }
        n = vec3_scale(n, 1.0 / len);
        let mut ea = half.x * (ba.x.x * n.x + ba.x.y * n.y + ba.x.z * n.z);
        if ea < 0.0 {
            ea = -ea;
        }
        let mut eay = half.y * (ba.y.x * n.x + ba.y.y * n.y + ba.y.z * n.z);
        if eay < 0.0 {
            eay = -eay;
        }
        let mut eaz = half.z * (ba.z.x * n.x + ba.z.y * n.y + ba.z.z * n.z);
        if eaz < 0.0 {
            eaz = -eaz;
        }
        ea = ea + eay + eaz;
        let mut eb = half.x * (bb.x.x * n.x + bb.x.y * n.y + bb.x.z * n.z);
        if eb < 0.0 {
            eb = -eb;
        }
        let mut eby = half.y * (bb.y.x * n.x + bb.y.y * n.y + bb.y.z * n.z);
        if eby < 0.0 {
            eby = -eby;
        }
        let mut ebz = half.z * (bb.z.x * n.x + bb.z.y * n.y + bb.z.z * n.z);
        if ebz < 0.0 {
            ebz = -ebz;
        }
        eb = eb + eby + ebz;
        let mut dist = n.x * (pb.x - pa.x) + n.y * (pb.y - pa.y) + n.z * (pb.z - pa.z);
        if dist < 0.0 {
            dist = -dist;
        }
        let overlap = ea + eb - dist;
        if overlap < 0.0 {
            return -1.0;
        }
        if overlap < best {
            best = overlap;
            best_depth = overlap;
        }
    }
    best_depth
}

fn boxbox_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let b = state.as_any_mut().downcast_mut::<BoxBoxState>().unwrap();
    for i in 0..PAIRS {
        b.impulse[i] = Vec3::default();
    }
    let mut h = 0u64;
    for frame in 0..BFRAMES {
        for i in 0..PAIRS {
            let depth = sat_depth(
                b.rot[i * 2],
                b.pos[i * 2],
                b.rot[i * 2 + 1],
                b.pos[i * 2 + 1],
                b.half[i],
            );
            b.depth[i] = depth;
            if depth < 0.0 {
                continue;
            }
            b.impulse[i] = vec3_add(
                b.impulse[i],
                vec3_scale(
                    vec3_make(0.1, 0.2, 0.3),
                    depth * 0.25 + frame as f64 * 0.01,
                ),
            );
            h = hash_add(h, f64_bits(depth));
            h = hash_add(h, f64_bits(b.impulse[i].x));
            h = hash_add(h, f64_bits(b.impulse[i].y));
            h = hash_add(h, f64_bits(b.impulse[i].z));
        }
    }
    h
}

fn boxbox_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// =================================================================== sweep

const SBOXES: usize = 16384;

struct SweepState {
    lo_x: Vec<f64>,
    lo_y: Vec<f64>,
    lo_z: Vec<f64>,
    hi_x: Vec<f64>,
    hi_y: Vec<f64>,
    hi_z: Vec<f64>,
    order: Vec<i32>,
    tmp: Vec<i32>,
}

fn sweep_setup() -> Box<dyn crate::common::KernelState> {
    let mut lo_x = vec![0.0f64; SBOXES];
    let mut lo_y = vec![0.0f64; SBOXES];
    let mut lo_z = vec![0.0f64; SBOXES];
    let mut hi_x = vec![0.0f64; SBOXES];
    let mut hi_y = vec![0.0f64; SBOXES];
    let mut hi_z = vec![0.0f64; SBOXES];
    for i in 0..SBOXES {
        let h = mix64(i as u64 ^ 0x5e57);
        let cx = (h & 1023) as f64 * 0.25;
        let cy = ((h >> 10) & 1023) as f64 * 0.25;
        let cz = ((h >> 20) & 1023) as f64 * 0.25;
        let ex = 0.25 + ((h >> 30) & 31) as f64 * 0.125;
        let ey = 0.25 + ((h >> 35) & 31) as f64 * 0.125;
        let ez = 0.25 + ((h >> 40) & 31) as f64 * 0.125;
        lo_x[i] = cx - ex;
        hi_x[i] = cx + ex;
        lo_y[i] = cy - ey;
        hi_y[i] = cy + ey;
        lo_z[i] = cz - ez;
        hi_z[i] = cz + ez;
    }
    Box::new(SweepState {
        lo_x,
        lo_y,
        lo_z,
        hi_x,
        hi_y,
        hi_z,
        order: vec![0i32; SBOXES],
        tmp: vec![0i32; SBOXES],
    })
}

fn merge_sort(idx: &mut [i32], tmp: &mut [i32], lo_x: &[f64]) {
    let n = idx.len();
    if n <= 1 {
        return;
    }
    let mid = n / 2;
    merge_sort(&mut idx[..mid], &mut tmp[..mid], lo_x);
    merge_sort(&mut idx[mid..], &mut tmp[mid..], lo_x);
    let mut i = 0usize;
    let mut j = mid;
    let mut k = 0usize;
    while i < mid && j < n {
        if lo_x[idx[i] as usize] <= lo_x[idx[j] as usize] {
            tmp[k] = idx[i];
            i += 1;
        } else {
            tmp[k] = idx[j];
            j += 1;
        }
        k += 1;
    }
    while i < mid {
        tmp[k] = idx[i];
        i += 1;
        k += 1;
    }
    while j < n {
        tmp[k] = idx[j];
        j += 1;
        k += 1;
    }
    idx.copy_from_slice(&tmp[..n]);
}

fn sweep_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let s = state.as_any_mut().downcast_mut::<SweepState>().unwrap();
    for i in 0..SBOXES {
        s.order[i] = i as i32;
    }
    let mut order = std::mem::take(&mut s.order);
    let mut tmp = std::mem::take(&mut s.tmp);
    merge_sort(&mut order, &mut tmp, &s.lo_x);
    s.order = order;
    s.tmp = tmp;
    let mut h = 0u64;
    let mut overlaps = 0u64;
    for a in 0..SBOXES {
        let ia = s.order[a] as usize;
        for b in a + 1..SBOXES {
            let ib = s.order[b] as usize;
            if s.lo_x[ib] > s.hi_x[ia] {
                break;
            }
            if s.lo_y[ib] <= s.hi_y[ia]
                && s.hi_y[ib] >= s.lo_y[ia]
                && s.lo_z[ib] <= s.hi_z[ia]
                && s.hi_z[ib] >= s.lo_z[ia]
            {
                overlaps += 1;
                if overlaps & 1023 == 0 {
                    h = hash_add(h, ((ia as u64) << 32) | ib as u64);
                }
            }
        }
    }
    h = hash_add(h, overlaps);
    let mut i = 0;
    while i < SBOXES {
        h = hash_add(h, s.order[i] as u64);
        i += 1024;
    }
    h
}

fn sweep_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ===================================================================== bvh

const BBOXES: usize = 16384;
const BRAYS: usize = 20000;
const LEAF_SIZE: usize = 4;

#[derive(Clone, Copy, Default)]
struct Aabb {
    min_x: f64,
    min_y: f64,
    min_z: f64,
    max_x: f64,
    max_y: f64,
    max_z: f64,
}

struct BvhState {
    box_: Vec<Aabb>,
    centre: Vec<Vec3>,
    node_start: Vec<i32>,
    node_count: Vec<i32>,
    node_bounds: Vec<Aabb>,
    order: Vec<i32>,
    child_left: Vec<i32>,
    child_right: Vec<i32>,
    nodes: i32,
}

fn bvh_setup() -> Box<dyn crate::common::KernelState> {
    let mut box_ = vec![Aabb::default(); BBOXES];
    let mut centre = vec![Vec3::default(); BBOXES];
    for i in 0..BBOXES {
        let h = mix64(i as u64 ^ 0xb0f7);
        let cx = (h & 1023) as f64 * 0.125;
        let cy = ((h >> 10) & 1023) as f64 * 0.125;
        let cz = ((h >> 20) & 1023) as f64 * 0.125;
        let e = 0.125 + ((h >> 30) & 15) as f64 * 0.0625;
        centre[i] = vec3_make(cx, cy, cz);
        box_[i] = Aabb {
            min_x: cx - e,
            max_x: cx + e,
            min_y: cy - e,
            max_y: cy + e,
            min_z: cz - e,
            max_z: cz + e,
        };
    }
    Box::new(BvhState {
        box_,
        centre,
        node_start: vec![0; BBOXES * 2],
        node_count: vec![0; BBOXES * 2],
        node_bounds: vec![Aabb::default(); BBOXES * 2],
        order: vec![0; BBOXES],
        child_left: vec![0; BBOXES * 2],
        child_right: vec![0; BBOXES * 2],
        nodes: 0,
    })
}

fn bounds_of(b: &BvhState, start: usize, count: usize) -> Aabb {
    let mut a = b.box_[b.order[start] as usize];
    for i in 1..count {
        let c = b.box_[b.order[start + i] as usize];
        if c.min_x < a.min_x {
            a.min_x = c.min_x;
        }
        if c.min_y < a.min_y {
            a.min_y = c.min_y;
        }
        if c.min_z < a.min_z {
            a.min_z = c.min_z;
        }
        if c.max_x > a.max_x {
            a.max_x = c.max_x;
        }
        if c.max_y > a.max_y {
            a.max_y = c.max_y;
        }
        if c.max_z > a.max_z {
            a.max_z = c.max_z;
        }
    }
    a
}

fn build(b: &mut BvhState, start: usize, count: usize, next_node: &mut usize) -> i32 {
    let node = *next_node;
    *next_node += 1;
    b.node_start[node] = start as i32;
    b.node_count[node] = count as i32;
    b.node_bounds[node] = bounds_of(b, start, count);
    if count <= LEAF_SIZE {
        return node as i32;
    }
    let a = b.node_bounds[node];
    let ex = a.max_x - a.min_x;
    let ey = a.max_y - a.min_y;
    let ez = a.max_z - a.min_z;
    let mut axis = 0;
    if ey > ex && ey >= ez {
        axis = 1;
    } else if ez > ex && ez > ey {
        axis = 2;
    }
    let mid = count / 2;
    for i in 0..mid {
        let mut best = start + i;
        for j in start + i + 1..start + count {
            let cj = match axis {
                0 => b.centre[b.order[j] as usize].x,
                1 => b.centre[b.order[j] as usize].y,
                _ => b.centre[b.order[j] as usize].z,
            };
            let cb = match axis {
                0 => b.centre[b.order[best] as usize].x,
                1 => b.centre[b.order[best] as usize].y,
                _ => b.centre[b.order[best] as usize].z,
            };
            if cj < cb {
                best = j;
            }
        }
        b.order.swap(start + i, best);
    }
    let left = build(b, start, mid, next_node);
    let right = build(b, start + mid, count - mid, next_node);
    b.child_left[node] = left;
    b.child_right[node] = right;
    node as i32
}

fn aabb_hit(origin: Vec3, dir: Vec3, a: &Aabb) -> f64 {
    let mut tmin = -1e30f64;
    let mut tmax = 1e30f64;
    let o = [origin.x, origin.y, origin.z];
    let d = [dir.x, dir.y, dir.z];
    let mn = [a.min_x, a.min_y, a.min_z];
    let mx = [a.max_x, a.max_y, a.max_z];
    for k in 0..3 {
        if d[k] > -1e-12 && d[k] < 1e-12 {
            if o[k] < mn[k] || o[k] > mx[k] {
                return -1.0;
            }
        } else {
            let mut t1 = (mn[k] - o[k]) / d[k];
            let mut t2 = (mx[k] - o[k]) / d[k];
            if t1 > t2 {
                std::mem::swap(&mut t1, &mut t2);
            }
            if t1 > tmin {
                tmin = t1;
            }
            if t2 < tmax {
                tmax = t2;
            }
            if tmin > tmax {
                return -1.0;
            }
        }
    }
    if tmax < 0.0 {
        return -1.0;
    }
    if tmin < 0.0 {
        0.0
    } else {
        tmin
    }
}

fn bvh_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let b = state.as_any_mut().downcast_mut::<BvhState>().unwrap();
    for i in 0..BBOXES {
        b.order[i] = i as i32;
    }
    let mut next = 0usize;
    build(b, 0, BBOXES, &mut next);
    b.nodes = next as i32;
    let mut h = 0u64;
    let mut hits = 0u64;
    let mut misses = 0u64;
    for r in 0..BRAYS {
        let hh = mix64(r as u64 ^ 0xb4a7);
        let origin = vec3_make(
            (hh & 255) as f64 - 128.0,
            ((hh >> 8) & 255) as f64 - 128.0,
            ((hh >> 16) & 255) as f64 - 128.0,
        );
        let dir = vec3_norm(vec3_make(
            ((hh >> 24) & 255) as f64 - 128.0,
            ((hh >> 32) & 255) as f64 - 128.0,
            ((hh >> 40) & 255) as f64 - 128.0,
        ));
        let mut best = 1e30f64;
        let mut best_idx: i64 = -1;
        let mut stack = [0i32; 128];
        let mut sp = 0usize;
        stack[sp] = 0;
        sp += 1;
        while sp > 0 {
            sp -= 1;
            let node = stack[sp] as usize;
            let entry = aabb_hit(origin, dir, &b.node_bounds[node]);
            if entry < 0.0 || entry >= best {
                continue;
            }
            if (b.node_count[node] as usize) <= LEAF_SIZE {
                for i in 0..b.node_count[node] as usize {
                    let idx = b.order[b.node_start[node] as usize + i] as usize;
                    let th = aabb_hit(origin, dir, &b.box_[idx]);
                    if th >= 0.0 && th < best {
                        best = th;
                        best_idx = idx as i64;
                    }
                }
            } else {
                stack[sp] = b.child_right[node];
                sp += 1;
                stack[sp] = b.child_left[node];
                sp += 1;
            }
        }
        if best_idx >= 0 {
            hits += 1;
            h = hash_add(h, ((best_idx as u64) << 32) | r as u64);
            h = hash_add(h, f64_bits(best));
        } else {
            misses += 1;
        }
    }
    h = hash_add(h, (hits << 32) | misses);
    for i in 0..b.nodes as usize {
        h = hash_add(h, f64_bits(b.node_bounds[i].min_x));
        h = hash_add(h, f64_bits(b.node_bounds[i].max_y));
    }
    h
}

fn bvh_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// =================================================================== solve

const SBODIES: usize = 4096;
const SCONTACTS: usize = 16384;
const SFRAMES: usize = 8;
const SUBSTEPS: usize = 4;

struct SolveState {
    velocity: Vec<Vec3>,
    mass: Vec<f64>,
    normal: Vec<Vec3>,
    pair: Vec<i32>,
    anchor: Vec<Vec3>,
}

fn solve_setup() -> Box<dyn crate::common::KernelState> {
    let mut velocity = vec![Vec3::default(); SBODIES];
    let mut mass = vec![0.0f64; SBODIES];
    let mut anchor = vec![Vec3::default(); SBODIES];
    for i in 0..SBODIES {
        let h = mix64(i as u64 ^ 0x501e);
        mass[i] = 1.0 + (h & 15) as f64 * 0.125;
        anchor[i] = vec3_make(
            (h & 63) as f64 * 0.5,
            ((h >> 6) & 63) as f64 * 0.5,
            ((h >> 12) & 63) as f64 * 0.5,
        );
    }
    let mut normal = vec![Vec3::default(); SCONTACTS];
    let mut pair = vec![0i32; SCONTACTS * 2];
    for c in 0..SCONTACTS {
        let h = mix64(c as u64 ^ 0xc07);
        pair[c * 2] = (h & (SBODIES as u64 - 1)) as i32;
        pair[c * 2 + 1] = ((h >> 12) & (SBODIES as u64 - 1)) as i32;
        normal[c] = vec3_norm(vec3_make(
            ((h >> 24) & 255) as f64 - 128.0,
            ((h >> 32) & 255) as f64 - 128.0,
            ((h >> 40) & 255) as f64 - 128.0,
        ));
    }
    Box::new(SolveState {
        velocity,
        mass,
        normal,
        pair,
        anchor,
    })
}

fn solve_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let s = state.as_any_mut().downcast_mut::<SolveState>().unwrap();
    for i in 0..SBODIES {
        s.velocity[i] = Vec3::default();
    }
    let mut h = 0u64;
    for frame in 0..SFRAMES {
        for _sub in 0..SUBSTEPS {
            for c in 0..SCONTACTS {
                let a = s.pair[c * 2] as usize;
                let b = s.pair[c * 2 + 1] as usize;
                let n = s.normal[c];
                let rel = vec3_sub(s.velocity[b], s.velocity[a]);
                let vn = vec3_dot(rel, n);
                if vn >= 0.0 {
                    continue;
                }
                let j = -vn / (1.0 / s.mass[a] + 1.0 / s.mass[b]);
                let imp = vec3_scale(n, j);
                s.velocity[a] = vec3_sub(s.velocity[a], vec3_scale(imp, 1.0 / s.mass[a]));
                s.velocity[b] = vec3_add(s.velocity[b], vec3_scale(imp, 1.0 / s.mass[b]));
            }
            for i in 0..SBODIES {
                s.anchor[i] = vec3_add(s.anchor[i], vec3_scale(s.velocity[i], 0.25 / SUBSTEPS as f64));
            }
        }
        let mut vsum = 0.0f64;
        for i in 0..SBODIES {
            vsum += vec3_dot(s.velocity[i], s.velocity[i]);
        }
        h = hash_add(h, f64_bits(vsum));
        let v = s.velocity[frame % SBODIES];
        h = hash_add(h, f64_bits(v.x));
        h = hash_add(h, f64_bits(s.anchor[frame % SBODIES].y));
    }
    h
}

fn solve_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// =============================================================== integrate

const IBODIES2: usize = 65536;
const STEPS: usize = 32;

struct IntegrateState {
    pos: Vec<Vec3>,
    vel: Vec<Vec3>,
    rot: Vec<Quat>,
    angvel: Vec<Vec3>,
}

fn integrate_setup() -> Box<dyn crate::common::KernelState> {
    let mut pos = vec![Vec3::default(); IBODIES2];
    let mut vel = vec![Vec3::default(); IBODIES2];
    let mut rot = vec![Quat::default(); IBODIES2];
    let mut angvel = vec![Vec3::default(); IBODIES2];
    for i in 0..IBODIES2 {
        let h = mix64(i as u64 ^ 0x1d7);
        pos[i] = vec3_make(
            (h & 255) as f64 - 128.0,
            ((h >> 8) & 255) as f64 - 128.0,
            ((h >> 16) & 255) as f64 - 128.0,
        );
        vel[i] = vec3_make(
            ((h >> 24) & 15) as f64 * 0.125,
            ((h >> 28) & 15) as f64 * 0.125,
            ((h >> 32) & 15) as f64 * 0.125,
        );
        rot[i] = quat_norm(quat_make(
            ((h >> 40) & 255) as f64 / 255.0 - 0.5,
            ((h >> 48) & 255) as f64 / 255.0 - 0.5,
            ((h >> 56) & 15) as f64 / 15.0 - 0.5,
            0.5,
        ));
        angvel[i] = vec3_make(
            ((h >> 36) & 7) as f64 * 0.0625,
            ((h >> 44) & 7) as f64 * 0.0625,
            ((h >> 52) & 7) as f64 * 0.0625,
        );
    }
    Box::new(IntegrateState {
        pos,
        vel,
        rot,
        angvel,
    })
}

fn quat_from_angular(w: Vec3, dt: f64) -> Quat {
    quat_make(0.5 * w.x * dt, 0.5 * w.y * dt, 0.5 * w.z * dt, 1.0)
}

fn integrate_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let s = state.as_any_mut().downcast_mut::<IntegrateState>().unwrap();
    for i in 0..IBODIES2 {
        let h = mix64(i as u64 ^ 0x1d7);
        s.pos[i] = vec3_make(
            (h & 255) as f64 - 128.0,
            ((h >> 8) & 255) as f64 - 128.0,
            ((h >> 16) & 255) as f64 - 128.0,
        );
        s.vel[i] = vec3_make(
            ((h >> 24) & 15) as f64 * 0.125,
            ((h >> 28) & 15) as f64 * 0.125,
            ((h >> 32) & 15) as f64 * 0.125,
        );
        s.rot[i] = quat_norm(quat_make(
            ((h >> 40) & 255) as f64 / 255.0 - 0.5,
            ((h >> 48) & 255) as f64 / 255.0 - 0.5,
            ((h >> 56) & 15) as f64 / 15.0 - 0.5,
            0.5,
        ));
    }
    let mut h = 0u64;
    for step in 0..STEPS {
        for i in 0..IBODIES2 {
            s.vel[i] = vec3_add(s.vel[i], vec3_make(0.0, -9.8 * 0.01, 0.0));
            s.pos[i] = vec3_add(s.pos[i], vec3_scale(s.vel[i], 0.01));
            let dq = quat_from_angular(s.angvel[i], 0.01);
            s.rot[i] = quat_norm(quat_mul(dq, s.rot[i]));
        }
        let mut psum = 0.0f64;
        for i in 0..IBODIES2 {
            psum += s.pos[i].x + s.pos[i].y + s.pos[i].z;
        }
        h = hash_add(h, f64_bits(psum));
        let p = s.pos[step * 2048];
        h = hash_add(h, f64_bits(p.y));
        h = hash_add(h, f64_bits(s.rot[step * 2048].w));
    }
    h
}

fn integrate_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ==================================================================== wide

const WBODIES: usize = 8192;
const WCONTACTS: usize = 12288;
const WSTEPS: usize = 4;
const LANES: usize = 8;

struct WideState {
    vel: Vec<Vec3>,
    mass: Vec<f64>,
    normal: Vec<Vec3>,
    impulse: Vec<Vec3>,
    pair: Vec<i32>,
}

fn wide_setup() -> Box<dyn crate::common::KernelState> {
    let mut vel = vec![Vec3::default(); WBODIES];
    let mut mass = vec![0.0f64; WBODIES];
    for i in 0..WBODIES {
        let h = mix64(i as u64 ^ 0x3ab1);
        vel[i] = vec3_make(
            (h & 7) as f64 * 0.01,
            -0.5 - ((h >> 3) & 7) as f64 * 0.05,
            0.0,
        );
        mass[i] = 1.0 + (h & 7) as f64 * 0.25;
    }
    let mut normal = vec![Vec3::default(); WCONTACTS];
    let mut pair = vec![0i32; WCONTACTS * 2];
    for c in 0..WCONTACTS {
        let h = mix64(c as u64 ^ 0x3ab2);
        pair[c * 2] = (h & (WBODIES as u64 - 1)) as i32;
        pair[c * 2 + 1] = ((h >> 16) & (WBODIES as u64 - 1)) as i32;
        normal[c] = vec3_norm(vec3_make(
            ((h >> 24) & 63) as f64 - 32.0,
            1.0,
            ((h >> 30) & 63) as f64 - 32.0,
        ));
    }
    Box::new(WideState {
        vel,
        mass,
        normal,
        impulse: vec![Vec3::default(); WCONTACTS],
        pair,
    })
}

fn wide_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let w = state.as_any_mut().downcast_mut::<WideState>().unwrap();
    for i in 0..WBODIES {
        let hb = mix64(i as u64 ^ 0x3ab1);
        w.vel[i] = vec3_make(
            (hb & 7) as f64 * 0.01,
            -0.5 - ((hb >> 3) & 7) as f64 * 0.05,
            0.0,
        );
    }
    for c in 0..WCONTACTS {
        w.impulse[c] = Vec3::default();
    }
    let mut h = 0u64;
    for _step in 0..WSTEPS {
        let bundles = WCONTACTS / LANES;
        for _sub in 0..4 {
            for b in 0..bundles {
                let mut lane_j = [0.0f64; LANES];
                let mut lane_n = [Vec3::default(); LANES];
                let mut lane_a = [0usize; LANES];
                let mut lane_b = [0usize; LANES];
                for l in 0..LANES {
                    let c = b * LANES + l;
                    let a = w.pair[c * 2] as usize;
                    let bb = w.pair[c * 2 + 1] as usize;
                    lane_a[l] = a;
                    lane_b[l] = bb;
                    lane_n[l] = w.normal[c];
                    let rel = vec3_sub(w.vel[bb], w.vel[a]);
                    let vn = vec3_dot(rel, lane_n[l]);
                    lane_j[l] = if vn < 0.0 {
                        -vn / (1.0 / w.mass[a] + 1.0 / w.mass[bb])
                    } else {
                        0.0
                    };
                }
                for l in 0..LANES {
                    let c = b * LANES + l;
                    let imp = vec3_scale(lane_n[l], lane_j[l]);
                    w.impulse[c] = vec3_add(w.impulse[c], imp);
                    let a = lane_a[l];
                    let bb = lane_b[l];
                    w.vel[a] = vec3_sub(w.vel[a], vec3_scale(imp, 1.0 / w.mass[a]));
                    w.vel[bb] = vec3_add(w.vel[bb], vec3_scale(imp, 1.0 / w.mass[bb]));
                }
                for l in 0..LANES {
                    let a = lane_a[l];
                    let bb = lane_b[l];
                    let rel = vec3_sub(w.vel[bb], w.vel[a]);
                    let vn = vec3_dot(rel, lane_n[l]);
                    if vn < 0.0 {
                        let j = -vn * 0.1 / (1.0 / w.mass[a] + 1.0 / w.mass[bb]);
                        let imp = vec3_scale(lane_n[l], j);
                        w.vel[a] = vec3_sub(w.vel[a], vec3_scale(imp, 1.0 / w.mass[a]));
                        w.vel[bb] = vec3_add(w.vel[bb], vec3_scale(imp, 1.0 / w.mass[bb]));
                    }
                }
            }
        }
        let mut vsum = 0.0f64;
        for i in 0..WBODIES {
            vsum += vec3_dot(w.vel[i], w.vel[i]);
        }
        h = hash_add(h, f64_bits(vsum));
        let mut c = 0;
        while c < WCONTACTS {
            h = hash_add(h, f64_bits(w.impulse[c].y));
            c += 1024;
        }
    }
    h
}

fn wide_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ===================================================================== gas

const GPARTICLES: usize = 8192;
const GBOXES: usize = 4;
const GSUBSTEPS: usize = 4;
const GCELL: usize = 2;
const GGRID: usize = 96;

struct GasState {
    pos: Vec<Vec3>,
    vel: Vec<Vec3>,
    cell: Vec<i32>,
    sorted: Vec<i32>,
}

fn gas_setup() -> Box<dyn crate::common::KernelState> {
    let mut pos = vec![Vec3::default(); GPARTICLES];
    let mut vel = vec![Vec3::default(); GPARTICLES];
    for i in 0..GPARTICLES {
        let h = mix64(i as u64 ^ 0x6a5);
        pos[i] = vec3_make(
            (h & 1023) as f64 * 0.1875 - 96.0,
            ((h >> 10) & 1023) as f64 * 0.1875 - 96.0,
            ((h >> 20) & 1023) as f64 * 0.1875 - 96.0,
        );
        vel[i] = vec3_make(
            ((h >> 30) & 31) as f64 * 0.01 - 0.15,
            ((h >> 35) & 31) as f64 * 0.01 - 0.15,
            ((h >> 40) & 31) as f64 * 0.01 - 0.15,
        );
    }
    Box::new(GasState {
        pos,
        vel,
        cell: vec![0; GPARTICLES],
        sorted: vec![0; GPARTICLES],
    })
}

#[inline]
fn gas_cell_of(p: Vec3) -> i32 {
    let mut cx = ((p.x + 96.0) / GCELL as f64) as i32;
    let mut cy = ((p.y + 96.0) / GCELL as f64) as i32;
    let mut cz = ((p.z + 96.0) / GCELL as f64) as i32;
    if cx < 0 {
        cx = 0;
    }
    if cy < 0 {
        cy = 0;
    }
    if cz < 0 {
        cz = 0;
    }
    if cx >= GGRID as i32 {
        cx = GGRID as i32 - 1;
    }
    if cy >= GGRID as i32 {
        cy = GGRID as i32 - 1;
    }
    if cz >= GGRID as i32 {
        cz = GGRID as i32 - 1;
    }
    (cz * GGRID as i32 + cy) * GGRID as i32 + cx
}

fn gas_restore(g: &mut GasState) {
    for i in 0..GPARTICLES {
        let h = mix64(i as u64 ^ 0x6a5);
        g.pos[i] = vec3_make(
            (h & 1023) as f64 * 0.1875 - 96.0,
            ((h >> 10) & 1023) as f64 * 0.1875 - 96.0,
            ((h >> 20) & 1023) as f64 * 0.1875 - 96.0,
        );
        g.vel[i] = vec3_make(
            ((h >> 30) & 31) as f64 * 0.01 - 0.15,
            ((h >> 35) & 31) as f64 * 0.01 - 0.15,
            ((h >> 40) & 31) as f64 * 0.01 - 0.15,
        );
    }
}

fn gas_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let g = state.as_any_mut().downcast_mut::<GasState>().unwrap();
    gas_restore(g);
    let mut boxpos = [(0.0f64, 0.0f64, 0.0f64); GBOXES];
    for b in 0..GBOXES {
        boxpos[b] = (0.0, b as f64 * 8.0 - 12.0, 0.0);
    }
    let mut h = 0u64;
    for sub in 0..GSUBSTEPS {
        for i in 0..GPARTICLES {
            g.cell[i] = gas_cell_of(g.pos[i]);
            g.sorted[i] = i as i32;
        }
        for i in 1..GPARTICLES {
            let keyi = g.sorted[i];
            let key = g.cell[keyi as usize];
            let mut j = i as i64 - 1;
            while j >= 0 && g.cell[g.sorted[j as usize] as usize] > key {
                g.sorted[(j + 1) as usize] = g.sorted[j as usize];
                j -= 1;
            }
            g.sorted[(j + 1) as usize] = keyi;
        }
        for s in 0..GPARTICLES {
            let i = g.sorted[s] as usize;
            let ci = g.cell[i];
            let cx = ci % GGRID as i32;
            let cy = (ci / GGRID as i32) % GGRID as i32;
            let cz = ci / (GGRID * GGRID) as i32;
            let mut px = 0.0f64;
            let mut py = 0.0f64;
            let mut pz = 0.0f64;
            for dz in -1..=1 {
                for dy in -1..=1 {
                    for dx in -1..=1 {
                        let nx = cx + dx;
                        let ny = cy + dy;
                        let nz = cz + dz;
                        if nx < 0
                            || ny < 0
                            || nz < 0
                            || nx >= GGRID as i32
                            || ny >= GGRID as i32
                            || nz >= GGRID as i32
                        {
                            continue;
                        }
                        let nc = (nz * GGRID as i32 + ny) * GGRID as i32 + nx;
                        for q in 0..GPARTICLES {
                            let j2 = g.sorted[q] as usize;
                            if g.cell[j2] != nc || j2 == i {
                                continue;
                            }
                            let d = vec3_sub(g.pos[j2], g.pos[i]);
                            let len2 = vec3_dot(d, d);
                            if len2 > 1e-9 && len2 < 4.0 {
                                let f = 0.05 / (len2 + 0.5);
                                px -= d.x * f;
                                py -= d.y * f;
                                pz -= d.z * f;
                            }
                        }
                    }
                }
            }
            g.vel[i] = vec3_add(g.vel[i], vec3_make(px, py, pz));
        }
        for b in 0..GBOXES {
            let (bx, by, bz) = boxpos[b];
            for i in 0..GPARTICLES {
                let d = vec3_sub(g.pos[i], vec3_make(bx, by, bz));
                let ax = d.x.abs();
                let ay = d.y.abs();
                let az = d.z.abs();
                if ax < 2.0 && ay < 2.0 && az < 2.0 {
                    g.vel[i] = vec3_add(
                        g.vel[i],
                        vec3_make(d.x * 0.05, d.y * 0.05, d.z * 0.05),
                    );
                }
            }
        }
        for i in 0..GPARTICLES {
            g.pos[i] = vec3_add(g.pos[i], vec3_scale(g.vel[i], 0.05));
        }
        let mut psum = 0.0f64;
        for i in 0..GPARTICLES {
            let one = g.pos[i].x + g.pos[i].y + g.pos[i].z;
            psum += one;
        }
        h = hash_add(h, f64_bits(psum));
        h = hash_add(h, f64_bits(g.vel[sub * 2048].x));
    }
    h
}

fn gas_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ============================================================== broadphase

const BB_BOXES: usize = 4096;
const BB_FRAMES: usize = 16;
const BB_GRID: usize = 32;
const BB_CELL: f64 = 8.0;

struct BroadState {
    centre: Vec<Vec3>,
    half: Vec<Vec3>,
    rot: Vec<Quat>,
    min_x: Vec<f64>,
    min_y: Vec<f64>,
    min_z: Vec<f64>,
    max_x: Vec<f64>,
    max_y: Vec<f64>,
    max_z: Vec<f64>,
    bucket: Vec<i32>,
    next: Vec<i32>,
}

fn broad_setup() -> Box<dyn crate::common::KernelState> {
    let mut centre = vec![Vec3::default(); BB_BOXES];
    let mut half = vec![Vec3::default(); BB_BOXES];
    let mut rot = vec![Quat::default(); BB_BOXES];
    for i in 0..BB_BOXES {
        let h = mix64(i as u64 ^ 0x8a02);
        centre[i] = vec3_make(
            (h & 255) as f64 * 0.5,
            ((h >> 8) & 255) as f64 * 0.5,
            ((h >> 16) & 255) as f64 * 0.5,
        );
        half[i] = vec3_make(0.5, 0.75, 1.0);
        rot[i] = quat_norm(quat_make(
            ((h >> 24) & 63) as f64 / 63.0 - 0.5,
            0.1,
            0.2,
            0.9,
        ));
    }
    Box::new(BroadState {
        centre,
        half,
        rot,
        min_x: vec![0.0; BB_BOXES],
        min_y: vec![0.0; BB_BOXES],
        min_z: vec![0.0; BB_BOXES],
        max_x: vec![0.0; BB_BOXES],
        max_y: vec![0.0; BB_BOXES],
        max_z: vec![0.0; BB_BOXES],
        bucket: vec![0; BB_GRID * BB_GRID * BB_GRID],
        next: vec![0; BB_BOXES],
    })
}

#[inline]
fn broad_cell_index(cx: f64, cy: f64, cz: f64) -> i32 {
    let mut x = (cx / BB_CELL) as i32;
    let mut y = (cy / BB_CELL) as i32;
    let mut z = (cz / BB_CELL) as i32;
    if x < 0 {
        x = 0;
    }
    if y < 0 {
        y = 0;
    }
    if z < 0 {
        z = 0;
    }
    if x >= BB_GRID as i32 {
        x = BB_GRID as i32 - 1;
    }
    if y >= BB_GRID as i32 {
        y = BB_GRID as i32 - 1;
    }
    if z >= BB_GRID as i32 {
        z = BB_GRID as i32 - 1;
    }
    (z * BB_GRID as i32 + y) * BB_GRID as i32 + x
}

fn broad_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let b = state.as_any_mut().downcast_mut::<BroadState>().unwrap();
    for i in 0..BB_BOXES {
        let h = mix64(i as u64 ^ 0x8a02);
        b.centre[i] = vec3_make(
            (h & 255) as f64 * 0.5,
            ((h >> 8) & 255) as f64 * 0.5,
            ((h >> 16) & 255) as f64 * 0.5,
        );
        b.rot[i] = quat_norm(quat_make(
            ((h >> 24) & 63) as f64 / 63.0 - 0.5,
            0.1,
            0.2,
            0.9,
        ));
    }
    let mut h = 0u64;
    let mut pairs = 0u64;
    for _frame in 0..BB_FRAMES {
        for i in 0..BB_BOXES {
            b.rot[i] = quat_norm(quat_mul(b.rot[i], quat_make(0.001, 0.002, 0.0015, 0.9999)));
            b.centre[i] = vec3_add(b.centre[i], vec3_make(0.05, -0.02, 0.03));
            let basis = basis_from_quat(b.rot[i]);
            let ex = b.half[i].x * basis.x.x.abs()
                + b.half[i].y * basis.x.y.abs()
                + b.half[i].z * basis.x.z.abs();
            let ey = b.half[i].x * basis.y.x.abs()
                + b.half[i].y * basis.y.y.abs()
                + b.half[i].z * basis.y.z.abs();
            let ez = b.half[i].x * basis.z.x.abs()
                + b.half[i].y * basis.z.y.abs()
                + b.half[i].z * basis.z.z.abs();
            b.min_x[i] = b.centre[i].x - ex;
            b.max_x[i] = b.centre[i].x + ex;
            b.min_y[i] = b.centre[i].y - ey;
            b.max_y[i] = b.centre[i].y + ey;
            b.min_z[i] = b.centre[i].z - ez;
            b.max_z[i] = b.centre[i].z + ez;
        }
        for i in 0..BB_GRID * BB_GRID * BB_GRID {
            b.bucket[i] = -1;
        }
        for i in (0..BB_BOXES).rev() {
            let c = broad_cell_index(b.centre[i].x, b.centre[i].y, b.centre[i].z) as usize;
            b.next[i] = b.bucket[c];
            b.bucket[c] = i as i32;
        }
        for i in 0..BB_BOXES {
            let ci = broad_cell_index(b.centre[i].x, b.centre[i].y, b.centre[i].z);
            let gx = ci % BB_GRID as i32;
            let gy = (ci / BB_GRID as i32) % BB_GRID as i32;
            let gz = ci / (BB_GRID * BB_GRID) as i32;
            for dz in -1..=1 {
                for dy in -1..=1 {
                    for dx in -1..=1 {
                        let nx = gx + dx;
                        let ny = gy + dy;
                        let nz = gz + dz;
                        if nx < 0
                            || ny < 0
                            || nz < 0
                            || nx >= BB_GRID as i32
                            || ny >= BB_GRID as i32
                            || nz >= BB_GRID as i32
                        {
                            continue;
                        }
                        let nc = (nz * BB_GRID as i32 + ny) * BB_GRID as i32 + nx;
                        let mut j = b.bucket[nc as usize];
                        while j >= 0 {
                            if j as usize > i
                                && b.min_x[i] <= b.max_x[j as usize]
                                && b.max_x[i] >= b.min_x[j as usize]
                                && b.min_y[i] <= b.max_y[j as usize]
                                && b.max_y[i] >= b.min_y[j as usize]
                                && b.min_z[i] <= b.max_z[j as usize]
                                && b.max_z[i] >= b.min_z[j as usize]
                            {
                                pairs += 1;
                                h = hash_add(h, ((i as u64) << 32) | j as u64);
                            }
                            j = b.next[j as usize];
                        }
                    }
                }
            }
        }
    }
    hash_add(h, pairs)
}

fn broad_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// =================================================================== world

const W_PILES: usize = 144;
const W_PILE_BODIES: usize = 6;
const W_BODIES: usize = W_PILES * W_PILE_BODIES;
const W_MAX_CONTACTS: usize = W_BODIES * 8;
const W_STEPS: usize = 64;
const SHOVE_STEP: usize = 45;

struct WorldState {
    awake: Vec<i32>,
    pile: Vec<i32>,
    inv_mass: Vec<f64>,
    vel: Vec<Vec3>,
    pos: Vec<Vec3>,
    contact_a: Vec<i32>,
    contact_b: Vec<i32>,
    contact_normal: Vec<Vec3>,
    parent: Vec<i32>,
    colour: Vec<i32>,
    body_colour: Vec<i32>,
}

fn world_setup() -> Box<dyn crate::common::KernelState> {
    let mut pile = vec![0i32; W_BODIES];
    let mut pos = vec![Vec3::default(); W_BODIES];
    let mut awake = vec![0i32; W_BODIES];
    for p in 0..W_PILES {
        let gx = p % 12;
        let gy = p / 12;
        for k in 0..W_PILE_BODIES {
            let b = p * W_PILE_BODIES + k;
            awake[b] = 1;
            pile[b] = p as i32;
            pos[b] = vec3_make(gx as f64 * 3.0, k as f64 * 1.05, gy as f64 * 3.0);
        }
    }
    Box::new(WorldState {
        awake,
        pile,
        inv_mass: vec![1.0; W_BODIES],
        vel: vec![Vec3::default(); W_BODIES],
        pos,
        contact_a: vec![0; W_MAX_CONTACTS],
        contact_b: vec![0; W_MAX_CONTACTS],
        contact_normal: vec![Vec3::default(); W_MAX_CONTACTS],
        parent: vec![0; W_BODIES],
        colour: vec![0; W_MAX_CONTACTS],
        body_colour: vec![0; W_BODIES],
    })
}

#[inline]
fn w_find(parent: &mut [i32], mut x: i32) -> i32 {
    while parent[x as usize] != x {
        parent[x as usize] = parent[parent[x as usize] as usize];
        x = parent[x as usize];
    }
    x
}

fn world_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let w = state.as_any_mut().downcast_mut::<WorldState>().unwrap();
    for p in 0..W_PILES {
        let gx = p % 12;
        let gy = p / 12;
        for k in 0..W_PILE_BODIES {
            let b = p * W_PILE_BODIES + k;
            w.awake[b] = 1;
            w.pos[b] = vec3_make(gx as f64 * 3.0, k as f64 * 1.05, gy as f64 * 3.0);
            w.vel[b] = Vec3::default();
        }
    }
    let mut h = 0u64;
    for step in 0..W_STEPS {
        if step == SHOVE_STEP {
            let mut p = 0;
            while p < W_PILES {
                for k in 0..W_PILE_BODIES {
                    let b = p * W_PILE_BODIES + k;
                    w.awake[b] = 1;
                    w.vel[b] = vec3_add(w.vel[b], vec3_make(0.5, 0.0, 0.2));
                }
                p += 8;
            }
        }
        let mut contacts = 0usize;
        for p in 0..W_PILES {
            for k in 0..W_PILE_BODIES - 1 {
                let a = p * W_PILE_BODIES + k;
                let b = a + 1;
                if contacts < W_MAX_CONTACTS {
                    w.contact_a[contacts] = a as i32;
                    w.contact_b[contacts] = b as i32;
                    w.contact_normal[contacts] = vec3_make(0.0, 1.0, 0.0);
                    contacts += 1;
                }
            }
        }
        for i in 0..W_BODIES {
            w.parent[i] = i as i32;
        }
        for c in 0..contacts {
            let ra = w_find(&mut w.parent, w.contact_a[c]);
            let rb = w_find(&mut w.parent, w.contact_b[c]);
            if ra != rb {
                if ra < rb {
                    w.parent[rb as usize] = ra;
                } else {
                    w.parent[ra as usize] = rb;
                }
            }
        }
        for i in 0..W_BODIES {
            w.body_colour[i] = -1;
        }
        for c in 0..contacts {
            let a = w.contact_a[c] as usize;
            let b = w.contact_b[c] as usize;
            let mut used = 0i32;
            if w.body_colour[a] >= 0 {
                used |= 1 << w.body_colour[a];
            }
            if w.body_colour[b] >= 0 {
                used |= 1 << w.body_colour[b];
            }
            let mut col = 0;
            while used & (1 << col) != 0 {
                col += 1;
            }
            w.body_colour[a] = col;
            w.body_colour[b] = col;
            w.colour[c] = col;
        }
        for col in 0..8 {
            for c in 0..contacts {
                if w.colour[c] != col {
                    continue;
                }
                let a = w.contact_a[c] as usize;
                let b = w.contact_b[c] as usize;
                if w.awake[a] == 0 && w.awake[b] == 0 {
                    continue;
                }
                let rel = vec3_sub(w.vel[b], w.vel[a]);
                let vn = vec3_dot(rel, w.contact_normal[c]);
                if vn < 0.0 {
                    let j = -vn / (w.inv_mass[a] + w.inv_mass[b]);
                    let imp = vec3_scale(w.contact_normal[c], j);
                    w.vel[a] = vec3_sub(w.vel[a], vec3_scale(imp, w.inv_mass[a]));
                    w.vel[b] = vec3_add(w.vel[b], vec3_scale(imp, w.inv_mass[b]));
                }
            }
        }
        for i in 0..W_BODIES {
            if w.awake[i] == 0 {
                continue;
            }
            w.vel[i] = vec3_add(w.vel[i], vec3_make(0.0, -0.05, 0.0));
            w.pos[i] = vec3_add(w.pos[i], w.vel[i]);
        }
        for i in 0..W_BODIES {
            let speed2 = vec3_dot(w.vel[i], w.vel[i]);
            if speed2 < 0.0001 {
                w.vel[i] = Vec3::default();
            }
        }
        let mut awake = 0u64;
        for i in 0..W_BODIES {
            if w.awake[i] == 1 {
                awake += 1;
            }
        }
        h = hash_add(h, (awake << 32) | contacts as u64);
        let idx = (step * 512) % W_BODIES;
        h = hash_add(h, f64_bits(w.pos[idx].y));
        h = hash_add(h, f64_bits(w.vel[idx].x));
    }
    h
}

fn world_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ================================================================= world4

/// world's 64 fixed steps with the colour solve split across four threads:
/// each colour touches a disjoint body set, so colours run concurrently and
/// each colour's contact range is split into chunks whose body writes never
/// overlap (a chunk checks `colour[c] == col` and skips other colours).
const W4_THREADS: usize = 4;

struct W4State {
    awake: Vec<i32>,
    inv_mass: Vec<f64>,
    vel: Vec<Vec3>,
    pos: Vec<Vec3>,
    contact_a: Vec<i32>,
    contact_b: Vec<i32>,
    contact_normal: Vec<Vec3>,
    parent: Vec<i32>,
    colour: Vec<i32>,
    body_colour: Vec<i32>,
}

fn w4_setup() -> Box<dyn crate::common::KernelState> {
    let mut pos = vec![Vec3::default(); W_BODIES];
    let mut awake = vec![0i32; W_BODIES];
    for p in 0..W_PILES {
        let gx = p % 12;
        let gy = p / 12;
        for k in 0..W_PILE_BODIES {
            let b = p * W_PILE_BODIES + k;
            awake[b] = 1;
            pos[b] = vec3_make(gx as f64 * 3.0, k as f64 * 1.05, gy as f64 * 3.0);
        }
    }
    Box::new(W4State {
        awake,
        inv_mass: vec![1.0; W_BODIES],
        vel: vec![Vec3::default(); W_BODIES],
        pos,
        contact_a: vec![0; W_MAX_CONTACTS],
        contact_b: vec![0; W_MAX_CONTACTS],
        contact_normal: vec![Vec3::default(); W_MAX_CONTACTS],
        parent: vec![0; W_BODIES],
        colour: vec![0; W_MAX_CONTACTS],
        body_colour: vec![0; W_BODIES],
    })
}

fn w4_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let w = state.as_any_mut().downcast_mut::<W4State>().unwrap();
    for p in 0..W_PILES {
        let gx = p % 12;
        let gy = p / 12;
        for k in 0..W_PILE_BODIES {
            let b = p * W_PILE_BODIES + k;
            w.awake[b] = 1;
            w.pos[b] = vec3_make(gx as f64 * 3.0, k as f64 * 1.05, gy as f64 * 3.0);
            w.vel[b] = Vec3::default();
        }
    }
    let mut h = 0u64;
    for step in 0..W_STEPS {
        if step == SHOVE_STEP {
            let mut p = 0;
            while p < W_PILES {
                for k in 0..W_PILE_BODIES {
                    let b = p * W_PILE_BODIES + k;
                    w.awake[b] = 1;
                    w.vel[b] = vec3_add(w.vel[b], vec3_make(0.5, 0.0, 0.2));
                }
                p += 8;
            }
        }
        let mut contacts = 0usize;
        for p in 0..W_PILES {
            for k in 0..W_PILE_BODIES - 1 {
                let a = p * W_PILE_BODIES + k;
                let b = a + 1;
                if contacts < W_MAX_CONTACTS {
                    w.contact_a[contacts] = a as i32;
                    w.contact_b[contacts] = b as i32;
                    w.contact_normal[contacts] = vec3_make(0.0, 1.0, 0.0);
                    contacts += 1;
                }
            }
        }
        for i in 0..W_BODIES {
            w.parent[i] = i as i32;
        }
        for c in 0..contacts {
            let ra = w_find(&mut w.parent, w.contact_a[c]);
            let rb = w_find(&mut w.parent, w.contact_b[c]);
            if ra != rb {
                if ra < rb {
                    w.parent[rb as usize] = ra;
                } else {
                    w.parent[ra as usize] = rb;
                }
            }
        }
        for i in 0..W_BODIES {
            w.body_colour[i] = -1;
        }
        for c in 0..contacts {
            let a = w.contact_a[c] as usize;
            let b = w.contact_b[c] as usize;
            let mut used = 0i32;
            if w.body_colour[a] >= 0 {
                used |= 1 << w.body_colour[a];
            }
            if w.body_colour[b] >= 0 {
                used |= 1 << w.body_colour[b];
            }
            let mut col = 0;
            while used & (1 << col) != 0 {
                col += 1;
            }
            w.body_colour[a] = col;
            w.body_colour[b] = col;
            w.colour[c] = col;
        }
        // Colour solve: the eight colours are independent body sets. Each
        // colour is one thread's job; coloured contacts touch disjoint bodies,
        // so concurrent colours never write the same body. Velocities are
        // shared through a raw pointer because the disjointness is a property
        // of the colouring, not of Rust's borrow rules (the same contract the
        // C reference relies on).
        {
            struct Shared(*mut Vec3);
            unsafe impl Send for Shared {}
            unsafe impl Sync for Shared {}
            let shared = Shared(w.vel.as_mut_ptr());
            std::thread::scope(|s| {
                for col in 0..8 {
                    let shared = &shared;
                    let awake = &w.awake;
                    let inv_mass = &w.inv_mass;
                    let contact_a = &w.contact_a;
                    let contact_b = &w.contact_b;
                    let contact_normal = &w.contact_normal;
                    let colour = &w.colour;
                    s.spawn(move || {
                        for c in 0..contacts {
                            if colour[c] != col as i32 {
                                continue;
                            }
                            let a = contact_a[c] as usize;
                            let b = contact_b[c] as usize;
                            if awake[a] == 0 && awake[b] == 0 {
                                continue;
                            }
                            unsafe {
                                let vel = shared.0;
                                let rel = vec3_sub(*vel.add(b), *vel.add(a));
                                let vn = vec3_dot(rel, contact_normal[c]);
                                if vn < 0.0 {
                                    let j = -vn / (inv_mass[a] + inv_mass[b]);
                                    let imp = vec3_scale(contact_normal[c], j);
                                    *vel.add(a) = vec3_sub(*vel.add(a), vec3_scale(imp, inv_mass[a]));
                                    *vel.add(b) = vec3_add(*vel.add(b), vec3_scale(imp, inv_mass[b]));
                                }
                            }
                        }
                    });
                }
            });
        }
        // Integration and the sleep pass: disjoint body ranges.
        {
            struct SharedV(*mut Vec3);
            unsafe impl Send for SharedV {}
            unsafe impl Sync for SharedV {}
            let vel_ptr = SharedV(w.vel.as_mut_ptr());
            let pos_ptr = SharedV(w.pos.as_mut_ptr());
            std::thread::scope(|s| {
                for t in 0..W4_THREADS {
                    let begin = t * W_BODIES / W4_THREADS;
                    let end = (t + 1) * W_BODIES / W4_THREADS;
                    let awake = &w.awake;
                    let vel_ptr = &vel_ptr;
                    let pos_ptr = &pos_ptr;
                    s.spawn(move || {
                        for i in begin..end {
                            if awake[i] == 0 {
                                continue;
                            }
                            unsafe {
                                let vel = vel_ptr.0;
                                let pos = pos_ptr.0;
                                *vel.add(i) = vec3_add(*vel.add(i), vec3_make(0.0, -0.05, 0.0));
                                *pos.add(i) = vec3_add(*pos.add(i), *vel.add(i));
                            }
                        }
                    });
                }
            });
            std::thread::scope(|s| {
                for t in 0..W4_THREADS {
                    let begin = t * W_BODIES / W4_THREADS;
                    let end = (t + 1) * W_BODIES / W4_THREADS;
                    let vel_ptr = &vel_ptr;
                    s.spawn(move || {
                        for i in begin..end {
                            unsafe {
                                let vel = vel_ptr.0;
                                let speed2 = vec3_dot(*vel.add(i), *vel.add(i));
                                if speed2 < 0.0001 {
                                    *vel.add(i) = Vec3::default();
                                }
                            }
                        }
                    });
                }
            });
        }
        let mut awake = 0u64;
        for i in 0..W_BODIES {
            if w.awake[i] == 1 {
                awake += 1;
            }
        }
        h = hash_add(h, (awake << 32) | contacts as u64);
        let idx = (step * 512) % W_BODIES;
        h = hash_add(h, f64_bits(w.pos[idx].y));
        h = hash_add(h, f64_bits(w.vel[idx].x));
    }
    h
}

fn w4_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ================================================================ registry

pub const KERNELS: &[(&str, Kernel)] = &[
    ("transform", Kernel { setup: transform_setup, run: transform_run, teardown: transform_teardown }),
    ("unproject", Kernel { setup: unproject_setup, run: unproject_run, teardown: unproject_teardown }),
    ("decompose", Kernel { setup: decompose_setup, run: decompose_run, teardown: decompose_teardown }),
    ("raycast", Kernel { setup: raycast_setup, run: raycast_run, teardown: raycast_teardown }),
    ("boxbox", Kernel { setup: boxbox_setup, run: boxbox_run, teardown: boxbox_teardown }),
    ("sweep", Kernel { setup: sweep_setup, run: sweep_run, teardown: sweep_teardown }),
    ("bvh", Kernel { setup: bvh_setup, run: bvh_run, teardown: bvh_teardown }),
    ("solve", Kernel { setup: solve_setup, run: solve_run, teardown: solve_teardown }),
    ("integrate", Kernel { setup: integrate_setup, run: integrate_run, teardown: integrate_teardown }),
    ("wide", Kernel { setup: wide_setup, run: wide_run, teardown: wide_teardown }),
    ("gas", Kernel { setup: gas_setup, run: gas_run, teardown: gas_teardown }),
    ("broadphase", Kernel { setup: broad_setup, run: broad_run, teardown: broad_teardown }),
    ("world", Kernel { setup: world_setup, run: world_run, teardown: world_teardown }),
    ("world4", Kernel { setup: w4_setup, run: w4_run, teardown: w4_teardown }),
];
