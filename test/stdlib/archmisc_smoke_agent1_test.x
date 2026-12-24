import amdgpu
import archmisc
import mips
import mips64
import nvptx
import powerpc
import powerpc64
import riscv32
import riscv64
import s390x
import testing

function main() {
    let a: [integer] = [1, 2, 3, 4]
    let b: [integer] = [10, 20, 30, 40]
    let sum = s390x.vec_add(a, b)
    testing.equal(sum[0], 11)
    testing.equal(sum[3], 44)
    let r = powerpc.vec_add(a, b, 8)
    testing.equal(r[0], 11)
    let r64 = powerpc64.vec_add(a, b, 8)
    testing.equal(r64[0], 11)
    testing.equal(riscv64.add8(1, 2), 3)
    testing.equal(riscv32.add8(1, 2), 3)
    let packed = nvptx.f16x2_add(nvptx.f16x2_make(1.5, 2.0), nvptx.f16x2_make(0.5, 1.0))
    let lanes = nvptx.f16x2_lanes(packed)
    testing.close_enough(lanes.lo, 2.0, 0.01)
    testing.close_enough(lanes.hi, 3.0, 0.01)
    testing.equal(amdgpu.workitem_id_x(3, 0, 0), 3)
    testing.equal(amdgpu.wavefrontsize([1, 2, 3]), 3)
    testing.equal(amdgpu.ballot(true), -1)
    print("archmisc smoke ok")
}
