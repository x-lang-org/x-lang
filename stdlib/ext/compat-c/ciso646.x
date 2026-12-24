// X standard library: C <iso646.h> alternative operator spellings (module
// ciso646)
//
// C's <iso646.h> defines macros for bitwise/comparison operator spellings.
// In X, `and`, `or` and `not` are reserved words (mapped by the base table),
// while bitwise operations use the `& | ^ ~` operators directly.  This module
// provides named functions for the remaining spellings:
//   bitand   -> ciso646.bitand        (a & b)
//   bitor    -> ciso646.bitor         (a | b)
//   xor      -> ciso646.bitxor        (a ^ b)
//   compl    -> ciso646.compl         (~a)
//   not_eq   -> ciso646.not_eq        (a != b)
//   and_eq   -> ciso646.and_eq        (slot &= value)
//   or_eq    -> ciso646.or_eq         (slot |= value)
//   xor_eq   -> ciso646.xor_eq        (slot ^= value)

module ciso646

function ciso646_bitand(a: integer, b: integer) -> integer {
    return a & b
}

function ciso646_bitor(a: integer, b: integer) -> integer {
    return a | b
}

function ciso646_bitxor(a: integer, b: integer) -> integer {
    return a ^ b
}

function ciso646_compl(a: integer) -> integer {
    return ~a
}

function ciso646_not_eq<T>(a: T, b: T) -> boolean {
    return a != b
}

function ciso646_and_eq(slot: [integer], value: integer) -> integer {
    let mutable target = slot
    target[0] = target[0] & value
    return target[0]
}

function ciso646_or_eq(slot: [integer], value: integer) -> integer {
    let mutable target = slot
    target[0] = target[0] | value
    return target[0]
}

function ciso646_xor_eq(slot: [integer], value: integer) -> integer {
    let mutable target = slot
    target[0] = target[0] ^ value
    return target[0]
}
