import math
import testing

function main() {
    testing.equal(math.div_floor(7, 3), 2)
    testing.equal(math.div_floor(-7, 3), -3)
    testing.equal(math.div_floor(7, -3), -3)
    testing.equal(math.div_floor(-7, -3), 2)
    testing.equal(math.div_ceil(7, 3), 3)
    testing.equal(math.div_ceil(-7, 3), -2)
    testing.equal(math.div_ceil(7, -3), -2)
    testing.equal(math.div_ceil(-7, -3), 3)
    testing.equal(math.div_trunc(-7, 3), -2)
    testing.equal(math.div_trunc(7, -3), -2)
    testing.equal(math.mod_floor(-7, 3), 2)
    testing.equal(math.mod_floor(7, -3), -2)
    testing.equal(math.mod_floor(-7, -3), -1)
    testing.equal(math.mod_floor(6, 3), 0)
    testing.is_true(math.approx_equal_abs(1.0, 1.001, 0.01))
    testing.is_false(math.approx_equal_abs(1.0, 1.1, 0.01))
    testing.is_false(math.approx_equal_abs(1.0, 1.0, -1.0))
    testing.is_true(math.approx_equal_rel(1000.0, 1001.0, 0.01))
    testing.is_false(math.approx_equal_rel(1000.0, 1200.0, 0.01))
    testing.is_true(math.approx_equal_rel(math.inf(1), math.inf(1), 0.0))
    print("math extras ok")
}
