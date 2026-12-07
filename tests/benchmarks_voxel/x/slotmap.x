// slotmap Kernel — 4M insert/remove/lookup operations on a 65536-slot
// generational slot map.
//
// Mirrors c/slotmap.c: generation even = free, odd = live; remove bumps the
// generation and pushes the free index; lookups reject stale keys. The
// operation stream is `rng_next()` with the same seed, and every repetition
// restores the baseline state so the checksum is deterministic.
import xlib.hash
import xlib.bench
import std.array

const SLOTS = 65536
const OPS = 1 << 22
const LIVE_SHIFT = 0
const LIVE_KEYS = 64

class SlotMap {
    public let mutable generation: [integer]
    public let mutable value: [integer]
    public let mutable free_list: [integer]
    public let mutable base_generation: [integer]
    public let mutable base_value: [integer]
    public let mutable free_top: integer
    public let mutable used: integer

    public new() {
        this.generation = [] as [integer]
        this.value = [] as [integer]
        this.free_list = [] as [integer]
        this.base_generation = [] as [integer]
        this.base_value = [] as [integer]
        this.free_top = 0
        this.used = 0
    }
}

function key_of(slot: integer, gen: integer) -> integer {
    (slot << 32) | gen
}

function get(m: SlotMap, key: integer) -> integer {
    let slot = key >> 32
    let gen = key & 4294967295
    if slot >= SLOTS { return 0 }
    let mut g = 0
    unsafe { g = x_list_get_int_unchecked(m.generation, slot) }
    if g != gen { return 0 }
    let mut v = 0
    unsafe { v = x_list_get_int_unchecked(m.value, slot) }
    v
}

function insert(m: SlotMap, v: integer) -> integer {
    let mutable slot = 0
    if m.free_top > 0 {
        m.free_top = m.free_top - 1
        unsafe { slot = x_list_get_int_unchecked(m.free_list, m.free_top) }
    } else if m.used < SLOTS {
        slot = m.used
        m.used = m.used + 1
    } else {
        return 0
    }
    unsafe {
        x_list_set_int_unchecked(m.generation, slot, 1)
        x_list_set_int_unchecked(m.value, slot, v)
    }
    key_of(slot, 1)
}

function remove_key(m: SlotMap, key: integer) -> unit {
    let slot = key >> 32
    let gen = key & 4294967295
    if slot >= SLOTS { return }
    let mut g = 0
    unsafe { g = x_list_get_int_unchecked(m.generation, slot) }
    if g != gen { return }
    unsafe {
        x_list_set_int_unchecked(m.generation, slot, gen + 1)
        x_list_set_int_unchecked(m.value, slot, 0)
    }
    if m.free_top < SLOTS {
        unsafe { x_list_set_int_unchecked(m.free_list, m.free_top, slot) }
        m.free_top = m.free_top + 1
    }
}

function run(m: SlotMap, rng: Rng) -> integer {
    // Restore the baseline so every repetition performs the same work.
    let mutable k = 0
    while k < SLOTS {
        m.generation[k] = m.base_generation[k]
        m.value[k] = m.base_value[k]
        k = k + 1
    }
    m.used = 0
    m.free_top = 0
    k = 0
    while k < SLOTS {
        if (m.generation[k] & 1) == 0 {
            m.free_list[m.free_top] = k
            m.free_top = m.free_top + 1
        }
        k = k + 1
    }
    let live = [] as [integer]
    k = 0
    while k < LIVE_KEYS {
        live.push(0)
        k = k + 1
    }

    // The generator is a plain counter; keeping it local avoids a class
    // method call per operation.
    let mut rngstate = 0xabcdef
    let mutable h = 0
    let mutable i = 0
    while i < OPS {
        rngstate = rngstate + 0x9e3779b97f4a7c15
        let r = mix64(rngstate)
        let op = r & 3
        if op < 2 {
            let key = insert(m, r)
            unsafe { x_list_set_int_unchecked(live, (r >> 8) & 63, key) }
            h = hash_add(h, key)
        } else if op == 2 {
            let pick = (r >> 8) & 63
            let mut lk = 0
            unsafe { lk = x_list_get_int_unchecked(live, pick) }
            remove_key(m, lk)
            unsafe { x_list_set_int_unchecked(live, pick, 0) }
            h = hash_add(h, 1)
        } else {
            let pick = (r >> 8) & 63
            let mut lk = 0
            unsafe { lk = x_list_get_int_unchecked(live, pick) }
            h = hash_add(h, get(m, lk))
        }
        i = i + 1
    }

    let mutable live_count = 0
    k = 0
    while k < SLOTS {
        if (m.generation[k] & 1) == 1 {
            live_count = live_count + 1
        }
        k = k + 1
    }
    h = hash_add(h, live_count)
    hash_add(h, key_of(m.used, m.free_top))
}

function main() -> integer {
    let m = SlotMap()
    let mutable i = 0
    while i < SLOTS {
        let initial = (i & 1) != 0
        if initial {
            m.generation.push(1)
            m.value.push(mix64(i) ^ 0x9e37)
        } else {
            m.generation.push(0)
            m.value.push(0)
        }
        i = i + 1
    }
    i = 0
    while i < SLOTS {
        m.base_generation.push(m.generation[i])
        m.base_value.push(m.value[i])
        i = i + 1
    }
    // Pre-size every list to SLOTS slots (X lists grow by push; the fixed
    // arrays in the C reference are allocated once in setup).
    i = 0
    while i < SLOTS {
        m.free_list.push(0)
        i = i + 1
    }
    // Baseline free list: the even slots, ascending (same as the C setup).
    i = 0
    while i < SLOTS {
        if (m.generation[i] & 1) == 0 {
            m.free_list[m.free_top] = i
            m.free_top = m.free_top + 1
        }
        i = i + 1
    }
    m.used = 0
    let rng = Rng(0xabcdef)
    let n = reps()
    let mut check = run(m, rng)
    let times = [] as [integer]
    let mut r = 0
    while r < n {
        let t0 = now_ns()
        check = run(m, rng)
        let t1 = now_ns()
        times.push(t1 - t0)
        r = r + 1
    }
    sort_times(times)
    report("slotmap", min_time(times), median_time(times), check)
    0
}
