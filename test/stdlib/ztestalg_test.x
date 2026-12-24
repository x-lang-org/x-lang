import testing
import ztestalg

function check_run(index: integer) -> boolean {
    return index > 0
}

function main() {
    let a = ztestalg.failing_allocator_allocator(ztestalg.failing_allocator_init(1))
    testing.is_true(a.failed)
    let r = ztestalg.reader_init("abc")
    testing.equal(r.data, "abc")
    let s = ztestalg.smith_init(7)
    let (v, next) = ztestalg.smith_value_range_less_than_with_hash(s, 10, 3)
    testing.is_true(v >= 0 and v < 10)
    let result = ztestalg.check_all_allocation_failures(3, check_run)
    testing.is_true(ztestalg.expect_fmt("a", "a"))
    let n = ztestalg.fuzz(["x", "y"], check_fuzz)
    testing.equal(n, 2)
    print("ztestalg ok")
}
function check_fuzz(input: string) -> boolean { return input.length() > 0 }
