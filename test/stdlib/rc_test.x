import rc
import testing

function main() {
    let mutable h = rc.new(10)
    testing.equal(rc.strong_count(h), 1)
    let mutable h2 = rc.clone(h)
    testing.equal(rc.strong_count(h), 2)
    testing.equal(rc.weak_count(h), 0)
    let mutable w = rc.downgrade(h)
    testing.equal(rc.weak_count(h), 1)
    when rc.upgrade(w) is {
        Option.some(value: u) => { testing.equal(rc.strong_count(h), 3); rc.drop(u) }
        Option.none => { testing.fail("upgrade failed") }
    }
    rc.drop(h2)
    testing.equal(rc.strong_count(h), 1)
    let mutable m = rc.make_mut(h)
    testing.equal(rc.strong_count(h), 1)
    testing.equal(rc.strong_count(m), 1)
    let mutable a = rc.arc_new(5)
    let mutable b = rc.arc_clone(a)
    testing.equal(rc.arc_strong_count(a), 2)
    rc.arc_drop(b)
    when rc.arc_try_unwrap(a) is {
        Result.ok(value: v) => { testing.equal(v, 5) }
        Result.error(problem: _) => { testing.fail("try_unwrap failed") }
    }
    let mutable bx = rc.boxed_new(7)
    testing.equal(rc.boxed_get(bx), 7)
    rc.boxed_set(bx, 9)
    testing.equal(rc.boxed_into_inner(bx), 9)
}
