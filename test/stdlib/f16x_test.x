import f16x
import testing

function main() {
    let one = f16x.from_float(1.0)
    let two = f16x.from_float(2.0)
    testing.equal(f16x.to_float(f16x.add(one, two)), 3.0)
    testing.equal(f16x.to_float(f16x.mul(two, two)), 4.0)
    testing.equal(f16x.to_bits(one), 15360)
    testing.equal(f16x.to_float(one), 1.0)
    let third = f16x.div(one, f16x.from_float(3.0))
    testing.is_true(f16x.to_float(third) > 0.33 and f16x.to_float(third) < 0.34)
    let tiny = f16x.from_float(0.00006103515625)
    testing.is_true(f16x.is_normal(tiny))
    testing.equal(f16x.to_bits(tiny), 1024)
    let sub = f16x.from_bits(1)
    testing.is_true(f16x.is_subnormal(sub))
    testing.is_true(f16x.to_float(sub) > 0.0)
    testing.is_true(f16x.is_nan(f16x.nan()))
    testing.is_true(f16x.is_infinite(f16x.infinity()))
    testing.is_true(f16x.is_sign_negative(f16x.neg(one)))
    testing.equal(f16x.to_float(f16x.sqrt(f16x.from_float(9.0))), 3.0)
    testing.equal(f16x.to_float(f16x.max_value()), 65504.0)
    let b = f16x.to_le_bytes(one)
    testing.equal(f16x.to_bits(f16x.from_le_bytes(b)), 15360)
    testing.is_true(f16x.is_finite(one))
    testing.equal(f16x.to_float(f16x.copysign(two, f16x.neg_one())), -2.0)
}
