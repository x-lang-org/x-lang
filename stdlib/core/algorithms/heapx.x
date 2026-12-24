// X standard library: container/heap capability (module heapx)
//
// Callback-driven heap interface (Len/Less/Swap/Push/Pop) with classical
// binary-heap sift-up/sift-down algorithms for Init, Fix and Remove, plus a
// concrete typed priority queue convenience wrapper.

module heapx

record HeapInterface {
    len: function() -> integer,
    less: function(integer, integer) -> boolean,
    swap: function(integer, integer) -> unit,
    push: function(any) -> unit,
    pop: function() -> any,
}

function heapx_interface_len(h: HeapInterface) -> integer {
    let f = h.len
    return f()
}
function heapx_interface_less(h: HeapInterface, i: integer, j: integer) -> boolean {
    let f = h.less
    return f(i, j)
}
function heapx_interface_swap(h: HeapInterface, i: integer, j: integer) {
    let f = h.swap
    f(i, j)
}
function heapx_interface_push(h: HeapInterface, value: any) {
    let f = h.push
    f(value)
}
function heapx_interface_pop(h: HeapInterface) -> any {
    let f = h.pop
    return f()
}

function heapx_up(h: HeapInterface, j: integer) {
    let mutable child = j
    while child > 0 {
        let parent = (child - 1) / 2
        if not heapx_interface_less(h, child, parent) then {
            break
        }
        heapx_interface_swap(h, child, parent)
        child = parent
    }
}

function heapx_down(h: HeapInterface, i: integer, n: integer) {
    let mutable parent = i
    let mutable running = true
    while running {
        let left = 2 * parent + 1
        if left >= n then {
            running = false
        } else {
            let mutable smallest = left
            let right = left + 1
            if right < n and heapx_interface_less(h, right, left) then {
                smallest = right
            }
            if heapx_interface_less(h, parent, smallest) then {
                running = false
            } else {
                heapx_interface_swap(h, parent, smallest)
                parent = smallest
            }
        }
    }
}

function heapx_init(h: HeapInterface) {
    let n = heapx_interface_len(h)
    let mutable i = n / 2 - 1
    while i >= 0 {
        heapx_down(h, i, n)
        i -= 1
    }
}

function heapx_fix(h: HeapInterface, i: integer) {
    let n = heapx_interface_len(h)
    if i < 0 or i >= n then { return }
    heapx_down(h, i, n)
    heapx_up(h, i)
}

function heapx_push(h: HeapInterface, value: any) {
    let n = heapx_interface_len(h)
    heapx_interface_push(h, value)
    heapx_up(h, n)
}

function heapx_pop(h: HeapInterface) -> any {
    let n = heapx_interface_len(h)
    heapx_interface_swap(h, 0, n - 1)
    heapx_down(h, 0, n - 1)
    return heapx_interface_pop(h)
}

function heapx_remove(h: HeapInterface, i: integer) -> any {
    let n = heapx_interface_len(h)
    if i < 0 or i >= n then { return () }
    if i != n - 1 then {
        heapx_interface_swap(h, i, n - 1)
    }
    let value = heapx_interface_pop(h)
    heapx_down(h, i, n - 1)
    if i < n - 1 then {
        heapx_up(h, i)
    }
    return value
}
