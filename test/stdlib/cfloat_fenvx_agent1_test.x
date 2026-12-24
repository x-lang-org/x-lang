import cfloat
import cdecimal
import cerrno
import csignal
import cstddef
import errors
import fenv
import fenvx
import math
import testing

function dec64(text: string) -> CDecimal {
    let r = cdecimal.parse64(text)
    when r is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { _runtime_fail(e.message) }
    }
}

function main() {
    // cfloat
    testing.is_true(math.is_nan(cfloat.NAN))
    testing.is_true(math.is_nan(cfloat.DBL_SNAN))
    testing.is_true(math.is_nan(cfloat.FLT_SNAN))
    testing.is_true(math.is_nan(cfloat.LDBL_SNAN))
    testing.is_true(math.is_nan(cfloat.snan()))
    testing.is_false(cfloat.is_snan(0.0 / 0.0))
    testing.equal(cfloat.snan_bits(), 9218868437227405313)
    // fenvx
    testing.equal(fenvx.TONEARESTFROMZERO, 256)
    testing.equal(fenvx.round_mode(2.5, fenvx.TONEARESTFROMZERO), 3.0)
    testing.equal(fenvx.round_mode(-2.5, fenvx.TONEARESTFROMZERO), -3.0)
    testing.equal(fenvx.round_mode(2.5, fenvx.TONEAREST), 2.0)
    testing.equal(fenvx.round_mode(2.5, fenvx.UPWARD), 3.0)
    testing.equal(fenvx.round_mode(2.5, fenvx.DOWNWARD), 2.0)
    testing.equal(fenvx.round_mode(-2.5, fenvx.TOWARDZERO), -2.0)
    testing.is_true(fenvx.is_ties_away(256))
    testing.is_false(fenvx.is_ties_away(fenv.TONEAREST))
    // csignal
    testing.equal(csignal.SIG_ERR, -1)
    when csignal.sig_err() is {
        Result.ok(value: _) => { testing.fail("expected err") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.io_failure)) }
    }
    // cstddef alignas
    when cstddef.alignas(16) is {
        Result.ok(value: a) => { testing.equal(a, 16) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstddef.alignas(3) is {
        Result.ok(value: a) => { testing.fail("expected invalid") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    // cdecimal extras
    when cdecimal.strfromd128(1.25, "%.1f") is {
        Result.ok(value: s) => { testing.equal(s, "1.2") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cdecimal.strfromdn(2.0, "%g") is {
        Result.ok(value: s) => { testing.equal(s, "2") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cdecimal.strfromencfn(3.5, "%.0f") is {
        Result.ok(value: s) => { testing.equal(s, "4") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(cdecimal.to_fixed(cdecimal.dadd(dec64("1"), dec64("2"))), "3")
    testing.equal(cdecimal.to_fixed(cdecimal.dsub(dec64("5"), dec64("2"))), "3")
    testing.equal(cdecimal.to_fixed(cdecimal.dmul(dec64("3"), dec64("4"))), "12")
    testing.equal(cdecimal.to_fixed(cdecimal.ddiv(dec64("8"), dec64("2"))), "4")
    testing.equal(cdecimal.to_fixed(cdecimal.dfma(dec64("2"), dec64("3"), dec64("1"))), "7")
    testing.equal(cdecimal.to_fixed(cdecimal.dsqrt(dec64("16"))), "4")
    when cdecimal.parse32("1.23456789") is {
        Result.ok(value: v) => { testing.equal(cdecimal.to_string(v), "1.234568") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cdecimal.parse128("1.000000000000000000000000000000001") is {
        Result.ok(value: v) => { testing.equal(cdecimal.to_string(v), "1.000000000000000000000000000000001") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("cfloat/fenvx/csignal ok")
}
