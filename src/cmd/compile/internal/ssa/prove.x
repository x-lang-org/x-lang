// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/ssa/prove.x
module ssa

import cmd.compile.internal.types
import cmd.internal.src
import cmp
import fmt
import math
import math.bits
import slices
import strings
import unsafe as _

type Branch = integer

const UNKNOWN: Branch = 0

const POSITIVE: Branch = 1

const NEGATIVE: Branch = 2

// The outedges from a jump table are jumpTable0,
// jumpTable0+1, jumpTable0+2, etc. There could be an
// arbitrary number so we can't list them all here.
const JUMP_TABLE0: Branch = 3

export function (b: Branch).string() -> string {
    when b is {
        UNKNOWN => {
            return "unk"
        }
        POSITIVE => {
            return "pos"
        }
        NEGATIVE => {
            return "neg"
        }
        _ => {
            return fmt::sprintf("jmp%d", b - JUMP_TABLE0)
        }
    }
}

// Relation represents the set of possible relations between
// pairs of variables (v, w). Without a priori knowledge the
// mask is lt | eq | gt meaning v can be less than, equal to or
// greater than w. When the execution path branches on the condition
// `v op w` the set of relations is updated to exclude any
// relation not possible due to `v op w` being true (or false).
// E.g.
// r := relation(...)
// if v < w {
// newR := r & lt
// }
// if v >= w {
// newR := r & (eq|gt)
// }
// if v != w {
// newR := r & (lt|gt)
// }
type Relation = uint

const LT: Relation = 1

const EQ: Relation = 2

const GT: Relation = 4

//x:linkname relation_strings cmd/compile/internal/ssa.relationStrings
let relation_strings = ([string; 8]) { "none", "<", "==", "<=", ">", "!=", ">=", "any" }

export function (r: Relation).string() -> string {
    if r < relation_strings.length() as Relation {
        return relation_strings[r]
    }
    return fmt::sprintf("relation(%d)", r as uint)
}

// Domain represents the domain of a variable pair in which a set
// of relations is known. For example, relations learned for unsigned
// pairs cannot be transferred to signed pairs because the same bit
// representation can mean something else.
type Domain = uint

const SIGNED: Domain = 1

const UNSIGNED: Domain = 2

const POINTER: Domain = 4

const BOOLEAN: Domain = 8

//x:linkname domain_strings cmd/compile/internal/ssa.domainStrings
let domain_strings = ([string; 4]) { "signed", "unsigned", "pointer", "boolean" }

export function (mutable d: Domain).string() -> string {
    let mutable s = ""
    for (i, ds) in domain_strings {
        if d & (1 << (i as uint)) != 0 {
            if s.length() != 0 {
                s += "|"
            }
            s += ds
            d &= ~(1 << (i as uint))
        }
    }
    if d != 0 {
        if s.length() != 0 {
            s += "|"
        }
        s += fmt::sprintf("0x%x", d as uint)
    }
    return s
}

// a limit records known upper and lower bounds for a value.
// If we have min>max or umin>umax, then this limit is
// called "unsatisfiable". When we encounter such a limit, we
// know that any code for which that limit applies is unreachable.
// We don't particularly care how unsatisfiable limits propagate,
// including becoming satisfiable, because any optimization
// decisions based on those limits only apply to unreachable code.
struct Limit {
    min: int64,
    max: int64,
    umin: uint64,
    umax: uint64,
}

export function (l: Limit).string() -> string {
    return fmt::sprintf("sm,SM=%d,%d um,UM=%d,%d", l.min, l.max, l.umin, l.umax)
}

function (mutable l: Limit).intersect(l2: Limit) -> Limit {
    l.min = max(l.min, l2.min)
    l.umin = max(l.umin, l2.umin)
    l.max = min(l.max, l2.max)
    l.umax = min(l.umax, l2.umax)
    return l
}

function (mutable l: Limit).signed_min(m: int64) -> Limit {
    l.min = max(l.min, m)
    return l
}

function (mutable l: Limit).signed_min_max(minimum: int64, maximum: int64) -> Limit {
    l.min = max(l.min, minimum)
    l.max = min(l.max, maximum)
    return l
}

function (mutable l: Limit).unsigned_min(m: uint64) -> Limit {
    l.umin = max(l.umin, m)
    return l
}

function (mutable l: Limit).unsigned_max(m: uint64) -> Limit {
    l.umax = min(l.umax, m)
    return l
}

function (mutable l: Limit).unsigned_min_max(minimum: uint64, maximum: uint64) -> Limit {
    l.umin = max(l.umin, minimum)
    l.umax = min(l.umax, maximum)
    return l
}

function (l: Limit).nonzero() -> boolean {
    return l.min > 0 or l.umin > 0 or l.max < 0
}

function (l: Limit).maybe_zero() -> boolean {
    return not l.nonzero()
}

function (l: Limit).nonnegative() -> boolean {
    return l.min >= 0
}

function (l: Limit).unsat() -> boolean {
    return l.min > l.max or l.umin > l.umax
}

//x:linkname safe_add cmd/compile/internal/ssa.safeAdd
// If x and y can add without overflow or underflow
// (using b bits), safeAdd returns x+y, true.
// Otherwise, returns 0, false.
function safe_add(x: int64, y: int64, b: uint) -> (int64, boolean) {
    let s = x + y
    if x >= 0 and y >= 0 and s < 0 {
        return (0, false)
    }
    if x < 0 and y < 0 and s >= 0 {
        return (0, false)
    }
    if not fits_in_bits(s, b) {
        return (0, false)
    }
    return (s, true)
}

//x:linkname safe_add_u cmd/compile/internal/ssa.safeAddU
// same as safeAdd for unsigned arithmetic.
function safe_add_u(x: uint64, y: uint64, b: uint) -> (uint64, boolean) {
    let s = x + y
    if s < x or s < y {
        return (0, false)
    }
    if not fits_in_bits_u(s, b) {
        return (0, false)
    }
    return (s, true)
}

//x:linkname safe_sub cmd/compile/internal/ssa.safeSub
// same as safeAdd but for subtraction.
function safe_sub(mutable x: int64, mutable y: int64, b: uint) -> (int64, boolean) {
    if y == math::MIN_INT64 {
        if x == math::MAX_INT64 {
            return (0, false)
        }
        x += 1
        y += 1
    }
    return safe_add(x, -y, b)
}

//x:linkname safe_sub_u cmd/compile/internal/ssa.safeSubU
// same as safeAddU but for subtraction.
function safe_sub_u(x: uint64, y: uint64, b: uint) -> (uint64, boolean) {
    if x < y {
        return (0, false)
    }
    let s = x - y
    if not fits_in_bits_u(s, b) {
        return (0, false)
    }
    return (s, true)
}

//x:linkname fits_in_bits cmd/compile/internal/ssa.fitsInBits
// fits_in_bits reports whether x fits in b bits (signed).
function fits_in_bits(x: int64, b: uint) -> boolean {
    if b == 64 {
        return true
    }
    let m = ((-1) as int64) << (b - 1)
    let m_1 = -m - 1
    return x >= m and x <= m_1
}

//x:linkname fits_in_bits_u cmd/compile/internal/ssa.fitsInBitsU
// fits_in_bits_u reports whether x fits in b bits (unsigned).
function fits_in_bits_u(x: uint64, b: uint) -> boolean {
    return x >> b == 0
}

//x:linkname no_limit cmd/compile/internal/ssa.noLimit
function no_limit() -> Limit {
    return no_limit_for_bitsize(64)
}

//x:linkname no_limit_for_bitsize cmd/compile/internal/ssa.noLimitForBitsize
function no_limit_for_bitsize(bitsize: uint) -> Limit {
    return Limit { min: -(1 << (bitsize - 1)), max: (1 << (bitsize - 1)) - 1, umin: 0, umax: (1 << bitsize) - 1 }
}

function convert_int_with_bitsize<Target: uint64 | int64, Source: uint64 | int64>(x: Source, bitsize: uint) -> Target {
    when bitsize is {
        64 => {
            return x as Target
        }
        32 => {
            return x as int32 as Target
        }
        16 => {
            return x as int16 as Target
        }
        8 => {
            return x as int8 as Target
        }
        _ => {
            panic("unreachable")
        }
    }
}

// Limit.unsigned_fixed_leading_bits extracts the all the most significant fixed bits from the limit.
// fixed and count are an other way to represent a limit, you can convert them to a limit as follows:
// umin = fixed
// umax = fixed | (1<<(64-count) - 1)
// In order to be useful for bitmanip analysis fixed and count are a coarser tool than a limit:
// 1. the varying section (umax-umin) is always one less than a power of two
// 2. that section is naturally aligned inside the 64-bit space
function (l: Limit).unsigned_fixed_leading_bits() -> (uint64, uint) {
    let mutable fixed: uint64 = 0
    let mutable count: uint = 0
    let varying = bits::len64(l.umin ^ l.umax) as uint
    count = bits::leading_zeros64(l.umin ^ l.umax) as uint
    fixed = l.umin & ~((1 << varying) - 1)
    return (fixed, count)
}

// Limit.add returns the limit obtained by adding a value with limit l
// to a value with limit l2. The result must fit in b bits.
function (l: Limit).add(l2: Limit, b: uint) -> Limit {
    let mutable is_l_const: boolean = false
    let mutable is_l2_const: boolean = false
    let mutable l_const: uint64 = 0
    let mutable l2_const: uint64 = 0
    if l.min == l.max {
        is_l_const = true
        l_const = convert_int_with_bitsize<uint64>(l.min, b)
    } else if l.umin == l.umax {
        is_l_const = true
        l_const = l.umin
    }
    if l2.min == l2.max {
        is_l2_const = true
        l2_const = convert_int_with_bitsize<uint64>(l2.min, b)
    } else if l2.umin == l2.umax {
        is_l2_const = true
        l2_const = l2.umin
    }
    if is_l_const and is_l2_const {
        let mutable r = l_const + l2_const
        r &= ((1 as uint64) << b) - 1
        let int64r = convert_int_with_bitsize<int64>(r, b)
        return Limit { min: int64r, max: int64r, umin: r, umax: r }
    }
    let mutable r = no_limit()
    let (min, min_ok) = safe_add(l.min, l2.min, b)
    let (max, max_ok) = safe_add(l.max, l2.max, b)
    if min_ok and max_ok {
        r.min = min
        r.max = max
    }
    let (umin, umin_ok) = safe_add_u(l.umin, l2.umin, b)
    let (umax, umax_ok) = safe_add_u(l.umax, l2.umax, b)
    if umin_ok and umax_ok {
        r.umin = umin
        r.umax = umax
    }
    return r
}

// same as add but for subtraction.
function (l: Limit).sub(l2: Limit, b: uint) -> Limit {
    let mutable r = no_limit()
    let (min, min_ok) = safe_sub(l.min, l2.max, b)
    let (max, max_ok) = safe_sub(l.max, l2.min, b)
    if min_ok and max_ok {
        r.min = min
        r.max = max
    }
    let (umin, umin_ok) = safe_sub_u(l.umin, l2.umax, b)
    let (umax, umax_ok) = safe_sub_u(l.umax, l2.umin, b)
    if umin_ok and umax_ok {
        r.umin = umin
        r.umax = umax
    }
    return r
}

// same as add but for multiplication.
function (l: Limit).mul(l2: Limit, b: uint) -> Limit {
    let mutable r = no_limit()
    let (umaxhi, umaxlo) = bits::mul64(l.umax, l2.umax)
    if umaxhi == 0 and fits_in_bits_u(umaxlo, b) {
        r.umax = umaxlo
        r.umin = l.umin * l2.umin
    }
    return r
}

// Similar to add, but compute 1 << l if it fits without overflow in b bits.
function (l: Limit).exp2(b: uint) -> Limit {
    let mutable r = no_limit()
    if l.umax < b as uint64 {
        r.umin = 1 << l.umin
        r.umax = 1 << l.umax
    }
    return r
}

// Similar to add, but computes the complement of the limit for bitsize b.
function (l: Limit).com(b: uint) -> Limit {
    when b is {
        64 => {
            return Limit { min: ~l.max, max: ~l.min, umin: ~l.umax, umax: ~l.umin }
        }
        32 => {
            return Limit {
                min: (~(l.max as int32)) as int64,
                max: (~(l.min as int32)) as int64,
                umin: (~(l.umax as uint32)) as uint64,
                umax: (~(l.umin as uint32)) as uint64,
            }
        }
        16 => {
            return Limit {
                min: (~(l.max as int16)) as int64,
                max: (~(l.min as int16)) as int64,
                umin: (~(l.umax as uint16)) as uint64,
                umax: (~(l.umin as uint16)) as uint64,
            }
        }
        8 => {
            return Limit {
                min: (~(l.max as int8)) as int64,
                max: (~(l.min as int8)) as int64,
                umin: (~(l.umax as uint8)) as uint64,
                umax: (~(l.umin as uint8)) as uint64,
            }
        }
        _ => {
            panic("unreachable")
        }
    }
}

// Similar to add, but computes the negation of the limit for bitsize b.
function (l: Limit).neg(b: uint) -> Limit {
    return l.com(b).add(Limit { min: 1, max: 1, umin: 1, umax: 1 }, b)
}

// Similar to add, but computes the TrailingZeros of the limit for bitsize b.
function (l: Limit).ctz(b: uint) -> Limit {
    let (fixed, fixed_count) = l.unsigned_fixed_leading_bits()
    if fixed_count == 64 {
        let const_result = min(bits::trailing_zeros64(fixed) as uint, b)
        return Limit {
            min: const_result as int64,
            max: const_result as int64,
            umin: const_result as uint64,
            umax: const_result as uint64,
        }
    }
    let mutable varying = 64 - fixed_count
    if l.umin & ((1 << varying) - 1) != 0 {
        varying -= 1
        return no_limit().unsigned_max(varying as uint64)
    }
    return no_limit().unsigned_max(min(bits::trailing_zeros64(fixed) as uint, b) as uint64)
}

// Similar to add, but computes the Len of the limit for bitsize b.
function (l: Limit).bitlen(b: uint) -> Limit {
    return no_limit().unsigned_min_max(bits::len64(l.umin) as uint64, bits::len64(l.umax) as uint64)
}

// Similar to add, but computes the PopCount of the limit for bitsize b.
function (l: Limit).popcount(b: uint) -> Limit {
    let (fixed, fixed_count) = l.unsigned_fixed_leading_bits()
    let varying = 64 - fixed_count
    let fixed_contribution = bits::ones_count64(fixed) as uint64
    let mutable min = fixed_contribution
    let mutable max = fixed_contribution + (varying as uint64)
    let varying_mask = ((1 as uint64) << varying) - 1
    {
        let varying_part_of_umax = l.umax & varying_mask
        if bits::ones_count64(varying_part_of_umax) as uint != varying {
            max -= 1
        }
    }
    {
        let varying_part_of_umin = l.umin & varying_mask
        if varying_part_of_umin != 0 {
            min += 1
        }
    }
    return no_limit().unsigned_min_max(min, max)
}

function (l: Limit).const_value() -> (int64, boolean) {
    when {
        l.min == l.max => {
            return (l.min, true)
        }
        l.umin == l.umax => {
            return (l.umin as int64, true)
        }
        _ => {
            return (0, false)
        }
    }
}

// a limitFact is a limit known for a particular value.
struct LimitFact {
    vid: ID,
    limit: Limit,
}

// An ordering encodes facts like v < w.
struct Ordering {
    next: &Ordering,
    w: &Value,
    d: Domain,
    r: Relation,
}

// FactsTable keeps track of relations between pairs of values.
// The fact table logic is sound, but incomplete. Outside of a few
// special cases, it performs no deduction or arithmetic. While there
// are known decision procedures for this, the ad hoc approach taken
// by the facts table is effective for real code while remaining very
// efficient.
struct FactsTable {
    unsat: boolean,
    unsat_depth: integer,
    order_s: &Poset,
    order_u: &Poset,
    orderings: {ID: &Ordering},
    orderings_stack: [ID],
    ordering_cache: &Ordering,
    limits: [Limit],
    limit_stack: [LimitFact],
    recurse_check: [boolean],
    lens: {ID: &Value},
    caps: {ID: &Value},
    reused_topo_sort_scores_table: [uint],
}

//x:linkname checkpoint_bound cmd/compile/internal/ssa.checkpointBound
// checkpoint_bound is an invalid value used for checkpointing
// and restoring factsTable.
let checkpoint_bound = LimitFact {}

//x:linkname new_facts_table cmd/compile/internal/ssa.newFactsTable
function new_facts_table(mutable f: &Func) -> &FactsTable {
    let mutable ft = &FactsTable {}
    ft.order_s = f.new_poset()
    ft.order_u = f.new_poset()
    ft.order_s.set_unsigned(false)
    ft.order_u.set_unsigned(true)
    ft.orderings = ({ID: &Ordering})::new()
    ft.limits = f.cache.alloc_limit_slice(f.num_values())
    for b in f.blocks {
        for v in b.values {
            ft.limits[v.id] = init_limit(v)
        }
    }
    ft.limit_stack = ([LimitFact])::with_length(4)
    ft.recurse_check = f.cache.alloc_bool_slice(f.num_values())
    return ft
}

// FactsTable.init_limit_for_new_value initializes the limits for newly created values,
// possibly needing to expand the limits slice. Currently used by
// simplifyBlock when certain provably constant results are folded.
function (mutable ft: &FactsTable).init_limit_for_new_value(v: &Value) {
    if v.id as integer >= ft.limits.length() {
        let mutable f = v.block.func
        let n = f.num_values()
        if ft.limits.capacity() >= n {
            ft.limits = ft.limits[..<n]
        } else {
            let old = ft.limits
            ft.limits = f.cache.alloc_limit_slice(n)
            ft.limits.copy_from(old)
            f.cache.free_limit_slice(old)
        }
    }
    ft.limits[v.id] = init_limit(v)
}

// FactsTable.signed_min records the fact that we know v is at least
// min in the signed domain.
function (mutable ft: &FactsTable).signed_min(v: &Value, min: int64) {
    ft.new_limit(v, Limit { min: min, max: math::MAX_INT64, umin: 0, umax: math::MAX_UINT64 })
}

// FactsTable.signed_max records the fact that we know v is at most
// max in the signed domain.
function (mutable ft: &FactsTable).signed_max(v: &Value, max: int64) {
    ft.new_limit(v, Limit { min: math::MIN_INT64, max: max, umin: 0, umax: math::MAX_UINT64 })
}

function (mutable ft: &FactsTable).signed_min_max(v: &Value, min: int64, max: int64) {
    ft.new_limit(v, Limit { min: min, max: max, umin: 0, umax: math::MAX_UINT64 })
}

// FactsTable.set_non_negative records the fact that v is known to be non-negative.
function (mutable ft: &FactsTable).set_non_negative(v: &Value) {
    ft.signed_min(v, 0)
}

// FactsTable.unsigned_min records the fact that we know v is at least
// min in the unsigned domain.
function (mutable ft: &FactsTable).unsigned_min(v: &Value, min: uint64) {
    ft.new_limit(v, Limit { min: math::MIN_INT64, max: math::MAX_INT64, umin: min, umax: math::MAX_UINT64 })
}

// FactsTable.unsigned_max records the fact that we know v is at most
// max in the unsigned domain.
function (mutable ft: &FactsTable).unsigned_max(v: &Value, max: uint64) {
    ft.new_limit(v, Limit { min: math::MIN_INT64, max: math::MAX_INT64, umin: 0, umax: max })
}

function (mutable ft: &FactsTable).unsigned_min_max(v: &Value, min: uint64, max: uint64) {
    ft.new_limit(v, Limit { min: math::MIN_INT64, max: math::MAX_INT64, umin: min, umax: max })
}

function (mutable ft: &FactsTable).boolean_false(v: &Value) {
    ft.new_limit(v, Limit { min: 0, max: 0, umin: 0, umax: 0 })
}

function (mutable ft: &FactsTable).boolean_true(v: &Value) {
    ft.new_limit(v, Limit { min: 1, max: 1, umin: 1, umax: 1 })
}

function (mutable ft: &FactsTable).pointer_nil(v: &Value) {
    ft.new_limit(v, Limit { min: 0, max: 0, umin: 0, umax: 0 })
}

function (mutable ft: &FactsTable).pointer_non_nil(v: &Value) {
    let mutable l = no_limit()
    l.umin = 1
    ft.new_limit(v, l)
}

// FactsTable.new_limit adds new limiting information for v.
function (mutable ft: &FactsTable).new_limit(mutable v: &Value, new_lim: Limit) {
    let old_lim = ft.limits[v.id]
    let mutable lim = old_lim.intersect(new_lim)
    if lim.min >= 0 {
        lim = lim.unsigned_min_max(lim.min as uint64, lim.max as uint64)
    }
    if fits_in_bits_u(lim.umax, (8 * v.type.size() - 1) as uint) {
        lim = lim.signed_min_max(lim.umin as int64, lim.umax as int64)
    }
    if lim == old_lim {
        return
    }
    if lim.unsat() {
        ft.unsat = true
        return
    }
    if ft.recurse_check[v.id] {
        return
    }
    ft.recurse_check[v.id] = true
    defer function() {
        ft.recurse_check[v.id] = false
    }()
    ft.limit_stack = ft.limit_stack.appending(LimitFact { vid: v.id, limit: old_lim })
    ft.limits[v.id] = lim
    if v.block.func.pass.debug > 2 {
        v.block.func.warnl(v.pos, "new limit %s %s unsat=%v", v, lim.string(), ft.unsat)
    }
    {
        let mutable o = ft.orderings[v.id]
        while o != nil {
            when o.d is {
                SIGNED => {
                    when o.r is {
                        EQ => {
                            ft.signed_min_max(o.w, lim.min, lim.max)
                        }
                        (LT | EQ) => {
                            ft.signed_min(o.w, lim.min)
                        }
                        LT => {
                            ft.signed_min(o.w, lim.min + 1)
                        }
                        (GT | EQ) => {
                            ft.signed_max(o.w, lim.max)
                        }
                        GT => {
                            ft.signed_max(o.w, lim.max - 1)
                        }
                        (LT | GT) => {
                            if lim.min == lim.max {
                                let c = lim.min
                                if ft.limits[o.w.id].min == c {
                                    ft.signed_min(o.w, c + 1)
                                }
                                if ft.limits[o.w.id].max == c {
                                    ft.signed_max(o.w, c - 1)
                                }
                            }
                        }
                    }
                }
                UNSIGNED => {
                    when o.r is {
                        EQ => {
                            ft.unsigned_min_max(o.w, lim.umin, lim.umax)
                        }
                        (LT | EQ) => {
                            ft.unsigned_min(o.w, lim.umin)
                        }
                        LT => {
                            ft.unsigned_min(o.w, lim.umin + 1)
                        }
                        (GT | EQ) => {
                            ft.unsigned_max(o.w, lim.umax)
                        }
                        GT => {
                            ft.unsigned_max(o.w, lim.umax - 1)
                        }
                        (LT | GT) => {
                            if lim.umin == lim.umax {
                                let c = lim.umin
                                if ft.limits[o.w.id].umin == c {
                                    ft.unsigned_min(o.w, c + 1)
                                }
                                if ft.limits[o.w.id].umax == c {
                                    ft.unsigned_max(o.w, c - 1)
                                }
                            }
                        }
                    }
                }
                BOOLEAN => {
                    when o.r is {
                        EQ => {
                            if lim.min == 0 and lim.max == 0 {
                                ft.boolean_false(o.w)
                            }
                            if lim.min == 1 and lim.max == 1 {
                                ft.boolean_true(o.w)
                            }
                        }
                        (LT | GT) => {
                            if lim.min == 0 and lim.max == 0 {
                                ft.boolean_true(o.w)
                            }
                            if lim.min == 1 and lim.max == 1 {
                                ft.boolean_false(o.w)
                            }
                        }
                    }
                }
                POINTER => {
                    when o.r is {
                        EQ => {
                            if lim.umax == 0 {
                                ft.pointer_nil(o.w)
                            }
                            if lim.umin > 0 {
                                ft.pointer_non_nil(o.w)
                            }
                        }
                        (LT | GT) => {
                            if lim.umax == 0 {
                                ft.pointer_non_nil(o.w)
                            }
                        }
                    }
                }
            }
            o = o.next
        }
    }
    if v.type.is_boolean() {
        if lim.min != lim.max {
            v.block.func.fatalf("boolean not constant %v", v)
        }
        let is_true = lim.min == 1
        {
            let (dr, ok) = domain_relation_table[v.op]
            if ok and v.op != OP_IS_IN_BOUNDS and v.op != OP_IS_SLICE_IN_BOUNDS {
                let mutable d = dr.d
                let mutable r = dr.r
                if d == SIGNED and ft.is_non_negative(v.args[0]) and ft.is_non_negative(v.args[1]) {
                    d |= UNSIGNED
                }
                if not is_true {
                    r ^= LT | GT | EQ
                }
                add_restrictions(v.block, ft, d, v.args[0], v.args[1], r)
            }
        }
        when v.op is {
            OP_IS_NON_NIL => {
                if is_true {
                    ft.pointer_non_nil(v.args[0])
                } else {
                    ft.pointer_nil(v.args[0])
                }
            }
            OP_IS_IN_BOUNDS | OP_IS_SLICE_IN_BOUNDS => {
                let mutable r = LT
                if v.op == OP_IS_SLICE_IN_BOUNDS {
                    r |= EQ
                }
                if is_true {
                    ft.set_non_negative(v.args[0])
                    ft.update(v.block, v.args[0], v.args[1], SIGNED, r)
                    ft.update(v.block, v.args[0], v.args[1], UNSIGNED, r)
                } else {
                    r ^= LT | GT | EQ
                    if ft.is_non_negative(v.args[0]) {
                        ft.update(v.block, v.args[0], v.args[1], SIGNED, r)
                    }
                    ft.update(v.block, v.args[0], v.args[1], UNSIGNED, r)
                }
            }
        }
    }
}

function (mutable ft: &FactsTable).add_ordering(v: &Value, w: &Value, d: Domain, r: Relation) {
    let mutable o = ft.ordering_cache
    if o == nil {
        o = &Ordering {}
    } else {
        ft.ordering_cache = o.next
    }
    o.w = w
    o.d = d
    o.r = r
    o.next = ft.orderings[v.id]
    ft.orderings[v.id] = o
    ft.orderings_stack = ft.orderings_stack.appending(v.id)
}

// FactsTable.update updates the set of relations between v and w in domain d
// restricting it to r.
function (mutable ft: &FactsTable).update(mutable parent: &Block, mutable v: &Value, mutable w: &Value, d: Domain, mutable r: Relation) {
    if parent.func.pass.debug > 2 {
        parent.func.warnl(parent.pos, "parent=%s, update %s %s %s", parent, v, w, r)
    }
    if ft.unsat {
        return
    }
    if v == w {
        if r & EQ == 0 {
            ft.unsat = true
        }
        return
    }
    if d == SIGNED or d == UNSIGNED {
        let mutable ok: boolean = false
        let mutable order = ft.order_s
        if d == UNSIGNED {
            order = ft.order_u
        }
        when r is {
            LT => {
                ok = order.set_order(v, w)
            }
            GT => {
                ok = order.set_order(w, v)
            }
            (LT | EQ) => {
                ok = order.set_order_or_equal(v, w)
            }
            (GT | EQ) => {
                ok = order.set_order_or_equal(w, v)
            }
            EQ => {
                ok = order.set_equal(v, w)
            }
            (LT | GT) => {
                ok = order.set_non_equal(v, w)
            }
            _ => {
                panic("unknown relation")
            }
        }
        ft.add_ordering(v, w, d, r)
        ft.add_ordering(w, v, d, reverse_bits[r])
        if not ok {
            if parent.func.pass.debug > 2 {
                parent.func.warnl(parent.pos, "unsat %s %s %s", v, w, r)
            }
            ft.unsat = true
            return
        }
    }
    if d == BOOLEAN or d == POINTER {
        {
            let mutable o = ft.orderings[v.id]
            while o != nil {
                if o.d == d and o.w == w {
                    if o.r != r {
                        ft.unsat = true
                    }
                    return
                }
                o = o.next
            }
        }
        ft.add_ordering(v, w, d, r)
        ft.add_ordering(w, v, d, r)
    }
    let v_limit = ft.limits[v.id]
    let w_limit = ft.limits[w.id]
    when d is {
        SIGNED => {
            when r is {
                EQ => {
                    ft.signed_min_max(v, w_limit.min, w_limit.max)
                    ft.signed_min_max(w, v_limit.min, v_limit.max)
                }
                LT => {
                    ft.signed_max(v, w_limit.max - 1)
                    ft.signed_min(w, v_limit.min + 1)
                }
                (LT | EQ) => {
                    ft.signed_max(v, w_limit.max)
                    ft.signed_min(w, v_limit.min)
                }
                GT => {
                    ft.signed_min(v, w_limit.min + 1)
                    ft.signed_max(w, v_limit.max - 1)
                }
                (GT | EQ) => {
                    ft.signed_min(v, w_limit.min)
                    ft.signed_max(w, v_limit.max)
                }
                (LT | GT) => {
                    if v_limit.min == v_limit.max {
                        let c = v_limit.min
                        if w_limit.min == c {
                            ft.signed_min(w, c + 1)
                        }
                        if w_limit.max == c {
                            ft.signed_max(w, c - 1)
                        }
                    }
                    if w_limit.min == w_limit.max {
                        let c = w_limit.min
                        if v_limit.min == c {
                            ft.signed_min(v, c + 1)
                        }
                        if v_limit.max == c {
                            ft.signed_max(v, c - 1)
                        }
                    }
                }
            }
        }
        UNSIGNED => {
            when r is {
                EQ => {
                    ft.unsigned_min_max(v, w_limit.umin, w_limit.umax)
                    ft.unsigned_min_max(w, v_limit.umin, v_limit.umax)
                }
                LT => {
                    ft.unsigned_max(v, w_limit.umax - 1)
                    ft.unsigned_min(w, v_limit.umin + 1)
                }
                (LT | EQ) => {
                    ft.unsigned_max(v, w_limit.umax)
                    ft.unsigned_min(w, v_limit.umin)
                }
                GT => {
                    ft.unsigned_min(v, w_limit.umin + 1)
                    ft.unsigned_max(w, v_limit.umax - 1)
                }
                (GT | EQ) => {
                    ft.unsigned_min(v, w_limit.umin)
                    ft.unsigned_max(w, v_limit.umax)
                }
                (LT | GT) => {
                    if v_limit.umin == v_limit.umax {
                        let c = v_limit.umin
                        if w_limit.umin == c {
                            ft.unsigned_min(w, c + 1)
                        }
                        if w_limit.umax == c {
                            ft.unsigned_max(w, c - 1)
                        }
                    }
                    if w_limit.umin == w_limit.umax {
                        let c = w_limit.umin
                        if v_limit.umin == c {
                            ft.unsigned_min(v, c + 1)
                        }
                        if v_limit.umax == c {
                            ft.unsigned_max(v, c - 1)
                        }
                    }
                }
            }
        }
        BOOLEAN => {
            when r is {
                EQ => {
                    if v_limit.min == 1 {
                        ft.boolean_true(w)
                    }
                    if v_limit.max == 0 {
                        ft.boolean_false(w)
                    }
                    if w_limit.min == 1 {
                        ft.boolean_true(v)
                    }
                    if w_limit.max == 0 {
                        ft.boolean_false(v)
                    }
                }
                (LT | GT) => {
                    if v_limit.min == 1 {
                        ft.boolean_false(w)
                    }
                    if v_limit.max == 0 {
                        ft.boolean_true(w)
                    }
                    if w_limit.min == 1 {
                        ft.boolean_false(v)
                    }
                    if w_limit.max == 0 {
                        ft.boolean_true(v)
                    }
                }
            }
        }
        POINTER => {
            when r is {
                EQ => {
                    if v_limit.umax == 0 {
                        ft.pointer_nil(w)
                    }
                    if v_limit.umin > 0 {
                        ft.pointer_non_nil(w)
                    }
                    if w_limit.umax == 0 {
                        ft.pointer_nil(v)
                    }
                    if w_limit.umin > 0 {
                        ft.pointer_non_nil(v)
                    }
                }
                (LT | GT) => {
                    if v_limit.umax == 0 {
                        ft.pointer_non_nil(w)
                    }
                    if w_limit.umax == 0 {
                        ft.pointer_non_nil(v)
                    }
                }
            }
        }
    }
    if d != SIGNED and d != UNSIGNED {
        return
    }
    if v.op == OP_SLICE_LEN and r & LT == 0 and ft.caps[v.args[0].id] != nil {
        ft.update(parent, ft.caps[v.args[0].id], w, d, r | GT)
    }
    if w.op == OP_SLICE_LEN and r & GT == 0 and ft.caps[w.args[0].id] != nil {
        ft.update(parent, v, ft.caps[w.args[0].id], d, r | LT)
    }
    if v.op == OP_SLICE_CAP and r & GT == 0 and ft.lens[v.args[0].id] != nil {
        ft.update(parent, ft.lens[v.args[0].id], w, d, r | LT)
    }
    if w.op == OP_SLICE_CAP and r & LT == 0 and ft.lens[w.args[0].id] != nil {
        ft.update(parent, v, ft.lens[w.args[0].id], d, r | GT)
    }
    if r == LT or r == LT | EQ {
        (v, w) = (w, v)
        r = reverse_bits[r]
    }
    when r is {
        GT => {
            {
                let (x, delta) = is_const_delta(v)
                if x != nil and delta == 1 {
                    ft.update(parent, x, w, d, GT | EQ)
                } else {
                    {
                        let (x, delta) = is_const_delta(w)
                        if x != nil and delta == -1 {
                            ft.update(parent, v, x, d, GT | EQ)
                        }
                    }
                }
            }
        }
        (GT | EQ) => {
            {
                let (x, delta) = is_const_delta(v)
                if x != nil and delta == -1 {
                    let lim = ft.limits[x.id]
                    if (d == SIGNED and lim.min > op_min[v.op]) or (d == UNSIGNED and lim.umin > 0) {
                        ft.update(parent, x, w, d, GT)
                    }
                } else {
                    {
                        let (x, delta) = is_const_delta(w)
                        if x != nil and delta == 1 {
                            let lim = ft.limits[x.id]
                            if (d == SIGNED and lim.max < op_max[w.op]) or (d == UNSIGNED and lim.umax < op_u_max[w.op]) {
                                ft.update(parent, v, x, d, GT)
                            }
                        }
                    }
                }
            }
        }
    }
    if r == GT or r == GT | EQ {
        {
            let (mutable x, delta) = is_const_delta(v)
            if x != nil and d == SIGNED {
                if parent.func.pass.debug > 1 {
                    parent.func.warnl(parent.pos, "x+d %s w; x:%v %v delta:%v w:%v d:%v", r, x, parent.string(), delta, w.aux_int, d)
                }
                let mutable underflow = true
                if delta < 0 {
                    let l = ft.limits[x.id]
                    if (x.type.size() == 8 and l.min >= math::MIN_INT64 - delta) or (x.type.size() == 4 and l.min >= math::MIN_INT32 - delta) {
                        underflow = false
                    }
                }
                if delta < 0 and not underflow {
                    ft.update(parent, x, v, SIGNED, GT)
                }
                if not w.is_generic_int_const() {
                    if delta < 0 and not underflow {
                        ft.update(parent, x, w, SIGNED, r)
                    }
                } else {
                    let mutable min: int64 = 0
                    let mutable max: int64 = 0
                    when x.type.size() is {
                        8 => {
                            min = w.aux_int - delta
                            max = ((~(0 as uint64) >> 1) as int64) - delta
                        }
                        4 => {
                            min = ((w.aux_int as int32) - (delta as int32)) as int64
                            max = (((~(0 as uint32) >> 1) as int32) - (delta as int32)) as int64
                        }
                        2 => {
                            min = ((w.aux_int as int16) - (delta as int16)) as int64
                            max = (((~(0 as uint16) >> 1) as int16) - (delta as int16)) as int64
                        }
                        1 => {
                            min = ((w.aux_int as int8) - (delta as int8)) as int64
                            max = (((~(0 as uint8) >> 1) as int8) - (delta as int8)) as int64
                        }
                        _ => {
                            panic("unimplemented")
                        }
                    }
                    if min < max {
                        if r == GT {
                            min += 1
                        }
                        ft.signed_min_max(x, min, max)
                    } else {
                        let l = ft.limits[x.id]
                        if l.max <= min {
                            if r & EQ == 0 or l.max < min {
                                ft.signed_max(x, max)
                            }
                        } else if l.min > max {
                            if r == GT {
                                min += 1
                            }
                            ft.signed_min(x, min)
                        }
                    }
                }
            }
        }
    }
    if is_clean_ext(v) {
        when {
            d == SIGNED and v.args[0].type.is_signed() => {
                ft.update(parent, v.args[0], w, d, r)
            }
            d == UNSIGNED and not v.args[0].type.is_signed() => {
                ft.update(parent, v.args[0], w, d, r)
            }
        }
    }
    if is_clean_ext(w) {
        when {
            d == SIGNED and w.args[0].type.is_signed() => {
                ft.update(parent, v, w.args[0], d, r)
            }
            d == UNSIGNED and not w.args[0].type.is_signed() => {
                ft.update(parent, v, w.args[0], d, r)
            }
        }
    }
}

//x:linkname op_min cmd/compile/internal/ssa.opMin
let op_min: {Op: int64} = {
    OP_ADD64: math::MIN_INT64,
    OP_SUB64: math::MIN_INT64,
    OP_ADD32: math::MIN_INT32,
    OP_SUB32: math::MIN_INT32,
}

//x:linkname op_max cmd/compile/internal/ssa.opMax
let op_max: {Op: int64} = {
    OP_ADD64: math::MAX_INT64,
    OP_SUB64: math::MAX_INT64,
    OP_ADD32: math::MAX_INT32,
    OP_SUB32: math::MAX_INT32,
}

//x:linkname op_u_max cmd/compile/internal/ssa.opUMax
let op_u_max: {Op: uint64} = {
    OP_ADD64: math::MAX_UINT64,
    OP_SUB64: math::MAX_UINT64,
    OP_ADD32: math::MAX_UINT32,
    OP_SUB32: math::MAX_UINT32,
}

// FactsTable.is_non_negative reports whether v is known to be non-negative.
function (ft: &FactsTable).is_non_negative(v: &Value) -> boolean {
    return ft.limits[v.id].min >= 0
}

// FactsTable.checkpoint saves the current state of known relations.
// Called when descending on a branch.
function (mutable ft: &FactsTable).checkpoint() {
    if ft.unsat {
        ft.unsat_depth += 1
    }
    ft.limit_stack = ft.limit_stack.appending(checkpoint_bound)
    ft.order_s.checkpoint()
    ft.order_u.checkpoint()
    ft.orderings_stack = ft.orderings_stack.appending(0)
}

// FactsTable.restore restores known relation to the state just
// before the previous checkpoint.
// Called when backing up on a branch.
function (mutable ft: &FactsTable).restore() {
    if ft.unsat_depth > 0 {
        ft.unsat_depth -= 1
    } else {
        ft.unsat = false
    }
    loop {
        let old = ft.limit_stack[ft.limit_stack.length() - 1]
        ft.limit_stack = ft.limit_stack[..<ft.limit_stack.length() - 1]
        if old.vid == 0 {
            break
        }
        ft.limits[old.vid] = old.limit
    }
    ft.order_s.undo()
    ft.order_u.undo()
    loop {
        let id = ft.orderings_stack[ft.orderings_stack.length() - 1]
        ft.orderings_stack = ft.orderings_stack[..<ft.orderings_stack.length() - 1]
        if id == 0 {
            break
        }
        let mutable o = ft.orderings[id]
        ft.orderings[id] = o.next
        o.next = ft.ordering_cache
        ft.ordering_cache = o
    }
}

//x:linkname reverse_bits cmd/compile/internal/ssa.reverseBits
let reverse_bits = ([Relation; 8]) { 0, 4, 2, 6, 1, 5, 3, 7 }

//x:linkname domain_relation_table cmd/compile/internal/ssa.domainRelationTable
// maps what we learn when the positive branch is taken.
// For example:
// OpLess8:   {signed, lt},
// v1 = (OpLess8 v2 v3).
// If we learn that v1 is true, then we can deduce that v2<v3
// in the signed domain.
let domain_relation_table: {Op: struct { d: Domain, r: Relation }} = {
    OP_EQ8: struct { d: Domain, r: Relation } { d: SIGNED | UNSIGNED, r: EQ },
    OP_EQ16: struct { d: Domain, r: Relation } { d: SIGNED | UNSIGNED, r: EQ },
    OP_EQ32: struct { d: Domain, r: Relation } { d: SIGNED | UNSIGNED, r: EQ },
    OP_EQ64: struct { d: Domain, r: Relation } { d: SIGNED | UNSIGNED, r: EQ },
    OP_EQ_PTR: struct { d: Domain, r: Relation } { d: POINTER, r: EQ },
    OP_EQ_B: struct { d: Domain, r: Relation } { d: BOOLEAN, r: EQ },
    OP_NEQ8: struct { d: Domain, r: Relation } { d: SIGNED | UNSIGNED, r: LT | GT },
    OP_NEQ16: struct { d: Domain, r: Relation } { d: SIGNED | UNSIGNED, r: LT | GT },
    OP_NEQ32: struct { d: Domain, r: Relation } { d: SIGNED | UNSIGNED, r: LT | GT },
    OP_NEQ64: struct { d: Domain, r: Relation } { d: SIGNED | UNSIGNED, r: LT | GT },
    OP_NEQ_PTR: struct { d: Domain, r: Relation } { d: POINTER, r: LT | GT },
    OP_NEQ_B: struct { d: Domain, r: Relation } { d: BOOLEAN, r: LT | GT },
    OP_LESS8: struct { d: Domain, r: Relation } { d: SIGNED, r: LT },
    OP_LESS8_U: struct { d: Domain, r: Relation } { d: UNSIGNED, r: LT },
    OP_LESS16: struct { d: Domain, r: Relation } { d: SIGNED, r: LT },
    OP_LESS16_U: struct { d: Domain, r: Relation } { d: UNSIGNED, r: LT },
    OP_LESS32: struct { d: Domain, r: Relation } { d: SIGNED, r: LT },
    OP_LESS32_U: struct { d: Domain, r: Relation } { d: UNSIGNED, r: LT },
    OP_LESS64: struct { d: Domain, r: Relation } { d: SIGNED, r: LT },
    OP_LESS64_U: struct { d: Domain, r: Relation } { d: UNSIGNED, r: LT },
    OP_LEQ8: struct { d: Domain, r: Relation } { d: SIGNED, r: LT | EQ },
    OP_LEQ8_U: struct { d: Domain, r: Relation } { d: UNSIGNED, r: LT | EQ },
    OP_LEQ16: struct { d: Domain, r: Relation } { d: SIGNED, r: LT | EQ },
    OP_LEQ16_U: struct { d: Domain, r: Relation } { d: UNSIGNED, r: LT | EQ },
    OP_LEQ32: struct { d: Domain, r: Relation } { d: SIGNED, r: LT | EQ },
    OP_LEQ32_U: struct { d: Domain, r: Relation } { d: UNSIGNED, r: LT | EQ },
    OP_LEQ64: struct { d: Domain, r: Relation } { d: SIGNED, r: LT | EQ },
    OP_LEQ64_U: struct { d: Domain, r: Relation } { d: UNSIGNED, r: LT | EQ },
}

// FactsTable.cleanup returns the posets to the free list
function (ft: &FactsTable).cleanup(mutable f: &Func) {
    for po in (([&Poset]) { ft.order_s, ft.order_u }) {
        if check_enabled {
            {
                let err = po.check_empty()
                if err != nil {
                    f.fatalf("poset not empty after function %s: %v", f.name, err)
                }
            }
        }
        f.ret_poset(po)
    }
    f.cache.free_limit_slice(ft.limits)
    f.cache.free_bool_slice(ft.recurse_check)
    if ft.reused_topo_sort_scores_table.capacity() > 0 {
        f.cache.free_uint_slice(ft.reused_topo_sort_scores_table)
    }
}

//x:linkname add_slices_of_same_len cmd/compile/internal/ssa.addSlicesOfSameLen
// add_slices_of_same_len finds the slices that are in the same block and whose Op
// is OpPhi and always have the same length, then add the equality relationship
// between them to ft. If two slices start out with the same length and decrease
// in length by the same amount on each round of the loop (or in the if block),
// then we think their lengths are always equal.
// See https://go.dev/issues/75144
// In fact, we are just propagating the equality
// if a.length() == b.length() { // from here
// for a.length() > 4 {
// a = a[4:]
// b = b[4:]
// }
// if a.length() == b.length() { // to here
// return true
// }
// }
// or change the for to if:
// if a.length() == b.length() { // from here
// if a.length() > 4 {
// a = a[4:]
// b = b[4:]
// }
// if a.length() == b.length() { // to here
// return true
// }
// }
function add_slices_of_same_len(mutable ft: &FactsTable, b: &Block) {
    let mutable u: &Value = nil
    let mutable w: &Value = nil
    let mutable i = SliceInfo {}
    let mutable j = SliceInfo {}
    let mutable k = SliceInfo {}
    let is_interested = function(v: &Value) -> boolean {
        j = get_slice_info(v)
        return j.slice_where != SLICE_UNKNOWN
    }
    for v in b.values {
        if v.uses == 0 {
            continue
        }
        if v.op == OP_PHI and v.args.length() == 2 and ft.lens[v.id] != nil and is_interested(v) {
            if j.pred_index == 1 and ft.lens[v.args[0].id] != nil {
                if w == nil {
                    k = j
                    w = v
                    continue
                }
                if j == k and ft.order_s.equal(ft.lens[v.args[0].id], ft.lens[w.args[0].id]) {
                    ft.update(b, ft.lens[v.id], ft.lens[w.id], SIGNED, EQ)
                }
            } else if j.pred_index == 0 and ft.lens[v.args[1].id] != nil {
                if u == nil {
                    i = j
                    u = v
                    continue
                }
                if j == i and ft.order_s.equal(ft.lens[v.args[1].id], ft.lens[u.args[1].id]) {
                    ft.update(b, ft.lens[v.id], ft.lens[u.id], SIGNED, EQ)
                }
            }
        }
    }
}

type SliceWhere = integer

const SLICE_UNKNOWN: SliceWhere = 0

const SLICE_IN_FOR: SliceWhere = 1

const SLICE_IN_IF: SliceWhere = 2

// PredIndex is used to indicate the branch represented by the predecessor
// block in which the slicing operation occurs.
type PredIndex = integer

struct SliceInfo {
    length_diff: int64,
    slice_where: SliceWhere,
    pred_index: PredIndex,
}

//x:linkname get_slice_info cmd/compile/internal/ssa.getSliceInfo
// get_slice_info returns the negative increment of the slice length in a slice
// operation by examine the Phi node at the merge block. So, we only interest
// in the slice operation if it is inside a for block or an if block.
// Otherwise it returns sliceInfo{0, sliceUnknown, 0}.
// For the following for block:
// for a.length() > 4 {
// a = a[4:]
// }
// vp = (Phi v3 v9)
// v5 = (SliceLen vp)
// v7 = (Add64 (Const64 [-4]) v5)
// v9 = (SliceMake _ v7 _)
// returns sliceInfo{-4, sliceInFor, 1}
// For a subsequent merge block after an if block:
// if a.length() > 4 {
// a = a[4:]
// }
// a // here
// vp = (Phi v3 v9)
// v5 = (SliceLen v3)
// v7 = (Add64 (Const64 [-4]) v5)
// v9 = (SliceMake _ v7 _)
// returns sliceInfo{-4, sliceInIf, 1}
// Returns sliceInfo{0, sliceUnknown, 0} if it is not the slice
// operation we are interested in.
function get_slice_info(vp: &Value) -> SliceInfo {
    let inf = SliceInfo {}
    if vp.op != OP_PHI or vp.args.length() != 2 {
        return inf
    }
    let mutable i: PredIndex = 0
    let mutable l: &Value = nil
    if vp.args[0].op != OP_SLICE_MAKE and vp.args[1].op == OP_SLICE_MAKE {
        l = vp.args[1].args[1]
        i = 1
    } else if vp.args[0].op == OP_SLICE_MAKE and vp.args[1].op != OP_SLICE_MAKE {
        l = vp.args[0].args[1]
        i = 0
    } else {
        return inf
    }
    let mutable op: Op = 0
    when l.op is {
        OP_ADD64 => {
            op = OP_CONST64
        }
        OP_ADD32 => {
            op = OP_CONST32
        }
        _ => {
            return inf
        }
    }
    if l.args[0].op == op and l.args[1].op == OP_SLICE_LEN and l.args[1].args[0] == vp {
        return SliceInfo { length_diff: l.args[0].aux_int, slice_where: SLICE_IN_FOR, pred_index: i }
    }
    if l.args[1].op == op and l.args[0].op == OP_SLICE_LEN and l.args[0].args[0] == vp {
        return SliceInfo { length_diff: l.args[1].aux_int, slice_where: SLICE_IN_FOR, pred_index: i }
    }
    if l.args[0].op == op and l.args[1].op == OP_SLICE_LEN and l.args[1].args[0] == vp.args[1 - i] {
        return SliceInfo { length_diff: l.args[0].aux_int, slice_where: SLICE_IN_IF, pred_index: i }
    }
    if l.args[1].op == op and l.args[0].op == OP_SLICE_LEN and l.args[0].args[0] == vp.args[1 - i] {
        return SliceInfo { length_diff: l.args[1].aux_int, slice_where: SLICE_IN_IF, pred_index: i }
    }
    return inf
}

// prove removes redundant BlockIf branches that can be inferred
// from previous dominating comparisons.
// By far, the most common redundant pair are generated by bounds checking.
// For example for the code:
// a[i] = 4
// foo(a[i])
// The compiler will generate the following code:
// if i >= a.length() {
// panic("not in bounds")
// }
// a[i] = 4
// if i >= a.length() {
// panic("not in bounds")
// }
// foo(a[i])
// The second comparison i >= a.length() is clearly redundant because if the
// else branch of the first comparison is executed, we already know that i < a.length().
// The code for the second panic can be removed.
// prove works by finding contradictions and trimming branches whose
// conditions are unsatisfiable given the branches leading up to them.
// It tracks a "fact table" of branch conditions. For each branching
// block, it asserts the branch conditions that uniquely dominate that
// block, and then separately asserts the block's branch condition and
// its negation. If either leads to a contradiction, it can trim that
// successor.
function prove(mutable f: &Func) {
    let mutable ind_vars: {&Block: [IndVar]} = nil
    for v in find_ind_var(f) {
        let ind = v.ind
        if ind.args.length() != 2 {
            panic("unexpected induction with too many parents")
        }
        let nxt = v.nxt
        if not (ind.uses == 2 and nxt.uses == 1) {
            if ind_vars == nil {
                ind_vars = ({&Block: [IndVar]})::new()
            }
            ind_vars[v.entry] = ind_vars[v.entry].appending(v)
            continue
        }
        maybe_rewrite_loop_to_downward_counting_loop(f, v)
    }
    let mutable ft = new_facts_table(f)
    ft.checkpoint()
    for b in f.blocks {
        for v in b.values {
            if v.uses == 0 {
                continue
            }
            when v.op is {
                OP_SLICE_LEN => {
                    if ft.lens == nil {
                        ft.lens = ({ID: &Value})::new()
                    }
                    {
                        let (l, ok) = ft.lens[v.args[0].id]
                        if ok {
                            ft.update(b, v, l, SIGNED, EQ)
                        } else {
                            ft.lens[v.args[0].id] = v
                        }
                    }
                }
                OP_SLICE_CAP => {
                    if ft.caps == nil {
                        ft.caps = ({ID: &Value})::new()
                    }
                    {
                        let (c, ok) = ft.caps[v.args[0].id]
                        if ok {
                            ft.update(b, v, c, SIGNED, EQ)
                        } else {
                            ft.caps[v.args[0].id] = v
                        }
                    }
                }
            }
        }
    }
    // current node state
    type WalkState = integer
    const DESCEND: WalkState = 0
    const RESTORE: WalkState = 1
    // work maintains the DFS stack.
    struct Bp {
        block: &Block,
        state: WalkState,
    }
    let mutable work = ([Bp])::with_capacity(256)
    work = work.appending(Bp { block: f.entry, state: DESCEND })
    let idom = f.idom()
    let sdom = f.sdom()
    while work.length() > 0 {
        let node = work[work.length() - 1]
        work = work[..<work.length() - 1]
        let parent = idom[node.block.id]
        let branch = get_branch(sdom, parent, node.block)
        when node.state is {
            DESCEND => {
                ft.checkpoint()
                for iv in ind_vars[node.block] {
                    add_ind_var_restrictions(ft, parent, iv)
                }
                if branch != UNKNOWN {
                    add_branch_restrictions(ft, parent, branch)
                }
                add_slices_of_same_len(ft, node.block)
                if ft.unsat {
                    remove_branch(parent, branch)
                    ft.restore()
                    break
                }
                ft.topo_sort_values_in_block(node.block)
                for v in node.block.values {
                    ft.flow_limit(v)
                    ft.constant_fold_arguments(v)
                    ft.add_value_fact(node.block, v)
                    ft.simplify_value(node.block, v)
                }
                ft.simplify_block(sdom, node.block)
                work = work.appending(Bp { block: node.block, state: RESTORE })
                {
                    let mutable s = sdom.child(node.block)
                    while s != nil {
                        work = work.appending(Bp { block: s, state: DESCEND })
                        s = sdom.sibling(s)
                    }
                }
            }
            RESTORE => {
                ft.restore()
            }
        }
    }
    ft.restore()
    ft.cleanup(f)
}

//x:linkname init_limit cmd/compile/internal/ssa.initLimit
// init_limit sets initial constant limit for v.  This limit is based
// only on the operation itself, not any of its input arguments. This
// method is only used in two places, once when the prove pass startup
// and the other when a new ssa value is created, both for init. (unlike
// flowLimit, below, which computes additional constraints based on
// ranges of opcode arguments).
function init_limit(mutable v: &Value) -> Limit {
    if v.type.is_boolean() {
        when v.op is {
            OP_CONST_BOOL => {
                let b = v.aux_int
                return Limit { min: b, max: b, umin: b as uint64, umax: b as uint64 }
            }
            _ => {
                return Limit { min: 0, max: 1, umin: 0, umax: 1 }
            }
        }
    }
    if v.type.is_ptr_shaped() {
        when v.op is {
            OP_CONST_NIL => {
                return Limit { min: 0, max: 0, umin: 0, umax: 0 }
            }
            OP_ADDR | OP_LOCAL_ADDR => {
                let mutable l = no_limit()
                l.umin = 1
                return l
            }
            _ => {
                return no_limit()
            }
        }
    }
    if not v.type.is_integer() {
        return no_limit()
    }
    let mutable lim = no_limit_for_bitsize((v.type.size() as uint) * 8)
    when v.op is {
        OP_CONST64 => {
            lim = Limit { min: v.aux_int, max: v.aux_int, umin: v.aux_int as uint64, umax: v.aux_int as uint64 }
        }
        OP_CONST32 => {
            lim = Limit { min: v.aux_int, max: v.aux_int, umin: v.aux_int as uint32 as uint64, umax: v.aux_int as uint32 as uint64 }
        }
        OP_CONST16 => {
            lim = Limit { min: v.aux_int, max: v.aux_int, umin: v.aux_int as uint16 as uint64, umax: v.aux_int as uint16 as uint64 }
        }
        OP_CONST8 => {
            lim = Limit { min: v.aux_int, max: v.aux_int, umin: v.aux_int as uint8 as uint64, umax: v.aux_int as uint8 as uint64 }
        }
        OP_ZERO_EXT8TO64 | OP_ZERO_EXT8TO32 | OP_ZERO_EXT8TO16 => {
            lim = lim.signed_min_max(0, (1 << 8) - 1)
            lim = lim.unsigned_max((1 << 8) - 1)
        }
        OP_ZERO_EXT16TO64 | OP_ZERO_EXT16TO32 => {
            lim = lim.signed_min_max(0, (1 << 16) - 1)
            lim = lim.unsigned_max((1 << 16) - 1)
        }
        OP_ZERO_EXT32TO64 => {
            lim = lim.signed_min_max(0, (1 << 32) - 1)
            lim = lim.unsigned_max((1 << 32) - 1)
        }
        OP_SIGN_EXT8TO64 | OP_SIGN_EXT8TO32 | OP_SIGN_EXT8TO16 => {
            lim = lim.signed_min_max(math::MIN_INT8, math::MAX_INT8)
        }
        OP_SIGN_EXT16TO64 | OP_SIGN_EXT16TO32 => {
            lim = lim.signed_min_max(math::MIN_INT16, math::MAX_INT16)
        }
        OP_SIGN_EXT32TO64 => {
            lim = lim.signed_min_max(math::MIN_INT32, math::MAX_INT32)
        }
        OP_CTZ64 | OP_BIT_LEN64 | OP_POP_COUNT64 | OP_CTZ32 | OP_BIT_LEN32 | OP_POP_COUNT32 | OP_CTZ16 | OP_BIT_LEN16 | OP_POP_COUNT16 | OP_CTZ8 | OP_BIT_LEN8 | OP_POP_COUNT8 => {
            lim = lim.unsigned_max((v.args[0].type.size() * 8) as uint64)
        }
        OP_CVT_BOOL_TO_UINT8 => {
            lim = lim.unsigned_max(1)
        }
        OP_SLICE_LEN | OP_SLICE_CAP => {
            let f = v.block.func
            let elem_size = v.args[0].type.elem().size() as uint64
            if elem_size > 0 {
                let heap_size = ((1 as uint64) << ((f.config.ptr_size as uint64) * 8)) - 1
                let maximum_elements_fitting_in_heap = heap_size / elem_size
                lim = lim.unsigned_max(maximum_elements_fitting_in_heap)
            }
            {
                lim = lim.signed_min(0)
            }
        }
        OP_STRING_LEN => {
            lim = lim.signed_min(0)
        }
    }
    if lim.min >= 0 {
        lim = lim.unsigned_min_max(lim.min as uint64, lim.max as uint64)
    }
    if fits_in_bits_u(lim.umax, (8 * v.type.size() - 1) as uint) {
        lim = lim.signed_min_max(lim.umin as int64, lim.umax as int64)
    }
    return lim
}

// FactsTable.flow_limit updates the known limits of v in ft.
// flowLimit can use the ranges of input arguments.
// Note: this calculation only happens at the point the value is defined. We do not reevaluate
// it later. So for example:
// v := x + y
// if 0 <= x && x < 5 && 0 <= y && y < 5 { ... use v ... }
// we don't discover that the range of v is bounded in the conditioned
// block. We could recompute the range of v once we enter the block so
// we know that it is 0 <= v <= 8, but we don't have a mechanism to do
// that right now.
function (mutable ft: &FactsTable).flow_limit(mutable v: &Value) {
    if not v.type.is_integer() {
        return
    }
    when v.op is {
        OP_ZERO_EXT8TO64 | OP_ZERO_EXT8TO32 | OP_ZERO_EXT8TO16 | OP_ZERO_EXT16TO64 | OP_ZERO_EXT16TO32 | OP_ZERO_EXT32TO64 => {
            let a = ft.limits[v.args[0].id]
            ft.unsigned_min_max(v, a.umin, a.umax)
        }
        OP_SIGN_EXT8TO64 | OP_SIGN_EXT8TO32 | OP_SIGN_EXT8TO16 | OP_SIGN_EXT16TO64 | OP_SIGN_EXT16TO32 | OP_SIGN_EXT32TO64 => {
            let a = ft.limits[v.args[0].id]
            ft.signed_min_max(v, a.min, a.max)
        }
        OP_TRUNC64TO8 | OP_TRUNC64TO16 | OP_TRUNC64TO32 | OP_TRUNC32TO8 | OP_TRUNC32TO16 | OP_TRUNC16TO8 => {
            let a = ft.limits[v.args[0].id]
            if a.umax <= (1 << ((v.type.size() as uint64) * 8)) - 1 {
                ft.unsigned_min_max(v, a.umin, a.umax)
            }
        }
        OP_CTZ64 | OP_CTZ32 | OP_CTZ16 | OP_CTZ8 => {
            let mutable a = v.args[0]
            let al = ft.limits[a.id]
            ft.new_limit(v, al.ctz((a.type.size() as uint) * 8))
        }
        OP_POP_COUNT64 | OP_POP_COUNT32 | OP_POP_COUNT16 | OP_POP_COUNT8 => {
            let mutable a = v.args[0]
            let al = ft.limits[a.id]
            ft.new_limit(v, al.popcount((a.type.size() as uint) * 8))
        }
        OP_BIT_LEN64 | OP_BIT_LEN32 | OP_BIT_LEN16 | OP_BIT_LEN8 => {
            let mutable a = v.args[0]
            let al = ft.limits[a.id]
            ft.new_limit(v, al.bitlen((a.type.size() as uint) * 8))
        }
        OP_OR64 | OP_OR32 | OP_OR16 | OP_OR8 => {
            let a = ft.limits[v.args[0].id]
            let b = ft.limits[v.args[1].id]
            ft.unsigned_min_max(v, max(a.umin, b.umin), (1 << bits::len64(a.umax | b.umax)) - 1)
        }
        OP_XOR64 | OP_XOR32 | OP_XOR16 | OP_XOR8 => {
            let a = ft.limits[v.args[0].id]
            let b = ft.limits[v.args[1].id]
            ft.unsigned_max(v, (1 << bits::len64(a.umax | b.umax)) - 1)
        }
        OP_COM64 | OP_COM32 | OP_COM16 | OP_COM8 => {
            let a = ft.limits[v.args[0].id]
            ft.new_limit(v, a.com((v.type.size() as uint) * 8))
        }
        OP_ADD64 | OP_ADD32 | OP_ADD16 | OP_ADD8 => {
            let a = ft.limits[v.args[0].id]
            let b = ft.limits[v.args[1].id]
            ft.new_limit(v, a.add(b, (v.type.size() as uint) * 8))
        }
        OP_SUB64 | OP_SUB32 | OP_SUB16 | OP_SUB8 => {
            let a = ft.limits[v.args[0].id]
            let b = ft.limits[v.args[1].id]
            ft.new_limit(v, a.sub(b, (v.type.size() as uint) * 8))
            ft.detect_mod(v)
            ft.detect_slice_len_relation(v)
            ft.detect_sub_relations(v)
        }
        OP_NEG64 | OP_NEG32 | OP_NEG16 | OP_NEG8 => {
            let a = ft.limits[v.args[0].id]
            let bitsize = (v.type.size() as uint) * 8
            ft.new_limit(v, a.neg(bitsize))
        }
        OP_MUL64 | OP_MUL32 | OP_MUL16 | OP_MUL8 => {
            let a = ft.limits[v.args[0].id]
            let b = ft.limits[v.args[1].id]
            ft.new_limit(v, a.mul(b, (v.type.size() as uint) * 8))
        }
        OP_LSH64X64 | OP_LSH64X32 | OP_LSH64X16 | OP_LSH64X8 | OP_LSH32X64 | OP_LSH32X32 | OP_LSH32X16 | OP_LSH32X8 | OP_LSH16X64 | OP_LSH16X32 | OP_LSH16X16 | OP_LSH16X8 | OP_LSH8X64 | OP_LSH8X32 | OP_LSH8X16 | OP_LSH8X8 => {
            let a = ft.limits[v.args[0].id]
            let b = ft.limits[v.args[1].id]
            let bitsize = (v.type.size() as uint) * 8
            ft.new_limit(v, a.mul(b.exp2(bitsize), bitsize))
        }
        OP_RSH64X64 | OP_RSH64X32 | OP_RSH64X16 | OP_RSH64X8 | OP_RSH32X64 | OP_RSH32X32 | OP_RSH32X16 | OP_RSH32X8 | OP_RSH16X64 | OP_RSH16X32 | OP_RSH16X16 | OP_RSH16X8 | OP_RSH8X64 | OP_RSH8X32 | OP_RSH8X16 | OP_RSH8X8 => {
            let a = ft.limits[v.args[0].id]
            let b = ft.limits[v.args[1].id]
            if b.min >= 0 {
                let vmin = min(a.min >> b.min, a.min >> b.max)
                let vmax = max(a.max >> b.min, a.max >> b.max)
                ft.signed_min_max(v, vmin, vmax)
            }
        }
        OP_RSH64_UX64 | OP_RSH64_UX32 | OP_RSH64_UX16 | OP_RSH64_UX8 | OP_RSH32_UX64 | OP_RSH32_UX32 | OP_RSH32_UX16 | OP_RSH32_UX8 | OP_RSH16_UX64 | OP_RSH16_UX32 | OP_RSH16_UX16 | OP_RSH16_UX8 | OP_RSH8_UX64 | OP_RSH8_UX32 | OP_RSH8_UX16 | OP_RSH8_UX8 => {
            let a = ft.limits[v.args[0].id]
            let b = ft.limits[v.args[1].id]
            if b.min >= 0 {
                ft.unsigned_min_max(v, a.umin >> b.max, a.umax >> b.min)
            }
        }
        OP_DIV64 | OP_DIV32 | OP_DIV16 | OP_DIV8 => {
            let a = ft.limits[v.args[0].id]
            let b = ft.limits[v.args[1].id]
            if not (a.nonnegative() and b.nonnegative()) {
                break
            }
            {
                let a = ft.limits[v.args[0].id]
                let b = ft.limits[v.args[1].id]
                let mutable lim = no_limit()
                if b.umax > 0 {
                    lim = lim.unsigned_min(a.umin / b.umax)
                }
                if b.umin > 0 {
                    lim = lim.unsigned_max(a.umax / b.umin)
                }
                ft.new_limit(v, lim)
            }
        }
        OP_DIV64U | OP_DIV32U | OP_DIV16U | OP_DIV8U => {
            let a = ft.limits[v.args[0].id]
            let b = ft.limits[v.args[1].id]
            let mutable lim = no_limit()
            if b.umax > 0 {
                lim = lim.unsigned_min(a.umin / b.umax)
            }
            if b.umin > 0 {
                lim = lim.unsigned_max(a.umax / b.umin)
            }
            ft.new_limit(v, lim)
        }
        OP_MOD64 | OP_MOD32 | OP_MOD16 | OP_MOD8 => {
            ft.mod_limit(true, v, v.args[0], v.args[1])
        }
        OP_MOD64U | OP_MOD32U | OP_MOD16U | OP_MOD8U => {
            ft.mod_limit(false, v, v.args[0], v.args[1])
        }
        OP_PHI => {
            let mutable l = ft.limits[v.args[0].id]
            for a in v.args[1..] {
                let l2 = ft.limits[a.id]
                l.min = min(l.min, l2.min)
                l.max = max(l.max, l2.max)
                l.umin = min(l.umin, l2.umin)
                l.umax = max(l.umax, l2.umax)
            }
            ft.new_limit(v, l)
        }
    }
}

// FactsTable.detect_slice_len_relation matches the pattern where
// 1. v := slicelen - index, OR v := slicecap - index
// AND
// 2. index <= slicelen - K
// THEN
// slicecap - index >= slicelen - index >= K
// Note that "index" is not used for indexing in this pattern, but
// in the motivating example (chunked slice iteration) it is.
function (mutable ft: &FactsTable).detect_slice_len_relation(v: &Value) {
    if v.op != OP_SUB64 {
        return
    }
    if not (v.args[0].op == OP_SLICE_LEN or v.args[0].op == OP_STRING_LEN or v.args[0].op == OP_SLICE_CAP) {
        return
    }
    let index = v.args[1]
    if not ft.is_non_negative(index) {
        return
    }
    let slice = v.args[0].args[0]
    {
        let mutable o = ft.orderings[index.id]
        while o != nil {
            if o.d != SIGNED {
                o = o.next
                continue
            }
            let or_else = o.r
            if or_else != LT and or_else != LT | EQ {
                o = o.next
                continue
            }
            let ow = o.w
            if ow.op != OP_ADD64 and ow.op != OP_SUB64 {
                o = o.next
                continue
            }
            let mutable len_offset: &Value = nil
            {
                let bound = ow.args[0]
                if (bound.op == OP_SLICE_LEN or bound.op == OP_STRING_LEN) and bound.args[0] == slice {
                    len_offset = ow.args[1]
                } else {
                    {
                        let bound = ow.args[1]
                        if (bound.op == OP_SLICE_LEN or bound.op == OP_STRING_LEN) and bound.args[0] == slice {
                            if ow.op == OP_ADD64 {
                                len_offset = ow.args[0]
                            }
                        }
                    }
                }
            }
            if len_offset == nil or len_offset.op != OP_CONST64 {
                o = o.next
                continue
            }
            let mutable k = len_offset.aux_int
            if ow.op == OP_ADD64 {
                k = -k
            }
            if k < 0 {
                o = o.next
                continue
            }
            if or_else == LT {
                k += 1
            }
            if k < 0 {
                o = o.next
                continue
            }
            ft.signed_min(v, k)
            o = o.next
        }
    }
}

// v must be Sub{64,32,16,8}.
function (mutable ft: &FactsTable).detect_sub_relations(mutable v: &Value) {
    let x = v.args[0]
    let y = v.args[1]
    if x == y {
        ft.signed_min_max(v, 0, 0)
        return
    }
    let x_lim = ft.limits[x.id]
    let y_lim = ft.limits[y.id]
    let width = (v.type.size() as uint) * 8
    let mutable v_signed_min_one: boolean = false
    {
        let (_, ok) = safe_sub(x_lim.min, y_lim.max, width)
        if ok {
            {
                let (_, ok) = safe_sub(x_lim.max, y_lim.min, width)
                if ok {
                    if y_lim.min > 0 {
                        ft.update(v.block, v, x, SIGNED, LT)
                    } else if y_lim.min == 0 {
                        ft.update(v.block, v, x, SIGNED, LT | EQ)
                    }
                    if ft.order_s.ordered(y, x) {
                        ft.signed_min(v, 1)
                        v_signed_min_one = true
                    } else if ft.order_s.ordered_or_equal(y, x) {
                        ft.set_non_negative(v)
                    }
                }
            }
        }
    }
    {
        let (_, ok) = safe_sub_u(x_lim.umin, y_lim.umax, width)
        if ok {
            if y_lim.umin > 0 {
                ft.update(v.block, v, x, UNSIGNED, LT)
            } else {
                ft.update(v.block, v, x, UNSIGNED, LT | EQ)
            }
        }
    }
    if not v_signed_min_one and ft.order_u.ordered(y, x) {
        ft.unsigned_min(v, 1)
    }
}

// x%d has been rewritten to x - (x/d)*d.
function (mutable ft: &FactsTable).detect_mod(v: &Value) {
    let mutable op_div: Op = 0
    let mutable op_div_u: Op = 0
    let mutable op_mul: Op = 0
    let mutable op_const: Op = 0
    when v.op is {
        OP_SUB64 => {
            op_div = OP_DIV64
            op_div_u = OP_DIV64U
            op_mul = OP_MUL64
            op_const = OP_CONST64
        }
        OP_SUB32 => {
            op_div = OP_DIV32
            op_div_u = OP_DIV32U
            op_mul = OP_MUL32
            op_const = OP_CONST32
        }
        OP_SUB16 => {
            op_div = OP_DIV16
            op_div_u = OP_DIV16U
            op_mul = OP_MUL16
            op_const = OP_CONST16
        }
        OP_SUB8 => {
            op_div = OP_DIV8
            op_div_u = OP_DIV8U
            op_mul = OP_MUL8
            op_const = OP_CONST8
        }
    }
    let mul = v.args[1]
    if mul.op != op_mul {
        return
    }
    let mutable div = mul.args[0]
    let mutable con = mul.args[1]
    if div.op == op_const {
        (div, con) = (con, div)
    }
    if con.op != op_const or (div.op != op_div and div.op != op_div_u) or div.args[0] != v.args[0] or div.args[1].op != op_const or div.args[1].aux_int != con.aux_int {
        return
    }
    ft.mod_limit(div.op == op_div, v, v.args[0], con)
}

// FactsTable.mod_limit sets v with facts derived from v = p % q.
function (mutable ft: &FactsTable).mod_limit(signed: boolean, v: &Value, p: &Value, q: &Value) {
    let a = ft.limits[p.id]
    let b = ft.limits[q.id]
    if signed {
        if a.min < 0 and b.min > 0 {
            ft.signed_min_max(v, -(b.max - 1), b.max - 1)
            return
        }
        if not (a.nonnegative() and b.nonnegative()) {
            return
        }
        if a.min >= 0 and b.min > 0 {
            ft.set_non_negative(v)
        }
    }
    ft.unsigned_max(v, min(a.umax, b.umax - 1))
}

//x:linkname get_branch cmd/compile/internal/ssa.getBranch
// get_branch returns the range restrictions added by p
// when reaching b. p is the immediate dominator of b.
function get_branch(sdom: SparseTree, p: &Block, b: &Block) -> Branch {
    if p == nil {
        return UNKNOWN
    }
    when p.kind is {
        BLOCK_IF => {
            if sdom.is_ancestor_eq(p.succs[0].b, b) and p.succs[0].b.preds.length() == 1 {
                return POSITIVE
            }
            if sdom.is_ancestor_eq(p.succs[1].b, b) and p.succs[1].b.preds.length() == 1 {
                return NEGATIVE
            }
        }
        BLOCK_JUMP_TABLE => {
            for (i, e) in p.succs {
                if sdom.is_ancestor_eq(e.b, b) and e.b.preds.length() == 1 {
                    return JUMP_TABLE0 + (i as Branch)
                }
            }
        }
    }
    return UNKNOWN
}

//x:linkname add_ind_var_restrictions cmd/compile/internal/ssa.addIndVarRestrictions
// add_ind_var_restrictions updates the factsTables ft with the facts
// learned from the induction variable indVar which drives the loop
// starting in Block b.
function add_ind_var_restrictions(mutable ft: &FactsTable, b: &Block, iv: IndVar) {
    let mutable d = SIGNED
    if ft.is_non_negative(iv.min) and ft.is_non_negative(iv.max) {
        d |= UNSIGNED
    }
    if iv.flags & IND_VAR_MIN_EXC == 0 {
        add_restrictions(b, ft, d, iv.min, iv.ind, LT | EQ)
    } else {
        add_restrictions(b, ft, d, iv.min, iv.ind, LT)
    }
    if iv.flags & IND_VAR_MAX_INC == 0 {
        add_restrictions(b, ft, d, iv.ind, iv.max, LT)
    } else {
        add_restrictions(b, ft, d, iv.ind, iv.max, LT | EQ)
    }
}

//x:linkname add_branch_restrictions cmd/compile/internal/ssa.addBranchRestrictions
// add_branch_restrictions updates the factsTables ft with the facts learned when
// branching from Block b in direction br.
function add_branch_restrictions(mutable ft: &FactsTable, b: &Block, br: Branch) {
    let mutable c = b.controls[0]
    when {
        br == NEGATIVE => {
            ft.boolean_false(c)
        }
        br == POSITIVE => {
            ft.boolean_true(c)
        }
        br >= JUMP_TABLE0 => {
            let idx = br - JUMP_TABLE0
            let mutable val = idx as int64
            {
                let (v, off) = is_const_delta(c)
                if v != nil {
                    c = v
                    val -= off
                }
            }
            ft.new_limit(c, Limit { min: val, max: val, umin: val as uint64, umax: val as uint64 })
        }
        _ => {
            panic("unknown branch")
        }
    }
}

//x:linkname add_restrictions cmd/compile/internal/ssa.addRestrictions
// add_restrictions updates restrictions from the immediate
// dominating block (p) using r.
function add_restrictions(parent: &Block, mutable ft: &FactsTable, t: Domain, v: &Value, w: &Value, r: Relation) {
    if t == 0 {
        return
    }
    {
        let mutable i = 1 as Domain
        while i <= t {
            if t & i == 0 {
                i <<= 1
                continue
            }
            ft.update(parent, v, w, i, r)
            i <<= 1
        }
    }
}

//x:linkname unsigned_add_overflows cmd/compile/internal/ssa.unsignedAddOverflows
function unsigned_add_overflows(a: uint64, b: uint64, mutable t: &types::Type) -> boolean {
    when t.size() is {
        8 => {
            return a + b < a
        }
        4 => {
            return a + b > math::MAX_UINT32
        }
        2 => {
            return a + b > math::MAX_UINT16
        }
        1 => {
            return a + b > math::MAX_UINT8
        }
        _ => {
            panic("unreachable")
        }
    }
}

//x:linkname signed_add_overflows_or_underflows cmd/compile/internal/ssa.signedAddOverflowsOrUnderflows
function signed_add_overflows_or_underflows(a: int64, b: int64, mutable t: &types::Type) -> boolean {
    let r = a + b
    when t.size() is {
        8 => {
            return (a >= 0 and b >= 0 and r < 0) or (a < 0 and b < 0 and r >= 0)
        }
        4 => {
            return r < math::MIN_INT32 or math::MAX_INT32 < r
        }
        2 => {
            return r < math::MIN_INT16 or math::MAX_INT16 < r
        }
        1 => {
            return r < math::MIN_INT8 or math::MAX_INT8 < r
        }
        _ => {
            panic("unreachable")
        }
    }
}

//x:linkname unsigned_sub_underflows cmd/compile/internal/ssa.unsignedSubUnderflows
function unsigned_sub_underflows(a: uint64, b: uint64) -> boolean {
    return a < b
}

//x:linkname check_for_chunked_index_bounds cmd/compile/internal/ssa.checkForChunkedIndexBounds
// check_for_chunked_index_bounds looks for index expressions of the form
// A[i+delta] where delta < K and i <= A.length()-K.  That is, this is a chunked
// iteration where the index is not directly compared to the length.
// if isReslice, then delta can be equal to K.
function check_for_chunked_index_bounds(ft: &FactsTable, b: &Block, index: &Value, bound: &Value, is_reslice: boolean) -> boolean {
    if bound.op != OP_SLICE_LEN and bound.op != OP_STRING_LEN and bound.op != OP_SLICE_CAP {
        return false
    }
    let slice = bound.args[0]
    let lim = ft.limits[index.id]
    if lim.min < 0 {
        return false
    }
    let (i, delta) = is_const_delta(index)
    if i == nil {
        return false
    }
    if delta < 0 {
        return false
    }
    {
        let mutable o = ft.orderings[i.id]
        while o != nil {
            if o.d != SIGNED {
                o = o.next
                continue
            }
            {
                let ow = o.w
                if ow.op == OP_ADD64 {
                    let mutable len_offset: &Value = nil
                    {
                        let bound = ow.args[0]
                        if (bound.op == OP_SLICE_LEN or bound.op == OP_STRING_LEN) and bound.args[0] == slice {
                            len_offset = ow.args[1]
                        } else {
                            {
                                let bound = ow.args[1]
                                if (bound.op == OP_SLICE_LEN or bound.op == OP_STRING_LEN) and bound.args[0] == slice {
                                    len_offset = ow.args[0]
                                }
                            }
                        }
                    }
                    if len_offset == nil or len_offset.op != OP_CONST64 {
                        o = o.next
                        continue
                    }
                    {
                        let mutable k = -len_offset.aux_int
                        if k >= 0 {
                            let mutable or_else = o.r
                            if is_reslice {
                                k += 1
                            }
                            if or_else == LT {
                                or_else = LT | EQ
                                k += 1
                            }
                            if k < 0 {
                                o = o.next
                                continue
                            }
                            if delta < k and or_else == LT | EQ {
                                return true
                            }
                        }
                    }
                }
            }
            o = o.next
        }
    }
    return false
}

function (mutable ft: &FactsTable).add_value_fact(mutable b: &Block, v: &Value) {
    when v.op is {
        OP_ADD64 | OP_ADD32 | OP_ADD16 | OP_ADD8 => {
            let x = ft.limits[v.args[0].id]
            let y = ft.limits[v.args[1].id]
            if not unsigned_add_overflows(x.umax, y.umax, v.type) {
                let mutable r = GT
                if x.maybe_zero() {
                    r |= EQ
                }
                ft.update(b, v, v.args[1], UNSIGNED, r)
                r = GT
                if y.maybe_zero() {
                    r |= EQ
                }
                ft.update(b, v, v.args[0], UNSIGNED, r)
            }
            if x.min >= 0 and not signed_add_overflows_or_underflows(x.max, y.max, v.type) {
                let mutable r = GT
                if x.maybe_zero() {
                    r |= EQ
                }
                ft.update(b, v, v.args[1], SIGNED, r)
            }
            if y.min >= 0 and not signed_add_overflows_or_underflows(x.max, y.max, v.type) {
                let mutable r = GT
                if y.maybe_zero() {
                    r |= EQ
                }
                ft.update(b, v, v.args[0], SIGNED, r)
            }
            if x.max <= 0 and not signed_add_overflows_or_underflows(x.min, y.min, v.type) {
                let mutable r = LT
                if x.maybe_zero() {
                    r |= EQ
                }
                ft.update(b, v, v.args[1], SIGNED, r)
            }
            if y.max <= 0 and not signed_add_overflows_or_underflows(x.min, y.min, v.type) {
                let mutable r = LT
                if y.maybe_zero() {
                    r |= EQ
                }
                ft.update(b, v, v.args[0], SIGNED, r)
            }
        }
        OP_SUB64 | OP_SUB32 | OP_SUB16 | OP_SUB8 => {
            let x = ft.limits[v.args[0].id]
            let y = ft.limits[v.args[1].id]
            if not unsigned_sub_underflows(x.umin, y.umax) {
                let mutable r = LT
                if y.maybe_zero() {
                    r |= EQ
                }
                ft.update(b, v, v.args[0], UNSIGNED, r)
            }
        }
        OP_AND64 | OP_AND32 | OP_AND16 | OP_AND8 => {
            ft.update(b, v, v.args[0], UNSIGNED, LT | EQ)
            ft.update(b, v, v.args[1], UNSIGNED, LT | EQ)
            if ft.is_non_negative(v.args[0]) {
                ft.update(b, v, v.args[0], SIGNED, LT | EQ)
            }
            if ft.is_non_negative(v.args[1]) {
                ft.update(b, v, v.args[1], SIGNED, LT | EQ)
            }
        }
        OP_OR64 | OP_OR32 | OP_OR16 | OP_OR8 => {
        }
        OP_DIV64 | OP_DIV32 | OP_DIV16 | OP_DIV8 => {
            if not ft.is_non_negative(v.args[1]) {
                break
            }
            {
                if not ft.is_non_negative(v.args[0]) {
                    break
                }
            }
            {
                {
                    let add = v.args[0]
                    when add.op is {
                        OP_ADD64 | OP_ADD32 | OP_ADD16 | OP_ADD8 => {
                            let z = v.args[1]
                            let zl = ft.limits[z.id]
                            let mutable umin_divisor: uint64 = 0
                            when v.op is {
                                OP_DIV64U | OP_DIV32U | OP_DIV16U | OP_DIV8U | OP_DIV64 | OP_DIV32 | OP_DIV16 | OP_DIV8 => {
                                    umin_divisor = zl.umin
                                }
                                OP_RSH8_UX64 | OP_RSH8_UX32 | OP_RSH8_UX16 | OP_RSH8_UX8 | OP_RSH16_UX64 | OP_RSH16_UX32 | OP_RSH16_UX16 | OP_RSH16_UX8 | OP_RSH32_UX64 | OP_RSH32_UX32 | OP_RSH32_UX16 | OP_RSH32_UX8 | OP_RSH64_UX64 | OP_RSH64_UX32 | OP_RSH64_UX16 | OP_RSH64_UX8 | OP_RSH8X64 | OP_RSH8X32 | OP_RSH8X16 | OP_RSH8X8 | OP_RSH16X64 | OP_RSH16X32 | OP_RSH16X16 | OP_RSH16X8 | OP_RSH32X64 | OP_RSH32X32 | OP_RSH32X16 | OP_RSH32X8 | OP_RSH64X64 | OP_RSH64X32 | OP_RSH64X16 | OP_RSH64X8 => {
                                    umin_divisor = 1 << zl.umin
                                }
                                _ => {
                                    panic("unreachable")
                                }
                            }
                            let x = add.args[0]
                            let xl = ft.limits[x.id]
                            let y = add.args[1]
                            let yl = ft.limits[y.id]
                            if not unsigned_add_overflows(xl.umax, yl.umax, add.type) {
                                if xl.umax < umin_divisor {
                                    ft.update(b, v, y, UNSIGNED, LT | EQ)
                                }
                                if yl.umax < umin_divisor {
                                    ft.update(b, v, x, UNSIGNED, LT | EQ)
                                }
                            }
                        }
                    }
                }
                ft.update(b, v, v.args[0], UNSIGNED, LT | EQ)
            }
        }
        OP_RSH8X64 | OP_RSH8X32 | OP_RSH8X16 | OP_RSH8X8 | OP_RSH16X64 | OP_RSH16X32 | OP_RSH16X16 | OP_RSH16X8 | OP_RSH32X64 | OP_RSH32X32 | OP_RSH32X16 | OP_RSH32X8 | OP_RSH64X64 | OP_RSH64X32 | OP_RSH64X16 | OP_RSH64X8 => {
            if not ft.is_non_negative(v.args[0]) {
                break
            }
            {
                {
                    let add = v.args[0]
                    when add.op is {
                        OP_ADD64 | OP_ADD32 | OP_ADD16 | OP_ADD8 => {
                            let z = v.args[1]
                            let zl = ft.limits[z.id]
                            let mutable umin_divisor: uint64 = 0
                            when v.op is {
                                OP_DIV64U | OP_DIV32U | OP_DIV16U | OP_DIV8U | OP_DIV64 | OP_DIV32 | OP_DIV16 | OP_DIV8 => {
                                    umin_divisor = zl.umin
                                }
                                OP_RSH8_UX64 | OP_RSH8_UX32 | OP_RSH8_UX16 | OP_RSH8_UX8 | OP_RSH16_UX64 | OP_RSH16_UX32 | OP_RSH16_UX16 | OP_RSH16_UX8 | OP_RSH32_UX64 | OP_RSH32_UX32 | OP_RSH32_UX16 | OP_RSH32_UX8 | OP_RSH64_UX64 | OP_RSH64_UX32 | OP_RSH64_UX16 | OP_RSH64_UX8 | OP_RSH8X64 | OP_RSH8X32 | OP_RSH8X16 | OP_RSH8X8 | OP_RSH16X64 | OP_RSH16X32 | OP_RSH16X16 | OP_RSH16X8 | OP_RSH32X64 | OP_RSH32X32 | OP_RSH32X16 | OP_RSH32X8 | OP_RSH64X64 | OP_RSH64X32 | OP_RSH64X16 | OP_RSH64X8 => {
                                    umin_divisor = 1 << zl.umin
                                }
                                _ => {
                                    panic("unreachable")
                                }
                            }
                            let x = add.args[0]
                            let xl = ft.limits[x.id]
                            let y = add.args[1]
                            let yl = ft.limits[y.id]
                            if not unsigned_add_overflows(xl.umax, yl.umax, add.type) {
                                if xl.umax < umin_divisor {
                                    ft.update(b, v, y, UNSIGNED, LT | EQ)
                                }
                                if yl.umax < umin_divisor {
                                    ft.update(b, v, x, UNSIGNED, LT | EQ)
                                }
                            }
                        }
                    }
                }
                ft.update(b, v, v.args[0], UNSIGNED, LT | EQ)
            }
        }
        OP_DIV64U | OP_DIV32U | OP_DIV16U | OP_DIV8U | OP_RSH8_UX64 | OP_RSH8_UX32 | OP_RSH8_UX16 | OP_RSH8_UX8 | OP_RSH16_UX64 | OP_RSH16_UX32 | OP_RSH16_UX16 | OP_RSH16_UX8 | OP_RSH32_UX64 | OP_RSH32_UX32 | OP_RSH32_UX16 | OP_RSH32_UX8 | OP_RSH64_UX64 | OP_RSH64_UX32 | OP_RSH64_UX16 | OP_RSH64_UX8 => {
            {
                let add = v.args[0]
                when add.op is {
                    OP_ADD64 | OP_ADD32 | OP_ADD16 | OP_ADD8 => {
                        let z = v.args[1]
                        let zl = ft.limits[z.id]
                        let mutable umin_divisor: uint64 = 0
                        when v.op is {
                            OP_DIV64U | OP_DIV32U | OP_DIV16U | OP_DIV8U | OP_DIV64 | OP_DIV32 | OP_DIV16 | OP_DIV8 => {
                                umin_divisor = zl.umin
                            }
                            OP_RSH8_UX64 | OP_RSH8_UX32 | OP_RSH8_UX16 | OP_RSH8_UX8 | OP_RSH16_UX64 | OP_RSH16_UX32 | OP_RSH16_UX16 | OP_RSH16_UX8 | OP_RSH32_UX64 | OP_RSH32_UX32 | OP_RSH32_UX16 | OP_RSH32_UX8 | OP_RSH64_UX64 | OP_RSH64_UX32 | OP_RSH64_UX16 | OP_RSH64_UX8 | OP_RSH8X64 | OP_RSH8X32 | OP_RSH8X16 | OP_RSH8X8 | OP_RSH16X64 | OP_RSH16X32 | OP_RSH16X16 | OP_RSH16X8 | OP_RSH32X64 | OP_RSH32X32 | OP_RSH32X16 | OP_RSH32X8 | OP_RSH64X64 | OP_RSH64X32 | OP_RSH64X16 | OP_RSH64X8 => {
                                umin_divisor = 1 << zl.umin
                            }
                            _ => {
                                panic("unreachable")
                            }
                        }
                        let x = add.args[0]
                        let xl = ft.limits[x.id]
                        let y = add.args[1]
                        let yl = ft.limits[y.id]
                        if not unsigned_add_overflows(xl.umax, yl.umax, add.type) {
                            if xl.umax < umin_divisor {
                                ft.update(b, v, y, UNSIGNED, LT | EQ)
                            }
                            if yl.umax < umin_divisor {
                                ft.update(b, v, x, UNSIGNED, LT | EQ)
                            }
                        }
                    }
                }
            }
            ft.update(b, v, v.args[0], UNSIGNED, LT | EQ)
        }
        OP_MOD64 | OP_MOD32 | OP_MOD16 | OP_MOD8 => {
            if not ft.is_non_negative(v.args[0]) or not ft.is_non_negative(v.args[1]) {
                break
            }
            {
                ft.update(b, v, v.args[0], UNSIGNED, LT | EQ)
                ft.update(b, v, v.args[1], UNSIGNED, LT)
            }
        }
        OP_MOD64U | OP_MOD32U | OP_MOD16U | OP_MOD8U => {
            ft.update(b, v, v.args[0], UNSIGNED, LT | EQ)
            ft.update(b, v, v.args[1], UNSIGNED, LT)
        }
        OP_STRING_LEN => {
            if v.args[0].op == OP_STRING_MAKE {
                ft.update(b, v, v.args[0].args[1], SIGNED, EQ)
            }
        }
        OP_SLICE_LEN => {
            if v.args[0].op == OP_SLICE_MAKE {
                ft.update(b, v, v.args[0].args[1], SIGNED, EQ)
            }
        }
        OP_SLICE_CAP => {
            if v.args[0].op == OP_SLICE_MAKE {
                ft.update(b, v, v.args[0].args[2], SIGNED, EQ)
            }
        }
        OP_IS_IN_BOUNDS => {
            if check_for_chunked_index_bounds(ft, b, v.args[0], v.args[1], false) {
                if b.func.pass.debug > 0 {
                    b.func.warnl(v.pos, "Proved %s for blocked indexing", v.op)
                }
                ft.boolean_true(v)
            }
        }
        OP_IS_SLICE_IN_BOUNDS => {
            if check_for_chunked_index_bounds(ft, b, v.args[0], v.args[1], true) {
                if b.func.pass.debug > 0 {
                    b.func.warnl(v.pos, "Proved %s for blocked reslicing", v.op)
                }
                ft.boolean_true(v)
            }
        }
        OP_PHI => {
            add_local_facts_phi(ft, v)
        }
    }
}

//x:linkname add_local_facts_phi cmd/compile/internal/ssa.addLocalFactsPhi
function add_local_facts_phi(mutable ft: &FactsTable, v: &Value) {
    if v.args.length() != 2 {
        return
    }
    let b = v.block
    let x = v.args[0]
    let y = v.args[1]
    let mutable bx = b.preds[0].b
    let mutable by = b.preds[1].b
    let mutable z: &Block = nil
    when {
        bx == by => {
            z = bx
        }
        by.unique_pred() == bx => {
            z = bx
        }
        bx.unique_pred() == by => {
            z = by
        }
        bx.unique_pred() == by.unique_pred() => {
            z = bx.unique_pred()
        }
    }
    if z == nil or z.kind != BLOCK_IF {
        return
    }
    let c = z.controls[0]
    if c.args.length() != 2 {
        return
    }
    let mutable is_min: boolean = false
    if bx == z {
        is_min = b.preds[0].i == 0
    } else {
        is_min = bx.preds[0].i == 0
    }
    if c.args[0] == x and c.args[1] == y {
    } else if c.args[0] == y and c.args[1] == x {
        is_min = not is_min
    } else {
        return
    }
    let mutable dom: Domain = 0
    when c.op is {
        OP_LESS64 | OP_LESS32 | OP_LESS16 | OP_LESS8 | OP_LEQ64 | OP_LEQ32 | OP_LEQ16 | OP_LEQ8 => {
            dom = SIGNED
        }
        OP_LESS64_U | OP_LESS32_U | OP_LESS16_U | OP_LESS8_U | OP_LEQ64_U | OP_LEQ32_U | OP_LEQ16_U | OP_LEQ8_U => {
            dom = UNSIGNED
        }
        _ => {
            return
        }
    }
    let mutable rel: Relation = 0
    if is_min {
        rel = LT | EQ
    } else {
        rel = GT | EQ
    }
    ft.update(b, v, x, dom, rel)
    ft.update(b, v, y, dom, rel)
}

//x:linkname ctz_non_zero_op cmd/compile/internal/ssa.ctzNonZeroOp
let ctz_non_zero_op: {Op: Op} = {
    OP_CTZ8: OP_CTZ8_NON_ZERO,
    OP_CTZ16: OP_CTZ16_NON_ZERO,
    OP_CTZ32: OP_CTZ32_NON_ZERO,
    OP_CTZ64: OP_CTZ64_NON_ZERO,
}

//x:linkname most_negative_dividend cmd/compile/internal/ssa.mostNegativeDividend
let most_negative_dividend: {Op: int64} = {
    OP_DIV16: -1 << 15,
    OP_MOD16: -1 << 15,
    OP_DIV32: -1 << 31,
    OP_MOD32: -1 << 31,
    OP_DIV64: -1 << 63,
    OP_MOD64: -1 << 63,
}

//x:linkname unsigned_op cmd/compile/internal/ssa.unsignedOp
let unsigned_op: {Op: Op} = {
    OP_DIV8: OP_DIV8U,
    OP_DIV16: OP_DIV16U,
    OP_DIV32: OP_DIV32U,
    OP_DIV64: OP_DIV64U,
    OP_MOD8: OP_MOD8U,
    OP_MOD16: OP_MOD16U,
    OP_MOD32: OP_MOD32U,
    OP_MOD64: OP_MOD64U,
    OP_RSH8X8: OP_RSH8_UX8,
    OP_RSH8X16: OP_RSH8_UX16,
    OP_RSH8X32: OP_RSH8_UX32,
    OP_RSH8X64: OP_RSH8_UX64,
    OP_RSH16X8: OP_RSH16_UX8,
    OP_RSH16X16: OP_RSH16_UX16,
    OP_RSH16X32: OP_RSH16_UX32,
    OP_RSH16X64: OP_RSH16_UX64,
    OP_RSH32X8: OP_RSH32_UX8,
    OP_RSH32X16: OP_RSH32_UX16,
    OP_RSH32X32: OP_RSH32_UX32,
    OP_RSH32X64: OP_RSH32_UX64,
    OP_RSH64X8: OP_RSH64_UX8,
    OP_RSH64X16: OP_RSH64_UX16,
    OP_RSH64X32: OP_RSH64_UX32,
    OP_RSH64X64: OP_RSH64_UX64,
}

//x:linkname bytesize_to_const cmd/compile/internal/ssa.bytesizeToConst
let bytesize_to_const = ([Op; 9]) { 0, OP_CONST8, OP_CONST16, 0, OP_CONST32, 0, 0, 0, OP_CONST64 }

//x:linkname bytesize_to_neq cmd/compile/internal/ssa.bytesizeToNeq
let bytesize_to_neq = ([Op; 9]) { 0, OP_NEQ8, OP_NEQ16, 0, OP_NEQ32, 0, 0, 0, OP_NEQ64 }

//x:linkname bytesize_to_and cmd/compile/internal/ssa.bytesizeToAnd
let bytesize_to_and = ([Op; 9]) { 0, OP_AND8, OP_AND16, 0, OP_AND32, 0, 0, 0, OP_AND64 }

//x:linkname invert_eq_neq_op cmd/compile/internal/ssa.invertEqNeqOp
let invert_eq_neq_op: {Op: Op} = {
    OP_EQ8: OP_NEQ8,
    OP_NEQ8: OP_EQ8,
    OP_EQ16: OP_NEQ16,
    OP_NEQ16: OP_EQ16,
    OP_EQ32: OP_NEQ32,
    OP_NEQ32: OP_EQ32,
    OP_EQ64: OP_NEQ64,
    OP_NEQ64: OP_EQ64,
}

function (mutable ft: &FactsTable).simplify_value(mutable b: &Block, mutable v: &Value) {
    when v.op is {
        OP_STATIC_LE_CALL => {
            if b.func.pass.debug > 0 and v.args.length() == 2 {
                let mutable fn = aux_to_call(v.aux).fn
                if fn != nil and strings::contains(fn.string(), "prove") {
                    let x = v.args[0]
                    b.func.warnl(v.pos, "Proved %v (%v)", ft.limits[x.id], x)
                }
            }
        }
        OP_SLICEMASK => {
            let cap = v.args[0]
            let (x, delta) = is_const_delta(cap)
            if x != nil {
                let lim = ft.limits[x.id]
                if lim.umin > (-delta) as uint64 {
                    if v.type.size() == 8 {
                        v.reset(OP_CONST64)
                    } else {
                        v.reset(OP_CONST32)
                    }
                    if b.func.pass.debug > 0 {
                        b.func.warnl(v.pos, "Proved slicemask not needed")
                    }
                    v.aux_int = -1
                }
                break
            }
            let lim = ft.limits[cap.id]
            if lim.umin > 0 {
                if v.type.size() == 8 {
                    v.reset(OP_CONST64)
                } else {
                    v.reset(OP_CONST32)
                }
                if b.func.pass.debug > 0 {
                    b.func.warnl(v.pos, "Proved slicemask not needed (by limit)")
                }
                v.aux_int = -1
            }
        }
        OP_CTZ8 | OP_CTZ16 | OP_CTZ32 | OP_CTZ64 => {
            let x = v.args[0]
            let lim = ft.limits[x.id]
            if lim.umin > 0 or lim.min > 0 or lim.max < 0 {
                if b.func.pass.debug > 0 {
                    b.func.warnl(v.pos, "Proved %v non-zero", v.op)
                }
                v.op = ctz_non_zero_op[v.op]
            }
        }
        OP_RSH8X8 | OP_RSH8X16 | OP_RSH8X32 | OP_RSH8X64 | OP_RSH16X8 | OP_RSH16X16 | OP_RSH16X32 | OP_RSH16X64 | OP_RSH32X8 | OP_RSH32X16 | OP_RSH32X32 | OP_RSH32X64 | OP_RSH64X8 | OP_RSH64X16 | OP_RSH64X32 | OP_RSH64X64 => {
            if ft.is_non_negative(v.args[0]) {
                if b.func.pass.debug > 0 {
                    b.func.warnl(v.pos, "Proved %v is unsigned", v.op)
                }
                v.op = unsigned_op[v.op]
            }
            {
                let mutable by = v.args[1]
                let lim = ft.limits[by.id]
                let bits = 8 * v.args[0].type.size()
                if lim.umax < bits as uint64 or (lim.max < bits and ft.is_non_negative(by)) {
                    v.aux_int = 1
                    if b.func.pass.debug > 0 and not by.is_generic_int_const() {
                        b.func.warnl(v.pos, "Proved %v bounded", v.op)
                    }
                }
            }
        }
        OP_LSH8X8 | OP_LSH8X16 | OP_LSH8X32 | OP_LSH8X64 | OP_LSH16X8 | OP_LSH16X16 | OP_LSH16X32 | OP_LSH16X64 | OP_LSH32X8 | OP_LSH32X16 | OP_LSH32X32 | OP_LSH32X64 | OP_LSH64X8 | OP_LSH64X16 | OP_LSH64X32 | OP_LSH64X64 | OP_RSH8_UX8 | OP_RSH8_UX16 | OP_RSH8_UX32 | OP_RSH8_UX64 | OP_RSH16_UX8 | OP_RSH16_UX16 | OP_RSH16_UX32 | OP_RSH16_UX64 | OP_RSH32_UX8 | OP_RSH32_UX16 | OP_RSH32_UX32 | OP_RSH32_UX64 | OP_RSH64_UX8 | OP_RSH64_UX16 | OP_RSH64_UX32 | OP_RSH64_UX64 => {
            let mutable by = v.args[1]
            let lim = ft.limits[by.id]
            let bits = 8 * v.args[0].type.size()
            if lim.umax < bits as uint64 or (lim.max < bits and ft.is_non_negative(by)) {
                v.aux_int = 1
                if b.func.pass.debug > 0 and not by.is_generic_int_const() {
                    b.func.warnl(v.pos, "Proved %v bounded", v.op)
                }
            }
        }
        OP_DIV8 | OP_DIV16 | OP_DIV32 | OP_DIV64 | OP_MOD8 | OP_MOD16 | OP_MOD32 | OP_MOD64 => {
            let p = ft.limits[v.args[0].id]
            let q = ft.limits[v.args[1].id]
            if p.nonnegative() and q.nonnegative() {
                if b.func.pass.debug > 0 {
                    b.func.warnl(v.pos, "Proved %v is unsigned", v.op)
                }
                v.op = unsigned_op[v.op]
                v.aux_int = 0
                break
            }
            if v.op != OP_DIV8 and v.op != OP_MOD8 and (q.max < -1 or q.min > -1 or p.min > most_negative_dividend[v.op]) {
                if b.func.pass.debug > 0 {
                    b.func.warnl(v.pos, "Proved %v does not need fix-up", v.op)
                }
                if b.func.config.arch == "386" or b.func.config.arch == "amd64" {
                    v.aux_int = 1
                }
            }
        }
        OP_MUL64 | OP_MUL32 | OP_MUL16 | OP_MUL8 => {
            {
                let vl = ft.limits[v.id]
                if vl.min == vl.max or vl.umin == vl.umax {
                    break
                }
            }
            let mutable x = v.args[0]
            let xl = ft.limits[x.id]
            let mutable y = v.args[1]
            let yl = ft.limits[y.id]
            if (xl.umin == xl.umax and is_power_of_two(xl.umin)) or (xl.min == xl.max and is_power_of_two(xl.min)) or (yl.umin == yl.umax and is_power_of_two(yl.umin)) or (yl.min == yl.max and is_power_of_two(yl.min)) {
                break
            }
            {
                let x_one = xl.umax <= 1
                let y_one = yl.umax <= 1
                when {
                    x_one and y_one => {
                        v.op = bytesize_to_and[v.type.size()]
                        if b.func.pass.debug > 0 {
                            b.func.warnl(v.pos, "Rewrote Mul %v into And", v)
                        }
                    }
                    y_one and b.func.config.have_cond_select => {
                        (x, y) = (y, x)
                        {
                            if not can_cond_select(v, b.func.config.arch, nil) {
                                break
                            }
                            let zero = b.func.const_val(bytesize_to_const[v.type.size()], v.type, 0, true)
                            ft.init_limit_for_new_value(zero)
                            let check = b.new_value2(v.pos, bytesize_to_neq[v.type.size()], types::types[types::TBOOL], zero, x)
                            ft.init_limit_for_new_value(check)
                            v.reset(OP_COND_SELECT)
                            v.add_arg3(y, zero, check)
                            if b.func.pass.debug > 0 {
                                b.func.warnl(v.pos, "Rewrote Mul %v into CondSelect; %v is bool", v, x)
                            }
                        }
                    }
                    x_one and b.func.config.have_cond_select => {
                        if not can_cond_select(v, b.func.config.arch, nil) {
                            break
                        }
                        let zero = b.func.const_val(bytesize_to_const[v.type.size()], v.type, 0, true)
                        ft.init_limit_for_new_value(zero)
                        let check = b.new_value2(v.pos, bytesize_to_neq[v.type.size()], types::types[types::TBOOL], zero, x)
                        ft.init_limit_for_new_value(check)
                        v.reset(OP_COND_SELECT)
                        v.add_arg3(y, zero, check)
                        if b.func.pass.debug > 0 {
                            b.func.warnl(v.pos, "Rewrote Mul %v into CondSelect; %v is bool", v, x)
                        }
                    }
                }
            }
        }
        OP_EQ64 | OP_EQ32 | OP_EQ16 | OP_EQ8 | OP_NEQ64 | OP_NEQ32 | OP_NEQ16 | OP_NEQ8 => {
            let mutable x_pos = 0
            let mutable y_pos = 1
            let mutable x = v.args[x_pos]
            let mutable y = v.args[y_pos]
            let mutable xl = ft.limits[x.id]
            let mutable yl = ft.limits[y.id]
            let (mutable x_const, x_is_const) = xl.const_value()
            let (mutable y_const, y_is_const) = yl.const_value()
            when {
                x_is_const and y_is_const => {
                }
                x_is_const => {
                    (x_pos, y_pos) = (y_pos, x_pos)
                    (x, y) = (y, x)
                    (xl, yl) = (yl, xl)
                    (x_const, y_const) = (y_const, x_const)
                    {
                        if y_const != 1 or xl.umax > 1 {
                            break
                        }
                        let zero = b.func.const_val(bytesize_to_const[x.type.size()], x.type, 0, true)
                        ft.init_limit_for_new_value(zero)
                        let old_op = v.op
                        v.op = invert_eq_neq_op[v.op]
                        v.set_arg(y_pos, zero)
                        if b.func.pass.debug > 0 {
                            b.func.warnl(v.pos, "Rewrote %v (%v) %v argument is boolean-like; rewrote to %v against 0", v, old_op, x, v.op)
                        }
                    }
                }
                y_is_const => {
                    if y_const != 1 or xl.umax > 1 {
                        break
                    }
                    let zero = b.func.const_val(bytesize_to_const[x.type.size()], x.type, 0, true)
                    ft.init_limit_for_new_value(zero)
                    let old_op = v.op
                    v.op = invert_eq_neq_op[v.op]
                    v.set_arg(y_pos, zero)
                    if b.func.pass.debug > 0 {
                        b.func.warnl(v.pos, "Rewrote %v (%v) %v argument is boolean-like; rewrote to %v against 0", v, old_op, x, v.op)
                    }
                }
            }
        }
        OP_AND64 | OP_AND32 | OP_AND16 | OP_AND8 => {
            let mutable x = v.args[0]
            let mutable y = v.args[1]
            let mutable xl = ft.limits[x.id]
            let mutable yl = ft.limits[y.id]
            let (mutable x_const, x_is_const) = xl.const_value()
            let (mutable y_const, y_is_const) = yl.const_value()
            when {
                x_is_const and y_is_const => {
                }
                x_is_const => {
                    (x, y) = (y, x)
                    (xl, yl) = (yl, xl)
                    (x_const, y_const) = (y_const, x_const)
                    {
                        let (known_bits, fixed_len) = xl.unsigned_fixed_leading_bits()
                        let varying_len = 64 - fixed_len
                        let want_bits = known_bits | (((1 as uint64) << varying_len) - 1)
                        if want_bits & (y_const as uint64) != want_bits {
                            break
                        }
                        let old_op = v.op
                        v.copy_of(x)
                        if b.func.pass.debug > 0 {
                            b.func.warnl(v.pos, "Proved %v is a no-op %v", v, old_op)
                        }
                    }
                }
                y_is_const => {
                    let (known_bits, fixed_len) = xl.unsigned_fixed_leading_bits()
                    let varying_len = 64 - fixed_len
                    let want_bits = known_bits | (((1 as uint64) << varying_len) - 1)
                    if want_bits & (y_const as uint64) != want_bits {
                        break
                    }
                    let old_op = v.op
                    v.copy_of(x)
                    if b.func.pass.debug > 0 {
                        b.func.warnl(v.pos, "Proved %v is a no-op %v", v, old_op)
                    }
                }
            }
        }
        OP_OR64 | OP_OR32 | OP_OR16 | OP_OR8 => {
            let mutable x = v.args[0]
            let mutable y = v.args[1]
            let mutable xl = ft.limits[x.id]
            let mutable yl = ft.limits[y.id]
            let (mutable x_const, x_is_const) = xl.const_value()
            let (mutable y_const, y_is_const) = yl.const_value()
            when {
                x_is_const and y_is_const => {
                }
                x_is_const => {
                    (x, y) = (y, x)
                    (xl, yl) = (yl, xl)
                    (x_const, y_const) = (y_const, x_const)
                    {
                        let (want_bits, _) = xl.unsigned_fixed_leading_bits()
                        if want_bits | (y_const as uint64) != want_bits {
                            break
                        }
                        let old_op = v.op
                        v.copy_of(x)
                        if b.func.pass.debug > 0 {
                            b.func.warnl(v.pos, "Proved %v is a no-op %v", v, old_op)
                        }
                    }
                }
                y_is_const => {
                    let (want_bits, _) = xl.unsigned_fixed_leading_bits()
                    if want_bits | (y_const as uint64) != want_bits {
                        break
                    }
                    let old_op = v.op
                    v.copy_of(x)
                    if b.func.pass.debug > 0 {
                        b.func.warnl(v.pos, "Proved %v is a no-op %v", v, old_op)
                    }
                }
            }
        }
    }
}

function (mutable ft: &FactsTable).constant_fold_arguments(mutable v: &Value) {
    for (i, arg) in v.args {
        let lim = ft.limits[arg.id]
        let (const_value, ok) = lim.const_value()
        if not ok {
            continue
        }
        when arg.op is {
            OP_CONST64 | OP_CONST32 | OP_CONST16 | OP_CONST8 | OP_CONST_BOOL | OP_CONST_NIL => {
                continue
            }
        }
        let mutable typ = arg.type
        let mutable f = v.block.func
        let mutable c: &Value = nil
        when {
            typ.is_boolean() => {
                c = f.const_bool(typ, const_value != 0)
            }
            typ.is_integer() and typ.size() == 1 => {
                c = f.const_int8(typ, const_value as int8)
            }
            typ.is_integer() and typ.size() == 2 => {
                c = f.const_int16(typ, const_value as int16)
            }
            typ.is_integer() and typ.size() == 4 => {
                c = f.const_int32(typ, const_value as int32)
            }
            typ.is_integer() and typ.size() == 8 => {
                c = f.const_int64(typ, const_value)
            }
            typ.is_ptr_shaped() => {
                if const_value == 0 {
                    c = f.const_nil(typ)
                } else {
                    continue
                }
            }
            _ => {
                continue
            }
        }
        v.set_arg(i, c)
        ft.init_limit_for_new_value(c)
        if f.pass.debug > 1 {
            f.warnl(v.pos, "Proved %v's arg %d (%v) is constant %d", v, i, arg, const_value)
        }
    }
}

function (mutable ft: &FactsTable).simplify_block(sdom: SparseTree, b: &Block) {
    if b.kind != BLOCK_IF {
        return
    }
    let parent = b
    for (i, branch) in (([Branch; 2]) { POSITIVE, NEGATIVE }) {
        let child = parent.succs[i].b
        if get_branch(sdom, parent, child) != UNKNOWN {
            continue
        }
        ft.checkpoint()
        add_branch_restrictions(ft, parent, branch)
        let unsat = ft.unsat
        ft.restore()
        if unsat {
            remove_branch(parent, branch)
            break
        }
    }
}

//x:linkname remove_branch cmd/compile/internal/ssa.removeBranch
function remove_branch(mutable b: &Block, branch: Branch) {
    let c = b.controls[0]
    if c != nil and b.func.pass.debug > 0 {
        let mutable verb = "Proved"
        if branch == POSITIVE {
            verb = "Disproved"
        }
        if b.func.pass.debug > 1 {
            b.func.warnl(b.pos, "%s %s (%s)", verb, c.op, c)
        } else {
            b.func.warnl(b.pos, "%s %s", verb, c.op)
        }
    }
    if c != nil and c.pos.is_stmt() == src::POS_IS_STMT and c.pos.same_file_and_line(b.pos) {
        b.pos = b.pos.with_is_stmt()
    }
    if branch == POSITIVE or branch == NEGATIVE {
        b.kind = BLOCK_FIRST
        b.reset_controls()
        if branch == POSITIVE {
            b.swap_successors()
        }
    }
}

//x:linkname is_const_delta cmd/compile/internal/ssa.isConstDelta
// is_const_delta returns non-nil if v is equivalent to w+delta (signed).
function is_const_delta(v: &Value) -> (&Value, int64) {
    let mutable cop = OP_CONST64
    when v.op is {
        OP_ADD32 | OP_SUB32 => {
            cop = OP_CONST32
        }
        OP_ADD16 | OP_SUB16 => {
            cop = OP_CONST16
        }
        OP_ADD8 | OP_SUB8 => {
            cop = OP_CONST8
        }
    }
    when v.op is {
        OP_ADD64 | OP_ADD32 | OP_ADD16 | OP_ADD8 => {
            if v.args[0].op == cop {
                return (v.args[1], v.args[0].aux_int)
            }
            if v.args[1].op == cop {
                return (v.args[0], v.args[1].aux_int)
            }
        }
        OP_SUB64 | OP_SUB32 | OP_SUB16 | OP_SUB8 => {
            if v.args[1].op == cop {
                let aux = v.args[1].aux_int
                if aux != -aux {
                    return (v.args[0], -aux)
                }
            }
        }
    }
    return (nil, 0)
}

//x:linkname is_clean_ext cmd/compile/internal/ssa.isCleanExt
// is_clean_ext reports whether v is the result of a value-preserving
// sign or zero extension.
function is_clean_ext(mutable v: &Value) -> boolean {
    when v.op is {
        OP_SIGN_EXT8TO16 | OP_SIGN_EXT8TO32 | OP_SIGN_EXT8TO64 | OP_SIGN_EXT16TO32 | OP_SIGN_EXT16TO64 | OP_SIGN_EXT32TO64 => {
            return v.args[0].type.is_signed() and v.type.is_signed()
        }
        OP_ZERO_EXT8TO16 | OP_ZERO_EXT8TO32 | OP_ZERO_EXT8TO64 | OP_ZERO_EXT16TO32 | OP_ZERO_EXT16TO64 | OP_ZERO_EXT32TO64 => {
            return not v.args[0].type.is_signed()
        }
    }
    return false
}

//x:linkname get_dependency_score cmd/compile/internal/ssa.getDependencyScore
function get_dependency_score(mutable scores: [uint], v: &Value) -> (mutable score: uint) {
    {
        score = scores[v.id]
        if score != 0 {
            return score
        }
    }
    defer function() {
        scores[v.id] = score
    }()
    if v.op == OP_PHI {
        return 1
    }
    score = 2
    for a in v.args {
        if a.block != v.block {
            continue
        }
        score = max(score, get_dependency_score(scores, a) + 1)
    }
    return score
}

// FactsTable.topo_sort_values_in_block ensure ranging over b.Values visit values before they are being used.
// It does not consider dependencies with other blocks; thus Phi nodes are considered to not have any dependencies.
// The result is always deterministic and does not depend on the previous slice ordering.
function (mutable ft: &FactsTable).topo_sort_values_in_block(b: &Block) {
    let mutable f = b.func
    let want = f.num_values()
    let mutable scores = ft.reused_topo_sort_scores_table
    if want <= scores.capacity() {
        scores = scores[..<want]
    } else {
        if scores.capacity() > 0 {
            f.cache.free_uint_slice(scores)
        }
        scores = f.cache.alloc_uint_slice(want)
        ft.reused_topo_sort_scores_table = scores
    }
    for v in b.values {
        scores[v.id] = 0
    }
    slices::sort_func(b.values, function(a: &Value, b: &Value) -> integer {
        let dependency_score_a = get_dependency_score(scores, a)
        let dependency_score_b = get_dependency_score(scores, b)
        if dependency_score_a != dependency_score_b {
            return cmp::compare(dependency_score_a, dependency_score_b)
        }
        return cmp::compare(a.id, b.id)
    })
}
