import cdecimal
import errors
import testing

function dec64(text: string) -> CDecimal {
    let r = cdecimal.parse64(text)
    when r is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { _runtime_fail(e.message) }
    }
}

function main() {
    let x = dec64("1.50")
    testing.equal(cdecimal.to_fixed(x), "1.50")
    testing.equal(cdecimal.to_string(x), "1.50")
    let y = dec64("2.25")
    let sum = cdecimal.add(x, y)
    testing.equal(cdecimal.to_fixed(sum), "3.75")
    let diff = cdecimal.sub(x, y)
    testing.equal(cdecimal.to_fixed(diff), "-0.75")
    let prod = cdecimal.mul(x, y)
    testing.equal(cdecimal.to_fixed(prod), "3.3750")
    let q = cdecimal.div(dec64("1"), dec64("8"))
    testing.equal(cdecimal.to_fixed(q), "0.125")
    let one_third = cdecimal.div(dec64("1"), dec64("3"))
    testing.equal(cdecimal.to_string(one_third)[from 0 until 18], "0.3333333333333333")
    let fma = cdecimal.fma(dec64("2"), dec64("3"), dec64("4"))
    testing.equal(cdecimal.to_fixed(fma), "10")
    let root = cdecimal.sqrt(dec64("2"))
    print("sqrt2 " + cdecimal.to_string(root))
    testing.equal(cdecimal.to_string(root), "1.414213562373095")
    let root9 = cdecimal.sqrt(dec64("9"))
    testing.equal(cdecimal.to_fixed(root9), "3")
    let quant = cdecimal.quantize(dec64("2.675"), -2)
    when quant is {
        Result.ok(value: qv) => { testing.equal(cdecimal.to_fixed(qv), "2.68") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let quant2 = cdecimal.quantize(dec64("2.665"), -2)
    when quant2 is {
        Result.ok(value: qv) => { testing.equal(cdecimal.to_fixed(qv), "2.66") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(cdecimal.compare(dec64("1.5"), dec64("1.50")), 0)
    testing.equal(cdecimal.compare(dec64("-2"), dec64("1")), -1)
    testing.equal(cdecimal.compare(dec64("nan"), dec64("1")), 2)
    testing.is_true(cdecimal.is_nan(dec64("snan")))
    testing.is_true(cdecimal.is_signaling_nan(dec64("snan")))
    testing.is_true(cdecimal.is_infinite(dec64("-inf")))
    testing.is_true(cdecimal.is_zero(dec64("0e50")))
    let neg = cdecimal.negate(x)
    testing.equal(cdecimal.to_fixed(neg), "-1.50")
    testing.is_true(cdecimal.signbit(neg))
    // d32 rounding to 7 digits
    let sum32 = cdecimal.d32_add(dec64("1234567"), dec64("0.4"))
    testing.equal(cdecimal.to_fixed(sum32), "1234567")
    let sum32b = cdecimal.d32_add(dec64("1234567"), dec64("0.6"))
    testing.equal(cdecimal.to_fixed(sum32b), "1234568")
    let q32 = cdecimal.d32_div(dec64("1"), dec64("3"))
    testing.equal(cdecimal.to_string(q32), "0.3333333")
    let prod64 = cdecimal.d64_mul(dec64("1.234567890123456789"), dec64("1"))
    testing.equal(cdecimal.to_string(prod64), "1.234567890123457")
    let inf = cdecimal.div(dec64("1"), dec64("0"))
    testing.is_true(cdecimal.is_infinite(inf))
    let nanv = cdecimal.div(dec64("0"), dec64("0"))
    testing.is_true(cdecimal.is_nan(nanv))
    let infadd = cdecimal.add(dec64("inf"), dec64("-inf"))
    testing.is_true(cdecimal.is_nan(infadd))
    // parse failures
    when cdecimal.parse64("abc") is {
        Result.ok(value: v) => { testing.fail("expected parse error") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    when cdecimal.parse32("1e999999") is {
        Result.ok(value: v) => { testing.is_true(cdecimal.is_infinite(v)) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // strfromd
    when cdecimal.strfromd(1.5, "%.2f") is {
        Result.ok(value: s) => { testing.equal(s, "1.50") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cdecimal.strfromd(1234.5, "%+10.1f") is {
        Result.ok(value: s) => { testing.equal(s, "   +1234.5") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cdecimal.strfromd(0.0, "%e") is {
        Result.ok(value: s) => { testing.equal(s, "0.000000e+00") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("cdecimal ok")
}
