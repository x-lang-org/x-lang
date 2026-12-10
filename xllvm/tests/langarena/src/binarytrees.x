// LangArena: Binarytrees::Obj / Binarytrees::Arena
// Port of the LangArena C reference (MIT).  Both variants share the same
// node arena; the reference checksum is the per-node (item + 1) sum over
// warm-up plus measured iterations.
import helper

let arena_cap = 2097152
let g_item = array_filled_int(2097152, 0)
let g_left = array_filled_int(2097152, -1)
let g_right = array_filled_int(2097152, -1)
let mutable g_size = 0

function build(item: integer, depth: integer) -> integer {
    let idx = g_size
    g_size = g_size + 1
    g_item[idx] = item
    if depth > 0 {
        let shift = 1 << (depth - 1)
        let l = build(item - shift, depth - 1)
        let r = build(item + shift, depth - 1)
        g_left[idx] = l
        g_right[idx] = r
    }
    return idx
}

function tree_sum(idx: integer) -> integer {
    let mutable total = g_item[idx] + 1
    let l = g_left[idx]
    if l >= 0 {
        total = total + tree_sum(l)
    }
    let r = g_right[idx]
    if r >= 0 {
        total = total + tree_sum(r)
    }
    return total
}

function main() -> integer {
    let depth = 20
    let iterations = 30
    let warmup = (iterations * 2) / 10
    let runs = warmup + iterations
    let mutable checksum = 0
    let mutable i = 0
    while i < runs {
        g_size = 0
        let root = build(0, depth)
        checksum = (checksum + tree_sum(root)) & 4294967295
        i = i + 1
    }
    print_checksum(checksum)
    return 0
}
