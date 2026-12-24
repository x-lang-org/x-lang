// X standard library: bitset operations matching std.bit_set semantics (module zbitset)

module zbitset

import collections

function zbitset_init_full(length: integer) -> BitSet {
    let mutable mut_flags: [boolean] = []
    let mutable i = 0
    while i < length { mut_flags.push(true); i = i + 1 }
    return BitSet(flags: mut_flags)
}
function zbitset_init_empty(length: integer) -> BitSet {
    let mutable mut_flags: [boolean] = []
    let mutable i = 0
    while i < length { mut_flags.push(false); i = i + 1 }
    return BitSet(flags: mut_flags)
}
function zbitset_capacity(bits: BitSet) -> integer { return bits.flags.length() }
function zbitset_resize(bits: BitSet, length: integer) -> BitSet {
    let mutable mut_flags = bits.flags
    while mut_flags.length() > length { mut_flags.pop() }
    while mut_flags.length() < length { mut_flags.push(false) }
    return BitSet(flags: mut_flags)
}
function zbitset_set_all(bits: BitSet) -> BitSet {
    let mutable mut_flags: [boolean] = []
    let mutable i = 0
    while i < bits.flags.length() { mut_flags.push(true); i = i + 1 }
    return BitSet(flags: mut_flags)
}
function zbitset_unset_all(bits: BitSet) -> BitSet {
    return zbitset_init_empty(bits.flags.length())
}
function zbitset_toggle_all(bits: BitSet) -> BitSet {
    let mutable mut_flags: [boolean] = []
    let mutable i = 0
    while i < bits.flags.length() { mut_flags.push(not bits.flags[i]); i = i + 1 }
    return BitSet(flags: mut_flags)
}
function zbitset_toggle_first_set(bits: BitSet) -> BitSet {
    let mutable mut_bits = collections.bit_set_clone(bits)
    let mutable i = 0
    while i < mut_bits.flags.length() {
        if mut_bits.flags[i] then {
            collections.bit_set_clear(mut_bits, i)
            return mut_bits
        }
        i = i + 1
    }
    return mut_bits
}
function zbitset_toggle_set(bits: BitSet, index: integer) -> BitSet {
    let mutable mut_bits = collections.bit_set_clone(bits)
    if index >= 0 and index < mut_bits.flags.length() then {
        collections.bit_set_toggle(mut_bits, index)
    }
    return mut_bits
}
function zbitset_set_range_value(bits: BitSet, start: integer, len: integer, value: boolean) -> BitSet {
    let mutable mut_bits = collections.bit_set_clone(bits)
    let mutable i = start
    while i < start + len and i < mut_bits.flags.length() {
        if i >= 0 then {
            if value then { collections.bit_set_set(mut_bits, i) }
            else { collections.bit_set_clear(mut_bits, i) }
        }
        i = i + 1
    }
    return mut_bits
}
function zbitset_complement(bits: BitSet) -> BitSet {
    return zbitset_toggle_all(bits)
}
function zbitset_subset_of(a: BitSet, b: BitSet) -> boolean {
    return collections.bit_set_subset_of(a, b)
}
function zbitset_superset_of(a: BitSet, b: BitSet) -> boolean {
    return collections.bit_set_superset_of(a, b)
}
function zbitset_deinit(bits: BitSet) -> BitSet {
    return zbitset_init_empty(bits.flags.length())
}
