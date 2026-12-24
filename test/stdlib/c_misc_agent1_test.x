import catomic
import cerrno
import cinttypes
import ciso646
import cmath
import csetjmp
import cstddef
import cstdlib
import cstdver
import cstring
import ctime
import cthreads
import cwchar
import errors
import sync
import testing

function add_one(x: integer) -> integer {
    return x + 1
}

function main() {
    // cinttypes
    testing.equal(cinttypes.prid64(), "d")
    testing.equal(cinttypes.priXfast32(), "X")
    testing.equal(cinttypes.scnu64(), "u")
    testing.equal(cinttypes.scnx32(), "x")
    testing.equal(cinttypes.pri("d"), "d")
    testing.equal(cinttypes.scn("o"), "o")
    let q = cinttypes.imaxdiv(-7, 2)
    testing.equal(q.quot, -3)
    testing.equal(q.rem, -1)
    testing.equal(cinttypes.imaxdiv(7, -2).quot, -3)
    testing.equal(cinttypes.imaxdiv(7, -2).rem, 1)
    // ciso646
    testing.equal(ciso646.bitand(6, 3), 2)
    testing.equal(ciso646.bitor(4, 1), 5)
    testing.equal(ciso646.bitxor(6, 3), 5)
    testing.equal(ciso646.compl(0), -1)
    testing.is_true(ciso646.not_eq(1, 2))
    testing.is_false(ciso646.not_eq(2, 2))
    let mutable slot: [integer] = [6]
    testing.equal(ciso646.and_eq(slot, 3), 2)
    testing.equal(ciso646.or_eq(slot, 4), 6)
    testing.equal(ciso646.xor_eq(slot, 3), 5)
    // catomic
    testing.is_true(catomic.is_lock_free(1))
    when catomic.thread_fence(MemoryOrder.acquire_release) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when catomic.signal_fence(MemoryOrder.relaxed) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(catomic.kill_dependency(9), 9)
    // cstdver
    testing.equal(cstdver.VERSION, 202311)
    testing.equal(cstdver.complex(), 202311)
    testing.equal(cstdver.tgmath(), 202311)
    testing.is_true(cstdver.endian_native() == "little" or cstdver.endian_native() == "big")
    // cstddef
    testing.equal(cstddef.alignof(), 8)
    testing.equal(cstddef.alignof_value(1), 8)
    when cstddef.offsetof([4, 8, 2], [4, 8, 2], 2) is {
        Result.ok(value: off) => { testing.equal(off, 16) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstddef.offsetof([4, 8], [4, 8], 5) is {
        Result.ok(value: off) => { testing.fail("out of range") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when cstddef.layout_size([1, 4, 2], [1, 4, 2]) is {
        Result.ok(value: sz) => { testing.equal(sz, 12) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // cerrno
    cerrno.clear_errno()
    testing.equal(cerrno.errno(), 0)
    cerrno.set_errno(cerrno.ENOENT)
    testing.equal(cerrno.errno(), cerrno.ENOENT)
    testing.equal(cerrno.from_kind(ErrorKind.not_found), cerrno.ENOENT)
    testing.equal(cerrno.from_kind(ErrorKind.permission_denied), cerrno.EACCES)
    testing.equal(cerrno.from_kind(ErrorKind.out_of_range), cerrno.ERANGE)
    testing.equal(cerrno.from_kind(ErrorKind.invalid_data), cerrno.EILSEQ)
    when cerrno.to_kind(cerrno.ENOENT) is {
        ErrorKind.not_found => { }
        _ => { testing.fail("kind mismatch") }
    }
    cerrno.clear_errno()
    // cstdlib generic bsearch_s
    let values = [1, 3, 5, 7]
    when cstdlib.bsearch_s(values, 5, function (a: integer, b: integer) -> integer {
        if a < b then { return -1 }
        if a > b then { return 1 }
        return 0
    }) is {
        Option.some(value: at) => { testing.equal(at, 2) }
        Option.none => { testing.fail("expected 5") }
    }
    when cstdlib.malloc(4) is {
        Result.ok(value: buf) => { testing.equal(buf.length(), 4) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // cstring strncat_s
    let dst = cstdlib.malloc(32)
    when dst is {
        Result.ok(value: buf) => {
            when cstring.strcpy_s(buf, 32, "ab") is {
                Result.ok(value: n) => { testing.equal(n, 2) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when cstring.strncat_s(buf, 32, "cdef", 2) is {
                Result.ok(value: n) => { testing.equal(n, 4) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("c misc ok")
}
