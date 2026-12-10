// LangArena: Etc::CacheSimulation (port of cache_simulation.c, MIT).
// 5000 possible keys, LRU cache of 2500 entries, 1000 lookups per run over
// 1000 warm-up and 5000 measured runs.  The RNG restarts for the measured
// phase but the cache state carries over, exactly as the reference does.
import helper

let cs_values = 5000
let cs_cap = 2500
let cs_present = array_filled_int(5000, 0)
let cs_prev = array_filled_int(5000, -1)
let cs_next = array_filled_int(5000, -1)
let mutable cs_head = -1
let mutable cs_tail = -1
let mutable cs_size = 0
let mutable cs_hits = 0
let mutable cs_misses = 0

function cs_move_front(k: integer) -> unit {
    if k == cs_head { return }
    let p = cs_prev[k]
    let nx = cs_next[k]
    if p != -1 { cs_next[p] = nx }
    if nx != -1 { cs_prev[nx] = p }
    if k == cs_tail { cs_tail = p }
    cs_prev[k] = -1
    cs_next[k] = cs_head
    if cs_head != -1 { cs_prev[cs_head] = k }
    cs_head = k
    if cs_tail == -1 { cs_tail = k }
    return
}

function cs_remove_oldest() -> unit {
    if cs_tail == -1 { return }
    let oldest = cs_tail
    cs_present[oldest] = 0
    let p = cs_prev[oldest]
    let nx = cs_next[oldest]
    if p != -1 { cs_next[p] = nx }
    if nx != -1 { cs_prev[nx] = p }
    if cs_head == oldest { cs_head = nx }
    if cs_tail == oldest { cs_tail = p }
    cs_size = cs_size - 1
    return
}

function cs_put(k: integer) -> unit {
    if cs_present[k] == 1 {
        cs_move_front(k)
        return
    }
    if cs_size >= cs_cap { cs_remove_oldest() }
    cs_present[k] = 1
    cs_prev[k] = -1
    cs_next[k] = cs_head
    if cs_head != -1 { cs_prev[cs_head] = k }
    cs_head = k
    if cs_tail == -1 { cs_tail = k }
    cs_size = cs_size + 1
    return
}

function cs_ops(count: integer) -> unit {
    let mut i = 0
    while i < count {
        let k = helper_next_int(cs_values)
        if cs_present[k] == 1 {
            cs_hits = cs_hits + 1
            cs_put(k)
        } else {
            cs_misses = cs_misses + 1
            cs_put(k)
        }
        i = i + 1
    }
    return
}

function main() -> integer {
    let iterations = 5000
    let warmup = (iterations * 2) / 10
    helper_reset()
    cs_ops(warmup * 1000)
    helper_reset()
    cs_ops(iterations * 1000)
    let mut final = 5432
    final = u32((final << 5) + cs_hits)
    final = u32((final << 5) + cs_misses)
    final = u32((final << 5) + cs_size)
    print_checksum(final)
    return 0
}
