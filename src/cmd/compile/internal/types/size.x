// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types/size.go
module types

import math
import slices
import cmd.compile.internal.base
import cmd.internal.src
import internal.buildcfg
import internal.types.errors

export let mutable ptr_size: integer = 0

export let mutable reg_size: integer = 0

export let mutable slice_ptr_offset: int64 = 0

export let mutable slice_len_offset: int64 = 0

export let mutable slice_cap_offset: int64 = 0

export let mutable slice_size: int64 = 0

export let mutable string_size: int64 = 0

export let mutable skip_size_for_tracing: boolean = false

// type_pos returns the position associated with t.
// This is where t was declared or where it appeared as a type expression.
function type_pos(mutable t: &Type) -> src::XPos {
    {
        let pos = t.pos()
        if pos.is_known() {
            return pos
        }
    }
    base::fatalf("bad type: %v", t)
    panic("unreachable")
}

// max_width is the maximum size of a value on the target architecture.
export let mutable max_width: int64 = 0

// calc_size_disabled indicates whether it is safe
// to calculate Types' widths and alignments. See CalcSize.
export let mutable calc_size_disabled: boolean = false

// machine size and rounding alignment is dictated around
// the size of a pointer, set in gc.Main (see ../gc/main.go).
let mutable defercalc: integer = 0

// round_up rounds o to a multiple of r, r is a power of 2.
export function round_up(o: int64, r: int64) -> int64 {
    if r < 1 or r > 8 or r & (r - 1) != 0 {
        base::fatalf("Round %d", r)
    }
    return (o + r - 1) & ~(r - 1)
}

// expandiface computes the method set for interface type t by
// expanding embedded interfaces.
function expandiface(mutable t: &Type) {
    let mutable seen = ({&Sym: &Field})::new()
    let mutable methods: [&Field] = nil
    let add_method = function(m: &Field, explicit: boolean) {
        {
            let prev = seen[m.sym]
            when {
                prev == nil => {
                    seen[m.sym] = m
                }
                not explicit and identical(m.type, prev.type) => {
                    return
                }
                _ => {
                    base::errorf_at(m.pos, errors::DUPLICATE_DECL, "duplicate method %s", m.sym.name)
                }
            }
        }
        methods = methods.appending(m)
    }
    {
        let methods = t.methods()
        slices::sort_stable_func(methods, function(mutable a: &Field, mutable b: &Field) -> integer {
            if a.sym == nil and b.sym == nil {
                return compare_syms(a.type.sym(), b.type.sym())
            }
            if a.sym == nil {
                return -1
            } else if b.sym == nil {
                return +1
            }
            return compare_syms(a.sym, b.sym)
        })
    }
    for m in t.methods() {
        if m.sym == nil {
            continue
        }
        check_size(m.type)
        add_method(m, true)
    }
    for m in t.methods() {
        if m.sym != nil or m.type == nil {
            continue
        }
        if not m.type.is_interface() {
            continue
        }
        for t1 in m.type.all_methods() {
            let mutable f = new_field(m.pos, t1.sym, t1.type)
            add_method(f, false)
            f.pos = src::no_x_pos
        }
        m.pos = src::no_x_pos
    }
    slices::sort_func(methods, compare_fields)
    if methods.length() as int64 >= max_width / (ptr_size as int64) {
        base::errorf_at(type_pos(t), 0, "interface too large")
    }
    for (i, m) in methods {
        m.offset = (i as int64) * (ptr_size as int64)
    }
    t.set_all_methods(methods)
}

// calc_struct_offset computes the offsets of a sequence of fields,
// starting at the given offset. It returns the resulting offset and
// maximum field alignment.
function calc_struct_offset(mutable t: &Type, fields: [&Field], mutable offset: int64) -> int64 {
    for f in fields {
        calc_size(f.type)
        offset = round_up(offset, f.type.align as int64)
        if t.is_struct() {
            f.offset = offset
            if f.type.not_in_heap() {
                t.set_not_in_heap(true)
            }
        }
        offset += f.type.width
        let mutable maxwidth = max_width
        if maxwidth < 1 << 32 {
            maxwidth = (1 << 31) - 1
        }
        if offset >= maxwidth {
            base::errorf_at(type_pos(t), 0, "type %L too large", t)
            offset = 8
        }
    }
    return offset
}

function is_atomic_std_pkg(p: &Pkg) -> boolean {
    if p.prefix == "\"\"" {
        panic("bad package prefix")
    }
    return p.prefix == "sync/atomic" or p.prefix == "internal/runtime/atomic"
}

// calc_size calculates and stores the size, alignment, eq/hash algorithm,
// and ptrBytes for t.
// If CalcSizeDisabled is set, and the size/alignment
// have not already been calculated, it calls Fatal.
// This is used to prevent data races in the back end.
export function calc_size(mutable t: &Type) {
    if base::ENABLE_TRACE and skip_size_for_tracing {
        return
    }
    if ptr_size == 0 {
        return
    }
    if t == nil {
        return
    }
    if t.width == -2 {
        t.width = 0
        t.align = 1
        base::fatalf("invalid recursive type %v", t)
        return
    }
    if t.width_calculated() {
        return
    }
    if calc_size_disabled {
        base::fatalf("width not calculated: %v", t)
    }
    defer_check_size()
    let lno = base::pos
    {
        let pos = t.pos()
        if pos.is_known() {
            base::pos = pos
        }
    }
    t.width = -2
    t.align = 0
    t.alg = AMEM
    if t.noalg() {
        t.set_alg(ANOALG)
    }
    let mutable et = t.kind()
    when et is {
        TFUNC | TCHAN | TMAP | TSTRING => {
            break
        }
        _ => {
            if sim_type[t.kind()] != 0 {
                et = sim_type[t.kind()]
            }
        }
    }
    let mutable w: int64 = 0
    when et is {
        TINT8 | TUINT8 | TBOOL => {
            w = 1
            t.int_regs = 1
        }
        TINT16 | TUINT16 => {
            w = 2
            t.int_regs = 1
        }
        TINT32 | TUINT32 => {
            w = 4
            t.int_regs = 1
        }
        TINT64 | TUINT64 => {
            w = 8
            t.align = reg_size as uint8
            t.int_regs = (8 / reg_size) as uint8
        }
        TFLOAT32 => {
            w = 4
            t.float_regs = 1
            t.set_alg(AFLOAT32)
        }
        TFLOAT64 => {
            w = 8
            t.align = reg_size as uint8
            t.float_regs = 1
            t.set_alg(AFLOAT64)
        }
        TCOMPLEX64 => {
            w = 8
            t.align = 4
            t.float_regs = 2
            t.set_alg(ACPLX64)
        }
        TCOMPLEX128 => {
            w = 16
            t.align = reg_size as uint8
            t.float_regs = 2
            t.set_alg(ACPLX128)
        }
        TPTR => {
            w = ptr_size as int64
            t.int_regs = 1
            check_size(t.elem())
            t.ptr_bytes = ptr_size as int64
        }
        TUNSAFEPTR => {
            w = ptr_size as int64
            t.int_regs = 1
            t.ptr_bytes = ptr_size as int64
        }
        TINTER => {
            w = 2 * (ptr_size as int64)
            t.align = ptr_size as uint8
            t.int_regs = 2
            expandiface(t)
            if t.all_methods_field.slice().length() == 0 {
                t.set_alg(ANILINTER)
            } else {
                t.set_alg(AINTER)
            }
            t.ptr_bytes = (2 * ptr_size) as int64
        }
        TCHAN => {
            w = ptr_size as int64
            t.int_regs = 1
            t.ptr_bytes = ptr_size as int64
            check_size(t.elem())
            let t1 = new_chan_args(t)
            check_size(t1)
        }
        TCHANARGS => {
            let mutable t1 = t.chan_args()
            calc_size(t1)
            calc_size(t1.elem())
            if t1.elem().width >= 1 << 16 {
                base::errorf("channel element type too large (>64kB)")
            }
            w = 1
        }
        TMAP => {
            w = ptr_size as int64
            t.int_regs = 1
            check_size(t.elem())
            check_size(t.key())
            if t.elem().width >= 1 << 31 {
                base::errorf("map element type too large")
            }
            if t.key().width >= 1 << 31 {
                base::errorf("map key type too large")
            }
            t.set_alg(ANOEQ)
            t.ptr_bytes = ptr_size as int64
        }
        TFORW => {
            base::fatalf("invalid recursive type %v", t)
        }
        TANY => {
            base::fatalf("CalcSize any")
        }
        TSTRING => {
            if string_size == 0 {
                base::fatalf("early CalcSize string")
            }
            w = string_size
            t.align = ptr_size as uint8
            t.int_regs = 2
            t.set_alg(ASTRING)
            t.ptr_bytes = ptr_size as int64
        }
        TARRAY => {
            if t.elem() == nil {
                break
            }
            calc_array_size(t)
            w = t.width
        }
        TSLICE => {
            if t.elem() == nil {
                break
            }
            w = slice_size
            check_size(t.elem())
            t.align = ptr_size as uint8
            t.int_regs = 3
            t.set_alg(ANOEQ)
            if not t.elem().not_in_heap() {
                t.ptr_bytes = ptr_size as int64
            }
        }
        TSTRUCT => {
            if t.is_func_arg_struct() {
                base::fatalf("CalcSize fn struct %v", t)
            }
            calc_struct_size(t)
            w = t.width
        }
        TFUNC => {
            let t1 = new_func_args(t)
            check_size(t1)
            w = ptr_size as int64
            t.int_regs = 1
            t.set_alg(ANOEQ)
            t.ptr_bytes = ptr_size as int64
        }
        TFUNCARGS => {
            let mutable t1 = t.func_args()
            w = calc_struct_offset(t1, t1.recvs(), 0)
            w = calc_struct_offset(t1, t1.params(), w)
            w = round_up(w, reg_size as int64)
            w = calc_struct_offset(t1, t1.results(), w)
            w = round_up(w, reg_size as int64)
            (assert_as<&Func>(t1.extra)).argwid = w
            t.align = 1
        }
        _ => {
            base::fatalf("CalcSize: unknown type: %v", t)
        }
    }
    if ptr_size == 4 and w != w as int32 as int64 {
        base::errorf("type %v too large", t)
    }
    t.width = w
    if t.align == 0 {
        if w == 0 or w > 8 or w & (w - 1) != 0 {
            base::fatalf("invalid alignment for %v", t)
        }
        t.align = w as uint8
    }
    base::pos = lno
    resume_check_size()
}

// simdify marks as type as "SIMD", either as a tag field,
// or having the SIMD attribute.  The tag field is a marker
// type used to identify a struct that is not really a struct.
// A SIMD type is allocated to a vector register (on amd64,
// xmm, ymm, or zmm).  The fields of a SIMD type are ignored
// by the compiler except for the space that they reserve.
function simdify(mutable st: &Type, is_tag: boolean) {
    st.align = 8
    st.alg = ANOALG
    st.int_regs = 0
    st.is_simd_field = true
    if is_tag {
        st.width = 0
        st.is_simd_tag = true
        st.float_regs = 0
    } else {
        st.float_regs = 1
    }
}

// calc_struct_size calculates the size of t,
// filling in t.width, t.align, t.intRegs, and t.floatRegs,
// even if size calculation is otherwise disabled.
export function calc_struct_size(mutable t: &Type) {
    let mutable max_align: uint8 = 1
    {
        let sym = t.sym()
        if sym != nil {
            when {
                sym.name == "align64" and is_atomic_std_pkg(sym.pkg) => {
                    max_align = 8
                }
                buildcfg::experiment.flags.simd and sym.pkg.path == "simd/archsimd" and t.fields().length() >= 1 => {
                    when sym.name is {
                        "v128" => {
                            simdify(t, true)
                            return
                        }
                        "v256" => {
                            simdify(t, true)
                            return
                        }
                        "v512" => {
                            simdify(t, true)
                            return
                        }
                    }
                }
            }
        }
    }
    let mutable fields = t.fields()
    let mutable size = calc_struct_offset(t, fields, 0)
    if size > 0 and fields[fields.length() - 1].type.width == 0 {
        size += 1
    }
    let mutable int_regs: uint64 = 0
    let mutable float_regs: uint64 = 0
    for field in fields {
        let typ = field.type
        {
            let align = typ.align
            if align > max_align {
                max_align = align
            }
        }
        int_regs += typ.int_regs as uint64
        float_regs += typ.float_regs as uint64
    }
    size = round_up(size, max_align as int64)
    if int_regs > math::MAX_UINT8 or float_regs > math::MAX_UINT8 {
        int_regs = math::MAX_UINT8
        float_regs = math::MAX_UINT8
    }
    t.width = size
    t.align = max_align
    t.int_regs = int_regs as uint8
    t.float_regs = float_regs as uint8
    t.alg = AMEM
    if t.noalg() {
        t.set_alg(ANOALG)
    }
    if fields.length() == 1 and not fields[0].sym.is_blank() {
        t.set_alg(fields[0].type.alg)
    } else {
        for (i, f) in fields {
            let mutable a = f.type.alg
            when a is {
                ANOEQ | ANOALG => {
                }
                AMEM => {
                    if f.sym.is_blank() or is_padded_field(t, i) {
                        a = ASPECIAL
                    }
                }
                _ => {
                    a = ASPECIAL
                }
            }
            t.set_alg(a)
        }
    }
    {
        let mutable i = fields.length() - 1
        while i >= 0 {
            let f = fields[i]
            {
                let size = ptr_data_size(f.type)
                if size > 0 {
                    t.ptr_bytes = f.offset + size
                    break
                }
            }
            i -= 1
        }
    }
    if t.fields().length() >= 1 and t.fields()[0].type.is_simd_tag {
        simdify(t, false)
    }
}

// calc_array_size calculates the size of t,
// filling in t.width, t.align, t.alg, and t.ptrBytes,
// even if size calculation is otherwise disabled.
export function calc_array_size(mutable t: &Type) {
    let mutable elem = t.elem()
    let n = t.num_elem()
    calc_size(elem)
    t.set_not_in_heap(elem.not_in_heap())
    if elem.width != 0 {
        let cap = ((max_width as uint64) - 1) / (elem.width as uint64)
        if n as uint64 > cap {
            base::errorf("type %L larger than address space", t)
        }
    }
    t.width = elem.width * n
    t.align = elem.align
    when n is {
        0 => {
            t.int_regs = 0
            t.float_regs = 0
        }
        1 => {
            t.int_regs = elem.int_regs
            t.float_regs = elem.float_regs
        }
        _ => {
            t.int_regs = math::MAX_UINT8
            t.float_regs = math::MAX_UINT8
        }
    }
    t.alg = AMEM
    if t.noalg() {
        t.set_alg(ANOALG)
    }
    {
        let a = elem.alg
        when a is {
            AMEM | ANOEQ | ANOALG => {
                t.set_alg(a)
            }
            _ => {
                when n is {
                    0 => {
                        t.set_alg(AMEM)
                    }
                    1 => {
                        t.set_alg(a)
                    }
                    _ => {
                        t.set_alg(ASPECIAL)
                    }
                }
            }
        }
    }
    if n > 0 {
        let x = ptr_data_size(elem)
        if x > 0 {
            t.ptr_bytes = elem.width * (n - 1) + x
        }
    }
}

function (t: &Type).width_calculated() -> boolean {
    return t.align > 0
}

let mutable deferred_type_stack: [&Type] = nil

export function check_size(mutable t: &Type) {
    if t == nil {
        return
    }
    if t.is_func_arg_struct() {
        base::fatalf("CheckSize %v", t)
    }
    if defercalc == 0 {
        calc_size(t)
        return
    }
    if not t.deferwidth() {
        t.set_deferwidth(true)
        deferred_type_stack = deferred_type_stack.appending(t)
    }
}

export function defer_check_size() {
    defercalc += 1
}

export function resume_check_size() {
    if defercalc == 1 {
        while deferred_type_stack.length() > 0 {
            let mutable t = deferred_type_stack[deferred_type_stack.length() - 1]
            deferred_type_stack = deferred_type_stack[..<deferred_type_stack.length() - 1]
            t.set_deferwidth(false)
            calc_size(t)
        }
    }
    defercalc -= 1
}

// ptr_data_size returns the length in bytes of the prefix of t
// containing pointer data. Anything after this offset is scalar data.
// PtrDataSize is only defined for actual Go types. It's an error to
// use it on compiler-internal types (e.g., TSSA, TRESULTS).
export function ptr_data_size(mutable t: &Type) -> int64 {
    calc_size(t)
    let mutable x = t.ptr_bytes
    if t.kind() == TPTR and t.elem().not_in_heap() {
        x = 0
    }
    return x
}
