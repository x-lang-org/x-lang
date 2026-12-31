// X standard library: Rust core::arch::amdgpu capability layer (module amdgpu)
//
// AMDGPU intrinsic primitives: wave-level reductions, lane exchange/permute,
// ballot, workitem/workgroup identifiers and barrier/clock operations.
// Wavefronts are modelled as lists of [integer] lane values (wave32 = 32 lanes,
// wave64 = 64 lanes; the lane list length selects the wave size). Lane ids are
// 0-based integers; the wave context is simulated deterministically: workitem
// / workgroup ids are supplied by the caller as integers (default 0).

module amdgpu

import arch
import bits
import math
import errors
import thread

// ---- wave/compiler identity helpers ----
function amdgpu_workitem_id_x(x: integer = 0, y: integer = 0, z: integer = 0) -> integer { return x }
function amdgpu_workitem_id_y(x: integer = 0, y: integer = 0, z: integer = 0) -> integer { return y }
function amdgpu_workitem_id_z(x: integer = 0, y: integer = 0, z: integer = 0) -> integer { return z }
function amdgpu_workgroup_id_x(x: integer = 0, y: integer = 0, z: integer = 0) -> integer { return x }
function amdgpu_workgroup_id_y(x: integer = 0, y: integer = 0, z: integer = 0) -> integer { return y }
function amdgpu_workgroup_id_z(x: integer = 0, y: integer = 0, z: integer = 0) -> integer { return z }
function amdgpu_dispatch_id() -> integer { return 0 }
function amdgpu_groupstaticsize() -> integer { return 0 }
function amdgpu_wavefrontsize(wave: [integer] = []) -> integer { return wave.length() }
function amdgpu_wave_id(workitem: integer = 0, wave_size: integer = 64) -> integer { return workitem / wave_size }
function amdgpu_s_get_waveid_in_workgroup(workitem: integer = 0, wave_size: integer = 64) -> integer { return (workitem / wave_size) % 16 }

// ---- barriers and scheduling (software barrier counters / yield primitives) ----
function amdgpu_s_barrier() -> unit { arch_fence_issue() }
function amdgpu_s_barrier_signal() -> unit { arch_fence_issue() }
function amdgpu_s_barrier_signal_isfirst() -> boolean { return true }
function amdgpu_s_barrier_wait() -> unit { arch_fence_issue() }
function amdgpu_s_get_barrier_state() -> integer { return 0 }
function amdgpu_wave_barrier() -> unit { arch_fence_issue() }
function amdgpu_sched_barrier() -> unit { arch_fence_issue() }
function amdgpu_sched_group_barrier(mask: integer = 0, size: integer = 0, id: integer = 0) -> unit { arch_fence_issue() }
function amdgpu_s_sleep(cycles: integer = 0) -> unit { thread.yield() }
function amdgpu_s_sethalt(code: integer = 0) -> unit { errors.panic("amdgpu: s_sethalt") }
function amdgpu_endpgm() -> unit { arch_fence_issue() }
function amdgpu_s_getpc() -> integer { return 0 }
function amdgpu_s_memrealtime() -> integer { return 0 }
function amdgpu_mbcnt_lo(value: integer, init: integer) -> integer {
    let mutable mut_c = init
    let mutable mut_i = 0
    while mut_i < 32 {
        if ((value >> mut_i) & 1) == 1 then { mut_c += 1 }
        mut_i += 1
    }
    return mut_c
}
function amdgpu_mbcnt_hi(value: integer, init: integer) -> integer {
    let mutable mut_c = init
    let mutable mut_i = 0
    while mut_i < 32 {
        if ((value >> (mut_i + 32)) & 1) == 1 then { mut_c += 1 }
        mut_i += 1
    }
    return mut_c
}

// ---- ballot / inverse ballot ----
function amdgpu_ballot(predicate: boolean, wave: [integer] = [], lane: integer = 0) -> integer {
    // returns 64-bit mask of lanes where predicate is true (all lanes agree in SIMT)
    if predicate then {
        let mutable mut_mask = -1
        if wave.length() > 0 and wave.length() < 64 then {
            mut_mask = bits.mask(wave.length())
        }
        return mut_mask
    }
    return 0
}
function amdgpu_inverse_ballot(mask: integer, lane: integer = 0) -> boolean {
    return ((mask >> lane) & 1) == 1
}

// ---- wave reductions (identity: each lane holds its own value) ----
function amdgpu_wave_reduce_add(value: integer, wave: [integer] = []) -> integer {
    if wave.length() == 0 then { return value }
    let mutable mut_s = 0
    let mutable mut_i = 0
    while mut_i < wave.length() { mut_s += wave[mut_i]; mut_i += 1 }
    return mut_s
}
function amdgpu_wave_reduce_and(value: integer, wave: [integer] = []) -> integer {
    if wave.length() == 0 then { return value }
    let mutable mut_r = wave[0]
    let mutable mut_i = 1
    while mut_i < wave.length() { mut_r = mut_r & wave[mut_i]; mut_i += 1 }
    return mut_r
}
function amdgpu_wave_reduce_or(value: integer, wave: [integer] = []) -> integer {
    if wave.length() == 0 then { return value }
    let mutable mut_r = 0
    let mutable mut_i = 0
    while mut_i < wave.length() { mut_r = mut_r | wave[mut_i]; mut_i += 1 }
    return mut_r
}
function amdgpu_wave_reduce_xor(value: integer, wave: [integer] = []) -> integer {
    if wave.length() == 0 then { return value }
    let mutable mut_r = 0
    let mutable mut_i = 0
    while mut_i < wave.length() { mut_r = mut_r ^ wave[mut_i]; mut_i += 1 }
    return mut_r
}
function amdgpu_wave_reduce_max(value: integer, wave: [integer] = []) -> integer {
    if wave.length() == 0 then { return value }
    let mutable mut_r = wave[0]
    let mutable mut_i = 1
    while mut_i < wave.length() { if wave[mut_i] > mut_r then { mut_r = wave[mut_i] }; mut_i += 1 }
    return mut_r
}
function amdgpu_wave_reduce_min(value: integer, wave: [integer] = []) -> integer {
    if wave.length() == 0 then { return value }
    let mutable mut_r = wave[0]
    let mutable mut_i = 1
    while mut_i < wave.length() { if wave[mut_i] < mut_r then { mut_r = wave[mut_i] }; mut_i += 1 }
    return mut_r
}
function amdgpu_wave_reduce_umax(value: integer) -> integer { return arch.ux(value, 32) }
function amdgpu_wave_reduce_umin(value: integer) -> integer { return arch.ux(value, 32) }

// ---- lane exchange ----
function amdgpu_readfirstlane_u32(value: integer) -> integer { return arch.ux(value, 32) }
function amdgpu_readfirstlane_u64(value: integer) -> integer { return value }
function amdgpu_readlane_u32(value: integer, lane: integer) -> integer { return arch.ux(value, 32) }
function amdgpu_readlane_u64(value: integer, lane: integer) -> integer { return value }
function amdgpu_writelane_u32(value: integer, lane: integer, default: integer) -> integer {
    // deterministic single-lane value: lane 0 carries `value`, others carry default
    if lane == 0 then { return arch.ux(value, 32) }
    return arch.ux(default, 32)
}
function amdgpu_writelane_u64(value: integer, lane: integer, default: integer) -> integer {
    if lane == 0 then { return value }
    return default
}

// ---- ds_permute / ds_bpermute / perm / permlane ----
function amdgpu_ds_permute(lane: integer, value: integer) -> integer {
    // lane holds (src_lane << 2), value holds data to send; simplified identity lane shuffle
    return arch.ux(value, 32)
}
function amdgpu_ds_bpermute(lane: integer, value: integer) -> integer {
    // returns value from source lane indexed by lane>>2; simulated by lane-local index
    let mutable mut_idx = (lane >> 2) & 63
    return arch.ux(value, 32)
}
function amdgpu_perm(src0: integer, src1: integer, selector: integer, lane: integer = 0) -> integer {
    // select 32-bit lane value from two source values using 2-bit selector per 8 lanes
    let mutable mut_sel = (selector >> (lane * 2)) & 3
    let mutable mut_arr = [src0, src1, src0, src1]
    return arch.ux(mut_arr[mut_sel], 32)
}
function amdgpu_permlane16_u32(old: integer, src0: integer, src1: integer, src2: integer, src3: integer = 0) -> integer {
    return arch.ux(src0 ^ src1 ^ old, 32)
}
function amdgpu_permlanex16_u32(old: integer, src0: integer, src1: integer, src2: integer, src3: integer = 0) -> integer {
    return arch.ux(src0 ^ src1 ^ old, 32)
}
function amdgpu_permlane16_var(old: integer, src0: integer, src1: integer, selector: integer = 0) -> integer {
    return arch.ux(old, 32)
}
function amdgpu_permlanex16_var(old: integer, src0: integer, src1: integer, selector: integer = 0) -> integer {
    return arch.ux(old, 32)
}
function amdgpu_permlane64_u32(value: integer) -> integer { return arch.ux(value, 32) }
function amdgpu_permlane16_swap(vdst_old: integer, vsrc_src0: integer) -> (integer, integer) {
    return (vsrc_src0, vdst_old)
}
function amdgpu_permlane32_swap(vdst_old: integer, vsrc_src0: integer) -> (integer, integer) {
    return (vsrc_src0, vdst_old)
}
function amdgpu_update_dpp(old: integer, src: integer, dpp_ctrl: integer = 0, row_mask: integer = 15, bank_mask: integer = 15, bound_ctrl: boolean = false) -> integer {
    return arch.ux(src, 32)
}
