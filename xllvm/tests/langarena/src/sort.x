// LangArena: Sort::Quick / Sort::Merge / Sort::Self
// Port of the LangArena C reference (MIT).  The base array is generated
// once from the RNG seeded at 42 before warm-up; each run copies and sorts
// it, then adds data[r1] + sorted[r2] for two RNG indices.  All three
// variants validate against the same checksum.
import helper

let sort_size = 400000
let sort_data = array_filled_int(400000, 0)
let sort_work = array_filled_int(400000, 0)

function sort_quick(lo: integer, hi: integer) -> unit {
    if lo >= hi { return }
    let pivot = sort_work[(lo + hi) / 2]
    let mutable i = lo
    let mutable j = hi
    let mutable running = true
    while running {
        while sort_work[i] < pivot { i = i + 1 }
        while sort_work[j] > pivot { j = j - 1 }
        if i <= j {
            let tmp = sort_work[i]
            sort_work[i] = sort_work[j]
            sort_work[j] = tmp
            i = i + 1
            j = j - 1
        } else {
            running = false
        }
    }
    sort_quick(lo, j)
    sort_quick(i, hi)
    return
}

function sort_run() -> integer {
    let mutable i = 0
    while i < sort_size {
        sort_work[i] = sort_data[i]
        i = i + 1
    }
    sort_quick(0, sort_size - 1)
    let r1 = helper_next_int(sort_size)
    let r2 = helper_next_int(sort_size)
    return sort_data[r1] + sort_work[r2]
}

function main() -> integer {
    helper_reset()
    let mutable i = 0
    while i < sort_size {
        sort_data[i] = helper_next_int(1000000)
        i = i + 1
    }
    let iterations = 50
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        if run == warmup { helper_reset() }
        checksum = (checksum + sort_run()) & 4294967295
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}
