import cmpx
import testing

function expect_order(ordering: Ordering, eq: boolean, lt: boolean, gt: boolean) {
    testing.equal(cmpx.ordering_is_eq(ordering), eq)
    testing.equal(cmpx.ordering_is_ne(ordering), not eq)
    testing.equal(cmpx.ordering_is_lt(ordering), lt)
    testing.equal(cmpx.ordering_is_le(ordering), lt or eq)
    testing.equal(cmpx.ordering_is_gt(ordering), gt)
    testing.equal(cmpx.ordering_is_ge(ordering), gt or eq)
}

function compare_ints(a: integer, b: integer) -> integer {
    if a < b then { return -1 }
    if a > b then { return 1 }
    return 0
}

function main() {
    testing.equal(cmpx.ordering_to_code(cmpx.ordering_from_code(-9)), -1)
    testing.equal(cmpx.ordering_to_code(cmpx.ordering_from_code(-1)), -1)
    testing.equal(cmpx.ordering_to_code(cmpx.ordering_from_code(0)), 0)
    testing.equal(cmpx.ordering_to_code(cmpx.ordering_from_code(1)), 1)
    testing.equal(cmpx.ordering_to_code(cmpx.ordering_from_code(77)), 1)
    expect_order(Ordering.less, false, true, false)
    expect_order(Ordering.equal, true, false, false)
    expect_order(Ordering.greater, false, false, true)
    testing.equal(cmpx.ordering_to_code(cmpx.ordering_reverse(Ordering.less)), 1)
    testing.equal(cmpx.ordering_to_code(cmpx.ordering_reverse(Ordering.equal)), 0)
    testing.equal(cmpx.ordering_to_code(cmpx.ordering_reverse(Ordering.greater)), -1)
    testing.equal(cmpx.ordering_to_code(cmpx.ordering_then(Ordering.less, Ordering.greater)), -1)
    testing.equal(cmpx.ordering_to_code(cmpx.ordering_then(Ordering.equal, Ordering.greater)), 1)
    testing.equal(cmpx.ordering_to_code(cmpx.ordering_then(Ordering.greater, Ordering.less)), 1)
    let mutable called = false
    let short = cmpx.ordering_then_with(Ordering.less, function() -> Ordering { called = true; return Ordering.greater })
    testing.equal(cmpx.ordering_to_code(short), -1)
    testing.is_false(called)
    called = false
    let called_result = cmpx.ordering_then_with(Ordering.equal, function() -> Ordering { called = true; return Ordering.greater })
    testing.is_true(called)
    testing.equal(cmpx.ordering_to_code(called_result), 1)
    testing.equal(cmpx.min(3, 7), 3)
    testing.equal(cmpx.min(7, 3), 3)
    testing.equal(cmpx.min(4, 4), 4)
    testing.equal(cmpx.max(3, 7), 7)
    testing.equal(cmpx.max(7, 3), 7)
    testing.equal(cmpx.min("b", "a"), "a")
    testing.equal(cmpx.max("b", "a"), "b")
    testing.equal(cmpx.min_by(5, 2, compare_ints), 2)
    testing.equal(cmpx.max_by(5, 2, compare_ints), 5)
    let (lo, hi) = cmpx.minmax(9, 2)
    testing.equal(lo, 2)
    testing.equal(hi, 9)
    let (lo2, hi2) = cmpx.minmax(1, 6)
    testing.equal(lo2, 1)
    testing.equal(hi2, 6)
    let (same_lo, same_hi) = cmpx.minmax(3, 3)
    testing.equal(same_lo, 3)
    testing.equal(same_hi, 3)
    testing.equal(cmpx.smallest(function() -> integer { return 11 }), 11)
    testing.equal(cmpx.largest(function() -> integer { return 12 }), 12)
    print("verify_cmpx ok")
}
