import bigint
import bytes
import crand
import fips140
import subtle
import testing

function main() {
    testing.is_false(fips140.enabled(), "fips not enabled")
    testing.is_false(fips140.enforced(), "fips not enforced")
    testing.equal(fips140.version(), "latest", "fips version")
    let mutable ran = false
    subtle.with_data_independent_timing(function() -> unit { ran = true })
    testing.is_true(ran, "subtle callback ran")
    fips140.without_enforcement(function() -> unit { ran = false })
    testing.is_false(ran, "fips callback ran")
    let reader = crand.reader()
    when crand.reader_read(reader, 16) is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 16, "reader 16 bytes") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when crand.int(bigint.from_integer(10)) is {
        Result.ok(value: n) => {
            testing.is_true(bigint.compare(n, bigint.from_integer(0)) >= 0, "int >= 0")
            testing.is_true(bigint.compare(n, bigint.from_integer(10)) < 0, "int < max")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when crand.int(bigint.from_integer(0)) is {
        Result.ok(value: n) => { testing.fail("zero max accepted") }
        Result.error(problem: e) => { }
    }
    when crand.prime(16) is {
        Result.ok(value: p) => {
            testing.equal(bigint.bit_length(p), 16, "prime bit length")
            testing.is_true(bigint.is_odd(p), "prime odd")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when crand.prime(1) is {
        Result.ok(value: p) => { testing.fail("small prime accepted") }
        Result.error(problem: e) => { }
    }
    when crand.prime(2) is {
        Result.ok(value: p) => { testing.equal(bigint.to_string(p), "2", "2-bit prime") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let text = crand.text()
    testing.equal(text.length(), 26, "random text length")
    let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
    let mutable ok = true
    let mutable i = 0
    while i < text.length() {
        let mutable found = false
        let mutable j = 0
        while j < alphabet.length() {
            if text[i] == alphabet[j] then { found = true }
            j += 1
        }
        if not found then { ok = false }
        i += 1
    }
    testing.is_true(ok, "random text alphabet")
    print("crand ok")
}
