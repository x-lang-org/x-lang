import heapx
import testing

record HeapBox {
    data: [integer],
    size: integer,
}

function box_swap(mutable box: HeapBox, i: integer, j: integer) {
    let tmp = box.data[i]
    box.data[i] = box.data[j]
    box.data[j] = tmp
}

function box_push(mutable box: HeapBox, v: any) {
    if v is integer then { box.data.push(v) }
    box.size += 1
}

function box_pop(mutable box: HeapBox) -> any {
    box.size -= 1
    return box.data[box.size]
}

function box_less(box: HeapBox, i: integer, j: integer) -> boolean {
    return box.data[i] < box.data[j]
}

function main() {
    let mutable data = [5, 3, 8, 1, 9, 2]
    let box = HeapBox(data: data, size: 6)
    let h = HeapInterface(
        len: function () -> integer { return box.size },
        less: function (i: integer, j: integer) -> boolean { return box_less(box, i, j) },
        swap: function (i: integer, j: integer) { box_swap(box, i, j) },
        push: function (v: any) { box_push(box, v) },
        pop: function () -> any { return box_pop(box) })
    heapx.init(h)
    testing.equal(box.data[0], 1)
    heapx.push(h, 0)
    testing.equal(box.size, 7)
    testing.equal(box.data[0], 0)
    let first = heapx.pop(h)
    if first is integer then { testing.equal(first, 0) }
    testing.equal(box.size, 6)
    let second = heapx.pop(h)
    if second is integer then { testing.equal(second, 1) }
    testing.equal(box.size, 5)
    print("heapx ok")
}
