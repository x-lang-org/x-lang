import arch
import riscv64
import riscv32
import testing

function main() {
    let sum = riscv64.add8(0x0102030405060708, 0x0101010101010101)
    testing.equal(sum, 0x0203040506070809)
    testing.equal(riscv64.add16(1, 2), 3)
    let pbs = riscv64.pbsad(0x01020304, 0x05060708)
    testing.equal(pbs, 16)
    testing.equal(riscv64.orc_b(0), 0)
    testing.equal(riscv64.clmul(3, 3), 5)
    let cz = riscv64.clz8(0x000101ff)
    testing.equal(cz & 255, 0)
    testing.equal((cz >> 8) & 255, 7)
    testing.equal((cz >> 24) & 255, 8)
    let sum32 = riscv32.add16(0x00010002, 0x00030004)
    testing.equal(sum32 & 65535, 6)
    testing.equal((sum32 >> 16) & 65535, 4)
    // Software barrier/fence instructions record their issue in arch's
    // observable counter rather than being silent no-ops.
    let before = arch_fence_count()
    riscv32.nop()
    riscv32.fence_i()
    riscv64.sfence_vma(0, 0)
    riscv32.wfi()
    testing.equal(arch_fence_count() - before, 4)
    write_string("arch_riscv_test ok\n")
}
