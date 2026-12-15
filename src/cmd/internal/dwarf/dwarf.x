// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package dwarf generates DWARF debugging information.
// DWARF generation is split between the compiler and the linker,
// this package contains the shared code.

// X 0.0.3 — src/cmd/internal/dwarf/dwarf.x
module dwarf

import bytes
import cmd.internal.src
import cmp
import errors
import fmt
import internal.buildcfg
import os.exec
import slices
import strconv
import strings

// INFO_PREFIX is the prefix for all the symbols containing DWARF info entries.
export const INFO_PREFIX = "go:info."

// CONST_INFO_PREFIX is the prefix for all symbols containing DWARF info
// entries that contain constants.
export const CONST_INFO_PREFIX = "go:constinfo."

// CU_INFO_PREFIX is the prefix for symbols containing information to
// populate the DWARF compilation unit info entries.
export const CU_INFO_PREFIX = "go:cuinfo."

// Used to form the symbol name assigned to the DWARF "abstract subprogram"
// info entry for a function
export const ABSTRACT_FUNC_SUFFIX = "$abstract"

// Controls logging/debugging for selected aspects of DWARF subprogram
// generation (functions, scopes).
let mutable log_dwarf: boolean

// Sym represents a symbol.
export type Sym = any

// A Var represents a local variable or a function parameter.
export struct Var {
    export name: string,
    export tag: integer,
    export with_loclist: boolean,
    export is_return_value: boolean,
    export is_inl_formal: boolean,
    export dict_index: uint16,
    export stack_offset: int32,
    export put_location_list: (Sym, Sym) -> unit,
    export scope: int32,
    export type: Sym,
    export decl_file: string,
    export decl_line: uint,
    export decl_col: uint,
    export inl_index: int32,
    export child_index: int32,
    export is_in_abstract: boolean,
    export closure_offset: int64,
}

// A Scope represents a lexical scope. All variables declared within a
// scope will only be visible to instructions covered by the scope.
// Lexical scopes are contiguous in source files but can end up being
// compiled to discontiguous blocks of instructions in the executable.
// The Ranges field lists all the blocks of instructions that belong
// in this scope.
export struct Scope {
    export parent: int32,
    export ranges: [Range],
    export vars: [&Var],
}

// A Range represents a half-open interval [Start, End).
export struct Range {
    export start: int64,
    export end: int64,
}

// This container is used by the PutFunc* variants below when
// creating the DWARF subprogram DIE(s) for a function.
export struct FnState {
    export name: string,
    export info: Sym,
    export loc: Sym,
    export ranges: Sym,
    export absfn: Sym,
    export start_pc: Sym,
    export start_pos: src::Pos,
    export size: int64,
    export external: boolean,
    export scopes: [Scope],
    export inl_calls: InlCalls,
    export use_bas_entries: boolean,
    dict_index_to_offset: [int64],
}

export function enable_logging(doit: boolean) {
    log_dwarf = doit
}

// merge_ranges creates a new range list by merging the ranges from
// its two arguments, then returns the new list.
export function merge_ranges(in1: [Range], in2: [Range]) -> [Range] {
    let mutable out = ([Range])::with_capacity(in1.length() + in2.length())
    let mutable i = 0
    let mutable j = 0
    loop {
        let mutable cur = Range {}
        if i < in2.length() and j < in1.length() {
            if in2[i].start < in1[j].start {
                cur = in2[i]
                i += 1
            } else {
                cur = in1[j]
                j += 1
            }
        } else if i < in2.length() {
            cur = in2[i]
            i += 1
        } else if j < in1.length() {
            cur = in1[j]
            j += 1
        } else {
            break
        }
        {
            let n = out.length()
            if n > 0 and cur.start <= out[n - 1].end {
                out[n - 1].end = cur.end
            } else {
                out = out.appending(cur)
            }
        }
    }
    return out
}

// Scope.unify_ranges merges the ranges from 'c' into the list of ranges for 's'.
export function (mutable s: &Scope).unify_ranges(c: &Scope) {
    s.ranges = merge_ranges(s.ranges, c.ranges)
}

// Scope.append_range adds r to s, if r is non-empty.
// If possible, it extends the last Range in s.Ranges; if not, it creates a new one.
export function (mutable s: &Scope).append_range(r: Range) {
    if r.end <= r.start {
        return
    }
    let i = s.ranges.length()
    if i > 0 and s.ranges[i - 1].end == r.start {
        s.ranges[i - 1].end = r.end
        return
    }
    s.ranges = s.ranges.appending(r)
}

export struct InlCalls {
    export calls: [InlCall],
}

export struct InlCall {
    export inl_index: integer,
    export call_pos: src::Pos,
    export abs_fun_sym: Sym,
    export children: [integer],
    export inl_vars: [&Var],
    export ranges: [Range],
    export root: boolean,
}

// A Context specifies how to add data to a Sym.
export interface Context {
    function ptr_size() -> integer
    function size(s: Sym) -> int64
    function add_int(s: Sym, size: integer, i: int64)
    function add_bytes(s: Sym, b: [byte])
    function add_address(s: Sym, t: any, ofs: int64)
    function add_cu_relative_address(s: Sym, t: any, ofs: int64)
    function add_section_offset(s: Sym, size: integer, t: any, ofs: int64)
    function add_dwarf_addr_section_offset(s: Sym, t: any, ofs: int64)
    function add_indirect_text_ref(s: Sym, t: any)
    function current_offset(s: Sym) -> int64
    function record_dcl_reference(from: Sym, to: Sym, dcl_idx: integer, inl_index: integer)
    function record_child_die_offsets(s: Sym, vars: [&Var], offsets: [int32])
    function add_string(s: Sym, v: string)
    function logf(format: string, args: [any]...)
}

// append_uleb128 appends v to b using DWARF's unsigned LEB128 encoding.
export function append_uleb128(mutable b: [byte], mutable v: uint64) -> [byte] {
    loop {
        let mutable c = (v & 0x7f) as uint8
        v >>= 7
        if v != 0 {
            c |= 0x80
        }
        b = b.appending(c)
        if c & 0x80 == 0 {
            break
        }
    }
    return b
}

// append_sleb128 appends v to b using DWARF's signed LEB128 encoding.
export function append_sleb128(mutable b: [byte], mutable v: int64) -> [byte] {
    loop {
        let mutable c = (v & 0x7f) as uint8
        let s = (v & 0x40) as uint8
        v >>= 7
        if (v != -1 or s == 0) and (v != 0 or s != 0) {
            c |= 0x80
        }
        b = b.appending(c)
        if c & 0x80 == 0 {
            break
        }
    }
    return b
}

// sevenbits contains all unsigned seven bit numbers, indexed by their value.
let sevenbits = ([byte; 128]) { 0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f, 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1a, 0x1b, 0x1c, 0x1d, 0x1e, 0x1f, 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x28, 0x29, 0x2a, 0x2b, 0x2c, 0x2d, 0x2e, 0x2f, 0x30, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39, 0x3a, 0x3b, 0x3c, 0x3d, 0x3e, 0x3f, 0x40, 0x41, 0x42, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, 0x49, 0x4a, 0x4b, 0x4c, 0x4d, 0x4e, 0x4f, 0x50, 0x51, 0x52, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5a, 0x5b, 0x5c, 0x5d, 0x5e, 0x5f, 0x60, 0x61, 0x62, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68, 0x69, 0x6a, 0x6b, 0x6c, 0x6d, 0x6e, 0x6f, 0x70, 0x71, 0x72, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, 0x79, 0x7a, 0x7b, 0x7c, 0x7d, 0x7e, 0x7f }

// seven_bit_u returns the unsigned LEB128 encoding of v if v is seven bits and nil otherwise.
// The contents of the returned slice must not be modified.
function seven_bit_u(v: int64) -> [byte] {
    if v as uint64 < sevenbits.length() as uint64 {
        return sevenbits[v..<v + 1]
    }
    return nil
}

// seven_bit_s returns the signed LEB128 encoding of v if v is seven bits and nil otherwise.
// The contents of the returned slice must not be modified.
function seven_bit_s(v: int64) -> [byte] {
    if v as uint64 <= 63 {
        return sevenbits[v..<v + 1]
    }
    if (-v) as uint64 <= 64 {
        return sevenbits[128 + v..<128 + v + 1]
    }
    return nil
}

// uleb128put appends v to s using DWARF's unsigned LEB128 encoding.
export function uleb128put(ctxt: Context, s: Sym, v: int64) {
    let mutable b = seven_bit_u(v)
    if b == nil {
        let encbuf: [byte; 20] = ([byte; 20])::zero()
        b = append_uleb128(encbuf[..<0], v as uint64)
    }
    ctxt.add_bytes(s, b)
}

// sleb128put appends v to s using DWARF's signed LEB128 encoding.
export function sleb128put(ctxt: Context, s: Sym, v: int64) {
    let mutable b = seven_bit_s(v)
    if b == nil {
        let encbuf: [byte; 20] = ([byte; 20])::zero()
        b = append_sleb128(encbuf[..<0], v)
    }
    ctxt.add_bytes(s, b)
}

// Defining Abbrevs. This is hardcoded on a per-platform basis (that is,
// each platform will see a fixed abbrev table for all objects); the number
// of abbrev entries is fairly small (compared to C++ objects).  The DWARF
// spec places no restriction on the ordering of attributes in the
// Abbrevs and DIEs, and we will always write them out in the order
// of declaration in the abbrev.
struct DwAttrForm {
    attr: uint16,
    form: uint8,
}

export const DW_AT_GO_KIND = 0x2900

export const DW_AT_GO_KEY = 0x2901

export const DW_AT_GO_ELEM = 0x2902

// Attribute for DW_TAG_member of a struct type.
// Nonzero value indicates the struct field is an embedded field.
export const DW_AT_GO_EMBEDDED_FIELD = 0x2903

export const DW_AT_GO_RUNTIME_TYPE = 0x2904

export const DW_AT_GO_PACKAGE_NAME = 0x2905

export const DW_AT_GO_DICT_INDEX = 0x2906

export const DW_AT_GO_CLOSURE_OFFSET = 0x2907

export const DW_AT_INTERNAL_LOCATION = 253

export const DW_ABRV_NULL = 0

export const DW_ABRV_COMPUNIT = 1

export const DW_ABRV_COMPUNIT_TEXTLESS = 2

export const DW_ABRV_FUNCTION = 3

export const DW_ABRV_WRAPPER = 4

export const DW_ABRV_FUNCTION_ABSTRACT = 5

export const DW_ABRV_FUNCTION_CONCRETE = 6

export const DW_ABRV_WRAPPER_CONCRETE = 7

export const DW_ABRV_INLINED_SUBROUTINE = 8

export const DW_ABRV_INLINED_SUBROUTINE_RANGES = 9

export const DW_ABRV_VARIABLE = 10

export const DW_ABRV_INT_CONSTANT = 11

export const DW_ABRV_LEXICAL_BLOCK_RANGES = 12

export const DW_ABRV_LEXICAL_BLOCK_SIMPLE = 13

export const DW_ABRV_STRUCTFIELD = 14

export const DW_ABRV_FUNCTYPEPARAM = 15

export const DW_ABRV_FUNCTYPEOUTPARAM = 16

export const DW_ABRV_DOTDOTDOT = 17

export const DW_ABRV_ARRAYRANGE = 18

export const DW_ABRV_NULLTYPE = 19

export const DW_ABRV_BASETYPE = 20

export const DW_ABRV_ARRAYTYPE = 21

export const DW_ABRV_CHANTYPE = 22

export const DW_ABRV_FUNCTYPE = 23

export const DW_ABRV_IFACETYPE = 24

export const DW_ABRV_MAPTYPE = 25

export const DW_ABRV_PTRTYPE = 26

export const DW_ABRV_BARE_PTRTYPE = 27

export const DW_ABRV_SLICETYPE = 28

export const DW_ABRV_STRINGTYPE = 29

export const DW_ABRV_STRUCTTYPE = 30

export const DW_ABRV_TYPEDECL = 31

export const DW_ABRV_DICT_INDEX = 32

export const DW_ABRV_PUTVAR_START = 33

struct DwAbbrev {
    tag: uint8,
    children: uint8,
    attr: [DwAttrForm],
}

let mutable abbrevs_finalized: boolean

// expand_pseudo_form takes an input DW_FORM_xxx value and translates it
// into a version- and platform-appropriate concrete form. Existing
// concrete/real DW_FORM values are left untouched. For the moment the
// only platform-specific pseudo-form is DW_FORM_udata_pseudo, which
// gets expanded to DW_FORM_data4 on Darwin and DW_FORM_udata
// everywhere else. See issue #31459 for more context. Then we have a
// pair of pseudo-forms for lo and hi PC attributes, which are
// expanded differently depending on whether we're generating DWARF
// version 4 or 5.
function expand_pseudo_form(form: uint8) -> uint8 {
    when form is {
        DW_FORM_UDATA_PSEUDO => {
            let mutable expanded_form = DW_FORM_UDATA
            if buildcfg::goos == "darwin" or buildcfg::goos == "ios" {
                expanded_form = DW_FORM_DATA4
            }
            return expanded_form as uint8
        }
        DW_FORM_LO_PC_PSEUDO => {
            if buildcfg::experiment.flags.dwarf5 {
                return DW_FORM_ADDRX
            }
            return DW_FORM_ADDR
        }
        DW_FORM_HI_PC_PSEUDO => {
            if buildcfg::experiment.flags.dwarf5 {
                return DW_FORM_UDATA
            }
            return DW_FORM_ADDR
        }
        _ => {
            return form
        }
    }
}

// abbrevs returns the finalized abbrev array for the platform,
// expanding any DW_FORM pseudo-ops to real values.
export function abbrevs() -> [DwAbbrev] {
    if abbrevs_finalized {
        return abbrevs_inner
    }
    abbrevs_inner = abbrevs_inner.extend(putvar_abbrevs)
    {
        let mutable i = 1
        while i < abbrevs_inner.length() {
            {
                let mutable j = 0
                while j < abbrevs_inner[i].attr.length() {
                    abbrevs_inner[i].attr[j].form = expand_pseudo_form(abbrevs_inner[i].attr[j].form)
                    j += 1
                }
            }
            i += 1
        }
    }
    if buildcfg::experiment.flags.dwarf5 {
        {
            let mutable i = 1
            while i < abbrevs_inner.length() {
                let mutable have_lo = false
                {
                    let mutable j = 0
                    while j < abbrevs_inner[i].attr.length() {
                        if abbrevs_inner[i].attr[j].attr == DW_AT_LOW_PC {
                            have_lo = true
                        }
                        j += 1
                    }
                }
                if abbrevs_inner[i].tag == DW_TAG_COMPILE_UNIT and have_lo {
                    abbrevs_inner[i].attr = abbrevs_inner[i].attr.appending(DwAttrForm { attr: DW_AT_ADDR_BASE, form: DW_FORM_SEC_OFFSET })
                }
                i += 1
            }
        }
    }
    abbrevs_finalized = true
    return abbrevs_inner
}

let mutable abbrevs_inner: [DwAbbrev] = [DwAbbrev { tag: 0, children: 0, attr: ([DwAttrForm])::with_length(0) }, DwAbbrev { tag: DW_TAG_COMPILE_UNIT, children: DW_CHILDREN_YES, attr: [
    DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_LANGUAGE, form: DW_FORM_DATA1 },
    DwAttrForm { attr: DW_AT_STMT_LIST, form: DW_FORM_SEC_OFFSET },
    DwAttrForm { attr: DW_AT_LOW_PC, form: DW_FORM_ADDR },
    DwAttrForm { attr: DW_AT_RANGES, form: DW_FORM_SEC_OFFSET },
    DwAttrForm { attr: DW_AT_COMP_DIR, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_PRODUCER, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_GO_PACKAGE_NAME, form: DW_FORM_STRING }
] }, DwAbbrev { tag: DW_TAG_COMPILE_UNIT, children: DW_CHILDREN_YES, attr: [
    DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_LANGUAGE, form: DW_FORM_DATA1 },
    DwAttrForm { attr: DW_AT_COMP_DIR, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_PRODUCER, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_GO_PACKAGE_NAME, form: DW_FORM_STRING }
] }, DwAbbrev { tag: DW_TAG_SUBPROGRAM, children: DW_CHILDREN_YES, attr: [
    DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_LOW_PC, form: DW_FORM_LO_PC_PSEUDO },
    DwAttrForm { attr: DW_AT_HIGH_PC, form: DW_FORM_HI_PC_PSEUDO },
    DwAttrForm { attr: DW_AT_FRAME_BASE, form: DW_FORM_BLOCK1 },
    DwAttrForm { attr: DW_AT_DECL_FILE, form: DW_FORM_DATA4 },
    DwAttrForm { attr: DW_AT_DECL_LINE, form: DW_FORM_UDATA },
    DwAttrForm { attr: DW_AT_EXTERNAL, form: DW_FORM_FLAG }
] }, DwAbbrev { tag: DW_TAG_SUBPROGRAM, children: DW_CHILDREN_YES, attr: [
    DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_LOW_PC, form: DW_FORM_LO_PC_PSEUDO },
    DwAttrForm { attr: DW_AT_HIGH_PC, form: DW_FORM_HI_PC_PSEUDO },
    DwAttrForm { attr: DW_AT_FRAME_BASE, form: DW_FORM_BLOCK1 },
    DwAttrForm { attr: DW_AT_TRAMPOLINE, form: DW_FORM_FLAG }
] }, DwAbbrev { tag: DW_TAG_SUBPROGRAM, children: DW_CHILDREN_YES, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }, DwAttrForm { attr: DW_AT_INLINE, form: DW_FORM_DATA1 }, DwAttrForm { attr: DW_AT_DECL_LINE, form: DW_FORM_UDATA }, DwAttrForm { attr: DW_AT_EXTERNAL, form: DW_FORM_FLAG }] }, DwAbbrev { tag: DW_TAG_SUBPROGRAM, children: DW_CHILDREN_YES, attr: [DwAttrForm { attr: DW_AT_ABSTRACT_ORIGIN, form: DW_FORM_REF_ADDR }, DwAttrForm { attr: DW_AT_LOW_PC, form: DW_FORM_LO_PC_PSEUDO }, DwAttrForm { attr: DW_AT_HIGH_PC, form: DW_FORM_HI_PC_PSEUDO }, DwAttrForm { attr: DW_AT_FRAME_BASE, form: DW_FORM_BLOCK1 }] }, DwAbbrev { tag: DW_TAG_SUBPROGRAM, children: DW_CHILDREN_YES, attr: [
    DwAttrForm { attr: DW_AT_ABSTRACT_ORIGIN, form: DW_FORM_REF_ADDR },
    DwAttrForm { attr: DW_AT_LOW_PC, form: DW_FORM_LO_PC_PSEUDO },
    DwAttrForm { attr: DW_AT_HIGH_PC, form: DW_FORM_HI_PC_PSEUDO },
    DwAttrForm { attr: DW_AT_FRAME_BASE, form: DW_FORM_BLOCK1 },
    DwAttrForm { attr: DW_AT_TRAMPOLINE, form: DW_FORM_FLAG }
] }, DwAbbrev { tag: DW_TAG_INLINED_SUBROUTINE, children: DW_CHILDREN_YES, attr: [
    DwAttrForm { attr: DW_AT_ABSTRACT_ORIGIN, form: DW_FORM_REF_ADDR },
    DwAttrForm { attr: DW_AT_LOW_PC, form: DW_FORM_LO_PC_PSEUDO },
    DwAttrForm { attr: DW_AT_HIGH_PC, form: DW_FORM_HI_PC_PSEUDO },
    DwAttrForm { attr: DW_AT_CALL_FILE, form: DW_FORM_DATA4 },
    DwAttrForm { attr: DW_AT_CALL_LINE, form: DW_FORM_UDATA_PSEUDO }
] }, DwAbbrev { tag: DW_TAG_INLINED_SUBROUTINE, children: DW_CHILDREN_YES, attr: [DwAttrForm { attr: DW_AT_ABSTRACT_ORIGIN, form: DW_FORM_REF_ADDR }, DwAttrForm { attr: DW_AT_RANGES, form: DW_FORM_SEC_OFFSET }, DwAttrForm { attr: DW_AT_CALL_FILE, form: DW_FORM_DATA4 }, DwAttrForm { attr: DW_AT_CALL_LINE, form: DW_FORM_UDATA_PSEUDO }] }, DwAbbrev { tag: DW_TAG_VARIABLE, children: DW_CHILDREN_NO, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }, DwAttrForm { attr: DW_AT_LOCATION, form: DW_FORM_BLOCK1 }, DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR }, DwAttrForm { attr: DW_AT_EXTERNAL, form: DW_FORM_FLAG }] }, DwAbbrev { tag: DW_TAG_CONSTANT, children: DW_CHILDREN_NO, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }, DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR }, DwAttrForm { attr: DW_AT_CONST_VALUE, form: DW_FORM_SDATA }] }, DwAbbrev { tag: DW_TAG_LEXICAL_BLOCK, children: DW_CHILDREN_YES, attr: [DwAttrForm { attr: DW_AT_RANGES, form: DW_FORM_SEC_OFFSET }] }, DwAbbrev { tag: DW_TAG_LEXICAL_BLOCK, children: DW_CHILDREN_YES, attr: [DwAttrForm { attr: DW_AT_LOW_PC, form: DW_FORM_ADDR }, DwAttrForm { attr: DW_AT_HIGH_PC, form: DW_FORM_ADDR }] }, DwAbbrev { tag: DW_TAG_MEMBER, children: DW_CHILDREN_NO, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }, DwAttrForm { attr: DW_AT_DATA_MEMBER_LOCATION, form: DW_FORM_UDATA }, DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR }, DwAttrForm { attr: DW_AT_GO_EMBEDDED_FIELD, form: DW_FORM_FLAG }] }, DwAbbrev { tag: DW_TAG_FORMAL_PARAMETER, children: DW_CHILDREN_NO, attr: [DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR }] }, DwAbbrev { tag: DW_TAG_FORMAL_PARAMETER, children: DW_CHILDREN_NO, attr: [DwAttrForm { attr: DW_AT_VARIABLE_PARAMETER, form: DW_FORM_FLAG }, DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR }] }, DwAbbrev { tag: DW_TAG_UNSPECIFIED_PARAMETERS, children: DW_CHILDREN_NO, attr: ([DwAttrForm])::with_length(0) }, DwAbbrev { tag: DW_TAG_SUBRANGE_TYPE, children: DW_CHILDREN_NO, attr: [DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR }, DwAttrForm { attr: DW_AT_COUNT, form: DW_FORM_UDATA }] }, DwAbbrev { tag: DW_TAG_UNSPECIFIED_TYPE, children: DW_CHILDREN_NO, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }] }, DwAbbrev { tag: DW_TAG_BASE_TYPE, children: DW_CHILDREN_NO, attr: [
    DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_ENCODING, form: DW_FORM_DATA1 },
    DwAttrForm { attr: DW_AT_BYTE_SIZE, form: DW_FORM_DATA1 },
    DwAttrForm { attr: DW_AT_GO_KIND, form: DW_FORM_DATA1 },
    DwAttrForm { attr: DW_AT_GO_RUNTIME_TYPE, form: DW_FORM_ADDR }
] }, DwAbbrev { tag: DW_TAG_ARRAY_TYPE, children: DW_CHILDREN_YES, attr: [
    DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR },
    DwAttrForm { attr: DW_AT_BYTE_SIZE, form: DW_FORM_UDATA },
    DwAttrForm { attr: DW_AT_GO_KIND, form: DW_FORM_DATA1 },
    DwAttrForm { attr: DW_AT_GO_RUNTIME_TYPE, form: DW_FORM_ADDR }
] }, DwAbbrev { tag: DW_TAG_TYPEDEF, children: DW_CHILDREN_NO, attr: [
    DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR },
    DwAttrForm { attr: DW_AT_GO_KIND, form: DW_FORM_DATA1 },
    DwAttrForm { attr: DW_AT_GO_RUNTIME_TYPE, form: DW_FORM_ADDR },
    DwAttrForm { attr: DW_AT_GO_ELEM, form: DW_FORM_REF_ADDR }
] }, DwAbbrev { tag: DW_TAG_SUBROUTINE_TYPE, children: DW_CHILDREN_YES, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }, DwAttrForm { attr: DW_AT_BYTE_SIZE, form: DW_FORM_UDATA }, DwAttrForm { attr: DW_AT_GO_KIND, form: DW_FORM_DATA1 }, DwAttrForm { attr: DW_AT_GO_RUNTIME_TYPE, form: DW_FORM_ADDR }] }, DwAbbrev { tag: DW_TAG_TYPEDEF, children: DW_CHILDREN_YES, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }, DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR }, DwAttrForm { attr: DW_AT_GO_KIND, form: DW_FORM_DATA1 }, DwAttrForm { attr: DW_AT_GO_RUNTIME_TYPE, form: DW_FORM_ADDR }] }, DwAbbrev { tag: DW_TAG_TYPEDEF, children: DW_CHILDREN_NO, attr: [
    DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR },
    DwAttrForm { attr: DW_AT_GO_KIND, form: DW_FORM_DATA1 },
    DwAttrForm { attr: DW_AT_GO_RUNTIME_TYPE, form: DW_FORM_ADDR },
    DwAttrForm { attr: DW_AT_GO_KEY, form: DW_FORM_REF_ADDR },
    DwAttrForm { attr: DW_AT_GO_ELEM, form: DW_FORM_REF_ADDR }
] }, DwAbbrev { tag: DW_TAG_POINTER_TYPE, children: DW_CHILDREN_NO, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }, DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR }, DwAttrForm { attr: DW_AT_GO_KIND, form: DW_FORM_DATA1 }, DwAttrForm { attr: DW_AT_GO_RUNTIME_TYPE, form: DW_FORM_ADDR }] }, DwAbbrev { tag: DW_TAG_POINTER_TYPE, children: DW_CHILDREN_NO, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }, DwAttrForm { attr: DW_AT_GO_RUNTIME_TYPE, form: DW_FORM_ADDR }] }, DwAbbrev { tag: DW_TAG_STRUCTURE_TYPE, children: DW_CHILDREN_YES, attr: [
    DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING },
    DwAttrForm { attr: DW_AT_BYTE_SIZE, form: DW_FORM_UDATA },
    DwAttrForm { attr: DW_AT_GO_KIND, form: DW_FORM_DATA1 },
    DwAttrForm { attr: DW_AT_GO_RUNTIME_TYPE, form: DW_FORM_ADDR },
    DwAttrForm { attr: DW_AT_GO_ELEM, form: DW_FORM_REF_ADDR }
] }, DwAbbrev { tag: DW_TAG_STRUCTURE_TYPE, children: DW_CHILDREN_YES, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }, DwAttrForm { attr: DW_AT_BYTE_SIZE, form: DW_FORM_UDATA }, DwAttrForm { attr: DW_AT_GO_KIND, form: DW_FORM_DATA1 }, DwAttrForm { attr: DW_AT_GO_RUNTIME_TYPE, form: DW_FORM_ADDR }] }, DwAbbrev { tag: DW_TAG_STRUCTURE_TYPE, children: DW_CHILDREN_YES, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }, DwAttrForm { attr: DW_AT_BYTE_SIZE, form: DW_FORM_UDATA }, DwAttrForm { attr: DW_AT_GO_KIND, form: DW_FORM_DATA1 }, DwAttrForm { attr: DW_AT_GO_RUNTIME_TYPE, form: DW_FORM_ADDR }] }, DwAbbrev { tag: DW_TAG_TYPEDEF, children: DW_CHILDREN_NO, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }, DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR }] }, DwAbbrev { tag: DW_TAG_TYPEDEF, children: DW_CHILDREN_NO, attr: [DwAttrForm { attr: DW_AT_NAME, form: DW_FORM_STRING }, DwAttrForm { attr: DW_AT_TYPE, form: DW_FORM_REF_ADDR }, DwAttrForm { attr: DW_AT_GO_DICT_INDEX, form: DW_FORM_UDATA }] }]

// get_abbrev returns the contents of the .debug_abbrev section.
export function get_abbrev() -> [byte] {
    let abbrevs_1 = abbrevs()
    let mutable buf: [byte] = nil
    {
        let mutable i = 1
        while i < abbrevs_1.length() {
            buf = append_uleb128(buf, i as uint64)
            buf = append_uleb128(buf, abbrevs_1[i].tag as uint64)
            buf = buf.appending(abbrevs_1[i].children)
            for f in abbrevs_1[i].attr {
                buf = append_uleb128(buf, f.attr as uint64)
                buf = append_uleb128(buf, f.form as uint64)
            }
            buf = buf.appending_all([0, 0])
            i += 1
        }
    }
    return buf.appending(0)
}

// DWAttr represents an attribute of a DWDie.
// For DW_CLS_string and _block, value should contain the length, and
// data the data, for _reference, value is 0 and data is a DWDie* to
// the referenced instance, for all others, value is the whole thing
// and data is null.
export struct DWAttr {
    export link: &DWAttr,
    export atr: uint16,
    export cls: uint8,
    export value: int64,
    export data: any,
}

// DWDie represents a DWARF debug info entry.
export struct DWDie {
    export abbrev: integer,
    export link: &DWDie,
    export child: &DWDie,
    export attr: &DWAttr,
    export sym: Sym,
}

function putattr(ctxt: Context, s: Sym, abbrev: integer, form: integer, cls: integer, mutable value: int64, data: any) -> Error {
    when form is {
        DW_FORM_ADDR => {
            if data == nil and value == 0 {
                ctxt.add_int(s, ctxt.ptr_size(), 0)
                break
            }
            if cls == DW_CLS_GO_TYPEREF {
                ctxt.add_section_offset(s, ctxt.ptr_size(), data, value)
                break
            }
            ctxt.add_address(s, data, value)
        }
        DW_FORM_BLOCK1 => {
            if cls == DW_CLS_ADDRESS {
                ctxt.add_int(s, 1, (1 + ctxt.ptr_size()) as int64)
                ctxt.add_int(s, 1, DW_OP_ADDR)
                ctxt.add_address(s, data, 0)
                break
            }
            value &= 0xff
            ctxt.add_int(s, 1, value)
            let p = assert_as<[byte]>(data)[..<value]
            ctxt.add_bytes(s, p)
        }
        DW_FORM_BLOCK2 => {
            value &= 0xffff
            ctxt.add_int(s, 2, value)
            let p = assert_as<[byte]>(data)[..<value]
            ctxt.add_bytes(s, p)
        }
        DW_FORM_BLOCK4 => {
            value &= 0xffffffff
            ctxt.add_int(s, 4, value)
            let p = assert_as<[byte]>(data)[..<value]
            ctxt.add_bytes(s, p)
        }
        DW_FORM_BLOCK => {
            uleb128put(ctxt, s, value)
            let p = assert_as<[byte]>(data)[..<value]
            ctxt.add_bytes(s, p)
        }
        DW_FORM_DATA1 => {
            ctxt.add_int(s, 1, value)
        }
        DW_FORM_DATA2 => {
            ctxt.add_int(s, 2, value)
        }
        DW_FORM_DATA4 => {
            if cls == DW_CLS_PTR {
                ctxt.add_dwarf_addr_section_offset(s, data, value)
                break
            }
            ctxt.add_int(s, 4, value)
        }
        DW_FORM_DATA8 => {
            ctxt.add_int(s, 8, value)
        }
        DW_FORM_SDATA => {
            sleb128put(ctxt, s, value)
        }
        DW_FORM_UDATA => {
            uleb128put(ctxt, s, value)
        }
        DW_FORM_STRING => {
            let str = assert_as<string>(data)
            ctxt.add_string(s, str)
            {
                let mutable i = str.length() as int64
                while i < value {
                    ctxt.add_int(s, 1, 0)
                    i += 1
                }
            }
        }
        DW_FORM_FLAG => {
            if value != 0 {
                ctxt.add_int(s, 1, 1)
            } else {
                ctxt.add_int(s, 1, 0)
            }
        }
        DW_FORM_REF_ADDR => {
            if data == nil {
                return fmt::errorf("dwarf: null reference in %d", abbrev)
            }
            ctxt.add_dwarf_addr_section_offset(s, data, value)
        }
        DW_FORM_SEC_OFFSET => {
            if data == nil {
                return fmt::errorf("dwarf: null reference in %d", abbrev)
            }
            ctxt.add_dwarf_addr_section_offset(s, data, value)
        }
        DW_FORM_ADDRX => {
            ctxt.add_indirect_text_ref(s, data)
        }
        DW_FORM_REF1 | DW_FORM_REF2 | DW_FORM_REF4 | DW_FORM_REF8 | DW_FORM_REF_UDATA | DW_FORM_STRP | DW_FORM_INDIRECT => {
            return fmt::errorf("dwarf: unsupported attribute form %d / class %d", form, cls)
        }
        _ => {
            return fmt::errorf("dwarf: unsupported attribute form %d / class %d", form, cls)
        }
    }
    return nil
}

// put_attrs writes the attributes for a DIE to symbol 's'.
// Note that we can (and do) add arbitrary attributes to a DIE, but
// only the ones actually listed in the Abbrev will be written out.
export function put_attrs(ctxt: Context, s: Sym, abbrev: integer, attr: &DWAttr) {
    let abbrevs_1 = abbrevs()
    label 'outer:
    for f in abbrevs_1[abbrev].attr {
        {
            let mutable ap = attr
            while ap != nil {
                if ap.atr == f.attr {
                    putattr(ctxt, s, abbrev, f.form as integer, ap.cls as integer, ap.value, ap.data)
                    continue 'outer
                }
                ap = ap.link
            }
        }
        putattr(ctxt, s, abbrev, f.form as integer, 0, 0, nil)
    }
}

// has_children reports whether 'die' uses an abbrev that supports children.
export function has_children(die: &DWDie) -> boolean {
    let abbrevs_1 = abbrevs()
    return abbrevs_1[die.abbrev].children != 0
}

// put_int_const writes a DIE for an integer constant
export function put_int_const(ctxt: Context, info: Sym, typ: Sym, name: string, val: int64) {
    uleb128put(ctxt, info, DW_ABRV_INT_CONSTANT)
    putattr(ctxt, info, DW_ABRV_INT_CONSTANT, DW_FORM_STRING, DW_CLS_STRING, name.length() as int64, name)
    putattr(ctxt, info, DW_ABRV_INT_CONSTANT, DW_FORM_REF_ADDR, DW_CLS_REFERENCE, 0, typ)
    putattr(ctxt, info, DW_ABRV_INT_CONSTANT, DW_FORM_SDATA, DW_CLS_CONSTANT, val, nil)
}

// put_global writes a DIE for a global variable.
export function put_global(ctxt: Context, info: Sym, typ: Sym, gvar: Sym, name: string) {
    uleb128put(ctxt, info, DW_ABRV_VARIABLE)
    putattr(ctxt, info, DW_ABRV_VARIABLE, DW_FORM_STRING, DW_CLS_STRING, name.length() as int64, name)
    putattr(ctxt, info, DW_ABRV_VARIABLE, DW_FORM_BLOCK1, DW_CLS_ADDRESS, 0, gvar)
    putattr(ctxt, info, DW_ABRV_VARIABLE, DW_FORM_REF_ADDR, DW_CLS_REFERENCE, 0, typ)
    putattr(ctxt, info, DW_ABRV_VARIABLE, DW_FORM_FLAG, DW_CLS_FLAG, 1, nil)
}

// put_based_ranges writes a range table to sym. All addresses in ranges are
// relative to some base address, which must be arranged by the caller
// (e.g., with a DW_AT_low_pc attribute, or in a BASE-prefixed range).
export function put_based_ranges(ctxt: Context, sym: Sym, ranges: [Range]) {
    let ps = ctxt.ptr_size()
    for r in ranges {
        ctxt.add_int(sym, ps, r.start)
        ctxt.add_int(sym, ps, r.end)
    }
    ctxt.add_int(sym, ps, 0)
    ctxt.add_int(sym, ps, 0)
}

// put_rng_list_ranges writes a DWARF5-style set of rangelist entries to sym,
// using base as a starting/base address.
export function put_rng_list_ranges(ctxt: Context, sym: Sym, base: Sym, ranges: [Range]) {
    let add_uleb128 = function(v: int64) {
        let mutable b = seven_bit_u(v)
        if b == nil {
            let encbuf: [byte; 20] = ([byte; 20])::zero()
            b = append_uleb128(encbuf[..<0], v as uint64)
        }
        ctxt.add_bytes(sym, b)
    }
    ctxt.add_int(sym, 1, DW_RLE_BASE_ADDRESSX)
    ctxt.add_indirect_text_ref(sym, base)
    for r in ranges {
        ctxt.add_int(sym, 1, DW_RLE_OFFSET_PAIR)
        add_uleb128(r.start)
        add_uleb128(r.end)
    }
    ctxt.add_int(sym, 1, DW_RLE_END_OF_LIST)
}

// FnState.put_ranges writes a range table to s.Ranges.
// All addresses in ranges are relative to s.base.
export function (s: &FnState).put_ranges(ctxt: Context, ranges: [Range]) {
    let ps = ctxt.ptr_size()
    let sym = s.ranges
    let base = s.start_pc
    if buildcfg::experiment.flags.dwarf5 {
        put_rng_list_ranges(ctxt, sym, base, ranges)
        return
    }
    if s.use_bas_entries {
        ctxt.add_int(sym, ps, -1)
        ctxt.add_address(sym, base, 0)
        put_based_ranges(ctxt, sym, ranges)
        return
    }
    for r in ranges {
        ctxt.add_cu_relative_address(sym, base, r.start)
        ctxt.add_cu_relative_address(sym, base, r.end)
    }
    ctxt.add_int(sym, ps, 0)
    ctxt.add_int(sym, ps, 0)
}

// Return TRUE if the inlined call in the specified slot is empty,
// meaning it has a zero-length range (no instructions), and all
// of its children are empty.
function is_empty_inlined_call(slot: integer, mutable calls: &InlCalls) -> boolean {
    let mutable ic = &calls.calls[slot]
    if ic.inl_index == -2 {
        return true
    }
    let mutable live = false
    for k in ic.children {
        if not is_empty_inlined_call(k, calls) {
            live = true
        }
    }
    if ic.ranges.length() > 0 {
        live = true
    }
    if not live {
        ic.inl_index = -2
    }
    return not live
}

// Slot -1:    return top-level inlines.
// Slot >= 0:  return children of that slot.
function inl_children(slot: integer, calls: &InlCalls) -> [integer] {
    let mutable kids: [integer] = nil
    if slot != -1 {
        for k in calls.calls[slot].children {
            if not is_empty_inlined_call(k, calls) {
                kids = kids.appending(k)
            }
        }
    } else {
        {
            let mutable k = 0
            while k < calls.calls.length() {
                if calls.calls[k].root and not is_empty_inlined_call(k, calls) {
                    kids = kids.appending(k)
                }
                k += 1
            }
        }
    }
    return kids
}

function inlined_var_table(inlcalls: &InlCalls) -> {&Var: boolean} {
    let mutable vars = ({&Var: boolean})::new()
    for ic in inlcalls.calls {
        for v in ic.inl_vars {
            vars[v] = true
        }
    }
    return vars
}

// The s.Scopes slice contains variables were originally part of the
// function being emitted, as well as variables that were imported
// from various callee functions during the inlining process. This
// function prunes out any variables from the latter category (since
// they will be emitted as part of DWARF inlined_subroutine DIEs) and
// then generates scopes for vars in the former category.
function put_pruned_scopes(ctxt: Context, mutable s: &FnState, fnabbrev: integer) -> Error {
    if s.scopes.length() == 0 {
        return nil
    }
    let mutable scopes = ([Scope])::with_length_and_capacity(s.scopes.length(), s.scopes.length())
    let pvars = inlined_var_table(&s.inl_calls)
    for (k, s) in s.scopes {
        let mutable pruned = Scope { parent: s.parent, ranges: s.ranges }
        {
            let mutable i = 0
            while i < s.vars.length() {
                let (_, found) = pvars[s.vars[i]]
                if not found {
                    pruned.vars = pruned.vars.appending(s.vars[i])
                }
                i += 1
            }
        }
        slices::sort_func(pruned.vars, by_child_index_cmp)
        scopes[k] = pruned
    }
    s.dict_index_to_offset = putparamtypes(ctxt, s, scopes, fnabbrev)
    let encbuf: [byte; 20] = ([byte; 20])::zero()
    if putscope(ctxt, s, scopes, 0, fnabbrev, encbuf[..<0]) < scopes.length() as int32 {
        return errors::new("multiple toplevel scopes")
    }
    return nil
}

// Emit DWARF attributes and child DIEs for an 'abstract' subprogram.
// The abstract subprogram DIE for a function contains its
// location-independent attributes (name, type, etc). Other instances
// of the function (any inlined copy of it, or the single out-of-line
// 'concrete' instance) will contain a pointer back to this abstract
// DIE (as a space-saving measure, so that name/type etc doesn't have
// to be repeated for each inlined copy).
export function put_abstract_func(ctxt: Context, mutable s: &FnState) -> Error {
    if log_dwarf {
        ctxt.logf("PutAbstractFunc(%v)\n", s.absfn)
    }
    let abbrev = DW_ABRV_FUNCTION_ABSTRACT
    uleb128put(ctxt, s.absfn, abbrev as int64)
    let fullname = s.name
    if strings::has_prefix(s.name, "\"\".") {
        return fmt::errorf("unqualified symbol name: %v", s.name)
    }
    putattr(ctxt, s.absfn, abbrev, DW_FORM_STRING, DW_CLS_STRING, fullname.length() as int64, fullname)
    putattr(ctxt, s.absfn, abbrev, DW_FORM_DATA1, DW_CLS_CONSTANT, DW_INL_INLINED as int64, nil)
    putattr(ctxt, s.absfn, abbrev, DW_FORM_UDATA, DW_CLS_CONSTANT, s.start_pos.rel_line() as int64, nil)
    let mutable ev: int64 = 0
    if s.external {
        ev = 1
    }
    putattr(ctxt, s.absfn, abbrev, DW_FORM_FLAG, DW_CLS_FLAG, ev, 0)
    let mutable flattened: [&Var] = nil
    let mutable offsets: [int32] = nil
    if s.scopes.length() > 0 {
        let pvars = inlined_var_table(&s.inl_calls)
        for scope in s.scopes {
            {
                let mutable i = 0
                while i < scope.vars.length() {
                    let (_, found) = pvars[scope.vars[i]]
                    if found or not scope.vars[i].is_in_abstract {
                        i += 1
                        continue
                    }
                    flattened = flattened.appending(scope.vars[i])
                    i += 1
                }
            }
        }
        if flattened.length() > 0 {
            slices::sort_func(flattened, by_child_index_cmp)
            if log_dwarf {
                ctxt.logf("putAbstractScope(%v): vars:", s.info)
                for (i, v) in flattened {
                    ctxt.logf(" %d:%s", i, v.name)
                }
                ctxt.logf("\n")
            }
            for v in flattened {
                offsets = offsets.appending(ctxt.current_offset(s.absfn) as int32)
                put_abstract_var(ctxt, s.absfn, v)
            }
        }
    }
    ctxt.record_child_die_offsets(s.absfn, flattened, offsets)
    uleb128put(ctxt, s.absfn, 0)
    return nil
}

// dwarf_file_index returns the DWARF file index value for the file associated
// with pos.
function dwarf_file_index(pos: src::Pos) -> int64 {
    return (1 + pos.file_index()) as int64
}

// Emit DWARF attributes and child DIEs for an inlined subroutine. The
// first attribute of an inlined subroutine DIE is a reference back to
// its corresponding 'abstract' DIE (containing location-independent
// attributes such as name, type, etc). Inlined subroutine DIEs can
// have other inlined subroutine DIEs as children.
function put_inlined_func(ctxt: Context, mutable s: &FnState, call_idx: integer) -> Error {
    let ic = s.inl_calls.calls[call_idx]
    let callee = ic.abs_fun_sym
    let mutable abbrev = DW_ABRV_INLINED_SUBROUTINE_RANGES
    if ic.ranges.length() == 1 and not buildcfg::experiment.flags.dwarf5 {
        abbrev = DW_ABRV_INLINED_SUBROUTINE
    }
    uleb128put(ctxt, s.info, abbrev as int64)
    if log_dwarf {
        ctxt.logf("putInlinedFunc(callee=%v,abbrev=%d)\n", callee, abbrev)
    }
    putattr(ctxt, s.info, abbrev, DW_FORM_REF_ADDR, DW_CLS_REFERENCE, 0, callee)
    if abbrev == DW_ABRV_INLINED_SUBROUTINE_RANGES {
        putattr(ctxt, s.info, abbrev, DW_FORM_SEC_OFFSET, DW_CLS_PTR, ctxt.size(s.ranges), s.ranges)
        s.put_ranges(ctxt, ic.ranges)
    } else {
        let st = ic.ranges[0].start
        let en = ic.ranges[0].end
        emit_hi_lo_pc(ctxt, abbrev, s, st, en)
    }
    putattr(ctxt, s.info, abbrev, DW_FORM_DATA4, DW_CLS_CONSTANT, dwarf_file_index(ic.call_pos), nil)
    let form = expand_pseudo_form(DW_FORM_UDATA_PSEUDO) as integer
    putattr(ctxt, s.info, abbrev, form, DW_CLS_CONSTANT, ic.call_pos.rel_line() as int64, nil)
    let vars = ic.inl_vars
    slices::sort_func(vars, by_child_index_cmp)
    let inl_index = ic.inl_index
    let encbuf: [byte; 20] = ([byte; 20])::zero()
    for v in vars {
        if not v.is_in_abstract {
            continue
        }
        putvar(ctxt, s, v, callee, abbrev, inl_index, encbuf[..<0])
    }
    for sib in inl_children(call_idx, &s.inl_calls) {
        let err = put_inlined_func(ctxt, s, sib)
        if err != nil {
            return err
        }
    }
    uleb128put(ctxt, s.info, 0)
    return nil
}

function emit_hi_lo_pc(ctxt: Context, abbrev: integer, fns: &FnState, st: int64, en: int64) {
    if buildcfg::experiment.flags.dwarf5 {
        putattr(ctxt, fns.info, abbrev, DW_FORM_ADDRX, DW_CLS_CONSTANT, st, fns.start_pc)
        putattr(ctxt, fns.info, abbrev, DW_FORM_UDATA, DW_CLS_CONSTANT, en, 0)
    } else {
        putattr(ctxt, fns.info, abbrev, DW_FORM_ADDR, DW_CLS_ADDRESS, st, fns.start_pc)
        putattr(ctxt, fns.info, abbrev, DW_FORM_ADDR, DW_CLS_ADDRESS, en, fns.start_pc)
    }
}

// Emit DWARF attributes and child DIEs for a 'concrete' subprogram,
// meaning the out-of-line copy of a function that was inlined at some
// point during the compilation of its containing package. The first
// attribute for a concrete DIE is a reference to the 'abstract' DIE
// for the function (which holds location-independent attributes such
// as name, type), then the remainder of the attributes are specific
// to this instance (location, frame base, etc).
export function put_concrete_func(ctxt: Context, mutable s: &FnState, is_wrapper: boolean, fncount: integer) -> Error {
    if log_dwarf {
        ctxt.logf("PutConcreteFunc(%v)\n", s.info)
    }
    let mutable abbrev = DW_ABRV_FUNCTION_CONCRETE
    if is_wrapper {
        abbrev = DW_ABRV_WRAPPER_CONCRETE
    }
    uleb128put(ctxt, s.info, abbrev as int64)
    putattr(ctxt, s.info, abbrev, DW_FORM_REF_ADDR, DW_CLS_REFERENCE, 0, s.absfn)
    emit_hi_lo_pc(ctxt, abbrev, s, 0, s.size)
    putattr(ctxt, s.info, abbrev, DW_FORM_BLOCK1, DW_CLS_BLOCK, 1, ([byte]) { DW_OP_CALL_FRAME_CFA })
    if is_wrapper {
        putattr(ctxt, s.info, abbrev, DW_FORM_FLAG, DW_CLS_FLAG, 1 as int64, 0)
    }
    {
        let err = put_pruned_scopes(ctxt, s, abbrev)
        if err != nil {
            return err
        }
    }
    for sib in inl_children(-1, &s.inl_calls) {
        let err = put_inlined_func(ctxt, s, sib)
        if err != nil {
            return err
        }
    }
    uleb128put(ctxt, s.info, 0)
    return nil
}

// Emit DWARF attributes and child DIEs for a subprogram. Here
// 'default' implies that the function in question was not inlined
// when its containing package was compiled (hence there is no need to
// emit an abstract version for it to use as a base for inlined
// routine records).
export function put_default_func(ctxt: Context, mutable s: &FnState, is_wrapper: boolean) -> Error {
    if log_dwarf {
        ctxt.logf("PutDefaultFunc(%v)\n", s.info)
    }
    let mutable abbrev = DW_ABRV_FUNCTION
    if is_wrapper {
        abbrev = DW_ABRV_WRAPPER
    }
    uleb128put(ctxt, s.info, abbrev as int64)
    let name = s.name
    if strings::has_prefix(name, "\"\".") {
        return fmt::errorf("unqualified symbol name: %v", name)
    }
    putattr(ctxt, s.info, DW_ABRV_FUNCTION, DW_FORM_STRING, DW_CLS_STRING, name.length() as int64, name)
    emit_hi_lo_pc(ctxt, abbrev, s, 0, s.size)
    putattr(ctxt, s.info, abbrev, DW_FORM_BLOCK1, DW_CLS_BLOCK, 1, ([byte]) { DW_OP_CALL_FRAME_CFA })
    if is_wrapper {
        putattr(ctxt, s.info, abbrev, DW_FORM_FLAG, DW_CLS_FLAG, 1 as int64, 0)
    } else {
        putattr(ctxt, s.info, abbrev, DW_FORM_DATA4, DW_CLS_CONSTANT, dwarf_file_index(s.start_pos), nil)
        putattr(ctxt, s.info, abbrev, DW_FORM_UDATA, DW_CLS_CONSTANT, s.start_pos.rel_line() as int64, nil)
        let mutable ev: int64 = 0
        if s.external {
            ev = 1
        }
        putattr(ctxt, s.info, abbrev, DW_FORM_FLAG, DW_CLS_FLAG, ev, 0)
    }
    {
        let err = put_pruned_scopes(ctxt, s, abbrev)
        if err != nil {
            return err
        }
    }
    for sib in inl_children(-1, &s.inl_calls) {
        let err = put_inlined_func(ctxt, s, sib)
        if err != nil {
            return err
        }
    }
    uleb128put(ctxt, s.info, 0)
    return nil
}

// putparamtypes writes typedef DIEs for any parametric types that are used by this function.
function putparamtypes(ctxt: Context, s: &FnState, scopes: [Scope], fnabbrev: integer) -> [int64] {
    if fnabbrev == DW_ABRV_FUNCTION_CONCRETE {
        return nil
    }
    let mutable max_dict_index = 0 as uint16
    for i in 0..<scopes.length() {
        for v in scopes[i].vars {
            if v.dict_index > max_dict_index {
                max_dict_index = v.dict_index
            }
        }
    }
    if max_dict_index == 0 {
        return nil
    }
    let mutable dict_index_to_offset = ([int64])::with_length(max_dict_index)
    for i in 0..<scopes.length() {
        for v in scopes[i].vars {
            if v.dict_index == 0 or dict_index_to_offset[v.dict_index - 1] != 0 {
                continue
            }
            dict_index_to_offset[v.dict_index - 1] = ctxt.current_offset(s.info)
            uleb128put(ctxt, s.info, DW_ABRV_DICT_INDEX as int64)
            let n = fmt::sprintf(".param%d", v.dict_index - 1)
            putattr(ctxt, s.info, DW_ABRV_DICT_INDEX, DW_FORM_STRING, DW_CLS_STRING, n.length() as int64, n)
            putattr(ctxt, s.info, DW_ABRV_DICT_INDEX, DW_FORM_REF_ADDR, DW_CLS_REFERENCE, 0, v.type)
            putattr(ctxt, s.info, DW_ABRV_DICT_INDEX, DW_FORM_UDATA, DW_CLS_CONSTANT, (v.dict_index - 1) as int64, nil)
        }
    }
    return dict_index_to_offset
}

function putscope(ctxt: Context, mutable s: &FnState, scopes: [Scope], mutable curscope: int32, fnabbrev: integer, encbuf: [byte]) -> int32 {
    if log_dwarf {
        ctxt.logf("putscope(%v,%d): vars:", s.info, curscope)
        for (i, v) in scopes[curscope].vars {
            ctxt.logf(" %d:%d:%s", i, v.child_index, v.name)
        }
        ctxt.logf("\n")
    }
    for v in scopes[curscope].vars {
        putvar(ctxt, s, v, s.absfn, fnabbrev, -1, encbuf)
    }
    let this = curscope
    curscope += 1
    while curscope < scopes.length() as int32 {
        let scope = scopes[curscope]
        if scope.parent != this {
            return curscope
        }
        if scopes[curscope].vars.length() == 0 {
            curscope = putscope(ctxt, s, scopes, curscope, fnabbrev, encbuf)
            continue
        }
        if scope.ranges.length() == 1 and not buildcfg::experiment.flags.dwarf5 {
            uleb128put(ctxt, s.info, DW_ABRV_LEXICAL_BLOCK_SIMPLE)
            putattr(ctxt, s.info, DW_ABRV_LEXICAL_BLOCK_SIMPLE, DW_FORM_ADDR, DW_CLS_ADDRESS, scope.ranges[0].start, s.start_pc)
            putattr(ctxt, s.info, DW_ABRV_LEXICAL_BLOCK_SIMPLE, DW_FORM_ADDR, DW_CLS_ADDRESS, scope.ranges[0].end, s.start_pc)
        } else {
            uleb128put(ctxt, s.info, DW_ABRV_LEXICAL_BLOCK_RANGES)
            putattr(ctxt, s.info, DW_ABRV_LEXICAL_BLOCK_RANGES, DW_FORM_SEC_OFFSET, DW_CLS_PTR, ctxt.size(s.ranges), s.ranges)
            s.put_ranges(ctxt, scope.ranges)
        }
        curscope = putscope(ctxt, s, scopes, curscope, fnabbrev, encbuf)
        uleb128put(ctxt, s.info, 0)
    }
    return curscope
}

function concrete_var(fnabbrev: integer, v: &Var) -> boolean {
    let mutable concrete = true
    when fnabbrev is {
        DW_ABRV_FUNCTION | DW_ABRV_WRAPPER => {
            concrete = false
        }
        DW_ABRV_FUNCTION_CONCRETE | DW_ABRV_WRAPPER_CONCRETE => {
            if not v.is_in_abstract {
                concrete = false
            }
        }
        DW_ABRV_INLINED_SUBROUTINE | DW_ABRV_INLINED_SUBROUTINE_RANGES => {
        }
        _ => {
            panic("should never happen")
        }
    }
    return concrete
}

// Emit DWARF attributes for a variable belonging to an 'abstract' subprogram.
function put_abstract_var(ctxt: Context, info: Sym, v: &Var) {
    let abbrev = put_abstract_var_abbrev(v)
    uleb128put(ctxt, info, abbrev as int64)
    putattr(ctxt, info, abbrev, DW_FORM_STRING, DW_CLS_STRING, v.name.length() as int64, v.name)
    if v.tag == DW_TAG_FORMAL_PARAMETER {
        let mutable is_return: int64 = 0
        if v.is_return_value {
            is_return = 1
        }
        putattr(ctxt, info, abbrev, DW_FORM_FLAG, DW_CLS_FLAG, is_return, nil)
    }
    if v.tag == DW_TAG_VARIABLE {
        putattr(ctxt, info, abbrev, DW_FORM_UDATA, DW_CLS_CONSTANT, v.decl_line as int64, nil)
    }
    putattr(ctxt, info, abbrev, DW_FORM_REF_ADDR, DW_CLS_REFERENCE, 0, v.type)
}

function putvar(ctxt: Context, s: &FnState, v: &Var, absfn: Sym, fnabbrev: integer, inl_index: integer, encbuf: [byte]) {
    let concrete = concrete_var(fnabbrev, v)
    let has_parametric_type = not concrete and (v.dict_index > 0 and s.dict_index_to_offset != nil and s.dict_index_to_offset[v.dict_index - 1] != 0)
    let with_loclist = v.with_loclist and v.put_location_list != nil
    let abbrev = putvar_abbrev(v, concrete, with_loclist)
    uleb128put(ctxt, s.info, abbrev as int64)
    if concrete {
        putattr(ctxt, s.info, abbrev, DW_FORM_REF_ADDR, DW_CLS_REFERENCE, 0, absfn)
        ctxt.record_dcl_reference(s.info, absfn, v.child_index as integer, inl_index)
    } else {
        let n = v.name
        putattr(ctxt, s.info, abbrev, DW_FORM_STRING, DW_CLS_STRING, n.length() as int64, n)
        if v.tag == DW_TAG_FORMAL_PARAMETER {
            let mutable is_return: int64 = 0
            if v.is_return_value {
                is_return = 1
            }
            putattr(ctxt, s.info, abbrev, DW_FORM_FLAG, DW_CLS_FLAG, is_return, nil)
        }
        putattr(ctxt, s.info, abbrev, DW_FORM_UDATA, DW_CLS_CONSTANT, v.decl_line as int64, nil)
        if has_parametric_type {
            putattr(ctxt, s.info, abbrev, DW_FORM_REF_ADDR, DW_CLS_REFERENCE, s.dict_index_to_offset[v.dict_index - 1], s.info)
        } else {
            putattr(ctxt, s.info, abbrev, DW_FORM_REF_ADDR, DW_CLS_REFERENCE, 0, v.type)
        }
        if v.closure_offset > 0 {
            putattr(ctxt, s.info, abbrev, DW_FORM_UDATA, DW_CLS_CONSTANT, v.closure_offset, nil)
        }
    }
    if with_loclist {
        putattr(ctxt, s.info, abbrev, DW_FORM_SEC_OFFSET, DW_CLS_PTR, ctxt.size(s.loc), s.loc)
        v.put_location_list(s.loc, s.start_pc)
    } else {
        let mutable loc = encbuf[..<0]
        when {
            v.with_loclist => {
                break
            }
            v.stack_offset == 0 => {
                loc = loc.appending(DW_OP_CALL_FRAME_CFA)
            }
            _ => {
                loc = loc.appending(DW_OP_FBREG)
                loc = append_sleb128(loc, v.stack_offset as int64)
            }
        }
        putattr(ctxt, s.info, abbrev, DW_FORM_BLOCK1, DW_CLS_BLOCK, loc.length() as int64, loc)
    }
}

// by_child_index_cmp compares two *dwarf.Var by child index.
function by_child_index_cmp(a: &Var, b: &Var) -> integer {
    return cmp::compare(a.child_index, b.child_index)
}

// is_dwarf_enabled_on_aix_ld returns true if DWARF is possible on the
// current extld.
// AIX ld doesn't support DWARF with -bnoobjreorder with version
// prior to 7.2.2.
export function is_dwarf_enabled_on_aix_ld(extld: [string]) -> (boolean, Error) {
    let name = extld[0]
    let mutable args = extld[1..]
    args = args.appending("-Wl,-V")
    let (mutable out, err) = exec::command(name, args...).combined_output()
    if err != nil {
        if not bytes::contains(out, "0711-317" as [byte]) {
            return (false, fmt::errorf("%s -Wl,-V failed: %v\n%s", extld, err, out))
        }
    }
    out = bytes::trim_prefix(out, "/usr/bin/ld: LD " as [byte])
    let vers = bytes::split(out, "(" as [byte])[0] as string
    let subvers = strings::split(vers, ".")
    if subvers.length() != 3 {
        return (false, fmt::errorf("cannot parse %s -Wl,-V (%s): %v\n", extld, out, err))
    }
    {
        let (v, err) = strconv::atoi(subvers[0])
        if err != nil or v < 7 {
            return (false, nil)
        } else if v > 7 {
            return (true, nil)
        }
    }
    {
        let (v, err) = strconv::atoi(subvers[1])
        if err != nil or v < 2 {
            return (false, nil)
        } else if v > 2 {
            return (true, nil)
        }
    }
    {
        let (v, err) = strconv::atoi(subvers[2])
        if err != nil or v < 2 {
            return (false, nil)
        }
    }
    return (true, nil)
}
