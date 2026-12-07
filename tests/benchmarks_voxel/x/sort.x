// sort Kernel — deterministic sort of 2^19 non-negative 63-bit integer keys.
//
// The checksum is folded from the sorted array, which is uniquely determined
// by the key multiset, so the X implementation uses a stable LSD radix sort
// (four 16-bit passes) instead of the reference's introsort: both produce the
// identical sorted sequence. `KEYS` and the sampling stride are shared
// constants.
import std.array
import xlib.hash
import xlib.bench

const KEYS = 1 << 19
const SAMPLE_STRIDE = 977
const DRAIN = 16

// List passed as mutable container (lists are reference values in X).
class SortState {
    public let mutable keys: [integer]
    public let mutable initial: [integer]
    public let mutable tmp: [integer]
    public let mutable counts: [integer]

    public new() {
        this.keys = [] as [integer]
        this.initial = [] as [integer]
        this.tmp = [] as [integer]
        this.counts = [] as [integer]
    }
}

const RADIX = 1 << 16
const RADIX_MASK = RADIX - 1

// One stable LSD pass over 16 bits of every key.
function radix_pass(src: [integer], dst: [integer], counts: [integer], shift: integer) -> unit {
    let mut i = 0
    while i < RADIX {
        counts[i] = 0
        i = i + 1
    }
    i = 0
    while i < KEYS {
        let d = (src[i] >> shift) & RADIX_MASK
        counts[d] = counts[d] + 1
        i = i + 1
    }
    let mut acc = 0
    i = 0
    while i < RADIX {
        let c = counts[i]
        counts[i] = acc
        acc = acc + c
        i = i + 1
    }
    i = 0
    while i < KEYS {
        let v = src[i]
        let d = (v >> shift) & RADIX_MASK
        let at = counts[d]
        dst[at] = v
        counts[d] = at + 1
        i = i + 1
    }
}

function run(state: SortState) -> integer {
    let keys = state.keys
    let initial = state.initial
    let tmp = state.tmp
    let counts = state.counts
    let mut i = 0
    while i < KEYS {
        keys[i] = initial[i]
        i = i + 1
    }
    // Four stable 16-bit passes: keys -> tmp -> keys -> tmp -> keys.
    radix_pass(keys, tmp, counts, 0)
    radix_pass(tmp, keys, counts, 16)
    radix_pass(keys, tmp, counts, 32)
    radix_pass(tmp, keys, counts, 48)
    let mutable h = 0
    i = 0
    while i < KEYS {
        h = hash_add(h, keys[i])
        i = i + SAMPLE_STRIDE
    }
    hash_add(h, keys[KEYS - 1])
}

function fill_list(n: integer, seed: integer) -> [integer] {
    let xs = [] as [integer]
    let rng = Rng(seed)
    let mutable i = 0
    while i < n {
        // 高位清零：X 的 integer 是有符号 64 位，C 参考按无符号比较；
        // 保持键值域非负，四语言的排序次序才一致。
        xs.push(rng.next() >> 1)
        i = i + 1
    }
    xs
}

function main() -> integer {
    let state = SortState()
    state.initial = fill_list(KEYS, 0x5027)
    state.keys = fill_list(KEYS, 0)
    state.tmp = array_filled_int(KEYS, 0)
    state.counts = array_filled_int(RADIX, 0)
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
    report("sort", min_time(times), median_time(times), check)
    0
}
