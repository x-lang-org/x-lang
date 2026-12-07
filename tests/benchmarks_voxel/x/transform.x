// transform Kernel — 8 frames of scene-graph propagation over 65536 nodes.
//
// Mirrors c/transform.c: parents precede children (one pass per frame), node
// matrices come from rotation/translation/scale, and every 256th node's MVP
// product folds into the checksum by float bit pattern. Root rotations are
// restored at the start of each repetition.
import xlib.hash
import xlib.bench
import xlib.vecmath

const NODES = 65536
const FRAMES = 8

class TransformState {
    public let mutable rot: [Quat]
    public let mutable trans: [Vec3]
    public let mutable scale: [float]
    public let mutable parent: [integer]
    public let mutable world: [float]
    public let mutable base_rot: [Quat]
    public new() {
        this.rot = [] as [Quat]
        this.trans = [] as [Vec3]
        this.scale = [] as [float]
        this.parent = [] as [integer]
        this.world = [] as [float]
        this.base_rot = [] as [Quat]
    }
}

function node_matrix(rot: Quat, trans: Vec3, scale: float) -> [float; 16] {
    let b = basis_from_quat(rot)
    let m = mat4_identity()
    m[0] = b.xx * scale
    m[5] = b.yy * scale
    m[10] = b.zz * scale
    m[1] = b.xy * scale
    m[2] = b.xz * scale
    m[4] = b.yx * scale
    m[6] = b.yz * scale
    m[8] = b.zx * scale
    m[9] = b.zy * scale
    m[12] = trans.x
    m[13] = trans.y
    m[14] = trans.z
    return m
}

function run(state: TransformState) -> integer {
    // Restore the baseline rotations so repetitions are identical.
    let mut i = 0
    while i < NODES {
        state.rot[i] = state.base_rot[i]
        i = i + 1
    }
    let eye = Vec3(0.0, 32.0, 96.0)
    let view = mat4_look_at(eye, Vec3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
    let proj = mat4_perspective(16.0 / 9.0, 0.875)
    let vp = mat4_mul(proj, view)
    let mut h = 0
    let mut frame = 0
    while frame < FRAMES {
        i = 0
        while i < NODES {
            let local = node_matrix(state.rot[i], state.trans[i], state.scale[i])
            let pi = state.parent[i]
            if pi < 0 {
                mat4_store(state.world, i * 16, local)
            } else {
                let parent_world = mat4_load(state.world, pi * 16)
                mat4_store(state.world, i * 16, mat4_mul(local, parent_world))
            }
            i = i + 1
        }
        i = 0
        while i < NODES {
            let node_world = mat4_load(state.world, i * 16)
            let mvp = mat4_mul(node_world, vp)
            h = hash_add(h, float_bits64(mvp[0]))
            h = hash_add(h, float_bits64(mvp[5]))
            h = hash_add(h, float_bits64(mvp[10]))
            h = hash_add(h, float_bits64(mvp[15]))
            i = i + 256
        }
        i = 0
        while i < NODES {
            state.rot[i] = quat_norm(quat_mul(state.rot[i], Quat(0.001, 0.002, 0.003, 0.9999)))
            i = i + 16
        }
        frame = frame + 1
    }
    h
}

function main() -> integer {
    let state = TransformState()
    let mut i = 0
    while i < NODES {
        let hv = mix64(i ^ 0x7fa3)
        state.rot.push(quat_norm(Quat((hv & 255) as float / 255.0 - 0.5,
                                     ((hv >> 8) & 255) as float / 255.0 - 0.5,
                                     ((hv >> 16) & 255) as float / 255.0 - 0.5,
                                     ((hv >> 24) & 255) as float / 255.0 - 0.5)))
        state.trans.push(Vec3(((hv >> 32) & 255) as float - 128.0,
                              ((hv >> 40) & 255) as float - 128.0,
                              ((hv >> 48) & 255) as float - 128.0))
        state.scale.push(1.0 + ((hv >> 56) as float) / 64.0)
        let mut pi = 0
        if (i % 16) == 0 {
            pi = 0 - 1
        } else {
            pi = i - (i % 16) + (i % 4)
        }
        if pi >= i {
            pi = 0 - 1
        }
        state.parent.push(pi)
        let mut k = 0
        while k < 16 {
            state.world.push(0.0)
            k = k + 1
        }
        state.base_rot.push(quat_norm(Quat(0.0, 0.0, 0.0, 1.0)))
        i = i + 1
    }
    // World matrices are scratch; initialise them from the parent pass below.
    i = 0
    while i < NODES {
        state.base_rot[i] = state.rot[i]
        i = i + 1
    }
    let n = reps()
    let mut check = run(state)
    let times = [] as [integer]
    let mut r = 0
    while r < n {
        let t0 = now_ns()
        check = run(state)
        let t1 = now_ns()
        times.push(t1 - t0)
        r = r + 1
    }
    sort_times(times)
    report("transform", min_time(times), median_time(times), check)
    0
}
