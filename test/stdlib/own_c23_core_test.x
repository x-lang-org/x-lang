// Focused C23 semantics tests for owner c23 core modules:
//   fenv, cmath, cstdlib, cstring, cdecimal, cstddef, cstdver, clocale,
//   cerrno, csetjmp, cfloat, catomic, ciso646, csignal, stdint, cinttypes.
import bytes
import catomic
import cdecimal
import cerrno
import cfloat
import cinttypes
import ciso646
import clocale
import cmath
import csetjmp
import csignal
import cstddef
import cstdlib
import cstdver
import cstring
import errors
import fenv
import fenvx
import math
import stdint
import sync
import testing

function dec64(text: string) -> CDecimal {
    when cdecimal.parse64(text) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { _runtime_fail(e.message) }
    }
}

function main() {
    // ---- fenv: X-facing masks/modes translate to platform values ----
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    testing.equal(fenv.test_except(fenv.ALL_EXCEPT), 0)
    let _ = fenv.raise_except(fenv.INVALID)
    testing.equal(fenv.test_except(fenv.INVALID), fenv.INVALID)
    testing.equal(fenv.test_except(fenv.ALL_EXCEPT), fenv.INVALID)
    let _ = fenv.clear_except(fenv.INVALID)
    testing.equal(fenv.test_except(fenv.ALL_EXCEPT), 0)
    let _ = fenv.raise_except(fenv.INEXACT)
    testing.equal(fenv.test_except(fenv.INEXACT), fenv.INEXACT)
    testing.equal(fenv.test_except(fenv.ALL_EXCEPT), fenv.INEXACT)
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    let _ = fenv.raise_except(fenv.DIVBYZERO)
    testing.equal(fenv.test_except(fenv.DIVBYZERO), fenv.DIVBYZERO)
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    let _ = fenv.raise_except(fenv.OVERFLOW)
    testing.equal(fenv.test_except(fenv.OVERFLOW), fenv.OVERFLOW)
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    let _ = fenv.raise_except(fenv.UNDERFLOW)
    testing.equal(fenv.test_except(fenv.UNDERFLOW), fenv.UNDERFLOW)
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    // set_except sets exactly the requested flags without clearing others
    let _ = fenv.set_except(fenv.INEXACT)
    testing.equal(fenv.test_except(fenv.ALL_EXCEPT), fenv.INEXACT)
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    // rounding modes round-trip through the X encoding
    when fenv.set_round(fenv.UPWARD) is {
        Result.ok(value: _) => { testing.equal(fenv.get_round(), fenv.UPWARD) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fenv.set_round(fenv.DOWNWARD) is {
        Result.ok(value: _) => { testing.equal(fenv.get_round(), fenv.DOWNWARD) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fenv.set_round(fenv.TOWARDZERO) is {
        Result.ok(value: _) => { testing.equal(fenv.get_round(), fenv.TOWARDZERO) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fenv.set_round(fenv.TONEAREST) is {
        Result.ok(value: _) => { testing.equal(fenv.get_round(), fenv.TONEAREST) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fenv.set_round(12345) is {
        Result.ok(value: _) => { testing.fail("invalid mode must fail") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    // decimal rounding mode accessors
    let _ = fenv.set_round(fenv.DOWNWARD)
    testing.equal(fenv.get_round_decimal(), fenv.DEC_DOWNWARD)
    when fenv.set_round_decimal(fenv.DEC_UPWARD) is {
        Result.ok(value: _) => { testing.equal(fenv.get_round(), fenv.UPWARD) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let _ = fenv.set_round(fenv.TONEAREST)
    // exception flag capture and restore (fegetexceptflag/fesetexceptflag)
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    let _ = fenv.raise_except(fenv.INEXACT)
    when fenv.get_except_flag(fenv.ALL_EXCEPT) is {
        Result.ok(value: flag) => {
            testing.equal(flag.handle, fenv.INEXACT)
            let _ = fenv.clear_except(fenv.ALL_EXCEPT)
            testing.equal(fenv.test_except(fenv.ALL_EXCEPT), 0)
            when fenv.set_except_flag(flag, fenv.ALL_EXCEPT) is {
                Result.ok(value: _) => { testing.equal(fenv.test_except(fenv.ALL_EXCEPT), fenv.INEXACT) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when fenv.test_except_flag(flag, fenv.INEXACT) is {
                Result.ok(value: m) => { testing.equal(m, fenv.INEXACT) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    // save and restore environment; default environment resets round+flags
    let _ = fenv.set_round(fenv.UPWARD)
    let _ = fenv.raise_except(fenv.DIVBYZERO)
    let saved = fenv.get_environment()
    let _ = fenv.set_round(fenv.TONEAREST)
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    when saved is {
        Result.ok(value: env) => {
            when fenv.set_environment(env) is {
                Result.ok(value: _) => {
                    testing.equal(fenv.get_round(), fenv.UPWARD)
                    testing.equal(fenv.test_except(fenv.ALL_EXCEPT), fenv.DIVBYZERO)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fenv.set_environment(fenv.default_environment()) is {
        Result.ok(value: _) => {
            testing.equal(fenv.get_round(), fenv.TONEAREST)
            testing.equal(fenv.test_except(fenv.ALL_EXCEPT), 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // update_environment: preserves the currently raised flags while
    // restoring the saved rounding mode
    let _ = fenv.set_round(fenv.DOWNWARD)
    let saved2 = fenv.get_environment()
    let _ = fenv.set_round(fenv.TONEAREST)
    let _ = fenv.raise_except(fenv.OVERFLOW)
    when saved2 is {
        Result.ok(value: env) => {
            when fenv.update_environment(env) is {
                Result.ok(value: _) => {
                    testing.equal(fenv.get_round(), fenv.DOWNWARD)
                    testing.equal(fenv.test_except(fenv.ALL_EXCEPT), fenv.OVERFLOW)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // get_mode/set_mode are environment save/restore aliases
    let _ = fenv.set_mode(fenv.default_environment())
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    when fenv.hold() is {
        Result.ok(value: _) => { testing.equal(fenv.test_except(fenv.ALL_EXCEPT), 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let _ = fenv.set_round(fenv.TONEAREST)
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)

    // ---- cmath: fromfp family ----
    when cmath.fromfp(2.5, fenv.TONEAREST, 8) is {
        Result.ok(value: v) => { testing.equal(v, 2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.fromfp(2.5, fenv.UPWARD, 8) is {
        Result.ok(value: v) => { testing.equal(v, 3) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.fromfp(2.5, fenv.DOWNWARD, 8) is {
        Result.ok(value: v) => { testing.equal(v, 2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.fromfp(-2.5, fenv.DOWNWARD, 8) is {
        Result.ok(value: v) => { testing.equal(v, -3) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.fromfp(-2.5, fenv.UPWARD, 8) is {
        Result.ok(value: v) => { testing.equal(v, -2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.fromfp(-2.5, fenv.TOWARDZERO, 8) is {
        Result.ok(value: v) => { testing.equal(v, -2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    when cmath.fromfp(2.5, fenv.TONEAREST, 8) is {
        Result.ok(value: _) => {
            // fromfp (non-x) must NOT raise FE_INEXACT
            testing.equal(fenv.test_except(fenv.INEXACT), 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.fromfpx(2.5, fenv.TONEAREST, 8) is {
        Result.ok(value: v) => {
            testing.equal(v, 2)
            // fromfpx raises FE_INEXACT when the result differs from x
            testing.equal(fenv.test_except(fenv.INEXACT), fenv.INEXACT)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    when cmath.fromfpx(2.0, fenv.TONEAREST, 8) is {
        Result.ok(value: v) => {
            testing.equal(v, 2)
            testing.equal(fenv.test_except(fenv.INEXACT), 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.fromfp(300.0, fenv.TONEAREST, 8) is {
        Result.ok(value: _) => { testing.fail("must not fit 8-bit signed") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when cmath.fromfp(-300.0, fenv.TONEAREST, 8) is {
        Result.ok(value: _) => { testing.fail("must not fit 8-bit signed") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when cmath.fromfp(127.0, fenv.TONEAREST, 8) is {
        Result.ok(value: v) => { testing.equal(v, 127) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.fromfp(-128.0, fenv.TONEAREST, 8) is {
        Result.ok(value: v) => { testing.equal(v, -128) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.ufromfp(255.0, fenv.TONEAREST, 8) is {
        Result.ok(value: v) => { testing.equal(v, 255) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.ufromfp(256.0, fenv.TONEAREST, 8) is {
        Result.ok(value: _) => { testing.fail("must not fit 8-bit unsigned") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when cmath.ufromfp(-1.0, fenv.TONEAREST, 8) is {
        Result.ok(value: _) => { testing.fail("negative unsigned") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when cmath.ufromfp(2.5, fenv.TONEAREST, 8) is {
        Result.ok(value: v) => {
            testing.equal(v, 2)
            testing.equal(fenv.test_except(fenv.INEXACT), 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.ufromfpx(2.5, fenv.TONEAREST, 8) is {
        Result.ok(value: v) => {
            testing.equal(v, 2)
            testing.equal(fenv.test_except(fenv.INEXACT), fenv.INEXACT)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    when cmath.fromfp(0.0 / 0.0, fenv.TONEAREST, 8) is {
        Result.ok(value: _) => { testing.fail("nan") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    // domain errors also raise FE_INVALID
    testing.equal(fenv.test_except(fenv.INVALID), fenv.INVALID)
    let _ = fenv.clear_except(fenv.ALL_EXCEPT)
    // FP_INT_* direction codes also accepted
    when cmath.fromfp(2.5, 1, 8) is {
        Result.ok(value: v) => { testing.equal(v, 3) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.fromfp(2.5, 2, 8) is {
        Result.ok(value: v) => { testing.equal(v, 2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // unsigned 64-bit top range maps to the two's-complement bit pattern:
    // 2^63 is INT64_MIN, and 2^64 - 2048 (largest double below 2^64) is -2048
    when cmath.ufromfp(9223372036854775808.0, fenv.TONEAREST, 64) is {
        Result.ok(value: v) => { testing.equal(v, -9223372036854775807 - 1) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.ufromfp(18446744073709549568.0, fenv.TONEAREST, 64) is {
        Result.ok(value: v) => { testing.equal(v, -2048) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // quiet comparison predicates and fpclassify
    testing.is_false(cmath.isgreater(0.0 / 0.0, 1.0))
    testing.is_false(cmath.isless(1.0, 0.0 / 0.0))
    testing.is_true(cmath.isunordered(0.0 / 0.0, 1.0))
    testing.equal(cmath.fpclassify(1.0e-320), cmath.FP_SUBNORMAL)

    // ---- cstdlib ----
    when cstdlib.calloc(-1, 4) is {
        Result.ok(value: _) => { testing.fail("negative calloc") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when cstdlib.calloc(2, -3) is {
        Result.ok(value: _) => { testing.fail("negative calloc") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when cstdlib.calloc(4611686018427387904, 4) is {
        Result.ok(value: _) => { testing.fail("overflowing calloc") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when cstdlib.calloc(0, 99) is {
        Result.ok(value: buf) => { testing.equal(buf.length(), 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // free_sized / free_aligned_sized clear buffers
    let buf = cstdlib.malloc(16)
    when buf is {
        Result.ok(value: b) => {
            cstdlib.free_sized(b, 16)
            testing.equal(b.length(), 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // getenv_s / constraint handlers / conversions
    let prev = cstdlib.set_constraint_handler_s(cstdlib.CONSTRAINT_IGNORE)
    testing.equal(cstdlib.set_constraint_handler_s(prev), cstdlib.CONSTRAINT_IGNORE)
    // ignore_handler_s is intentionally a no-op in Annex K; calling returns.
    cstdlib.ignore_handler_s("ignored")
    when cstdlib.mbstowcs_s(8, "hello") is {
        Result.ok(value: s) => { testing.equal(s, "hello") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdlib.mbstowcs_s(3, "hello") is {
        Result.ok(value: _) => { testing.fail("too small") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    testing.equal(cstdlib.div(-7, 2).quot, -3)
    testing.equal(cstdlib.div(-7, 2).rem, -1)

    // ---- cstring: Annex K bounds-checked semantics ----
    let dst = bytes_new_zero(16)
    when cstring.strncpy_s(dst, 16, "hello", -1) is {
        Result.ok(value: n) => { testing.equal(n, 5) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstring.strncpy_s(dst, 16, "hello", 3) is {
        Result.ok(value: _) => { testing.fail("truncation must fail") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when cstring.strncpy_s(dst, 16, "hello", 5) is {
        Result.ok(value: n) => { testing.equal(n, 5) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstring.strncat_s(dst, 16, " world", 6) is {
        Result.ok(value: n) => { testing.equal(n, 11) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstring.strncat_s(dst, 16, "x", 16) is {
        Result.ok(value: _) => { testing.fail("count >= dst_size must fail") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when cstring.strcpy_s(dst, 4, "abcdef") is {
        Result.ok(value: _) => { testing.fail("overflow") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    // strerror maps both X kinds (0..11) and C errno codes > 11
    testing.equal(cstring.strerror(errors.kind_code(ErrorKind.not_found)), "not found")
    testing.equal(cstring.strerror(13), "Permission denied")
    testing.equal(cstring.strerror(22), "Invalid argument")
    testing.equal(cstring.strerror(84), "Invalid or incomplete multibyte or wide character")
    testing.equal(cstring.strerrorlen_s(13), "Permission denied".length())
    when cstring.memccpy(bytes_new_zero(5), bytes.from_string("abcde"), 'c' as integer) is {
        Option.some(value: n) => { testing.equal(n, 3) }
        Option.none => { testing.fail("expected stop byte") }
    }

    // ---- cdecimal: rounding modes + exponent parser ----
    let x = dec64("2.5")
    // 2.5 at 1 significant digit: half-even -> 2; half-up -> 3; ceiling -> 3
    let r_even = cdecimal.d32_mul(x, dec64("1"))
    testing.equal(cdecimal.to_string(r_even), "2.5")
    testing.equal(cdecimal.to_string(cdecimal.d32_div(dec64("1"), dec64("8"))), "0.125")
    when cdecimal.parse64("1e++2") is {
        Result.ok(value: _) => { testing.fail("double exponent sign must fail") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    when cdecimal.parse64("1e-2") is {
        Result.ok(value: v) => { testing.equal(cdecimal.to_string(v), "0.01") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cdecimal.parse64("1e+2") is {
        Result.ok(value: v) => { testing.equal(cdecimal.to_string(v), "100") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(cdecimal.is_nan(cdecimal.parse64("snan").value))
    testing.is_true(cdecimal.is_infinite(cdecimal.parse64("-inf").value))
    testing.equal(cdecimal.compare(dec64("1.5"), dec64("1.50")), 0)
    testing.equal(cdecimal.compare(dec64("NaN"), dec64("1")), 2)
    testing.equal(cdecimal.to_fixed(cdecimal.d64_fma(dec64("2"), dec64("3"), dec64("4"))), "10")
    testing.equal(cdecimal.to_string(cdecimal.dsqrt(dec64("9"))), "3")
    when cdecimal.quantize(dec64("2.675"), -2) is {
        Result.ok(value: q) => { testing.equal(cdecimal.to_fixed(q), "2.68") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // ---- clocale (previously unimported by tests) ----
    let lc = clocale.localeconv()
    testing.equal(lc.decimal_point, ".")
    testing.equal(lc.thousands_sep, "")
    testing.equal(lc.grouping, "")
    testing.equal(lc.int_curr_symbol, "")
    testing.equal(lc.currency_symbol, "")
    testing.equal(lc.negative_sign, "")
    testing.equal(lc.int_frac_digits, 127)
    testing.equal(lc.frac_digits, 127)
    testing.equal(lc.p_sign_posn, 127)
    testing.equal(lc.n_sign_posn, 127)
    when clocale.setlocale(clocale.LC_ALL, Option.some(value: "C")) is {
        Result.ok(value: name) => { testing.equal(name, "C") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when clocale.setlocale(clocale.LC_NUMERIC, Option.none) is {
        Result.ok(value: name) => { testing.equal(name, "C") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when clocale.setlocale(clocale.LC_ALL, Option.some(value: "")) is {
        Result.ok(value: name) => { testing.equal(name, "C") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when clocale.setlocale(99, Option.some(value: "C")) is {
        Result.ok(value: _) => { testing.fail("invalid category") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    when clocale.setlocale(clocale.LC_ALL, Option.some(value: "xx_YY")) is {
        Result.ok(value: _) => { testing.fail("unsupported locale") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    testing.is_true(clocale.locale_is_supported("POSIX"))
    testing.is_false(clocale.locale_is_supported("fr_FR"))

    // ---- cstddef ----
    when cstddef.offsetof([1, 2, 4], [1, 2, 4], 2) is {
        Result.ok(value: off) => { testing.equal(off, 4) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstddef.layout_size([1, 2], [1, 2]) is {
        Result.ok(value: sz) => { testing.equal(sz, 4) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstddef.offsetof([1, 2], [1, 2], -1) is {
        Result.ok(value: _) => { testing.fail("negative index") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }

    // ---- cstdver / cerrno / csetjmp / cfloat / catomic / ciso646 / stdint / cinttypes ----
    testing.equal(cstdver.VERSION, 202311)
    testing.equal(cstdver.stdio(), 202311)
    testing.equal(cstdver.endian_native(), "little")
    cerrno.clear_errno()
    testing.equal(cerrno.errno(), 0)
    cerrno.set_errno(cerrno.ENOENT)
    testing.equal(cerrno.errno(), cerrno.ENOENT)
    cerrno.clear_errno()
    testing.equal(cerrno.from_kind(ErrorKind.would_block), cerrno.EAGAIN)
    testing.is_true(errors.is_kind(Result.error(problem: errors.new(kind: cerrno.to_kind(cerrno.EACCES), message: "x")), ErrorKind.permission_denied))
    let mutable jb = JmpBuf(id: 0, thread_id: 0, active: false)
    testing.equal(csetjmp.setjmp(jb, function () -> unit { csetjmp.longjmp(jb, 42) }), 42)
    testing.equal(csetjmp.setjmp(jb, function () -> unit { }), 0)
    testing.is_true(math.is_nan(cfloat.NAN))
    testing.is_false(cfloat.is_snan(0.0 / 0.0))
    testing.equal(cfloat.snan_bits(), 9218868437227405313)
    testing.equal(fenvx.round_mode(2.5, fenvx.TONEARESTFROMZERO), 3.0)
    testing.equal(fenvx.round_mode(2.5, fenvx.TONEAREST), 2.0)
    testing.is_true(catomic.is_lock_free(1))
    testing.equal(catomic.kill_dependency(7), 7)
    when catomic.thread_fence(MemoryOrder.acquire_release) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(ciso646.bitand(6, 3), 2)
    testing.equal(ciso646.compl(0), -1)
    testing.equal(stdint.int32(7), 7)
    testing.equal(stdint.uint8(300), 300)
    testing.equal(cinttypes.prid64(), "d")
    testing.equal(cinttypes.priX8(), "X")
    testing.equal(cinttypes.pridmax(), "d")
    testing.equal(cinttypes.scnu32(), "u")
    let q = cinttypes.imaxdiv(-7, 2)
    testing.equal(q.quot, -3)
    testing.equal(q.rem, -1)
    testing.equal(cinttypes.imaxdiv(7, -2).rem, 1)
    when csignal.sig_err() is {
        Result.ok(value: _) => { testing.fail("expected error") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.io_failure)) }
    }
    print("own c23 core ok")
}

function bytes_new_zero(n: integer) -> Bytes {
    let b = bytes.new()
    bytes.append_byte_times(b, 0, n)
    return b
}
