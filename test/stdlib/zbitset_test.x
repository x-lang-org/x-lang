import testing
import zbitset

function main() {
    let b = zbitset.init_full(5)
    testing.equal(zbitset.capacity(b), 5)
    let c = zbitset.toggle_set(b, 1)
    testing.is_false(c.flags[1])
    let d = zbitset.set_range_value(c, 1, 2, true)
    testing.is_true(d.flags[2])
    testing.is_true(zbitset.subset_of(b, b))
    print("zbitset ok")
}
