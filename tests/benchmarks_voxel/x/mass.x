// mass Kernel — mass, centre of mass and inertia tensor of 128 bodies of 32^3
// voxels.
//
// Mirrors c/mass.c: solid = (mix64(i ^ 0x51f) & 7) < 3; each solid voxel
// contributes unit mass at its cell centre; floats fold by bit pattern.
import xlib.hash
import xlib.bench
import std.array

const BODIES = 128
const DIM = 32
const VOXELS = DIM * DIM * DIM

class MassState {
    public let mutable occ: [integer]
    public let mutable db: [integer]
    public new() {
        this.occ = [] as [integer]
        this.db = [] as [integer]
    }
}

function run(state: MassState) -> integer {
    let occ = state.occ
    let db = state.db
    let mut h = 0
    let mut b = 0
    while b < BODIES {
        // The material is bit-packed one voxel per bit. Iterating the set
        // bits in ascending index order visits exactly the solid voxels in
        // the same order as a dense scan, so the float sums round identically.
        let base = b * (VOXELS / 64)
        let mut mass = 0.0
        let mut cx = 0.0
        let mut cy = 0.0
        let mut cz = 0.0
        let mut ixx = 0.0
        let mut iyy = 0.0
        let mut izz = 0.0
        let mut w = 0
        while w < VOXELS / 64 {
            let mut bits = 0
            unsafe { bits = x_list_get_int_unchecked(occ, base + w) }
            while bits != 0 {
                let low = bits & (0 - bits)
                let mut bi = 0
                unsafe { bi = x_list_get_int_unchecked(db, (low * 0x03f79d71b4cb0a89) >> 58) }
                let vi = w * 64 + bi
                let x = vi & 31
                let y = (vi >> 5) & 31
                let z = vi >> 10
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
                bits = bits ^ low
            }
            w = w + 1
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
    // De Bruijn index table for the lowest set bit of a 64-bit word.
    let db = [] as [integer]
    let mut p = 0
    while p < 64 {
        db.push(0)
        p = p + 1
    }
    p = 0
    while p < 64 {
        let slot = ((1 << p) * 0x03f79d71b4cb0a89) >> 58
        db[slot] = p
        p = p + 1
    }
    state.db = db
    let total = BODIES * VOXELS
    let words = total / 64
    state.occ = array_filled_int(words, 0)
    let occ = state.occ
    let mut i = 0
    while i < words {
        let wb = i * 64
        let mut pack = 0
        let mut k = 0
        while k < 64 {
            if (mix64(wb + k ^ 0x51f) & 7) < 3 {
                pack = pack | (1 << k)
            }
            k = k + 1
        }
        occ[i] = pack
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
