import list
import ring
import testing

function main() {
    let r = ring.new(3)
    testing.equal(ring.len(r), 3)
    let mutable r2 = ring.new(2)
    ring.set_value(r2, 5)
    when ring.get_value(r2) is {
        Option.some(value: v) => { testing.equal(v, 5) }
        Option.none => { testing.fail("expected ring value") }
    }
    let r3 = ring.next(r)
    testing.equal(ring.len(r3), 3)
    let r4 = ring.prev(r)
    testing.equal(ring.len(r4), 3)

    let mutable l = list.new()
    let e1 = list.push_back(l, 5)
    let e2 = list.push_front(l, 1)
    let e3 = list.push_back(l, 9)
    testing.equal(list.len(l), 3)
    testing.equal(e1.value, 5)
    testing.equal(e2.value, 1)
    testing.equal(e3.value, 9)
    when list.front(l) is {
        Option.some(value: v) => { testing.equal(v, 1) }
        Option.none => { testing.fail("expected front") }
    }
    when list.back(l) is {
        Option.some(value: v) => { testing.equal(v, 9) }
        Option.none => { testing.fail("expected back") }
    }
    let moved_front = list.move_to_front(l, 2)
    testing.equal(moved_front.value, 9)
    when list.front(l) is {
        Option.some(value: v) => { testing.equal(v, 9) }
        Option.none => { testing.fail("expected front after move") }
    }
    let removed = list.remove(l, 1)
    testing.equal(removed.value, 1)
    testing.equal(list.len(l), 2)
    write_string("container_ext_test ok\n")
}
