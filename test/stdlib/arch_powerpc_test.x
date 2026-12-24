import powerpc
import powerpc64
import testing

function main() {
    let a = [1, 2, 3, 4]
    let b = [10, 20, 30, 40]
    let r = powerpc.vec_add(a, b, 32)
    testing.equal(r.length(), 4)
    testing.equal(r[0], 11)
    testing.equal(r[3], 44)
    let m = powerpc.vec_and([15, 15], [10, 5], 32)
    testing.equal(m[0], 10)
    testing.equal(m[1], 5)
    let mx = powerpc.vec_max([1, 9], [5, 3], 32)
    testing.equal(mx[0], 5)
    testing.equal(mx[1], 9)
    let sat = powerpc.vec_adds([200, 100], [100, 100], 8)
    testing.equal(sat[0], 44)
    testing.equal(sat[1], 127)
    let eq = powerpc.vec_cmpeq([1, 2], [1, 3], 32)
    testing.equal(eq[0], 4294967295)
    testing.equal(eq[1], 0)
    let sp = powerpc64.vec_splats(7)
    testing.equal(sp.length(), 4)
    testing.equal(sp[2], 7)
    let fl = powerpc.vec_add([1.0, 2.0], [3.0, 4.0])
    testing.equal(fl[0], 4.0)
    testing.equal(fl[1], 6.0)
    write_string("arch_powerpc_test ok\n")
}
