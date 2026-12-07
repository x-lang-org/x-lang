// dda Kernel — 100k rays through a 128^3 occupancy bitset.
//
// Mirrors c/dda.c: same occupancy seed (`mix64(i) & 7 == 0`), same DDA
// next-cell rule, same checksum folding. Integer-only indexing; the ray
// direction normalisation uses sqrt, which is exact in IEEE-754 arithmetic.
import xlib.hash
import xlib.bench
import std.array

const N = 128
const RAYS = 100000

class DdaState {
    public let mutable words: [integer]

    public new() {
        this.words = [] as [integer]
    }
}

function run(state: DdaState) -> integer {
    let words = state.words
    // The splitmix64 stream is a plain integer counter; keeping it in a local
    // avoids a class method call and field access per sample.
    let mut rngstate = 0x1234
    let mut h = 0
    let mut r = 0
    while r < RAYS {
        rngstate = rngstate + 0x9e3779b97f4a7c15
        let mutable u = (mix64(rngstate) >> 40) as float * (1.0 / 16777216.0)
        let ox = u * (N as float)
        rngstate = rngstate + 0x9e3779b97f4a7c15
        u = (mix64(rngstate) >> 40) as float * (1.0 / 16777216.0)
        let oy = u * (N as float)
        rngstate = rngstate + 0x9e3779b97f4a7c15
        u = (mix64(rngstate) >> 40) as float * (1.0 / 16777216.0)
        let oz = u * (N as float)
        rngstate = rngstate + 0x9e3779b97f4a7c15
        u = (mix64(rngstate) >> 40) as float * (1.0 / 16777216.0)
        let mutable dx = u * 2.0 - 1.0
        rngstate = rngstate + 0x9e3779b97f4a7c15
        u = (mix64(rngstate) >> 40) as float * (1.0 / 16777216.0)
        let mutable dy = u * 2.0 - 1.0
        rngstate = rngstate + 0x9e3779b97f4a7c15
        u = (mix64(rngstate) >> 40) as float * (1.0 / 16777216.0)
        let mutable dz = u * 2.0 - 1.0
        let mutable len = sqrt(dx * dx + dy * dy + dz * dz)
        if len < 1e-3 {
            dx = 1.0
            dy = 0.0
            dz = 0.0
            len = 1.0
        }
        dx = dx / len
        dy = dy / len
        dz = dz / len
        if fabs(dx) < 1e-6 { dx = 1e-6 }
        if fabs(dy) < 1e-6 { dy = 1e-6 }
        if fabs(dz) < 1e-6 { dz = 1e-6 }

        let mutable ix = ox as integer
        let mutable iy = oy as integer
        let mutable iz = oz as integer
        let mutable sx = 1
        let mutable sy = 1
        let mutable sz = 1
        if dx <= 0.0 { sx = 0 - 1 }
        if dy <= 0.0 { sy = 0 - 1 }
        if dz <= 0.0 { sz = 0 - 1 }
        let invx = 1.0 / dx
        let invy = 1.0 / dy
        let invz = 1.0 / dz
        let tdx = fabs(invx)
        let tdy = fabs(invy)
        let tdz = fabs(invz)
        let mutable tx = (ix as float - ox) * invx
        let mutable ty = (iy as float - oy) * invy
        let mutable tz = (iz as float - oz) * invz
        if dx > 0.0 { tx = ((ix + 1) as float - ox) * invx }
        if dy > 0.0 { ty = ((iy + 1) as float - oy) * invy }
        if dz > 0.0 { tz = ((iz + 1) as float - oz) * invz }

        let mutable steps = 0
        let mutable done = false
        while not done {
            // Inline solid test: the DDA only probes in-range cells.
            let cell = (ix * N + iy) * N + iz
            let mut w = 0
            unsafe { w = x_list_get_int_unchecked(words, cell >> 6) }
            if ((w >> (cell & 63)) & 1) == 1 {
                h = hash_add(h, cell | (steps << 32))
                done = true
            } else {
                if tx < ty {
                    if tx < tz {
                        ix = ix + sx
                        tx = tx + tdx
                    } else {
                        iz = iz + sz
                        tz = tz + tdz
                    }
                } else {
                    if ty < tz {
                        iy = iy + sy
                        ty = ty + tdy
                    } else {
                        iz = iz + sz
                        tz = tz + tdz
                    }
                }
                steps = steps + 1
                if ix >= N or iy >= N or iz >= N or ix < 0 or iy < 0 or iz < 0 {
                    h = hash_add(h, 4294967295 - steps)
                    done = true
                }
            }
        }
        r = r + 1
    }
    h
}

function main() -> integer {
    let state = DdaState()
    let words = [] as [integer]
    let mutable i = 0
    let total = N * N * N
    while i < total {
        words.push(0)
        i = i + 1
    }
    i = 0
    while i < total {
        if (mix64(i) & 7) == 0 {
            let wi = i >> 6
            words[wi] = words[wi] | (1 << (i & 63))
        }
        i = i + 1
    }
    state.words = words
    // Suite protocol: warm up once, then time `reps` runs.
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
    report("dda", min_time(times), median_time(times), check)
    0
}
