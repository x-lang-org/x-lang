// colour Kernel — greedy graph colouring of 524288 contacts between 65536
// bodies.
//
// Mirrors c/colour.c: an incidence table is built from the contact pairs
// (bodies masked from mix64), bodies are visited in slot order and take the
// smallest colour their coloured neighbours do not use. Colours >= 16 fold
// separately, matching the C overflow path.
import xlib.hash
import xlib.bench
import std.array

const BODIES = 65536
const CONTACTS = 524288
const MAX_COLOURS = 16

class ColourState {
    public let mutable pair: [integer]
    public let mutable inc_start: [integer]
    public let mutable inc: [integer]
    public let mutable colour: [integer]
    public new() {
        this.pair = [] as [integer]
        this.inc_start = [] as [integer]
        this.inc = [] as [integer]
        this.colour = [] as [integer]
    }
}

function run(state: ColourState) -> integer {
    let colour = state.colour
    let inc_start = state.inc_start
    let inc = state.inc
    let mut i = 0
    while i < BODIES {
        colour[i] = 0 - 1
        i = i + 1
    }
    let mut h = 0
    let mut b = 0
    while b < BODIES {
        let mut used = 0
        let mut e = inc_start[b]
        // Hoist the end offset so the inner loop bound is a local variable:
        // inc[e] then gets the loop range guard instead of a per-element
        // bounds test.
        let end = inc_start[b + 1]
        while e < end {
            // e and nb are body slots by construction; explicit unchecked
            // access removes two bounds tests from the hot scan.
            let mut nb = 0
            let mut c = 0
            unsafe {
                nb = x_list_get_int_unchecked(inc, e)
                c = x_list_get_int_unchecked(colour, nb)
            }
            if c != 0 - 1 {
                if c < 32 {
                    used = used | (1 << c)
                }
            }
            e = e + 1
        }
        let mut c = 0
        while (used & (1 << c)) != 0 {
            c = c + 1
        }
        colour[b] = c
        if c >= MAX_COLOURS {
            h = hash_add(h, 0x80000000 | b)
        }
        b = b + 1
    }
    let counts = [] as [integer]
    i = 0
    while i < MAX_COLOURS {
        counts.push(0)
        i = i + 1
    }
    b = 0
    while b < BODIES {
        let c = colour[b]
        if c < MAX_COLOURS {
            counts[c] = counts[c] + 1
        }
        b = b + 1
    }
    i = 0
    while i < MAX_COLOURS {
        h = hash_add(h, (i << 32) | counts[i])
        i = i + 1
    }
    h
}

function main() -> integer {
    let state = ColourState()
    // Contacts first, then the incidence table built from them. The bulk
    // arrays are allocated once and filled through their indices.
    state.pair = array_filled_int(CONTACTS * 2, 0)
    let pair = state.pair
    let mut i = 0
    while i < CONTACTS {
        let mut v = i ^ 0xc0f1e
        v = v ^ (v >> 30)
        v = v * 0xbf58476d1ce4e5b9
        v = v ^ (v >> 27)
        v = v * 0x94d049bb133111eb
        v = v ^ (v >> 31)
        pair[i * 2] = v & (BODIES - 1)
        pair[i * 2 + 1] = (v >> 32) & (BODIES - 1)
        i = i + 1
    }
    state.inc_start = array_filled_int(BODIES + 1, 0)
    let mut c = 0
    while c < CONTACTS {
        let a = state.pair[c * 2]
        let b = state.pair[c * 2 + 1]
        state.inc_start[a + 1] = state.inc_start[a + 1] + 1
        state.inc_start[b + 1] = state.inc_start[b + 1] + 1
        c = c + 1
    }
    i = 1
    while i <= BODIES {
        state.inc_start[i] = state.inc_start[i] + state.inc_start[i - 1]
        i = i + 1
    }
    let fill = array_filled_int(BODIES, 0)
    i = 0
    while i < BODIES {
        fill[i] = state.inc_start[i]
        i = i + 1
    }
    state.inc = array_filled_int(CONTACTS * 2, 0)
    c = 0
    while c < CONTACTS {
        let a = state.pair[c * 2]
        let b = state.pair[c * 2 + 1]
        state.inc[fill[a]] = b
        fill[a] = fill[a] + 1
        state.inc[fill[b]] = a
        fill[b] = fill[b] + 1
        c = c + 1
    }
    state.colour = array_filled_int(BODIES, 0)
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
    report("colour", min_time(times), median_time(times), check)
    0
}
