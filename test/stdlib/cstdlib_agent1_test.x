import bytes
import cstdlib
import errors
import testing

function compare_int(a: integer, b: integer) -> integer {
    if a < b then { return -1 }
    if a > b then { return 1 }
    return 0
}

function compare_str(a: string, b: string) -> integer {
    if a < b then { return -1 }
    if a > b then { return 1 }
    return 0
}

function main() {
    testing.equal(cstdlib.EXIT_SUCCESS, 0)
    testing.equal(cstdlib.EXIT_FAILURE, 1)
    let allocated = cstdlib.malloc(8)
    when allocated is {
        Result.ok(value: buf) => {
            testing.equal(bytes.length(buf), 8)
            cstdlib.free(buf)
            testing.equal(bytes.length(buf), 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdlib.calloc(4, 4) is {
        Result.ok(value: buf) => {
            testing.equal(bytes.length(buf), 16)
            when bytes.get(buf, 15) is {
                Option.some(value: v) => { testing.equal(v, 0) }
                Option.none => { testing.fail("missing") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdlib.aligned_alloc(16, 32) is {
        Result.ok(value: buf) => { testing.equal(bytes.length(buf), 32) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdlib.aligned_alloc(3, 32) is {
        Result.ok(value: buf) => { testing.fail("alignment must be pow2") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    when cstdlib.realloc(bytes.from_string("abcd"), 6) is {
        Result.ok(value: buf) => {
            testing.equal(bytes.length(buf), 6)
            when bytes.get(buf, 5) is {
                Option.some(value: v) => { testing.equal(v, 0) }
                Option.none => { testing.fail("missing") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(cstdlib.memalignment(0), 0)
    testing.equal(cstdlib.memalignment(8), 8)
    testing.equal(cstdlib.memalignment(64), 16)
    let d = cstdlib.div(-7, 2)
    testing.equal(d.quot, -3)
    testing.equal(d.rem, -1)
    let ld = cstdlib.ldiv(17, 5)
    testing.equal(ld.quot, 3)
    testing.equal(ld.rem, 2)
    let lld = cstdlib.lldiv(-9, 4)
    testing.equal(lld.quot, -2)
    testing.equal(lld.rem, -1)
    let mutable values = [5, 1, 4, 2, 3]
    cstdlib.qsort_s_integers(values, compare_int)
    testing.equal(values[0], 1)
    testing.equal(values[4], 5)
    let mutable names = ["pear", "apple", "fig"]
    cstdlib.qsort_s_strings(names, compare_str)
    testing.equal(names[0], "apple")
    testing.equal(names[2], "pear")
    when cstdlib.bsearch_s_integers(values, 4, compare_int) is {
        Option.some(value: at) => { testing.equal(at, 3) }
        Option.none => { testing.fail("expected 4") }
    }
    when cstdlib.bsearch_s_integers(values, 9, compare_int) is {
        Option.some(value: at) => { testing.fail("unexpected") }
        Option.none => { }
    }
    when cstdlib.bsearch_s_strings(names, "fig", compare_str) is {
        Option.some(value: at) => { testing.equal(at, 1) }
        Option.none => { testing.fail("expected fig") }
    }
    let mutable ran: [integer] = []
    when cstdlib.atexit(function () -> unit { ran.push(1) }) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdlib.atexit(function () -> unit { ran.push(2) }) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    cstdlib.run_exit_handlers()
    testing.equal(ran.length(), 2)
    testing.equal(ran[0], 2)
    testing.equal(ran[1], 1)
    let prev = cstdlib.set_constraint_handler_s(cstdlib.CONSTRAINT_ABORT)
    testing.equal(cstdlib.set_constraint_handler_s(prev), cstdlib.CONSTRAINT_ABORT)
    when cstdlib.wctomb_s(4, 'A') is {
        Result.ok(value: s) => { testing.equal(s, "A") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdlib.wctomb_s(0, 'A') is {
        Result.ok(value: s) => { testing.fail("too small") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    print("cstdlib ok")
}
