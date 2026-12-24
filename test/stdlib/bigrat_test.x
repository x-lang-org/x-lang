import bigint
import bigrat
import errors
import testing
function main() {
    let a = bigrat.new_int64(3)
    let b = bigrat.set_frac64(1, 2)
    let sum = bigrat.add(a, b)
    testing.equal(bigrat.rat_string(sum), "7/2")
    testing.equal(bigint.to_string(bigrat.num(sum)), "7")
    testing.equal(bigint.to_string(bigrat.denom(sum)), "2")
    testing.equal(bigrat.sign(sum), 1)
    testing.is_false(bigrat.is_int(sum))
    testing.is_true(bigrat.is_int(a))
    let diff = bigrat.sub(a, b)
    testing.equal(bigrat.rat_string(diff), "5/2")
    let prod = bigrat.mul(a, b)
    testing.equal(bigrat.rat_string(prod), "3/2")
    let quo = bigrat.quo(a, b)
    testing.equal(bigrat.rat_string(quo), "6")
    testing.is_true(bigrat.is_int(quo))
    testing.equal(bigrat.cmp(a, b), 1)
    testing.equal(bigrat.cmp(b, a), -1)
    testing.equal(bigrat.cmp(a, a), 0)
    testing.equal(bigrat.rat_string(bigrat.neg(b)), "-1/2")
    testing.equal(bigrat.rat_string(bigrat.abs(bigrat.neg(b))), "1/2")
    testing.equal(bigrat.rat_string(bigrat.inv(b)), "2")
    when bigrat.set_string("3/4") is {
        Result.ok(value: r) => { testing.equal(bigrat.rat_string(r), "3/4") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when bigrat.set_string("-2.5") is {
        Result.ok(value: r) => { testing.equal(bigrat.rat_string(r), "-5/2") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when bigrat.set_string("1.25e2") is {
        Result.ok(value: r) => {
            testing.equal(bigrat.rat_string(r), "125")
            testing.is_true(bigrat.is_int(r))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(bigrat.set_string("abc"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(bigrat.set_string("1/0"), ErrorKind.invalid_input))
    testing.equal(bigrat.float_string(sum, 2), "3.50")
    testing.equal(bigrat.float_string(a, 0), "3")
    testing.close_enough(bigrat.float64(b), 0.5, 1e-15)
    print("bigrat ok")
}
