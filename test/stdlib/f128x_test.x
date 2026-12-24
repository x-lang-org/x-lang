import f128x
import testing

function main() {
    let a = f128x.from_float(1.0)
    let b = f128x.from_float(2.0)
    testing.equal(f128x.to_float(f128x.add(a, b)), 3.0)
    let big = f128x.mul(f128x.from_float(1e150), f128x.from_float(1e150))
    testing.is_true(f128x.to_float(big) > 1e299)
    let q = f128x.div(f128x.from_float(1.0), f128x.from_float(3.0))
    let sq = f128x.sqrt(f128x.from_float(2.0))
    let res = f128x.sub(f128x.mul(sq, sq), f128x.from_float(2.0))
    testing.is_true(f128x.to_float(f128x.abs(res)) < 1e-30)
    testing.equal(f128x.to_float(f128x.sub(a, a)), 0.0)
    testing.equal(f128x.cmp(a, b), -1)
    testing.is_true(f128x.is_finite(a))
    testing.equal(f128x.to_float(f128x.powi(b, 10)), 1024.0)
}
