import amdgpu
import loongarch32
import mips
import mips64
import nvptx
import testing

function main() {
    testing.equal(amdgpu.ballot(true, [1, 2, 3]), 7)
    testing.equal(amdgpu.ballot(false, [1, 2, 3]), 0)
    testing.equal(amdgpu.inverse_ballot(5, 0), true)
    testing.equal(amdgpu.inverse_ballot(5, 1), false)
    testing.equal(amdgpu.wave_reduce_add(9), 9)
    testing.equal(amdgpu.wavefrontsize([1, 2, 3, 4]), 4)
    testing.equal(amdgpu.readlane_u32(42, 3), 42)
    testing.equal(amdgpu.mbcnt_lo(7, 0), 3)
    testing.equal(nvptx._block_dim_x(), 1)
    testing.equal(nvptx.f16_to_bits(1.0), 15360)
    testing.equal(nvptx.f16_to_bits(2.0), 16384)
    testing.equal(nvptx.f16_from_bits(0x3c00), 1.0)
    testing.equal(nvptx.f16_from_bits(0x4000), 2.0)
    let a = nvptx.f16x2_make(1.0, 2.0)
    let b = nvptx.f16x2_make(3.0, 4.0)
    let c = nvptx.f16x2_add(a, b)
    let pc = nvptx.f16x2_lanes(c)
    testing.equal(pc.lo, 4.0)
    testing.equal(pc.hi, 6.0)
    let d = nvptx.f16x2_mul(a, b)
    let pd = nvptx.f16x2_lanes(d)
    testing.equal(pd.lo, 3.0)
    testing.equal(pd.hi, 8.0)
    testing.equal(loongarch32.frecipe_d(4.0), 0.25)
    write_string("arch_gpu_test ok\n")
}
