// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/runtime/maps/group.x
module maps

import internal.abi
import internal.goarch
import internal.runtime.sys
import unsafe

// Maximum load factor prior to growing.
// 7/8 is the same load factor used by Abseil, but Abseil defaults to
// 16 slots per group, so they get two empty slots vs our one empty
// slot. We may want to reevaluate if this is best for us.
const MAX_AVG_GROUP_LOAD_inner = 7

const CTRL_EMPTY: Ctrl = 0b10000000

const CTRL_DELETED: Ctrl = 0b11111110

const BITSET_LSB = 0x0101010101010101

const BITSET_MSB = 0x8080808080808080

const BITSET_L7_B = 0x7f7f7f7f7f7f7f7f

const BITSET_EMPTY = BITSET_LSB * (CTRL_EMPTY as uint64)

// Bitset represents a set of slots within a group.
// The underlying representation depends on GOARCH.
// On AMD64, bitset uses one bit per slot, where the bit is set if the slot is
// part of the set. All of the ctrlGroup.match* methods are replaced with
// intrinsics that return this packed representation.
// On other architectures, bitset uses one byte per slot, where each byte is
// either 0x80 if the slot is part of the set or 0x00 otherwise. This makes it
// convenient to calculate for an entire group at once using standard
// arithmetic instructions.
type Bitset = uint64

// Bitset.first returns the relative index of the first control byte in the group that
// is in the set.
// Preconditions: b is not 0 (empty).
function (b: Bitset).first() -> uintptr {
    return bitset_first(b)
}

//x:linkname bitset_first internal/runtime/maps.bitsetFirst
// Portable implementation of first.
// On AMD64, this is replaced with an intrisic that simply does
// TrailingZeros64. There is no need to shift as the bitset is packed.
function bitset_first(b: Bitset) -> uintptr {
    return (sys::trailing_zeros64(b as uint64) as uintptr) >> 3
}

// Bitset.remove_first clears the first set bit (that is, resets the least significant
// set bit to 0).
function (b: Bitset).remove_first() -> Bitset {
    return b & (b - 1)
}

// Bitset.remove_below clears all set bits below slot i (non-inclusive).
function (b: Bitset).remove_below(i: uintptr) -> Bitset {
    return bitset_remove_below(b, i)
}

//x:linkname bitset_remove_below internal/runtime/maps.bitsetRemoveBelow
// Portable implementation of removeBelow.
// On AMD64, this is replaced with an intrisic that clears the lower i bits.
function bitset_remove_below(b: Bitset, i: uintptr) -> Bitset {
    let mask = ((1 as uint64) << (8 * (i as uint64))) - 1
    return b & ~(mask as Bitset)
}

// Bitset.lowest_set returns true if the bit is set for the lowest index in the bitset.
// This is intended for use with shiftOutLowest to loop over all entries in the
// bitset regardless of whether they are set.
function (b: Bitset).lowest_set() -> boolean {
    return bitset_lowest_set(b)
}

//x:linkname bitset_lowest_set internal/runtime/maps.bitsetLowestSet
// Portable implementation of lowestSet.
// On AMD64, this is replaced with an intrisic that checks the lowest bit.
function bitset_lowest_set(b: Bitset) -> boolean {
    return b & (1 << 7) != 0
}

// Bitset.shift_out_lowest shifts the lowest entry out of the bitset. Afterwards, the
// lowest entry in the bitset corresponds to the next slot.
function (b: Bitset).shift_out_lowest() -> Bitset {
    return bitset_shift_out_lowest(b)
}

//x:linkname bitset_shift_out_lowest internal/runtime/maps.bitsetShiftOutLowest
// Portable implementation of shiftOutLowest.
// On AMD64, this is replaced with an intrisic that shifts a single bit.
function bitset_shift_out_lowest(b: Bitset) -> Bitset {
    return b >> 8
}

// Bitset.count returns the number of bits set in b.
function (b: Bitset).count() -> integer {
    return sys::ones_count64(b as uint64)
}

// Each slot in the hash table has a control byte which can have one of three
// states: empty, deleted, and full. They have the following bit patterns:
// empty: 1 0 0 0 0 0 0 0
// deleted: 1 1 1 1 1 1 1 0
// full: 0 h h h h h h h  // h represents the H2 hash bits
// TODO(prattmic): Consider inverting the top bit so that the zero value is empty.
type Ctrl = uint8

// CtrlGroup_inner is a fixed size array of abi.MapGroupSlots control bytes
// stored in a uint64.
type CtrlGroup_inner = uint64

// CtrlGroup.get returns the i-th control byte.
function (g: &CtrlGroup_inner).get(i: uintptr) -> Ctrl {
    if goarch::BIG_ENDIAN {
        return *(unsafe::add(g as unsafe::Pointer, 7 - i) as &Ctrl)
    }
    return *(unsafe::add(g as unsafe::Pointer, i) as &Ctrl)
}

// CtrlGroup.set sets the i-th control byte.
function (g: &CtrlGroup_inner).set(i: uintptr, c: Ctrl) {
    if goarch::BIG_ENDIAN {
        *(unsafe::add(g as unsafe::Pointer, 7 - i) as &Ctrl) = c
        return
    }
    *(unsafe::add(g as unsafe::Pointer, i) as &Ctrl) = c
}

// CtrlGroup.set_empty sets all the control bytes to empty.
function (mutable g: &CtrlGroup_inner).set_empty() {
    *g = BITSET_EMPTY as CtrlGroup_inner
}

// CtrlGroup.match_h2 returns the set of slots which are full and for which the 7-bit hash
// matches the given value. May return false positives.
function (g: CtrlGroup_inner).match_h2(h: uintptr) -> Bitset {
    return ctrl_group_match_h2(g, h)
}

//x:linkname ctrl_group_match_h2 internal/runtime/maps.ctrlGroupMatchH2
// Portable implementation of matchH2.
// Note: On AMD64, this is an intrinsic implemented with SIMD instructions. See
// note on bitset about the packed intrinsified return value.
function ctrl_group_match_h2(g: CtrlGroup_inner, h: uintptr) -> Bitset {
    let mutable v = (g as uint64) ^ (BITSET_LSB * (h as uint64))
    if goarch::IS_ARM64 == 1 {
        v = ~v
        return (((v & BITSET_L7_B) + BITSET_LSB) & (v & BITSET_MSB)) as Bitset
    }
    return ((v - BITSET_LSB) & ~v & BITSET_MSB) as Bitset
}

// CtrlGroup.match_empty returns the set of slots in the group that are empty.
function (g: CtrlGroup_inner).match_empty() -> Bitset {
    return ctrl_group_match_empty(g)
}

//x:linkname ctrl_group_match_empty internal/runtime/maps.ctrlGroupMatchEmpty
// Portable implementation of matchEmpty.
// Note: On AMD64, this is an intrinsic implemented with SIMD instructions. See
// note on bitset about the packed intrinsified return value.
function ctrl_group_match_empty(g: CtrlGroup_inner) -> Bitset {
    let v = g as uint64
    return (v & ~(v << 6) & BITSET_MSB) as Bitset
}

// CtrlGroup.match_empty_or_deleted returns the set of slots in the group that are empty or
// deleted.
function (g: CtrlGroup_inner).match_empty_or_deleted() -> Bitset {
    return ctrl_group_match_empty_or_deleted(g)
}

//x:linkname ctrl_group_match_empty_or_deleted internal/runtime/maps.ctrlGroupMatchEmptyOrDeleted
// Portable implementation of matchEmptyOrDeleted.
// Note: On AMD64, this is an intrinsic implemented with SIMD instructions. See
// note on bitset about the packed intrinsified return value.
function ctrl_group_match_empty_or_deleted(g: CtrlGroup_inner) -> Bitset {
    let v = g as uint64
    return (v & BITSET_MSB) as Bitset
}

// CtrlGroup.match_full returns the set of slots in the group that are full.
function (g: CtrlGroup_inner).match_full() -> Bitset {
    return ctrl_group_match_full(g)
}

// CtrlGroup.any_full reports whether any slots in the group are full.
function (g: CtrlGroup_inner).any_full() -> boolean {
    return ~g & BITSET_MSB != 0
}

//x:linkname ctrl_group_match_full internal/runtime/maps.ctrlGroupMatchFull
// Portable implementation of matchFull.
// Note: On AMD64, this is an intrinsic implemented with SIMD instructions. See
// note on bitset about the packed intrinsified return value.
function ctrl_group_match_full(g: CtrlGroup_inner) -> Bitset {
    let v = g as uint64
    return (~v & BITSET_MSB) as Bitset
}

// GroupReference is a wrapper type representing a single slot group stored at
// data.
// A group holds abi.MapGroupSlots slots (key/elem pairs) plus their
// control word.
struct GroupReference {
    data: unsafe::Pointer,
}

//x:linkname align_up internal/runtime/maps.alignUp
// align_up rounds n up to a multiple of a. a must be a power of 2.
function align_up(n: uintptr, a: uintptr) -> uintptr {
    return (n + a - 1) & ~(a - 1)
}

//x:linkname align_up_pow2_inner internal/runtime/maps.alignUpPow2
// align_up_pow2_inner rounds n up to the next power of 2.
// Returns true if round up causes overflow.
function align_up_pow2_inner(n: uint64) -> (uint64, boolean) {
    if n == 0 {
        return (0, false)
    }
    let v = (1 as uint64) << sys::len64(n - 1)
    if v == 0 {
        return (0, true)
    }
    return (v, false)
}

// GroupReference.ctrls returns the group control word.
function (g: &GroupReference).ctrls() -> &CtrlGroup_inner {
    return g.data as &CtrlGroup_inner
}

// GroupReference.key returns a pointer to the key at index i.
function (g: &GroupReference).key(typ: &abi::MapType, i: uintptr) -> unsafe::Pointer {
    let offset = typ.keys_off + i * typ.key_stride
    return ((g.data as uintptr) + offset) as unsafe::Pointer
}

// GroupReference.elem returns a pointer to the element at index i.
function (g: &GroupReference).elem(typ: &abi::MapType, i: uintptr) -> unsafe::Pointer {
    let offset = typ.elems_off + i * typ.elem_stride
    return ((g.data as uintptr) + offset) as unsafe::Pointer
}

// GroupsReference is a wrapper type describing an array of groups stored at
// data.
struct GroupsReference {
    data: unsafe::Pointer,
    length_mask: uint64,
}

//x:linkname new_groups internal/runtime/maps.newGroups
// new_groups allocates a new array of length groups.
// Length must be a power of two.
function new_groups(typ: &abi::MapType, length: uint64) -> GroupsReference {
    return GroupsReference { data: newarray(typ.group, length as integer), length_mask: length - 1 }
}

// GroupsReference.group returns the group at index i.
function (g: &GroupsReference).group(typ: &abi::MapType, i: uint64) -> GroupReference {
    let offset = (i as uintptr) * typ.group_size
    return GroupReference { data: ((g.data as uintptr) + offset) as unsafe::Pointer }
}

//x:linkname clone_group internal/runtime/maps.cloneGroup
function clone_group(mutable typ: &abi::MapType, mutable new_group: GroupReference, mutable old_group: GroupReference) {
    typedmemmove(typ.group, new_group.data, old_group.data)
    if typ.indirect_key() {
        {
            let mutable i = 0 as uintptr
            while i < abi::MAP_GROUP_SLOTS {
                let old_key = *(old_group.key(typ, i) as &unsafe::Pointer)
                if old_key == nil {
                    i += 1
                    continue
                }
                let new_key = newobject(typ.key)
                typedmemmove(typ.key, new_key, old_key)
                *(new_group.key(typ, i) as &unsafe::Pointer) = new_key
                i += 1
            }
        }
    }
    if typ.indirect_elem() {
        {
            let mutable i = 0 as uintptr
            while i < abi::MAP_GROUP_SLOTS {
                let old_elem = *(old_group.elem(typ, i) as &unsafe::Pointer)
                if old_elem == nil {
                    i += 1
                    continue
                }
                let new_elem = newobject(typ.elem)
                typedmemmove(typ.elem, new_elem, old_elem)
                *(new_group.elem(typ, i) as &unsafe::Pointer) = new_elem
                i += 1
            }
        }
    }
}
