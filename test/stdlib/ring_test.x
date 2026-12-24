import ring
import testing
function main() {
    let r = ring.new(3)
    testing.equal(ring.len(r), 3)
    let node0 = r
    ring.set_value(node0, 1)
    let node1 = ring.next(node0)
    ring.set_value(node1, 2)
    let node2 = ring.next(node1)
    ring.set_value(node2, 4)
    testing.equal(node2.value, 4)
    testing.equal(ring.next(node2).value, 1)
    testing.equal(ring.prev(node0).value, 4)
    testing.equal(ring.move(node0, 1).value, 2)
    testing.equal(ring.move(node0, -1).value, 4)
    testing.equal(ring.move(node0, 4).value, 2)
    testing.equal(ring.move(node0, -7).value, 4)
    let mutable total = 0
    let mutable cur = node0
    let mutable i = 0
    while i < ring.len(node0) {
        total += cur.value
        cur = ring.next(cur)
        i += 1
    }
    testing.equal(total, 7)
    // Unlink 1 element after r: removed subring {2}, remaining {1,4}
    when ring.unlink(node0, 1) is {
        Option.some(value: removed) => {
            testing.equal(ring.len(removed), 1)
            testing.equal(removed.value, 2)
            testing.equal(ring.len(node0), 2)
            testing.equal(ring.next(node0).value, 4)
            testing.equal(ring.prev(node0).value, 4)
        }
        Option.none => { testing.fail("expected removed ring") }
    }
    // Unlink multiple yields the removed subring in order
    let r2 = ring.new(4)
    let mutable n = r2
    let mutable k = 0
    while k < 4 {
        ring.set_value(n, k)
        n = ring.next(n)
        k += 1
    }
    when ring.unlink(r2, 2) is {
        Option.some(value: removed) => {
            testing.equal(ring.len(removed), 2)
            testing.equal(removed.value, 1)
            testing.equal(ring.next(removed).value, 2)
            testing.equal(ring.len(r2), 2)
            testing.equal(ring.next(r2).value, 3)
        }
        Option.none => { testing.fail("expected removed ring") }
    }
    // Unlink by multiple of length yields none
    let r3 = ring.new(2)
    testing.is_none(ring.unlink(r3, 2))
    // Link two rings
    let a = ring.new(2)
    let b = ring.new(2)
    ring.set_value(a, 10)
    ring.set_value(b, 20)
    let returned = ring.link(a, b)
    // combined order: a(10), b(20), b2(unset), a2(unset); Link returns a2
    testing.equal(ring.len(a), 4)
    testing.equal(ring.next(a).value, 20)
    testing.equal(ring.next(ring.next(a)).has_value, false)
    testing.equal(ring.next(ring.next(a)).has_value, returned.has_value)
    testing.equal(ring.prev(a).has_value, returned.has_value)
    testing.equal(ring.next(ring.next(ring.next(a))).has_value, false)
    testing.equal(ring.len(returned), 4)
    // Empty ring
    let e = ring.new(0)
    testing.equal(ring.len(e), 0)
    print("ring ok")
}
