import bytes
import transmutex
import memaux
import math
import testing

function square_expr(x: Dual) -> Dual {
    let a = transmutex.dual_mul(x, x)
    return transmutex.dual_add(a, transmutex.dual_constant(3.0))
}

function main() {
    testing.equal(transmutex.integer_to_bool(3), true)
    testing.equal(transmutex.integer_to_bool(2), false)
    testing.equal(transmutex.bool_to_integer(true), 1)
    testing.equal(transmutex.bool_to_integer(false), 0)
    testing.equal(transmutex.char_to_integer(transmutex.integer_to_char(65)), 65)
    testing.equal(transmutex.u8_to_char(65), 'A')
    testing.equal(transmutex.char_to_u8('A'), 65)

    let ib = transmutex.integer_to_bytes(305419896)
    testing.equal(bytes.length(ib), 8)
    testing.equal(transmutex.bytes_to_integer(ib), 305419896)
    let neg = transmutex.integer_to_bytes(0 - 2)
    testing.equal(transmutex.bytes_to_integer(neg), 0 - 2)

    let bits = transmutex.f64_to_u64(1.5)
    testing.equal(transmutex.u64_to_f64(bits), 1.5)
    let fbits = transmutex.f32_to_u32(1.5)
    testing.equal(fbits, 1069547520)
    testing.equal(transmutex.u32_to_f32(fbits), 1.5)

    let dual = transmutex.dual_variable(5.0)
    let sq = transmutex.dual_mul(dual, dual)
    testing.equal(sq.value, 25.0)
    testing.equal(sq.derivative, 10.0)
    let d1 = transmutex.autodiff_derivative(square_expr, 4.0)
    testing.equal(d1, 8.0)
    let d2 = transmutex.autodiff_derivative(function(x: Dual) -> Dual {
        return transmutex.dual_sin(x)
    }, 0.0)
    testing.equal(d2, 1.0)
    let d3 = transmutex.autodiff_derivative(function(x: Dual) -> Dual {
        return transmutex.dual_exp(x)
    }, 0.0)
    testing.equal(d3, 1.0)
    let q = transmutex.dual_div(transmutex.dual_variable(1.0), transmutex.dual_variable(2.0))
    testing.equal(q.value, 0.5)
    testing.equal(q.derivative, 0.25)

    let cfg = transmutex.workgroup_size(64, 4)
    testing.equal(cfg.workgroup_size, 64)
    testing.equal(transmutex.workgroup_mem(cfg), 512)
    testing.equal(transmutex.dispatch_pointer(cfg), 2048)

    let slot = memaux.maybeuninit_new(255)
    let b = transmutex.maybeuninit_as_bytes(slot)
    testing.equal(bytes.length(b), 8)
    testing.equal(transmutex.bytes_to_integer(b), 255)
    let empty = memaux.maybeuninit_uninit()
    testing.equal(transmutex.maybeuninit_byte_len(empty), 0)
    testing.equal(transmutex.identity(9), 9)
    testing.equal(transmutex.copy_bits(7, 0), 7)
    testing.equal(transmutex.transmute(9), 9)
    testing.equal(transmutex.transmute_unchecked(8), 8)
    testing.equal(transmutex.transmute_copy(6, 0), 6)
    testing.equal(transmutex.transmute_prefix(5, 0), 5)
    testing.equal(transmutex.transmute_neo(4), 4)
}
