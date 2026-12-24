import sortx
import testing

function main() {
    when sortx.arg_min([5, 2, 9, 1], function(a: integer, b: integer) -> boolean { return a < b }) is {
        Option.some(value: at) => { testing.equal(at, 3) }
        Option.none => { testing.fail("arg_min returned none") }
    }
    when sortx.arg_max([5, 2, 9, 1], function(a: integer, b: integer) -> boolean { return a < b }) is {
        Option.some(value: at) => { testing.equal(at, 2) }
        Option.none => { testing.fail("arg_max returned none") }
    }
    when sortx.arg_min([1], function(a: integer, b: integer) -> boolean { return a < b }) is {
        Option.some(value: at) => { testing.equal(at, 0) }
        Option.none => { testing.fail("arg_min single failed") }
    }
    let asc_items = [1, 2, 2, 2, 5]
    let (start, end) = sortx.equal_range(asc_items, 2, function(a: integer, b: integer) -> boolean { return a < b })
    testing.equal(start, 1)
    testing.equal(end, 4)
    let (none_start, none_end) = sortx.equal_range(asc_items, 7, function(a: integer, b: integer) -> boolean { return a < b })
    testing.equal(none_start, 0)
    testing.equal(none_end, 0)
    testing.is_true(sortx.asc(1, 2))
    testing.is_false(sortx.asc(2, 1))
    testing.is_true(sortx.desc(2, 1))
    print("sortx ok")
}
