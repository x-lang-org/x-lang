import bytes
import testing

function x86prims_bit_get(v: integer, bit: integer) -> boolean {
    let mutable x = v
    let mutable i = 0
    while i < bit {
        x = x / 2
        i += 1
    }
    return x % 2 == 1
}

function main() {
    let (a0, b0, c0, d0) = _runtime_x86_cpuid(0, 0)
    testing.is_true(a0 >= 1)
    let (a1, b1, c1, d1) = _runtime_x86_cpuid(1, 0)
    testing.is_true(a1 != 0)
    let _ = b0
    let _ = c0
    let _ = d0
    let _ = b1
    let _ = d1

    // RDTSC monotonicity across a short spin
    let t1 = _runtime_x86_rdtsc()
    let mutable acc = 0
    let mutable i = 0
    while i < 10000 {
        acc += i
        i += 1
    }
    let t2 = _runtime_x86_rdtsc()
    testing.is_true(t2 >= t1)
    testing.equal(acc, 49995000)
    let (tscp, aux) = _runtime_x86_rdtscp()
    testing.is_true(tscp > 0)
    let _ = aux

    // RDRAND / RDSEED (guarded by CPUID)
    let has_rdrand = x86prims_bit_get(c1, 30)
    let (_, ebx7, _, _) = _runtime_x86_cpuid(7, 0)
    let has_rdseed = x86prims_bit_get(ebx7, 18)
    let (bad_ok, _) = _runtime_x86_rdrand(7)
    testing.is_false(bad_ok)
    if has_rdrand then {
        let (ok16, v16) = _runtime_x86_rdrand(16)
        let (ok32, v32) = _runtime_x86_rdrand(32)
        let (ok64, v64) = _runtime_x86_rdrand(64)
        testing.is_true(ok16)
        testing.is_true(ok32)
        testing.is_true(ok64)
        let _ = v16
        let _ = v32
        let _ = v64
    }
    let (bad_seed, _) = _runtime_x86_rdseed(7)
    testing.is_false(bad_seed)
    if has_rdseed then {
        let (sok, sv) = _runtime_x86_rdseed(32)
        testing.is_true(sok)
        testing.is_true(sv >= 0)
    }

    // MXCSR round trip
    let mx = _runtime_x86_get_mxcsr()
    testing.is_true(mx != 0)
    _runtime_x86_set_mxcsr(mx)
    testing.equal(_runtime_x86_get_mxcsr(), mx)

    // XGETBV / XSETBV (XSETBV is privileged -> false in user mode)
    let has_osxsave = x86prims_bit_get(c1, 27)
    let has_xsave = x86prims_bit_get(c1, 26)
    if has_osxsave then {
        let x0 = _runtime_x86_xgetbv(0)
        testing.is_true(x0 != 0)
        testing.is_false(_runtime_x86_xsetbv(0, x0))
        testing.equal(_runtime_x86_xgetbv(0), x0)
    }

    // Cache flush and FPU/XSAVE state save/restore on aligned memory
    let base = _runtime_mem_alloc(8192)
    let aligned64 = (base + 63) / 64 * 64
    let off64 = aligned64 - base
    _runtime_mem_write(base, bytes.from_string("cache-line"))
    _runtime_x86_clflush(base, 0)
    _runtime_x86_clflushopt(base, 0)
    _runtime_x86_clwb(base, 0)
    _runtime_x86_fxsave(base, off64)
    _runtime_x86_fxrstor(base, off64)
    if has_xsave and has_osxsave then {
        _runtime_x86_xsave(base, off64, 3)
        _runtime_x86_xsaveopt(base, off64, 3)
        _runtime_x86_xsavec(base, off64, 3)
        _runtime_x86_xsaves(base, off64, 3)
        _runtime_x86_xrstor(base, off64, 3)
        _runtime_x86_xrstors(base, off64, 3)
    }

    // TSX: must be safe even when RTM is absent
    let has_rtm = x86prims_bit_get(ebx7, 11)
    testing.is_false(_runtime_x86_xtest())
    _runtime_x86_xabort(0)
    _runtime_x86_xend()
    let status = _runtime_x86_xbegin()
    if has_rtm then {
        if status == 4294967295 then {
            testing.is_true(_runtime_x86_xtest())
            _runtime_x86_xabort(7)
            testing.is_false(_runtime_x86_xtest())
        }
    } else {
        testing.equal(status, 0)
    }

    // CMPXCHG16B success / failure path
    let cbase = _runtime_mem_alloc(128)
    let aligned16 = (cbase + 15) / 16 * 16
    let off16 = aligned16 - cbase
    let zeros = bytes.new()
    i = 0
    while i < 16 {
        bytes.append(zeros, 0)
        i += 1
    }
    let _ = _runtime_mem_write(cbase, zeros)
    let (ok1, lo1, hi1) = _runtime_x86_cmpxchg16b(cbase, off16, 0, 0, 11, 22)
    testing.is_true(ok1)
    testing.equal(lo1, 0)
    testing.equal(hi1, 0)
    let (ok2, lo2, hi2) = _runtime_x86_cmpxchg16b(cbase, off16, 0, 0, 33, 44)
    testing.is_false(ok2)
    testing.equal(lo2, 11)
    testing.equal(hi2, 22)
    let (ok3, lo3, hi3) = _runtime_x86_cmpxchg16b(cbase, off16, 11, 22, 55, 66)
    testing.is_true(ok3)
    testing.equal(lo3, 11)
    testing.equal(hi3, 22)

    // AMX primitives must be safe on hosts without AMX tiles
    _runtime_x86_tile_loadconfig(base, off64)
    _runtime_x86_tile_storeconfig(base, off64)
    _runtime_x86_tile_zero(0)
    _runtime_x86_tile_zero(9)
    _runtime_x86_tile_loadd(0, base, off64, 64)
    _runtime_x86_tile_stored(0, base, off64, 64)
    _runtime_x86_tile_dpbf16ps(0, 1, 2)
    _runtime_x86_tile_dpfp16ps(0, 1, 2)
    _runtime_x86_tile_dpbssd(0, 1, 2)
    _runtime_x86_tile_dpbsud(0, 1, 2)
    _runtime_x86_tile_dpbusd(0, 1, 2)
    _runtime_x86_tile_dpbuud(0, 1, 2)
    _runtime_x86_tile_dpbf16ps(0, 0, 2)
    _runtime_x86_tile_release()

    _runtime_mem_free(base)
    _runtime_mem_free(cbase)
}
