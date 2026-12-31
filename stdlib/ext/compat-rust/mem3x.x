// X standard library: remaining core::mem helpers (module mem3x)
//
// Alignment/size queries report X's uniform value word size (8 bytes) and
// alignment 8 because X values for integers/floats/handles are represented by
// 64-bit slots and heap objects are GC-managed.  Assume flags, DropGuard,
// MaybeUninit array/transpose operations are implemented explicitly.
// Generic reflection limits: X erases generic type arguments at runtime, and
// the existing reflection helpers (`intr3x.type_name_of_val`,
// `typeinfox.type_of`, `miscx.any_type_id`) only return caller-constructed
// "x-value"/descriptor records; none can inspect T.  Dynamic `is` tests can
// still distinguish the concrete built-in choices Option and Result, which
// `discriminant_value` handles using X's source variant order (Some/Ok = 0,
// None/Error = 1).  Other choices fall back to discriminant 0, and
// `variant_count` remains 0 because there is no runtime total-variant query;
// callers needing a particular discriminant can pass it explicitly via
// `mem3x_discriminant_new`.

module mem3x

import errors
import memaux
import ptrx

interface TransmuteFrom {
    function transmute(self) -> Self,
}

record Assume {
    flags: integer,
}

record DropGuard<T> {
    cells: [T],
    dismissed: [boolean],
}

record Discriminant {
    value: integer,
}

record DynMetadata {
    size_bytes: integer,
    align_bytes: integer,
}

function mem3x_size_of<T>() -> integer { return 8 }
function mem3x_size_of_val<T>(value: T) -> integer {
    if value is boolean then { return 1 }
    if value is character then { return 4 }
    return 8
}
function mem3x_size_of_val_raw<T>(value: T) -> integer { return mem3x_size_of_val(value) }
function mem3x_align_of<T>() -> integer { return 8 }
function mem3x_align_of_val<T>(value: T) -> integer {
    if value is boolean then { return 1 }
    if value is character then { return 4 }
    return 8
}
function mem3x_align_of_val_raw<T>(value: T) -> integer { return mem3x_align_of_val(value) }
function mem3x_min_align_of<T>() -> integer { return 1 }
function mem3x_min_align_of_val<T>(value: T) -> integer {
    if value is boolean then { return 1 }
    if value is character then { return 4 }
    return 8
}

function mem3x_forget_unsized<T>(value: T) {
    // X values are GC-managed and have no destructors to suppress; forward to
    // the shared forget contract so both core::mem entry points agree.
    memaux.forget(value)
}

function mem3x_conjure_zst<T>() -> MaybeUninit<T> {
    return memaux.maybeuninit_uninit()
}

// X has no runtime total-variant query for an erased generic type parameter.
function mem3x_variant_count<T>() -> integer { return 0 }

function mem3x_maybeuninit_array_assume_init<T>(slots: [MaybeUninit<T>]) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < slots.length() {
        out.push(memaux.maybeuninit_assume_init_read(slots[i]))
        i += 1
    }
    return out
}

function mem3x_maybeuninit_transpose<T>(slot: MaybeUninit<Option<T>>) -> Option<MaybeUninit<T>> {
    let inner = memaux.maybeuninit_assume_init(slot)
    when inner is {
        Option.some(value: v) => { return Option.some(value: memaux.maybeuninit_new(v)) }
        Option.none => { return Option.none }
    }
}

function mem3x_assume_nothing() -> Assume { return Assume(flags: 0) }
function mem3x_assume_alignment() -> Assume { return Assume(flags: 1) }
function mem3x_assume_lifetimes() -> Assume { return Assume(flags: 2) }
function mem3x_assume_safety() -> Assume { return Assume(flags: 4) }
function mem3x_assume_validity() -> Assume { return Assume(flags: 8) }

function mem3x_assume_and(first: Assume, second: Assume) -> Assume {
    return Assume(flags: first.flags | second.flags)
}

function mem3x_assume_but_not(first: Assume, second: Assume) -> Assume {
    return Assume(flags: first.flags & (0 - 1 - second.flags))
}

function mem3x_dropguard_new<T>(value: T) -> DropGuard<T> {
    let mutable cells: [T] = [value]
    let mutable dismissed: [boolean] = [false]
    return DropGuard(cells: cells, dismissed: dismissed)
}

function mem3x_dropguard_dismiss<T>(guard: DropGuard<T>) {
    let mutable d = guard.dismissed
    d[0] = true
}

function mem3x_discriminant_new(value: integer) -> Discriminant {
    return Discriminant(value: value)
}

// Dynamic `is`/`when` tests expose the concrete variant for the core Option
// and Result choices; their discriminant values follow X declaration order
// (Option.some/Result.ok = 0, Option.none/Result.error = 1).  Arbitrary user
// choices cannot be matched without knowing their type at compile time, so
// they retain the explicit 0 fallback; use mem3x_discriminant_new to supply a
// discriminant for those types.
function mem3x_discriminant_value<T>(value: T) -> Discriminant {
    if value is Option then {
        when value is {
            Option.some(value: _) => { return Discriminant(value: 0) }
            Option.none => { return Discriminant(value: 1) }
        }
    }
    if value is Result then {
        when value is {
            Result.ok(value: _) => { return Discriminant(value: 0) }
            Result.error(problem: _) => { return Discriminant(value: 1) }
        }
    }
    return Discriminant(value: 0)
}

function mem3x_dynmetadata_new(size_bytes: integer, align_bytes: integer) -> DynMetadata {
    return DynMetadata(size_bytes: size_bytes, align_bytes: align_bytes)
}

function mem3x_dynmetadata_size_of(meta: DynMetadata) -> integer { return meta.size_bytes }
function mem3x_dynmetadata_align_of(meta: DynMetadata) -> integer { return meta.align_bytes }

function mem3x_dynmetadata_layout(meta: DynMetadata) -> (integer, integer) {
    return (meta.size_bytes, meta.align_bytes)
}
