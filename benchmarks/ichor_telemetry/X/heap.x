function heap_push(mutable heap: [integer], hlen: integer, v: integer) -> integer {
    heap[hlen] = v
    let mutable i = hlen
    let mutable go = true
    while go and i > 0 {
        let p = (i - 1) / 2
        if heap[p] >= heap[i] then {
            go = false
        } else {
            let t = heap[p]
            heap[p] = heap[i]
            heap[i] = t
            i = p
        }
    }
    return hlen + 1
}

function heap_pop(mutable heap: [integer], hlen: integer) -> (integer, integer) {
    let top = heap[0]
    let nl = hlen - 1
    heap[0] = heap[nl]
    let mutable i = 0
    let mutable go = true
    while go {
        let l = 2 * i + 1
        let r = l + 1
        let mutable best = i
        if l < nl and heap[l] > heap[best] then { best = l }
        if r < nl and heap[r] > heap[best] then { best = r }
        if best == i then {
            go = false
        } else {
            let t = heap[i]
            heap[i] = heap[best]
            heap[best] = t
            i = best
        }
    }
    return (top, nl)
}

function main() {
    let n = 1000000
    let mutable heap: [integer] = []
    let mutable i = 0
    while i < n {
        heap.push(0)
        i += 1
    }
    let mutable hlen = 0
    let mutable st = 42
    i = 0
    while i < n {
        st = (st * 1103515245 + 12345) & 2147483647
        hlen = heap_push(heap, hlen, st)
        i += 1
    }
    let prev = 9223372036854775807
    let mutable checksum = 0
    i = 0
    while i < n {
        let (x, nl) = heap_pop(heap, hlen)
        hlen = nl
        if x > prev then { print(2); return }
        checksum = (checksum * 31 + x) & 2147483647
        i += 1
    }
    print(checksum)
}
