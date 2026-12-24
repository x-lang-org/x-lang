// X standard library: checked pointer abstraction (module ptrx)
//
// X has no raw machine pointers, but Rust's ptr/NonNull APIs can be modelled
// over X's container memory model: a Ptr<T> is a (list, element index) pair
// where the list is shared by reference and mutations are visible through all
// aliases.  Null/dangling pointers are represented by a negative index and an
// empty list; every dereference is bounds-checked (runtime failure on invalid
// access).  NonNull<T> is the same pair with constructor checks for a
// non-null, in-range position.  Address arithmetic is expressed in element
// units; byte_* variants scale/interpret positions as byte offsets for
// alignment checks.

module ptrx

import errors

record Ptr<T> {
    items: [T],
    pos: integer,
}

record NonNull<T> {
    items: [T],
    pos: integer,
}

function ptrx_valid<T>(items: [T], pos: integer) -> boolean {
    return pos >= 0 and pos < items.length()
}

function ptrx_new<T>(items: [T], index: integer) -> Ptr<T> {
    return Ptr(items: items, pos: index)
}

function ptrx_null<T>() -> Ptr<T> {
    let empty: [T] = []
    return Ptr(items: empty, pos: -1)
}

function ptrx_dangling<T>() -> Ptr<T> {
    return ptrx_null()
}

function ptrx_from_addr<T>(address: integer) -> Ptr<T> {
    let empty: [T] = []
    return Ptr(items: empty, pos: address)
}

function ptrx_is_null<T>(ptr: Ptr<T>) -> boolean {
    return ptr.pos < 0 or ptr.items.length() == 0
}

function ptrx_addr<T>(ptr: Ptr<T>) -> integer {
    return ptr.pos
}

function ptrx_as_ref<T>(ptr: Ptr<T>) -> Option<T> {
    if not ptrx_valid(ptr.items, ptr.pos) then { return Option.none }
    return Option.some(value: ptr.items[ptr.pos])
}

function ptrx_read<T>(ptr: Ptr<T>) -> T {
    if not ptrx_valid(ptr.items, ptr.pos) then {
        _runtime_fail("ptrx: dereference of null or out-of-range pointer")
    }
    return ptr.items[ptr.pos]
}

function ptrx_write<T>(ptr: Ptr<T>, value: T) {
    if not ptrx_valid(ptr.items, ptr.pos) then {
        _runtime_fail("ptrx: write through null or out-of-range pointer")
    }
    let mutable items = ptr.items
    items[ptr.pos] = value
}

function ptrx_replace<T>(ptr: Ptr<T>, value: T) -> T {
    let old = ptrx_read(ptr)
    ptrx_write(ptr, value)
    return old
}

function ptrx_swap<T>(a: Ptr<T>, b: Ptr<T>) {
    let tmp = ptrx_read(a)
    ptrx_write(a, ptrx_read(b))
    ptrx_write(b, tmp)
}

function ptrx_offset<T>(ptr: Ptr<T>, count: integer) -> Ptr<T> {
    return Ptr(items: ptr.items, pos: ptr.pos + count)
}

function ptrx_add<T>(ptr: Ptr<T>, count: integer) -> Ptr<T> {
    return ptrx_offset(ptr, count)
}

function ptrx_sub<T>(ptr: Ptr<T>, count: integer) -> Ptr<T> {
    return ptrx_offset(ptr, 0 - count)
}

function ptrx_wrapping_add<T>(ptr: Ptr<T>, count: integer) -> Ptr<T> {
    return ptrx_offset(ptr, count)
}

function ptrx_wrapping_sub<T>(ptr: Ptr<T>, count: integer) -> Ptr<T> {
    return ptrx_offset(ptr, 0 - count)
}

function ptrx_byte_add<T>(ptr: Ptr<T>, count: integer) -> Ptr<T> {
    return ptrx_offset(ptr, count)
}

function ptrx_byte_sub<T>(ptr: Ptr<T>, count: integer) -> Ptr<T> {
    return ptrx_offset(ptr, 0 - count)
}

function ptrx_byte_offset<T>(ptr: Ptr<T>, count: integer) -> Ptr<T> {
    return ptrx_offset(ptr, count)
}

function ptrx_wrapping_byte_add<T>(ptr: Ptr<T>, count: integer) -> Ptr<T> {
    return ptrx_offset(ptr, count)
}

function ptrx_wrapping_byte_sub<T>(ptr: Ptr<T>, count: integer) -> Ptr<T> {
    return ptrx_offset(ptr, 0 - count)
}

function ptrx_wrapping_byte_offset<T>(ptr: Ptr<T>, count: integer) -> Ptr<T> {
    return ptrx_offset(ptr, count)
}

function ptrx_wrapping_offset<T>(ptr: Ptr<T>, count: integer) -> Ptr<T> {
    return ptrx_offset(ptr, count)
}

function ptrx_offset_from<T>(origin: Ptr<T>, ptr: Ptr<T>) -> integer {
    if origin.items != ptr.items then {
        _runtime_fail("ptrx: offset_from on pointers to different allocations")
    }
    return ptr.pos - origin.pos
}

function ptrx_offset_from_unsigned<T>(origin: Ptr<T>, ptr: Ptr<T>) -> integer {
    return ptrx_offset_from(origin, ptr)
}

function ptrx_byte_offset_from<T>(origin: Ptr<T>, ptr: Ptr<T>) -> integer {
    return ptrx_offset_from(origin, ptr)
}

function ptrx_byte_offset_from_unsigned<T>(origin: Ptr<T>, ptr: Ptr<T>) -> integer {
    return ptrx_offset_from(origin, ptr)
}

function ptrx_eq<T>(a: Ptr<T>, b: Ptr<T>) -> boolean {
    return a.items == b.items and a.pos == b.pos
}

function ptrx_guaranteed_eq<T>(a: Ptr<T>, b: Ptr<T>) -> boolean {
    return ptrx_eq(a, b)
}

function ptrx_guaranteed_ne<T>(a: Ptr<T>, b: Ptr<T>) -> boolean {
    return not ptrx_eq(a, b)
}

function ptrx_is_empty<T>(ptr: Ptr<T>) -> boolean {
    return ptrx_len(ptr) == 0
}

function ptrx_len<T>(ptr: Ptr<T>) -> integer {
    if ptr.pos < 0 then { return 0 }
    if ptr.pos > ptr.items.length() then { return 0 }
    return ptr.items.length() - ptr.pos
}

function ptrx_is_aligned<T>(ptr: Ptr<T>) -> boolean {
    return ptrx_is_aligned_to(ptr, 8)
}

function ptrx_is_aligned_to<T>(ptr: Ptr<T>, align: integer) -> boolean {
    if align <= 0 then { _runtime_fail("ptrx: alignment must be positive") }
    return (ptr.pos * 8) % align == 0
}

function ptrx_align_offset<T>(ptr: Ptr<T>, align: integer) -> integer {
    if align <= 0 then { _runtime_fail("ptrx: alignment must be positive") }
    let mutable rem = (ptr.pos * 8) % align
    if rem < 0 then { rem += align }
    if rem == 0 then { return 0 }
    return align - rem
}

function ptrx_cast<T>(ptr: Ptr<T>) -> Ptr<T> {
    return ptr
}

function ptrx_map_addr<T>(ptr: Ptr<T>, address: integer) -> Ptr<T> {
    return Ptr(items: ptr.items, pos: address)
}

function ptrx_with_addr<T>(ptr: Ptr<T>, address: integer) -> Ptr<T> {
    return ptrx_map_addr(ptr, address)
}

function ptrx_expose_provenance<T>(ptr: Ptr<T>) -> integer {
    return ptr.pos
}

function ptrx_with_exposed_provenance<T>(address: integer) -> Ptr<T> {
    return ptrx_from_addr(address)
}

function ptrx_without_provenance<T>(address: integer) -> Ptr<T> {
    return ptrx_from_addr(address)
}

function ptrx_as_ptr<T>(ptr: Ptr<T>) -> Ptr<T> {
    return ptr
}

function ptrx_as_mut_ptr<T>(ptr: Ptr<T>) -> Ptr<T> {
    return ptr
}

function ptrx_as_mut<T>(ptr: Ptr<T>) -> Ptr<T> {
    return ptr
}

function ptrx_as_ref_unchecked<T>(ptr: Ptr<T>) -> T {
    return ptrx_read(ptr)
}

function ptrx_as_mut_unchecked<T>(ptr: Ptr<T>) -> T {
    return ptrx_read(ptr)
}

function ptrx_get_unchecked<T>(ptr: Ptr<T>, index: integer) -> T {
    return ptrx_read(ptrx_offset(ptr, index))
}

function ptrx_get_unchecked_mut<T>(ptr: Ptr<T>, index: integer) -> T {
    return ptrx_read(ptrx_offset(ptr, index))
}

function ptrx_copy<T>(dest: Ptr<T>, src: Ptr<T>, count: integer) {
    if count <= 0 then { return }
    let mutable temp: [T] = []
    let mutable i = 0
    while i < count {
        temp.push(ptrx_read(ptrx_offset(src, i)))
        i = i + 1
    }
    i = 0
    while i < count {
        ptrx_write(ptrx_offset(dest, i), temp[i])
        i = i + 1
    }
}

function ptrx_copy_nonoverlapping<T>(dest: Ptr<T>, src: Ptr<T>, count: integer) {
    ptrx_copy(dest, src, count)
}

function ptrx_copy_from<T>(dest: Ptr<T>, src: Ptr<T>, count: integer) {
    ptrx_copy(dest, src, count)
}

function ptrx_copy_from_nonoverlapping<T>(dest: Ptr<T>, src: Ptr<T>, count: integer) {
    ptrx_copy(dest, src, count)
}

function ptrx_copy_to<T>(src: Ptr<T>, dest: Ptr<T>, count: integer) {
    ptrx_copy(dest, src, count)
}

function ptrx_copy_to_nonoverlapping<T>(src: Ptr<T>, dest: Ptr<T>, count: integer) {
    ptrx_copy(dest, src, count)
}

function ptrx_write_bytes<T>(ptr: Ptr<T>, value: T, count: integer) {
    let mutable i = 0
    while i < count {
        ptrx_write(ptrx_offset(ptr, i), value)
        i = i + 1
    }
}

// X values are garbage-collected and have no destructors, so dropping in
// place has no cleanup to run; it still validates the pointee like the other
// checked dereference operations in this module.
function ptrx_drop_in_place<T>(ptr: Ptr<T>) {
    if not ptrx_valid(ptr.items, ptr.pos) then {
        _runtime_fail("ptrx: drop_in_place on null or out-of-range pointer")
    }
}

function ptrx_split_at_mut<T>(ptr: Ptr<T>, mid: integer) -> (Ptr<T>, Ptr<T>) {
    if mid < 0 or ptr.pos + mid > ptr.items.length() then {
        _runtime_fail("ptrx: split_at_mut out of range")
    }
    return (Ptr(items: ptr.items, pos: ptr.pos), Ptr(items: ptr.items, pos: ptr.pos + mid))
}

function ptrx_split_at_mut_unchecked<T>(ptr: Ptr<T>, mid: integer) -> (Ptr<T>, Ptr<T>) {
    return (Ptr(items: ptr.items, pos: ptr.pos), Ptr(items: ptr.items, pos: ptr.pos + mid))
}

function ptrx_to_raw_parts<T>(ptr: Ptr<T>) -> (Ptr<T>, integer) {
    return (ptr, ptrx_len(ptr))
}

// ---- NonNull ----

function ptrx_nonnull_new<T>(items: [T], index: integer) -> Option<NonNull<T>> {
    if not ptrx_valid(items, index) then { return Option.none }
    return Option.some(value: NonNull(items: items, pos: index))
}

function ptrx_nonnull_new_unchecked<T>(items: [T], index: integer) -> NonNull<T> {
    return NonNull(items: items, pos: index)
}

function ptrx_nonnull_dangling<T>() -> NonNull<T> {
    let empty: [T] = []
    return NonNull(items: empty, pos: -1)
}

function ptrx_nonnull_from_ref<T>(items: [T], index: integer) -> NonNull<T> {
    if not ptrx_valid(items, index) then { _runtime_fail("ptrx: NonNull::from_ref invalid index") }
    return NonNull(items: items, pos: index)
}

function ptrx_nonnull_from_mut<T>(items: [T], index: integer) -> NonNull<T> {
    return ptrx_nonnull_from_ref(items, index)
}

function ptrx_nonnull_from_raw_parts<T>(items: [T], index: integer) -> NonNull<T> {
    return NonNull(items: items, pos: index)
}

function ptrx_nonnull_as_ptr<T>(ptr: NonNull<T>) -> Ptr<T> {
    return Ptr(items: ptr.items, pos: ptr.pos)
}

function ptrx_nonnull_as_mut_ptr<T>(ptr: NonNull<T>) -> Ptr<T> {
    return Ptr(items: ptr.items, pos: ptr.pos)
}

function ptrx_nonnull_as_non_null_ptr<T>(ptr: NonNull<T>) -> NonNull<T> {
    return ptr
}

function ptrx_nonnull_addr<T>(ptr: NonNull<T>) -> integer {
    return ptr.pos
}

function ptrx_nonnull_read<T>(ptr: NonNull<T>) -> T {
    return ptrx_read(Ptr(items: ptr.items, pos: ptr.pos))
}

function ptrx_nonnull_write<T>(ptr: NonNull<T>, value: T) {
    ptrx_write(Ptr(items: ptr.items, pos: ptr.pos), value)
}

function ptrx_nonnull_as_ref<T>(ptr: NonNull<T>) -> T {
    return ptrx_nonnull_read(ptr)
}

function ptrx_nonnull_as_mut<T>(ptr: NonNull<T>) -> T {
    return ptrx_nonnull_read(ptr)
}

function ptrx_nonnull_replace<T>(ptr: NonNull<T>, value: T) -> T {
    return ptrx_replace(Ptr(items: ptr.items, pos: ptr.pos), value)
}

function ptrx_nonnull_swap<T>(a: NonNull<T>, b: NonNull<T>) {
    ptrx_swap(Ptr(items: a.items, pos: a.pos), Ptr(items: b.items, pos: b.pos))
}

function ptrx_nonnull_offset<T>(ptr: NonNull<T>, count: integer) -> NonNull<T> {
    return NonNull(items: ptr.items, pos: ptr.pos + count)
}

function ptrx_nonnull_add<T>(ptr: NonNull<T>, count: integer) -> NonNull<T> {
    return ptrx_nonnull_offset(ptr, count)
}

function ptrx_nonnull_sub<T>(ptr: NonNull<T>, count: integer) -> NonNull<T> {
    return ptrx_nonnull_offset(ptr, 0 - count)
}

function ptrx_nonnull_wrapping_add<T>(ptr: NonNull<T>, count: integer) -> NonNull<T> {
    return ptrx_nonnull_offset(ptr, count)
}

function ptrx_nonnull_wrapping_sub<T>(ptr: NonNull<T>, count: integer) -> NonNull<T> {
    return ptrx_nonnull_offset(ptr, 0 - count)
}

function ptrx_nonnull_byte_add<T>(ptr: NonNull<T>, count: integer) -> NonNull<T> {
    return ptrx_nonnull_offset(ptr, count)
}

function ptrx_nonnull_byte_sub<T>(ptr: NonNull<T>, count: integer) -> NonNull<T> {
    return ptrx_nonnull_offset(ptr, 0 - count)
}

function ptrx_nonnull_byte_offset<T>(ptr: NonNull<T>, count: integer) -> NonNull<T> {
    return ptrx_nonnull_offset(ptr, count)
}

function ptrx_nonnull_wrapping_byte_add<T>(ptr: NonNull<T>, count: integer) -> NonNull<T> {
    return ptrx_nonnull_offset(ptr, count)
}

function ptrx_nonnull_wrapping_byte_sub<T>(ptr: NonNull<T>, count: integer) -> NonNull<T> {
    return ptrx_nonnull_offset(ptr, 0 - count)
}

function ptrx_nonnull_wrapping_byte_offset<T>(ptr: NonNull<T>, count: integer) -> NonNull<T> {
    return ptrx_nonnull_offset(ptr, count)
}

function ptrx_nonnull_wrapping_offset<T>(ptr: NonNull<T>, count: integer) -> NonNull<T> {
    return ptrx_nonnull_offset(ptr, count)
}

function ptrx_nonnull_offset_from<T>(origin: NonNull<T>, ptr: NonNull<T>) -> integer {
    return ptrx_offset_from(Ptr(items: origin.items, pos: origin.pos), Ptr(items: ptr.items, pos: ptr.pos))
}

function ptrx_nonnull_offset_from_unsigned<T>(origin: NonNull<T>, ptr: NonNull<T>) -> integer {
    return ptrx_nonnull_offset_from(origin, ptr)
}

function ptrx_nonnull_byte_offset_from<T>(origin: NonNull<T>, ptr: NonNull<T>) -> integer {
    return ptrx_nonnull_offset_from(origin, ptr)
}

function ptrx_nonnull_byte_offset_from_unsigned<T>(origin: NonNull<T>, ptr: NonNull<T>) -> integer {
    return ptrx_nonnull_offset_from(origin, ptr)
}

function ptrx_nonnull_cast<T>(ptr: NonNull<T>) -> NonNull<T> {
    return ptr
}

function ptrx_nonnull_map_addr<T>(ptr: NonNull<T>, address: integer) -> NonNull<T> {
    return NonNull(items: ptr.items, pos: address)
}

function ptrx_nonnull_with_addr<T>(ptr: NonNull<T>, address: integer) -> NonNull<T> {
    return ptrx_nonnull_map_addr(ptr, address)
}

function ptrx_nonnull_expose_provenance<T>(ptr: NonNull<T>) -> integer {
    return ptr.pos
}

function ptrx_nonnull_with_exposed_provenance<T>(address: integer) -> NonNull<T> {
    let empty: [T] = []
    return NonNull(items: empty, pos: address)
}

function ptrx_nonnull_without_provenance<T>(address: integer) -> NonNull<T> {
    return ptrx_nonnull_with_exposed_provenance(address)
}

function ptrx_nonnull_len<T>(ptr: NonNull<T>) -> integer {
    return ptrx_len(Ptr(items: ptr.items, pos: ptr.pos))
}

function ptrx_nonnull_is_empty<T>(ptr: NonNull<T>) -> boolean {
    return ptrx_nonnull_len(ptr) == 0
}

function ptrx_nonnull_is_aligned<T>(ptr: NonNull<T>) -> boolean {
    return ptrx_is_aligned(Ptr(items: ptr.items, pos: ptr.pos))
}

function ptrx_nonnull_is_aligned_to<T>(ptr: NonNull<T>, align: integer) -> boolean {
    return ptrx_is_aligned_to(Ptr(items: ptr.items, pos: ptr.pos), align)
}

function ptrx_nonnull_align_offset<T>(ptr: NonNull<T>, align: integer) -> integer {
    return ptrx_align_offset(Ptr(items: ptr.items, pos: ptr.pos), align)
}

function ptrx_nonnull_copy_from<T>(dest: NonNull<T>, src: NonNull<T>, count: integer) {
    ptrx_copy(Ptr(items: dest.items, pos: dest.pos), Ptr(items: src.items, pos: src.pos), count)
}

function ptrx_nonnull_copy_from_nonoverlapping<T>(dest: NonNull<T>, src: NonNull<T>, count: integer) {
    ptrx_copy(Ptr(items: dest.items, pos: dest.pos), Ptr(items: src.items, pos: src.pos), count)
}

function ptrx_nonnull_copy_to<T>(src: NonNull<T>, dest: NonNull<T>, count: integer) {
    ptrx_copy(Ptr(items: dest.items, pos: dest.pos), Ptr(items: src.items, pos: src.pos), count)
}

function ptrx_nonnull_copy_to_nonoverlapping<T>(src: NonNull<T>, dest: NonNull<T>, count: integer) {
    ptrx_copy(Ptr(items: dest.items, pos: dest.pos), Ptr(items: src.items, pos: src.pos), count)
}

function ptrx_nonnull_write_bytes<T>(ptr: NonNull<T>, value: T, count: integer) {
    ptrx_write_bytes(Ptr(items: ptr.items, pos: ptr.pos), value, count)
}

function ptrx_nonnull_get_unchecked_mut<T>(ptr: NonNull<T>) -> T {
    return ptrx_nonnull_read(ptr)
}

function ptrx_nonnull_drop_in_place<T>(ptr: NonNull<T>) {
    ptrx_drop_in_place(Ptr(items: ptr.items, pos: ptr.pos))
}

function ptrx_nonnull_slice_from_raw_parts<T>(ptr: NonNull<T>) -> Ptr<T> {
    return Ptr(items: ptr.items, pos: ptr.pos)
}
