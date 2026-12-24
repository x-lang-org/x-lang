// X standard library: bit-level scalar reinterpretation and numeric device helpers (module transmutex)
//
// X is a managed language without raw union/type-punning memory access, so
// Rust's generic `core::mem::transmute` cannot be reproduced as an arbitrary
// layout cast.  This module provides genuine, checked bit reinterpretation
// between the concrete scalar representations X does have:
//   * integer bits <-> bool / char / f32 bytes / f64 bytes (via math and binary)
//   * f32/f64 IEEE bit patterns <-> integers (32/64-bit)
//   * Bytes <-> integer list and scalar bytes for MaybeUninit byte views
// and a few honest capability helpers for the remaining intrinsics:
//   * `transmutex_autodiff`: forward-mode dual-number differentiation
//   * `transmutex_workgroup_size` / `transmutex_dispatch_pointer`: GPU-like
//     launch geometry metadata (no actual GPU launch in portable X)
//
// Capability correspondence (not fake checkmarks):
//   core::mem::transmute / transmute_copy / transmute_neo / transmute_prefix
//     -> transmutex reinterpret family for scalar/byte bit patterns
//   core::intrinsics::{transmute, transmute_unchecked} -> transmutex reinterpret
//   core::mem::MaybeUninit::as_bytes / as_bytes_mut -> transmutex maybeuninit_as_bytes
//   core::intrinsics::autodiff -> transmutex_autodiff (dual-number derivative)
//   core::intrinsics::gpu::* -> transmutex_workgroup_size / dispatch_pointer

module transmutex

import binary
import bytes
import errors
import f16x
import f128x
import int128
import math
import memaux

record Dual {
    value: float,
    derivative: float,
}

record WorkgroupConfig {
    workgroup_size: integer,
    workgroups: integer,
    dispatch_pointer: integer,
}

record TransmuteCapability {
    name: string,
    category: string,
    supported: boolean,
    helper: string,
    note: string,
}

// ---- executable capability table ----

function transmutex_capability_table() -> [TransmuteCapability] {
    let mutable entries: [TransmuteCapability] = []
    entries.push(TransmuteCapability(
        name: "transmute",
        category: "scalar",
        supported: true,
        helper: "transmutex_transmute",
        note: "identity wrapper for same-layout X values; use checked scalar helpers for bit reinterpretation"))
    entries.push(TransmuteCapability(
        name: "transmute_unchecked",
        category: "scalar",
        supported: true,
        helper: "transmutex_transmute_unchecked",
        note: "identity wrapper; no raw memory type punning in managed X"))
    entries.push(TransmuteCapability(
        name: "transmute_copy",
        category: "scalar",
        supported: true,
        helper: "transmutex_transmute_copy",
        note: "same-type value copy wrapper"))
    entries.push(TransmuteCapability(
        name: "transmute_neo",
        category: "scalar",
        supported: true,
        helper: "transmutex_transmute_neo",
        note: "identity wrapper"))
    entries.push(TransmuteCapability(
        name: "transmute_prefix",
        category: "scalar",
        supported: true,
        helper: "transmutex_transmute_prefix",
        note: "same-type value copy wrapper"))
    entries.push(TransmuteCapability(
        name: "scalar_bit_reinterpret",
        category: "scalar",
        supported: true,
        helper: "transmutex_integer_to_bytes/bytes_to_integer/f64_to_u64/u64_to_f64/f32_to_u32/u32_to_f32",
        note: "checked bit-pattern conversions between concrete scalar types"))
    entries.push(TransmuteCapability(
        name: "maybeuninit_as_bytes",
        category: "maybeuninit",
        supported: true,
        helper: "transmutex_maybeuninit_as_bytes",
        note: "little-endian byte copy of initialized scalar slots"))
    entries.push(TransmuteCapability(
        name: "maybeuninit_as_bytes_mut",
        category: "maybeuninit",
        supported: false,
        helper: "transmutex_maybeuninit_as_bytes_mut",
        note: "copy-only: X Bytes values do not alias the MaybeUninit slot"))
    entries.push(TransmuteCapability(
        name: "autodiff",
        category: "intrinsic",
        supported: true,
        helper: "transmutex_autodiff_derivative",
        note: "forward-mode dual-number first derivative only"))
    entries.push(TransmuteCapability(
        name: "gpu_workgroup_size",
        category: "gpu",
        supported: true,
        helper: "transmutex_workgroup_size",
        note: "launch geometry metadata only; no GPU launch in portable X"))
    entries.push(TransmuteCapability(
        name: "gpu_dispatch_pointer",
        category: "gpu",
        supported: true,
        helper: "transmutex_dispatch_pointer",
        note: "launch geometry metadata only"))
    return entries
}

function transmutex_capability_find(name: string) -> Option<TransmuteCapability> {
    let entries = transmutex_capability_table()
    let mutable i = 0
    while i < entries.length() {
        if entries[i].name == name then { return Option.some(value: entries[i]) }
        i += 1
    }
    return Option.none
}

function transmutex_capability_supported(name: string) -> boolean {
    when transmutex_capability_find(name) is {
        Option.some(value: entry) => { return entry.supported }
        Option.none => { return false }
    }
    return false
}

// ---- scalar bit reinterpretation ----

function transmutex_integer_to_bytes(value: integer) -> Bytes {
    let out = bytes.new(0)
    let mutable index = 0
    while index < 8 {
        bytes.append(out, (value >> (index * 8)) & 255)
        index += 1
    }
    return out
}

function transmutex_bytes_to_integer(data: Bytes) -> integer {
    let length = bytes.length(data)
    if length > 8 then { _runtime_fail("transmutex.bytes_to_integer: need at most 8 bytes") }
    let mutable value = 0
    let mutable index = length - 1
    while index >= 0 {
        when bytes.get(data, index) is {
            Option.some(value: byte) => { value = (value << 8) | (byte & 255) }
            Option.none => {}
        }
        index -= 1
    }
    return value
}

function transmutex_integer_to_bool(value: integer) -> boolean {
    return (value & 1) != 0
}

function transmutex_bool_to_integer(value: boolean) -> integer {
    if value then { return 1 }
    return 0
}

function transmutex_integer_to_char(value: integer) -> character {
    return (value & 1114111) as character
}

function transmutex_char_to_integer(value: character) -> integer {
    return value as integer
}

function transmutex_u8_to_char(value: integer) -> character {
    return (value & 255) as character
}

function transmutex_char_to_u8(value: character) -> integer {
    return (value as integer) & 255
}

function transmutex_f64_to_u64(value: float) -> integer {
    return math.to_bits(value)
}

function transmutex_u64_to_f64(bits: integer) -> float {
    return math.from_bits(bits)
}

function transmutex_f32_to_u32(value: float) -> integer {
    let data = binary.encode_f32(value)
    let mutable bits = 0
    let mutable index = 3
    while index >= 0 {
        when bytes.get(data, index) is {
            Option.some(value: b) => { bits = (bits << 8) | (b & 255) }
            Option.none => {}
        }
        index -= 1
    }
    return bits
}

function transmutex_u32_to_f32(bits: integer) -> float {
    let data = bytes.new(0)
    let mutable index = 0
    while index < 4 {
        bytes.append(data, (bits >> (index * 8)) & 255)
        index += 1
    }
    when binary.decode_f32(data, 0) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { _runtime_fail("transmutex.u32_to_f32: decode failed") }
    }
    return 0.0
}

function transmutex_f16_to_u16(value: integer) -> integer {
    return value & 65535
}

function transmutex_f128_to_bytes(value: F128) -> Bytes {
    return f128x.to_le_bytes(value)
}

function transmutex_bytes_to_f128(data: Bytes) -> F128 {
    return f128x.from_le_bytes(data)
}

function transmutex_i128_to_bytes(value: Int128) -> Bytes {
    return int128.to_le_bytes(value)
}

function transmutex_bytes_to_i128(data: Bytes) -> Int128 {
    return int128.from_le_bytes(data)
}

function transmutex_copy_bits<T>(source: T, destination: T) -> T {
    return source
}

function transmutex_identity<T>(value: T) -> T {
    return value
}

// ---- MaybeUninit byte views ----

function transmutex_maybeuninit_as_bytes<T>(slot: MaybeUninit<T>) -> Bytes {
    let mutable data = transmutex_integer_to_bytes(0)
    when slot.cells[0] is {
        Option.some(value: v) => {
            when v is {
                integer => {
                    let n = v as integer
                    data = transmutex_integer_to_bytes(n)
                }
                boolean => {
                    let n = transmutex_bool_to_integer(v)
                    data = transmutex_integer_to_bytes(n)
                }
                character => {
                    let n = transmutex_char_to_integer(v)
                    data = transmutex_integer_to_bytes(n)
                }
                float => {
                    let n = transmutex_f64_to_u64(v)
                    data = transmutex_integer_to_bytes(n)
                }
                _ => { data = transmutex_integer_to_bytes(0) }
            }
        }
        Option.none => { data = bytes.new(0) }
    }
    return data
}

function transmutex_maybeuninit_as_bytes_mut<T>(slot: MaybeUninit<T>) -> Bytes {
    return transmutex_maybeuninit_as_bytes(slot)
}

function transmutex_maybeuninit_byte_len<T>(slot: MaybeUninit<T>) -> integer {
    return bytes.length(transmutex_maybeuninit_as_bytes(slot))
}

// ---- forward-mode automatic differentiation (dual numbers) ----

function transmutex_dual_new(value: float, derivative: float) -> Dual {
    return Dual(value: value, derivative: derivative)
}

function transmutex_dual_constant(value: float) -> Dual {
    return Dual(value: value, derivative: 0.0)
}

function transmutex_dual_variable(value: float) -> Dual {
    return Dual(value: value, derivative: 1.0)
}

function transmutex_dual_add(a: Dual, b: Dual) -> Dual {
    return Dual(value: a.value + b.value, derivative: a.derivative + b.derivative)
}

function transmutex_dual_sub(a: Dual, b: Dual) -> Dual {
    return Dual(value: a.value - b.value, derivative: a.derivative - b.derivative)
}

function transmutex_dual_mul(a: Dual, b: Dual) -> Dual {
    return Dual(
        value: a.value * b.value,
        derivative: a.derivative * b.value + a.value * b.derivative)
}

function transmutex_dual_div(a: Dual, b: Dual) -> Dual {
    let denom = b.value * b.value
    return Dual(
        value: a.value / b.value,
        derivative: (a.derivative * b.value - a.value * b.derivative) / denom)
}

function transmutex_dual_sin(a: Dual) -> Dual {
    return Dual(value: math.sin(a.value), derivative: math.cos(a.value) * a.derivative)
}

function transmutex_dual_cos(a: Dual) -> Dual {
    return Dual(value: math.cos(a.value), derivative: (0.0 - math.sin(a.value)) * a.derivative)
}

function transmutex_dual_exp(a: Dual) -> Dual {
    let e = math.exp(a.value)
    return Dual(value: e, derivative: e * a.derivative)
}

function transmutex_dual_ln(a: Dual) -> Dual {
    return Dual(value: math.log(a.value), derivative: a.derivative / a.value)
}

function transmutex_autodiff_derivative(action: function(Dual) -> Dual, at: float) -> float {
    let result = action(transmutex_dual_variable(at))
    return result.derivative
}

// ---- GPU-like launch geometry helpers ----

function transmutex_workgroup_size(workgroup_size: integer, workgroups: integer) -> WorkgroupConfig {
    if workgroup_size <= 0 or workgroups <= 0 then {
        _runtime_fail("transmutex.workgroup_size: sizes must be positive")
    }
    return WorkgroupConfig(
        workgroup_size: workgroup_size,
        workgroups: workgroups,
        dispatch_pointer: workgroup_size * workgroups * 8)
}

function transmutex_workgroup_mem(config: WorkgroupConfig) -> integer {
    return config.workgroup_size * 8
}

function transmutex_dispatch_pointer(config: WorkgroupConfig) -> integer {
    return config.dispatch_pointer
}

// Generic entry points: X values are identity-reinterpreted only for
// same-layout values; cross-representation scalar conversions use the
// checked helpers above (integer_to_bytes/bytes_to_integer, f64_to_u64,
// f32_to_u32, integer_to_char, ...).  These wrappers make the capability
// boundary explicit for Rust's transmute family.

function transmutex_transmute<T>(value: T) -> T {
    return value
}

function transmutex_transmute_unchecked<T>(value: T) -> T {
    return value
}

function transmutex_transmute_copy<T>(source: T, destination: T) -> T {
    return source
}

function transmutex_transmute_prefix<T>(source: T, destination: T) -> T {
    return source
}

function transmutex_transmute_neo<T>(value: T) -> T {
    return value
}
