// mass Kernel — mass, centre of mass and inertia tensor of 128 bodies of 32^3
// voxels.
//
// Mirrors c/mass.c: solid = (mix64(i ^ 0x51f) & 7) < 3; each solid voxel
// contributes unit mass at its cell centre; floats fold by bit pattern.
import xlib.hash
import xlib.bench

const BODIES = 128
const DIM = 32
const VOXELS = DIM * DIM * DIM

class MassState {
    public let mutable occ: [integer]
    public new() {
        this.occ = [] as [integer]
    }
}

function run(state: MassState) -> integer {
    let occ = state.occ
    let mut h = 0
    let mut b = 0
    while b < BODIES {
        let base = b * VOXELS
        let mut mass = 0.0
        let mut cx = 0.0
        let mut cy = 0.0
        let mut cz = 0.0
        let mut ixx = 0.0
        let mut iyy = 0.0
        let mut izz = 0.0
        let mut z = 0
        while z < DIM {
            let mut y = 0
            while y < DIM {
                let mut x = 0
                while x < DIM {
                    if occ[base + (z * DIM + y) * DIM + x] != 0 {
                        let px = (x as float) + 0.5
                        let py = (y as float) + 0.5
                        let pz = (z as float) + 0.5
                        mass = mass + 1.0
                        cx = cx + px
                        cy = cy + py
                        cz = cz + pz
                        ixx = ixx + py * py + pz * pz
                        iyy = iyy + px * px + pz * pz
                        izz = izz + px * px + py * py
                    }
                    x = x + 1
                }
                y = y + 1
            }
            z = z + 1
        }
        let mx = if mass > 0.0 { cx / mass } else { 0.0 }
        let my = if mass > 0.0 { cy / mass } else { 0.0 }
        let mz = if mass > 0.0 { cz / mass } else { 0.0 }
        h = hash_add(h, mass as integer)
        h = hash_add(h, float_bits64(mx))
        h = hash_add(h, float_bits64(my))
        h = hash_add(h, float_bits64(mz))
        h = hash_add(h, float_bits64(ixx))
        h = hash_add(h, float_bits64(iyy))
        h = hash_add(h, float_bits64(izz))
        b = b + 1
    }
    h
}

function main() -> integer {
    let state = MassState()
    let mut i = 0
    let total = BODIES * VOXELS
    while i < total {
        if (mix64(i ^ 0x51f) & 7) < 3 {
            state.occ.push(1)
        } else {
            state.occ.push(0)
        }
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
    report("mass", min_time(times), median_time(times), check)
    0
}
