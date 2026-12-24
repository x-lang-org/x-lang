import int128
import testing

function main() {
    let a = int128.from_parts(0, 100)
    let b = int128.from_u64(200)
    let sum = int128.add(a, b)
    testing.equal(int128.to_u64_raw(sum), 300)
    testing.equal(int128.to_string(sum), "300")
    let big = int128.from_str_radix("340282366920938463463374607431768211455", 10)
    when big is {
        Option.some(value: v) => {
            testing.is_true(int128.eq(v, int128.max()))
            testing.equal(int128.to_string(v), "340282366920938463463374607431768211455")
        }
        Option.none => { testing.fail("parse max failed") }
    }
    let x = int128.from_u64(1000000007)
    let y = int128.mul(x, x)
    testing.equal(int128.to_string(y), "1000000014000000049")
    let (q, r) = int128.divrem(y, x)
    testing.equal(int128.to_u64_raw(q), 1000000007)
    testing.equal(int128.to_u64_raw(r), 0)
    let p = int128.shl(int128.from_u64(1), 100)
    testing.equal(int128.leading_zeros(p), 27)
    testing.equal(int128.trailing_zeros(p), 100)
    testing.equal(int128.to_string(int128.shr(p, 100)), "1")
    testing.equal(int128.count_ones(int128.not(int128.zero())), 128)
    let neg = int128.from_i64(-5)
    testing.is_true(int128.is_negative(neg))
    testing.equal(int128.to_string_signed(neg), "-5")
    testing.equal(int128.to_string_signed(int128.neg(neg)), "5")
    let two64 = int128.from_parts(1, 0)
    let sq = int128.isqrt(two64)
    testing.equal(int128.to_string(sq), "4294967296")
    let bytes16 = int128.to_be_bytes(int128.from_u64(0x0102030405060708))
    testing.equal(bytes16.length(), 16)
    let back = int128.from_be_bytes(bytes16)
    testing.equal(int128.to_u64_raw(back), 0x0102030405060708)
    let bigone = int128.sub(two64, int128.one())
    let prod = int128.mul(bigone, bigone)
    testing.equal(int128.to_string(prod), "340282366920938463426481119284349108225")
    let prod2 = int128.mul(int128.max(), int128.from_u64(2))
    testing.equal(int128.to_string(prod2), "340282366920938463463374607431768211454")
    let (cm_lo, cm_hi) = int128.carrying_mul(int128.from_u64(3), int128.from_u64(4), int128.from_u64(5))
    testing.equal(int128.to_u64_raw(cm_lo), 17)
    testing.equal(int128.to_u64_raw(cm_hi), 0)
    let (mm_lo, mm_hi) = int128.carrying_mul(int128.max(), int128.max(), int128.from_u64(5))
    testing.equal(int128.to_u64_raw(mm_lo), 6)
    testing.equal(int128.cmp(mm_hi, int128.sub(int128.max(), int128.one())) == 0, true)
}
