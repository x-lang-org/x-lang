// Differential test: pure-X binary32/binary64 bit-pattern conversions in
// math.x and nextafter32 against historical runtime conversion primitives.
import math
import testing
import limits

function same_value(a: float, b: float) -> boolean {
    if a != a and b != b then {
        return true
    }
    if a != a or b != b then {
        return false
    }
    return a == b
}

function main() -> integer {
    let vals = [
        0.0, -0.0, 1.0, -1.0, 0.5, -0.5, 1.5, -1.5, 0.1, -0.1,
        1.0e-45, -1.0e-45, 1.17549435e-38, -1.17549435e-38,
        3.4028234e38, -3.4028234e38, 3.4028235e38, 1.0e39, -1.0e39,
        1.401298464324817e-45, 7.006492321624085e-46,
        16777216.0, 16777217.0, 16777218.0, 16777219.0,
        4294967295.0, -4294967295.0, 1.0e-320, 1.0e300,
        math.inf(1), math.inf(-1), math.nan(),
    ]
    let mutable i = 0
    while i < vals.length() {
        let x = vals[i]
        let bits = math.f32_bits_from_float(x)
        let ref_bits = _runtime_binary_f32_bits_from_double(x) as integer
        testing.equal(bits, ref_bits, "f32 bits")
        let back = math.f32_from_bits(bits)
        let ref_back = _runtime_binary_f32_from_bits(bits) as float
        testing.is_true(same_value(back, ref_back), "f32 from bits")
        let f64bits = math.f64_bits_from_float(x)
        let ref64 = _runtime_binary_f64_bits_from_double(x) as integer
        if x == x then {
            testing.equal(f64bits, ref64, "f64 bits")
            let back64 = math.f64_from_bits(f64bits)
            testing.is_true(same_value(back64, _runtime_binary_f64_from_bits(f64bits) as float), "f64 from bits")
        }
        let nu = math.nextafter32(x, math.inf(1))
        if x == x and math.is_finite(x) and x < 3.4028234e38 and x >= -3.4028234e38 and x != 0.0 then {
            let xb = _runtime_binary_f32_bits_from_double(x) as integer
            let mutable refbits = xb + 1
            if x < 0.0 then {
                refbits = xb - 1
            }
            let rnu = _runtime_binary_f32_from_bits(refbits) as float
            testing.is_true(same_value(nu, rnu), "nextafter32 toward inf " + string(x))
        }
        i += 1
    }
    // integer to f32 rounding around the 2^24 boundary
    let ints = [1, -1, 16777216, 16777217, 16777218, 16777219, 16777220, 4294967295, -4294967295]
    i = 0
    while i < ints.length() {
        let f = ints[i] as float
        let a = math.f32_bits_from_float(f)
        let b = _runtime_binary_f32_bits_from_double(f) as integer
        testing.equal(a, b, "int f32 bits")
        i += 1
    }
    print("math f32/f64 bits diff ok")
    return 0
}
