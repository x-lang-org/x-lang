import errors
import flagx
import io
import testing

function main() {
    let mutable flag_set = flagx.new("prog")
    testing.equal(flagx.name(flag_set), "prog")
    testing.is_false(flagx.parsed(flag_set))
    flagx.init(flag_set, "other")
    testing.equal(flagx.name(flag_set), "other")
    flagx.set_output(flag_set, io.stdout())
    testing.equal(flagx.output(flag_set), io.stdout())
    flagx.set_parsed(flag_set, true)
    testing.is_true(flagx.parsed(flag_set))
    let handling = flagx.error_handling(flag_set)
    when handling is {
        ErrorHandling.continue_on_error => { testing.equal(flagx.handling_code(handling), 0) }
        ErrorHandling.exit_on_error => { testing.fail("unexpected exit handling") }
        ErrorHandling.panic_on_error => { testing.fail("unexpected panic handling") }
    }
    testing.equal(flagx.CONTINUE_ON_ERROR, 0)
    let mutable seen = ""
    let mutable flag_value = flagx.value("default", function (text: string) -> Result<unit, Error> {
        seen = text
        return Result.ok(value: ())
    })
    testing.equal(flagx.value_string(flag_value), "default")
    let set_result = flagx.value_set(flag_value, "changed")
    testing.equal(seen, "changed")
    when set_result is {
        Result.ok(value: _) => { testing.equal(flagx.value_string(flag_value), "changed") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let failing = flagx.value("x", function (text: string) -> Result<unit, Error> {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "bad value"))
    })
    let bad = flagx.value_set(failing, "nope")
    when bad is {
        Result.ok(value: _) => { testing.fail("expected failure") }
        Result.error(problem: e) => { testing.equal(e.message, "bad value") }
    }
    let mutable backing = 7
    let getter = flagx.getter("", function () -> any { return backing }, function (text: string) -> Result<unit, Error> {
        return Result.ok(value: ())
    })
    let got = flagx.getter_get(getter)
    if got is integer then { testing.is_true(true) }
    testing.equal(flagx.getter_string(getter), "7")
    let getter_set = flagx.getter_set(getter, "text")
    when getter_set is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(flagx.getter_string(getter), "text")
    testing.is_false(flagx.parsed_global())
    flagx.set_parsed_global(true)
    testing.is_true(flagx.parsed_global())
    let value = flagx.value("initial", function (text: string) -> Result<unit, Error> { return Result.ok(value: ()) })
    testing.equal(flagx.value_string(value), "initial")
    testing.is_false(flagx.usage_configured())
    flagx.usage_set(custom_usage)
    testing.is_true(flagx.usage_configured())
    let callback = flagx.usage_get()
    callback()
    testing.equal(USAGE_COUNTER.count, 1)
    print("flagx ok")
}

record UsageCounter {
    count: integer,
}

constant USAGE_COUNTER = UsageCounter(count: 0)

function usage_bump(mutable counter: UsageCounter) {
    counter.count += 1
}

function custom_usage() {
    usage_bump(USAGE_COUNTER)
}
