// X standard library: Rust core::arch::loongarch32 capability layer (module loongarch32)
//
// LoongArch32 system/register intrinsics shared with loongarch64: CSR access,
// cache ops, barriers, timers, CRC helpers and float reciprocal estimates.
// The software architectural model (CSR/IO-CSR/FCSR registers, monotonic
// stable-counter timers, page-walk state, barrier counters) lives in loongv;
// these wrappers delegate to it after masking 32-bit results to their ILP32
// width.

module loongarch32

import arch
import loongv

function loongarch32_brk(code: integer = 0) -> unit { loongv.brk(code) }
function loongarch32_syscall(code: integer = 0) -> integer {
    loongv.syscall(code)
    return 0
}
function loongarch32_cacop(op: integer, addr: integer = 0) -> unit { loongv.cacop(addr, op, 0) }
function loongarch32_cpucfg(index: integer) -> integer { return loongv.cpucfg(index) & 4294967295 }
function loongarch32_csrrd(csr: integer) -> integer { return arch.ux(loongv.csrrd(csr), 32) }
function loongarch32_csrwr(val: integer, csr: integer) -> integer { return arch.ux(loongv.csrwr(arch.ux(val, 32), csr), 32) }
function loongarch32_csrxchg(val: integer, mask: integer, csr: integer) -> integer {
    return arch.ux(loongv.csrxchg(arch.ux(val, 32), arch.ux(mask, 32), csr), 32)
}
function loongarch32_dbar(hint: integer = 0) -> unit { loongv.dbar(hint) }
function loongarch32_ibar(hint: integer = 0) -> unit { loongv.ibar(hint) }
function loongarch32_frecipe_s(a: float) -> float { return loongv.frecipe_s(a) }
function loongarch32_frecipe_d(a: float) -> float { return loongv.frecipe_d(a) }
function loongarch32_frsqrte_s(a: float) -> float { return loongv.frsqrte_s(a) }
function loongarch32_frsqrte_d(a: float) -> float { return loongv.frsqrte_d(a) }
function loongarch32_iocsrrd_b(addr: integer) -> integer { return loongv.iocsrrd_b(addr) }
function loongarch32_iocsrrd_h(addr: integer) -> integer { return loongv.iocsrrd_h(addr) }
function loongarch32_iocsrrd_w(addr: integer) -> integer { return loongv.iocsrrd_w(addr) }
function loongarch32_iocsrwr_b(addr: integer, val: integer) -> unit { loongv.iocsrwr_b(val, addr) }
function loongarch32_iocsrwr_h(addr: integer, val: integer) -> unit { loongv.iocsrwr_h(val, addr) }
function loongarch32_iocsrwr_w(addr: integer, val: integer) -> unit { loongv.iocsrwr_w(val, addr) }
function loongarch32_movfcsr2gr(reg: integer) -> integer { return arch.ux(loongv.movfcsr2gr(reg), 32) }
function loongarch32_movgr2fcsr(reg: integer, val: integer) -> unit { loongv.movgr2fcsr(val, reg) }
function loongarch32_rdtimeh_w() -> integer {
    let (hi, id) = loongv.rdtimeh_w()
    return hi
}
function loongarch32_rdtimel_w() -> integer {
    let (lo, id) = loongv.rdtimel_w()
    return lo
}
