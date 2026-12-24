import s390x
import testing

function main() {
    let a = s390x.vec_add([1, 2, 3, 4], [10, 20, 30, 40])
    testing.equal(a[0], 11)
    testing.equal(a[3], 44)
    let f = s390x.vec_add([1.0, 2.0], [3.0, 4.0])
    testing.equal(f[0], 4.0)
    testing.equal(f[1], 6.0)
    let c = s390x.vec_and([15, 15], [10, 5])
    testing.equal(c[0], 10)
    testing.equal(c[1], 5)
    let m = s390x.vec_max([1, 9], [5, 3])
    testing.equal(m[0], 5)
    testing.equal(m[1], 9)
    let eq = s390x.vec_cmpeq([1, 2, 3, 4], [1, 0, 3, 0])
    testing.equal(eq[0], 4294967295)
    testing.equal(eq[1], 0)
    testing.equal(eq[2], 4294967295)
    testing.equal(eq[3], 0)
    testing.equal(s390x.vec_all_eq([1, 2], [1, 2]), 1)
    testing.equal(s390x.vec_any_eq([1, 2], [1, 3]), 1)
    testing.equal(s390x.vec_all_eq([1, 2], [1, 3]), 0)
    let sat = s390x.vec_adds_s([127, 100, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], [127, 100, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    testing.equal(sat[0], 127)
    testing.equal(sat[1], 127)
    let ubyte = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let ubyte2 = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]
    let s128 = s390x.vec_add_u128(ubyte, ubyte2)
    testing.equal(s128[0], 2)
    testing.equal(s128[15], 17)
    testing.equal(s390x.vec_popcnt([7, 0, 0, 0])[0], 3)
    testing.equal(s390x.vec_cntlz([0, 1, 2, 4])[0], 32)
    testing.equal(s390x.VEC_CLASS_FP_ZERO, 3072)
    let rev = s390x.vec_reve([1, 2, 3])
    testing.equal(rev[0], 3)
    write_string("arch_s390x_test ok\n")
}
