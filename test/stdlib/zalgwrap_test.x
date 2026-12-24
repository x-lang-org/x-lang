import testing
import zalgwrap
function main() {
    let m = zalgwrap.map_init()
    testing.equal(zalgwrap.map_get_index(m, "x"), -1)
    let mut_m = {"a": 1}
    let (m2, old) = zalgwrap.map_pop(mut_m)
    testing.equal(zalgwrap.map_get_index(m2, "a"), -1)
    testing.is_true(zalgwrap.string_eql("a", "a"))
    testing.is_true(zalgwrap.hash_string("abc") != 0)
    print("zalgwrap ok")
}
