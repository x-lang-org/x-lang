import bigint
import bigintx
import bytes
import gofmtx
import gorand
import testing

function main() {
    let x = bigintx.set_int64(-12345)
    let enc = bigintx.gob_encode(x)
    let dec = bigintx.gob_decode(enc)
    when dec is {
        Result.ok(value: v) => { testing.equal(bigint.to_string(v), "-12345") }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let zero = bigintx.set_int64(0)
    let zenc = bigintx.gob_encode(zero)
    testing.equal(bytes.length(zenc), 1)
    when bigintx.gob_decode(zenc) is {
        Result.ok(value: z) => { testing.equal(bigint.to_string(z), "0") }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    when bigintx.gob_decode(bytes.new(0)) is {
        Result.ok(value: _) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0) }
    }
    let mutable rng = gorand.new(gorand.new_source(42))
    let n = bigintx.set_int64(1000)
    let mutable i = 0
    let mutable all_in_range = true
    while i < 20 {
        let rv = bigintx.rand(rng, n)
        when rv is {
            Result.ok(value: v) => {
                if bigint.sign(v) < 0 or bigint.compare(v, n) >= 0 then { all_in_range = false }
            }
            Result.error(problem: e) => { all_in_range = false }
        }
        i += 1
    }
    testing.is_true(all_in_range)
    when bigintx.rand(rng, bigintx.set_int64(0)) is {
        Result.ok(value: _) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0) }
    }
    let mutable st = GoFmtScanState(input: "  -0xFF rest", pos: 0, last_pos: 0, width: 0, has_width: false)
    when bigintx.scan(st, 118) is {
        Result.ok(value: v) => { testing.equal(bigint.to_string(v), "-255") }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let mutable st2 = GoFmtScanState(input: "1_000", pos: 0, last_pos: 0, width: 0, has_width: false)
    when bigintx.scan(st2, 100) is {
        Result.ok(value: v) => { testing.equal(bigint.to_string(v), "1000") }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let mutable st3 = GoFmtScanState(input: "1010", pos: 0, last_pos: 0, width: 0, has_width: false)
    when bigintx.scan(st3, 98) is {
        Result.ok(value: v) => { testing.equal(bigint.to_string(v), "10") }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let mutable st4 = GoFmtScanState(input: "12", pos: 0, last_pos: 0, width: 0, has_width: false)
    when bigintx.scan(st4, 113) is {
        Result.ok(value: _) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0) }
    }
    print("bigintx core3 ok")
}
