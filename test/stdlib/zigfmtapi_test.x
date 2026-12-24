import testing
import zigfmtapi
function main() {
    testing.is_true(zigfmtapi.arg_has_unused([true, false]) == true)
    testing.is_false(zigfmtapi.arg_has_unused([true, true]))
    let next = zigfmtapi.arg_next(0, 2)
    when next is {
        Option.some(value: index) => { testing.equal(index, 0) }
        Option.none => { testing.is_true(false) }
    }
    let missing = zigfmtapi.arg_next(2, 2)
    when missing is {
        Option.some(value: index) => { testing.is_true(false) }
        Option.none => { }
    }
    let peeked = zigfmtapi.parser_peek("ab", 1)
    when peeked is {
        Option.some(value: ch) => { testing.is_true(ch == 'b') }
        Option.none => { testing.is_true(false) }
    }
    let matched = zigfmtapi.parser_maybe("hello", 0, "he")
    when matched is {
        Option.some(value: index) => { testing.equal(index, 2) }
        Option.none => { testing.is_true(false) }
    }
    let maybe_missing = zigfmtapi.parser_maybe("hello", 0, "x")
    when maybe_missing is {
        Option.some(value: index) => { testing.is_true(false) }
        Option.none => { }
    }
    let parsed = zigfmtapi.parser_number("x123y", 1)
    when parsed is {
        Result.ok(value: pair) => {
            let (number, index) = pair
            testing.equal(number, 123)
            testing.equal(index, 4)
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let bad_number = zigfmtapi.parser_number("abc", 0)
    when bad_number is {
        Result.ok(value: pair) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.is_true(e.code == 0) }
    }
    let (chunk, stop_index) = zigfmtapi.parser_until("a,b,c", 0, ",")
    testing.equal(chunk, "a")
    testing.equal(stop_index, 1)
    let spec = zigfmtapi.parser_specifier("a{{foo}}b", 1)
    when spec is {
        Result.ok(value: pair) => {
            let (text, index) = pair
            testing.equal(text, "foo")
            testing.equal(index, 6)
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let bad_spec = zigfmtapi.parser_specifier("abc", 0)
    when bad_spec is {
        Result.ok(value: pair) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.is_true(e.code == 0) }
    }
    print("zigfmtapi probe ok")
}
