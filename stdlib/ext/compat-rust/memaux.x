// X standard library: memory initialization and alignment helpers (module memaux)
//
// Software counterparts for core::mem helpers: Alignment arithmetic,
// MaybeUninit (explicit initialized/uninitialized tracking in a shared cell),
// ManuallyDrop and MaybeDangling wrappers, plus swap/take/replace/forget/drop.
// Values in X are garbage-collected; drop/needs_drop are therefore no-ops
// except where the wrapper itself clears tracked state.

module memaux

import errors

record MemAlignment {
    value: integer,
}

record MaybeUninit<T> {
    cells: [Option<T>],
}

record ManuallyDrop<T> {
    cells: [T],
}

record MaybeDangling<T> {
    cells: [T],
}

function memaux_alignment_min() -> MemAlignment {
    return MemAlignment(value: 1)
}

function memaux_is_valid_alignment(alignment: integer) -> boolean {
    if alignment <= 0 then { return false }
    return (alignment & (alignment - 1)) == 0
}

function memaux_alignment_new(alignment: integer) -> Option<MemAlignment> {
    if not memaux_is_valid_alignment(alignment) then {
        return Option.none
    }
    return Option.some(value: MemAlignment(value: alignment))
}

function memaux_alignment_new_unchecked(alignment: integer) -> MemAlignment {
    if not memaux_is_valid_alignment(alignment) then {
        errors.panic("memaux: alignment must be a nonzero power of two")
    }
    return MemAlignment(value: alignment)
}

function memaux_alignment_as_usize(alignment: MemAlignment) -> integer {
    return alignment.value
}

function memaux_alignment_as_nonzero(alignment: MemAlignment) -> Option<integer> {
    if alignment.value <= 0 then { return Option.none }
    return Option.some(value: alignment.value)
}

function memaux_alignment_as_nonzero_usize(alignment: MemAlignment) -> integer {
    return alignment.value
}

function memaux_alignment_log2(alignment: MemAlignment) -> integer {
    let mutable n = alignment.value
    let mutable count = 0
    while n > 1 {
        n = n / 2
        count += 1
    }
    return count
}

function memaux_alignment_mask(alignment: MemAlignment) -> integer {
    return alignment.value - 1
}

function memaux_alignment_of<T>() -> MemAlignment {
    return MemAlignment(value: 1)
}

function memaux_alignment_of_val<T>(value: T) -> MemAlignment {
    return MemAlignment(value: 1)
}

// ---- MaybeUninit ----

function memaux_maybeuninit_new<T>(value: T) -> MaybeUninit<T> {
    let mutable cell: [Option<T>] = [Option.some(value: value)]
    return MaybeUninit(cells: cell)
}

function memaux_maybeuninit_uninit<T>() -> MaybeUninit<T> {
    let mutable cell: [Option<T>] = [Option.none]
    return MaybeUninit(cells: cell)
}

function memaux_maybeuninit_zeroed<T>() -> MaybeUninit<T> {
    let mutable cell: [Option<T>] = [Option.none]
    return MaybeUninit(cells: cell)
}

function memaux_maybeuninit_write<T>(slot: MaybeUninit<T>, value: T) {
    let mutable c = slot.cells
    c[0] = Option.some(value: value)
}

function memaux_maybeuninit_assume_init<T>(slot: MaybeUninit<T>) -> T {
    when slot.cells[0] is {
        Option.some(value: v) => { return v }
        Option.none => { errors.panic("memaux: assume_init on uninitialized MaybeUninit") }
    }
}

function memaux_maybeuninit_assume_init_ref<T>(slot: MaybeUninit<T>) -> T {
    return memaux_maybeuninit_assume_init(slot)
}

function memaux_maybeuninit_assume_init_mut<T>(slot: MaybeUninit<T>) -> T {
    return memaux_maybeuninit_assume_init(slot)
}

function memaux_maybeuninit_assume_init_read<T>(slot: MaybeUninit<T>) -> T {
    let mutable c = slot.cells
    let old = c[0]
    c[0] = Option.none
    when old is {
        Option.some(value: v) => { return v }
        Option.none => { errors.panic("memaux: assume_init_read on uninitialized MaybeUninit") }
    }
}

function memaux_maybeuninit_assume_init_drop<T>(slot: MaybeUninit<T>) {
    let mutable c = slot.cells
    c[0] = Option.none
}

// ---- ManuallyDrop ----

function memaux_manuallydrop_new<T>(value: T) -> ManuallyDrop<T> {
    let mutable cell: [T] = [value]
    return ManuallyDrop(cells: cell)
}

function memaux_manuallydrop_into_inner<T>(slot: ManuallyDrop<T>) -> T {
    return slot.cells[0]
}

function memaux_manuallydrop_take<T>(slot: ManuallyDrop<T>) -> T {
    return slot.cells[0]
}

function memaux_manuallydrop_drop<T>(slot: ManuallyDrop<T>) {
    // X values are GC-managed; explicitly dropping only validates the wrapper.
    let ignored = slot.cells.length()
}

// ---- MaybeDangling ----

function memaux_maybedangling_new<T>(value: T) -> MaybeDangling<T> {
    let mutable cell: [T] = [value]
    return MaybeDangling(cells: cell)
}

function memaux_maybedangling_into_inner<T>(slot: MaybeDangling<T>) -> T {
    return slot.cells[0]
}

function memaux_maybedangling_as_ref<T>(slot: MaybeDangling<T>) -> T {
    return slot.cells[0]
}

function memaux_maybedangling_as_mut<T>(slot: MaybeDangling<T>) -> T {
    return slot.cells[0]
}

// ---- free helpers ----

function memaux_swap<T>(a: [T], b: [T]) {
    let mutable aa = a
    let mutable bb = b
    if aa.length() > 0 and bb.length() > 0 then {
        let tmp = aa[0]
        aa[0] = bb[0]
        bb[0] = tmp
    }
}

function memaux_take<T>(slot: [Option<T>]) -> Option<T> {
    let mutable s = slot
    let old = s[0]
    s[0] = Option.none
    return old
}

function memaux_replace<T>(slot: [T], value: T) -> T {
    let mutable s = slot
    if s.length() == 0 then {
        errors.panic("memaux: replace on empty slot")
    }
    let old = s[0]
    s[0] = value
    return old
}

function memaux_needs_drop<T>() -> boolean {
    return false
}

function memaux_forget<T>(value: T) {
    let ignored = value
}

function memaux_drop<T>(value: T) {
    let ignored = value
}
