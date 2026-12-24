import bigx
import bytes
import bigint
import testing

function main() {
    let v = bigint.parse("-123456789012345678901234567890")
    let enc = bigx.gob_encode(v)
    testing.equal(bytes.length(enc), 14)
    testing.equal(_runtime_bytes_get(enc, 0), 3)
    when bigx.gob_decode(enc) is {
        Result.ok(value: back) => { testing.equal(bigint.to_string(back), "-123456789012345678901234567890") }
        Result.error(problem: e) => { testing.fail("gob_decode: " + e.message) }
    }
    let zero_enc = bigx.gob_encode(bigint.from_integer(0))
    testing.equal(bytes.length(zero_enc), 1)
    testing.equal(_runtime_bytes_get(zero_enc, 0), 2)
    when bigx.gob_decode(bytes.new()) is {
        Result.ok(value: _) => { testing.fail("empty gob decode accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0) }
    }
    when bigx.gob_decode(enc) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("decode failed") }
    }
    when bigx.scan("0x1f", 0) is {
        Result.ok(value: s) => { testing.equal(bigint.to_string(s), "31") }
        Result.error(problem: e) => { testing.fail("scan hex: " + e.message) }
    }
    when bigx.scan("1_000", 0) is {
        Result.ok(value: s2) => { testing.equal(bigint.to_string(s2), "1000") }
        Result.error(problem: e) => { testing.fail("scan underscore: " + e.message) }
    }
    when bigx.scan("-101", 2) is {
        Result.ok(value: s3) => { testing.equal(bigint.to_string(s3), "-5") }
        Result.error(problem: e) => { testing.fail("scan base 2: " + e.message) }
    }
    let n = bigint.parse("100000000000000000000")
    let r = bigx.rand(n, 7)
    testing.is_true(bigint.sign(r) >= 0)
    testing.is_true(bigint.compare(r, n) < 0)
    let r2 = bigx.rand(n, 7)
    testing.equal(bigint.to_string(r), bigint.to_string(r2))
}
