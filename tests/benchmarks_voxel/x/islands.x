// islands Kernel — union-find over 524288 contacts between 65536 bodies.
//
// Mirrors c/islands.c: contacts are masked from mix64 (BODIES is a power of
// two), path-halving union-find merges components rooted at the lowest slot,
// and every component folds its root and member count into the checksum.
import xlib.hash
import xlib.bench
import std.array

const BODIES = 65536
const CONTACTS = 524288

class IslandState {
    public let mutable parent: [integer]
    public let mutable pair: [integer]
    public let mutable size: [integer]
    public new() {
        this.parent = [] as [integer]
        this.pair = [] as [integer]
        this.size = [] as [integer]
    }
}

function find(parent: [integer], x0: integer) -> integer {
    let mut x = x0
    let mut cur = 0
    unsafe { cur = x_list_get_int_unchecked(parent, x) }
    while cur != x {
        // Path halving with explicit unchecked slot access: x is a body slot
        // index, so the bounds test is redundant.
        let mut px = 0
        let mut pp = 0
        unsafe { px = x_list_get_int_unchecked(parent, x) }
        unsafe { pp = x_list_get_int_unchecked(parent, px) }
        unsafe { x_list_set_int_unchecked(parent, x, pp) }
        x = pp
        unsafe { cur = x_list_get_int_unchecked(parent, x) }
    }
    x
}

function unite(parent: [integer], a: integer, b: integer) -> unit {
    let ra = find(parent, a)
    let rb = find(parent, b)
    if ra != rb {
        if ra < rb {
            unsafe { x_list_set_int_unchecked(parent, rb, ra) }
        } else {
            unsafe { x_list_set_int_unchecked(parent, ra, rb) }
        }
    }
}

function run(state: IslandState) -> integer {
    let parent = state.parent
    let pair = state.pair
    let mut i = 0
    while i < BODIES {
        parent[i] = i
        i = i + 1
    }
    let mut c = 0
    while c < CONTACTS {
        // Unite inlined: removes one call per contact, and the pair reads
        // are plain slot loads (c * 2 + {0,1} is always inside the pair).
        let mut a = 0
        let mut b = 0
        unsafe {
            a = x_list_get_int_unchecked(pair, c * 2)
            b = x_list_get_int_unchecked(pair, c * 2 + 1)
        }
        // find(parent, a), inlined: saves one call per contact.
        let mut xa = a
        let mut cur = 0
        unsafe { cur = x_list_get_int_unchecked(parent, xa) }
        while cur != xa {
            let mut px = 0
            let mut pp = 0
            unsafe { px = x_list_get_int_unchecked(parent, xa) }
            unsafe { pp = x_list_get_int_unchecked(parent, px) }
            unsafe { x_list_set_int_unchecked(parent, xa, pp) }
            xa = pp
            unsafe { cur = x_list_get_int_unchecked(parent, xa) }
        }
        let ra = xa
        // find(parent, b), inlined.
        let mut xb = b
        unsafe { cur = x_list_get_int_unchecked(parent, xb) }
        while cur != xb {
            let mut px = 0
            let mut pp = 0
            unsafe { px = x_list_get_int_unchecked(parent, xb) }
            unsafe { pp = x_list_get_int_unchecked(parent, px) }
            unsafe { x_list_set_int_unchecked(parent, xb, pp) }
            xb = pp
            unsafe { cur = x_list_get_int_unchecked(parent, xb) }
        }
        let rb = xb
        if ra != rb {
            if ra < rb {
                unsafe { x_list_set_int_unchecked(parent, rb, ra) }
            } else {
                unsafe { x_list_set_int_unchecked(parent, ra, rb) }
            }
        }
        c = c + 1
    }
    // One pass over every body: count members for each root.
    let size = state.size
    i = 0
    while i < BODIES {
        size[i] = 0
        i = i + 1
    }
    i = 0
    while i < BODIES {
        let r = find(parent, i)
        unsafe {
            let c = x_list_get_int_unchecked(size, r)
            x_list_set_int_unchecked(size, r, c + 1)
        }
        i = i + 1
    }
    let mut h = 0
    let mut labeled = 0
    i = 0
    while i < BODIES {
        if size[i] != 0 {
            h = hash_add(h, (i << 32) | size[i])
            labeled = labeled + 1
        }
        i = i + 1
    }
    hash_add(h, labeled)
}

function main() -> integer {
    let state = IslandState()
    state.pair = array_filled_int(CONTACTS * 2, 0)
    let pair = state.pair
    let mut i = 0
    while i < CONTACTS {
        let mut v = i ^ 0x15a11
        v = v ^ (v >> 30)
        v = v * 0xbf58476d1ce4e5b9
        v = v ^ (v >> 27)
        v = v * 0x94d049bb133111eb
        v = v ^ (v >> 31)
        pair[i * 2] = v & (BODIES - 1)
        pair[i * 2 + 1] = (v >> 32) & (BODIES - 1)
        i = i + 1
    }
    state.parent = array_filled_int(BODIES, 0)
    state.size = array_filled_int(BODIES, 0)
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
    report("islands", min_time(times), median_time(times), check)
    0
}
