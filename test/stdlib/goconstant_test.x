import goconstant
import errors
import testing
function main() {
    testing.equal(goconstant.kind(goconstant.make_int64(5)), GOCONSTANT_INT)
    testing.equal(goconstant.kind(goconstant.make_float64(1.5)), GOCONSTANT_FLOAT)
    testing.equal(goconstant.kind(goconstant.make_string("hi")), GOCONSTANT_STRING)
    testing.equal(goconstant.kind(goconstant.make_bool(true)), GOCONSTANT_BOOL)
    testing.equal(goconstant.kind(goconstant.make_unknown()), GOCONSTANT_UNKNOWN)
    testing.equal(goconstant.exact_string(goconstant.make_int64(42)), "42")
    testing.equal(goconstant.exact_string(goconstant.make_float64(1.5)), "3/2")
    let sum = goconstant.binary_op("+", goconstant.make_int64(2), goconstant.make_int64(3))
    testing.equal(goconstant.exact_string(sum), "5")
    let prod = goconstant.binary_op("*", goconstant.make_int64(100), goconstant.make_int64(100))
    testing.equal(goconstant.exact_string(prod), "10000")
    let rf = goconstant.binary_op("/", goconstant.make_int64(1), goconstant.make_int64(3))
    testing.equal(goconstant.kind(rf), GOCONSTANT_FLOAT)
    testing.equal(goconstant.exact_string(rf), "1/3")
    let cat = goconstant.binary_op("+", goconstant.make_string("a"), goconstant.make_string("b"))
    when goconstant.string_val(cat) is {
        Result.ok(value: s) => { testing.equal(s, "ab") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("goconstant ok")
}
