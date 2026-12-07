// surface Kernel — exposed-face count of solid voxels in a 128^3 grid at ~75%
// fill.
//
// Mirrors c/surface.c: solid = (mix64(i) & 3) != 0; each solid cell counts its
// six faces whose neighbour is empty (outside counts as empty). The checksum
// folds the per-slice face counts and their total.
import xlib.hash
import xlib.bench
import std.array

const N = 128
const CELLS = N * N * N

class SurfaceState {
    public let mutable solid: [integer]
    public new() {
        this.solid = [] as [integer]
    }
}

function solid_at(s: [integer], x: integer, y: integer, z: integer) -> integer {
    if x < 0 or y < 0 or z < 0 or x >= N or y >= N or z >= N {
        return 0
    }
    s[(x * N + y) * N + z]
}

function run(state: SurfaceState) -> integer {
    let s = state.solid
    let mutable h = 0
    let mutable total = 0
    let mutable x = 0
    while x < N {
        let mutable slice = 0
        let mutable y = 0
        while y < N {
            let base = (x * N + y) * N
            // Neighbour base addresses, precomputed so the inner loop indexes
            // them as `neighbour + z`.
            let bx0 = base - N * N
            let bx1 = base + N * N
            let by0 = base - N
            let by1 = base + N
            let bz0 = base - 1
            let bz1 = base + 1
            let mut z = 0
            while z < N {
                // Neighbour counts inlined: one bounds check per axis edge,
                // plain slot reads elsewhere (the C reference inlines the
                // same helper).
                // Branches only on the edge positions; the solid test rides
                // the final multiply so the neighbour compares stay
                // branch-free (and vectorizable).
                let so = s[base + z]
                let mut faces = 0
                if x == 0 { faces = faces + 1 } else if s[bx0 + z] == 0 { faces = faces + 1 }
                if x + 1 == N { faces = faces + 1 } else if s[bx1 + z] == 0 { faces = faces + 1 }
                if y == 0 { faces = faces + 1 } else if s[by0 + z] == 0 { faces = faces + 1 }
                if y + 1 == N { faces = faces + 1 } else if s[by1 + z] == 0 { faces = faces + 1 }
                if z == 0 { faces = faces + 1 } else if s[bz0 + z] == 0 { faces = faces + 1 }
                if z + 1 == N { faces = faces + 1 } else if s[bz1 + z] == 0 { faces = faces + 1 }
                slice = slice + so * faces
                z = z + 1
            }
            y = y + 1
        }
        total = total + slice
        h = hash_add(h, slice)
        x = x + 1
    }
    hash_add(h, total)
}

function main() -> integer {
    let state = SurfaceState()
    state.solid = array_filled_int(CELLS, 0)
    let solid = state.solid
    let mut i = 0
    while i < CELLS {
        let mut v = i
        v = v ^ (v >> 30)
        v = v * 0xbf58476d1ce4e5b9
        v = v ^ (v >> 27)
        v = v * 0x94d049bb133111eb
        v = v ^ (v >> 31)
        if (v & 3) != 0 {
            solid[i] = 1
        } else {
            solid[i] = 0
        }
        i = i + 1
    }
    let n = reps()
    let mutable check = run(state)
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
    report("surface", min_time(times), median_time(times), check)
    0
}
