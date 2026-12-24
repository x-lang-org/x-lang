import cmp
import testing

function main() {
    testing.equal(cmp.compare(1, 2), -1)
    testing.equal(cmp.compare(2, 2), 0)
    testing.equal(cmp.compare(3, 2), 1)
    testing.equal(cmp.compare("a", "b"), -1)
    testing.is_true(cmp.less(1.5, 2.5))
    testing.is_false(cmp.less("z", "a"))
    testing.equal(cmp.or_integers([0, 0, 7, 9]), 7)
    testing.equal(cmp.or_integers([0, 0]), 0)
    testing.equal(cmp.or_strings(["", "first", "second"]), "first")
    testing.equal(cmp.or_floats([0.0, 2.5]), 2.5)
    print("cmp ok")
}
