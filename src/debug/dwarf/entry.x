// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// DWARF debug information entry parser.
// An entry is a sequence of data items of a given format.
// The first word in the entry is an index into what DWARF
// calls the ``abbreviation table.''  An abbreviation is really
// just a type descriptor: it's an array of attribute tag/value format pairs.

// Translated from go1.27.5 src/debug/dwarf/entry.go
module dwarf

import encoding.binary
import errors
import fmt
import strconv

// a single entry's description: a sequence of attributes
struct Abbrev {
    tag: Tag,
    children: boolean,
    field: [Afield],
}

struct Afield {
    attr: Attr,
    fmt: Format,
    class: Class,
    val: int64,
}

// a map from entry format ids to their descriptions
type AbbrevTable = {uint32: Abbrev}

// Data.parse_abbrev returns the abbreviation table that starts at byte off
// in the .debug_abbrev section.
function (mutable d: &Data).parse_abbrev(off: uint64, vers: integer) -> (AbbrevTable, Error) {
    {
        let (m, ok) = d.abbrev_cache[off]
        if ok {
            return (m, nil)
        }
    }
    let mutable data = d.abbrev
    if off > data.length() as uint64 {
        data = nil
    } else {
        data = data[off..]
    }
    let mutable b = make_buf(d, UnknownFormat {}, "abbrev", 0, data)
    let mutable m = AbbrevTable::new()
    loop {
        let id = b.uint() as uint32
        if id == 0 {
            break
        }
        let mutable n = 0
        let mutable b1 = b
        b1.uint()
        b1.uint8()
        loop {
            let tag = b1.uint()
            let fmt = b1.uint()
            if tag == 0 and fmt == 0 {
                break
            }
            if fmt as Format == FORM_IMPLICIT_CONST {
                b1.int()
            }
            n += 1
        }
        if b1.err != nil {
            return (nil, b1.err)
        }
        let mutable a = Abbrev {}
        a.tag = b.uint() as Tag
        a.children = b.uint8() != 0
        a.field = ([Afield])::with_length(n)
        for i in 0..<a.field.length() {
            a.field[i].attr = b.uint() as Attr
            a.field[i].fmt = b.uint() as Format
            a.field[i].class = form_to_class(a.field[i].fmt, a.field[i].attr, vers, &b)
            if a.field[i].fmt == FORM_IMPLICIT_CONST {
                a.field[i].val = b.int()
            }
        }
        b.uint()
        b.uint()
        m[id] = a
    }
    if b.err != nil {
        return (nil, b.err)
    }
    d.abbrev_cache[off] = m
    return (m, nil)
}

// attr_is_exprloc indicates attributes that allow exprloc values that
// are encoded as block values in DWARF 2 and 3. See DWARF 4, Figure
// 20.
let attr_is_exprloc = {
    ATTR_LOCATION: true,
    ATTR_BYTE_SIZE: true,
    ATTR_BIT_OFFSET: true,
    ATTR_BIT_SIZE: true,
    ATTR_STRING_LENGTH: true,
    ATTR_LOWER_BOUND: true,
    ATTR_RETURN_ADDR: true,
    ATTR_STRIDE_SIZE: true,
    ATTR_UPPER_BOUND: true,
    ATTR_COUNT: true,
    ATTR_DATA_MEMBER_LOC: true,
    ATTR_FRAME_BASE: true,
    ATTR_SEGMENT: true,
    ATTR_STATIC_LINK: true,
    ATTR_USE_LOCATION: true,
    ATTR_VTABLE_ELEM_LOC: true,
    ATTR_ALLOCATED: true,
    ATTR_ASSOCIATED: true,
    ATTR_DATA_LOCATION: true,
    ATTR_STRIDE: true,
}

// attr_ptr_class indicates the *ptr class of attributes that have
// encoding formSecOffset in DWARF 4 or formData* in DWARF 2 and 3.
let attr_ptr_class = {
    ATTR_LOCATION: CLASS_LOC_LIST_PTR,
    ATTR_STMT_LIST: CLASS_LINE_PTR,
    ATTR_STRING_LENGTH: CLASS_LOC_LIST_PTR,
    ATTR_RETURN_ADDR: CLASS_LOC_LIST_PTR,
    ATTR_START_SCOPE: CLASS_RANGE_LIST_PTR,
    ATTR_DATA_MEMBER_LOC: CLASS_LOC_LIST_PTR,
    ATTR_FRAME_BASE: CLASS_LOC_LIST_PTR,
    ATTR_MACRO_INFO: CLASS_MAC_PTR,
    ATTR_SEGMENT: CLASS_LOC_LIST_PTR,
    ATTR_STATIC_LINK: CLASS_LOC_LIST_PTR,
    ATTR_USE_LOCATION: CLASS_LOC_LIST_PTR,
    ATTR_VTABLE_ELEM_LOC: CLASS_LOC_LIST_PTR,
    ATTR_RANGES: CLASS_RANGE_LIST_PTR,
    ATTR_STR_OFFSETS_BASE: CLASS_STR_OFFSETS_PTR,
    ATTR_ADDR_BASE: CLASS_ADDR_PTR,
    ATTR_RNGLISTS_BASE: CLASS_RNG_LISTS_PTR,
    ATTR_LOCLISTS_BASE: CLASS_LOC_LIST_PTR,
}

// form_to_class returns the DWARF 4 Class for the given form. If the
// DWARF version is less then 4, it will disambiguate some forms
// depending on the attribute.
function form_to_class(form: Format, attr: Attr, vers: integer, mutable b: &Buf) -> Class {
    when form is {
        FORM_INDIRECT => {
            return CLASS_UNKNOWN
        }
        FORM_ADDR | FORM_ADDRX | FORM_ADDRX1 | FORM_ADDRX2 | FORM_ADDRX3 | FORM_ADDRX4 => {
            return CLASS_ADDRESS
        }
        FORM_DWARF_BLOCK1 | FORM_DWARF_BLOCK2 | FORM_DWARF_BLOCK4 | FORM_DWARF_BLOCK => {
            if attr_is_exprloc[attr] {
                return CLASS_EXPR_LOC
            }
            return CLASS_BLOCK
        }
        FORM_DATA1 | FORM_DATA2 | FORM_DATA4 | FORM_DATA8 | FORM_SDATA | FORM_UDATA | FORM_DATA16 | FORM_IMPLICIT_CONST => {
            {
                let (class_val, ok) = attr_ptr_class[attr]
                if vers < 4 and ok {
                    return class_val
                }
            }
            return CLASS_CONSTANT
        }
        FORM_FLAG | FORM_FLAG_PRESENT => {
            return CLASS_FLAG
        }
        FORM_REF_ADDR | FORM_REF1 | FORM_REF2 | FORM_REF4 | FORM_REF8 | FORM_REF_UDATA | FORM_REF_SUP4 | FORM_REF_SUP8 => {
            return CLASS_REFERENCE
        }
        FORM_REF_SIG8 => {
            return CLASS_REFERENCE_SIG
        }
        FORM_STRING | FORM_STRP | FORM_STRX | FORM_STRP_SUP | FORM_LINE_STRP | FORM_STRX1 | FORM_STRX2 | FORM_STRX3 | FORM_STRX4 => {
            return CLASS_STRING
        }
        FORM_SEC_OFFSET => {
            {
                let (class_val, ok) = attr_ptr_class[attr]
                if ok {
                    return class_val
                }
            }
            return CLASS_UNKNOWN
        }
        FORM_EXPRLOC => {
            return CLASS_EXPR_LOC
        }
        FORM_GNU_REF_ALT => {
            return CLASS_REFERENCE_ALT
        }
        FORM_GNU_STRP_ALT => {
            return CLASS_STRING_ALT
        }
        FORM_LOCLISTX => {
            return CLASS_LOC_LIST
        }
        FORM_RNGLISTX => {
            return CLASS_RNG_LIST
        }
        _ => {
            b.error("cannot determine class of unknown attribute form")
            return 0
        }
    }
}

// An Entry is a sequence of attribute/value pairs.
export struct Entry {
    export offset: Offset,
    export tag: Tag,
    export children: boolean,
    export field: [Field],
}

// A Field is a single attribute/value pair in an `Entry`.
// A value can be one of several "attribute classes" defined by DWARF.
// The Go types corresponding to each class are:
// DWARF class       Go type        Class
// -----------       -------        -----
// address           uint64         ClassAddress
// block             [byte]         ClassBlock
// constant          int64          ClassConstant
// flag              bool           ClassFlag
// reference
// to info         dwarf.Offset   ClassReference
// to type unit    uint64         ClassReferenceSig
// string            string         ClassString
// exprloc           [byte]         ClassExprLoc
// lineptr           int64          ClassLinePtr
// loclistptr        int64          ClassLocListPtr
// macptr            int64          ClassMacPtr
// rangelistptr      int64          ClassRangeListPtr
// For unrecognized or vendor-defined attributes, `Class` may be
// `CLASS_UNKNOWN`.
export struct Field {
    export attr: Attr,
    export val: any,
    export class: Class,
}

// A Class is the DWARF 4 class of an attribute value.
// In general, a given attribute's value may take on one of several
// possible classes defined by DWARF, each of which leads to a
// slightly different interpretation of the attribute.
// DWARF version 4 distinguishes attribute value classes more finely
// than previous versions of DWARF. The reader will disambiguate
// coarser classes from earlier versions of DWARF into the appropriate
// DWARF 4 class. For example, DWARF 2 uses "constant" for constants
// as well as all types of section offsets, but the reader will
// canonicalize attributes in DWARF 2 files that refer to section
// offsets to one of the Class*Ptr classes, even though these classes
// were only defined in DWARF 3.
export type Class = integer

// CLASS_UNKNOWN represents values of unknown DWARF class.
export const CLASS_UNKNOWN: Class = 0

// CLASS_ADDRESS represents values of type uint64 that are
// addresses on the target machine.
export const CLASS_ADDRESS: Class = 1

// CLASS_BLOCK represents values of type [byte] whose
// interpretation depends on the attribute.
export const CLASS_BLOCK: Class = 2

// CLASS_CONSTANT represents values of type int64 that are
// constants. The interpretation of this constant depends on
// the attribute.
export const CLASS_CONSTANT: Class = 3

// CLASS_EXPR_LOC represents values of type [byte] that contain
// an encoded DWARF expression or location description.
export const CLASS_EXPR_LOC: Class = 4

// CLASS_FLAG represents values of type bool.
export const CLASS_FLAG: Class = 5

// CLASS_LINE_PTR represents values that are an int64 offset
// into the "line" section.
export const CLASS_LINE_PTR: Class = 6

// CLASS_LOC_LIST_PTR represents values that are an int64 offset
// into the "loclist" section.
export const CLASS_LOC_LIST_PTR: Class = 7

// CLASS_MAC_PTR represents values that are an int64 offset into
// the "mac" section.
export const CLASS_MAC_PTR: Class = 8

// CLASS_RANGE_LIST_PTR represents values that are an int64 offset into
// the "rangelist" section.
export const CLASS_RANGE_LIST_PTR: Class = 9

// CLASS_REFERENCE represents values that are an Offset offset
// of an Entry in the info section (for use with Reader.Seek).
// The DWARF specification combines ClassReference and
// ClassReferenceSig into class "reference".
export const CLASS_REFERENCE: Class = 10

// CLASS_REFERENCE_SIG represents values that are a uint64 type
// signature referencing a type Entry.
export const CLASS_REFERENCE_SIG: Class = 11

// CLASS_STRING represents values that are strings. If the
// compilation unit specifies the AttrUseUTF8 flag (strongly
// recommended), the string value will be encoded in UTF-8.
// Otherwise, the encoding is unspecified.
export const CLASS_STRING: Class = 12

// CLASS_REFERENCE_ALT represents values of type int64 that are
// an offset into the DWARF "info" section of an alternate
// object file.
export const CLASS_REFERENCE_ALT: Class = 13

// CLASS_STRING_ALT represents values of type int64 that are an
// offset into the DWARF string section of an alternate object
// file.
export const CLASS_STRING_ALT: Class = 14

// CLASS_ADDR_PTR represents values that are an int64 offset
// into the "addr" section.
export const CLASS_ADDR_PTR: Class = 15

// CLASS_LOC_LIST represents values that are an int64 offset
// into the "loclists" section.
export const CLASS_LOC_LIST: Class = 16

// CLASS_RNG_LIST represents values that are a uint64 offset
// from the base of the "rnglists" section.
export const CLASS_RNG_LIST: Class = 17

// CLASS_RNG_LISTS_PTR represents values that are an int64 offset
// into the "rnglists" section. These are used as the base for
// ClassRngList values.
export const CLASS_RNG_LISTS_PTR: Class = 18

// CLASS_STR_OFFSETS_PTR represents values that are an int64
// offset into the "str_offsets" section.
export const CLASS_STR_OFFSETS_PTR: Class = 19

export function (i: Class).go_string() -> string {
    return "dwarf." + i.string()
}

// Entry.val returns the value associated with attribute `Attr` in `Entry`,
// or nil if there is no such attribute.
// A common idiom is to merge the check for nil return with
// the check that the value has the expected dynamic type, as in:
// v, ok := e.Val(AttrSibling).(int64)
export function (mutable e: &Entry).val(a: Attr) -> any {
    {
        let f = e.attr_field(a)
        if f != nil {
            return f.val
        }
    }
    return nil
}

// Entry.attr_field returns the `Field` associated with attribute `Attr` in
// `Entry`, or nil if there is no such attribute.
export function (mutable e: &Entry).attr_field(a: Attr) -> &Field {
    for (i, f) in e.field {
        if f.attr == a {
            return &e.field[i]
        }
    }
    return nil
}

// An Offset represents the location of an `Entry` within the DWARF info.
// (See `Reader.seek`.)
export type Offset = uint32

// Entry reads a single entry from buf, decoding
// according to the given abbreviation table.
function (mutable b: &Buf).entry(cu: &Entry, mutable u: &UnitType) -> &Entry {
    let atab = u.atable
    let ubase = u.base
    let vers = u.vers
    let off = b.off
    let id = b.uint() as uint32
    if id == 0 {
        return &Entry {}
    }
    let (a, ok) = atab[id]
    if not ok {
        b.error("unknown abbreviation table index")
        return nil
    }
    let mutable e = &Entry { offset: off, tag: a.tag, children: a.children, field: ([Field])::with_length(a.field.length()) }
    let resolve_strx = function(str_base: uint64, mutable off: uint64) -> string {
        off += str_base
        if off as integer as uint64 != off {
            b.error("DW_FORM_strx offset out of range")
        }
        let mutable b1 = make_buf(b.dwarf, b.format, "str_offsets", 0, b.dwarf.str_offsets)
        b1.skip(off as integer)
        let (is64, _) = b.format.dwarf64()
        if is64 {
            off = b1.uint64()
        } else {
            off = b1.uint32() as uint64
        }
        if b1.err != nil {
            b.err = b1.err
            return ""
        }
        if off as integer as uint64 != off {
            b.error("DW_FORM_strx indirect offset out of range")
        }
        b1 = make_buf(b.dwarf, b.format, "str", 0, b.dwarf.str)
        b1.skip(off as integer)
        let val = b1.string()
        if b1.err != nil {
            b.err = b1.err
        }
        return val
    }
    let resolve_rnglistx = function(rnglists_base: uint64, mutable off: uint64) -> uint64 {
        let (is64, _) = b.format.dwarf64()
        if is64 {
            off *= 8
        } else {
            off *= 4
        }
        off += rnglists_base
        if off as integer as uint64 != off {
            b.error("DW_FORM_rnglistx offset out of range")
        }
        let mutable b1 = make_buf(b.dwarf, b.format, "rnglists", 0, b.dwarf.rng_lists)
        b1.skip(off as integer)
        if is64 {
            off = b1.uint64()
        } else {
            off = b1.uint32() as uint64
        }
        if b1.err != nil {
            b.err = b1.err
            return 0
        }
        if off as integer as uint64 != off {
            b.error("DW_FORM_rnglistx indirect offset out of range")
        }
        return rnglists_base + off
    }
    for i in 0..<e.field.length() {
        e.field[i].attr = a.field[i].attr
        e.field[i].class = a.field[i].class
        let mutable fmt = a.field[i].fmt
        if fmt == FORM_INDIRECT {
            fmt = b.uint() as Format
            e.field[i].class = form_to_class(fmt, a.field[i].attr, vers, b)
        }
        let mutable val: any = nil
        when fmt is {
            FORM_ADDR => {
                val = b.addr()
            }
            FORM_ADDRX | FORM_ADDRX1 | FORM_ADDRX2 | FORM_ADDRX3 | FORM_ADDRX4 => {
                let mutable off: uint64 = 0
                when fmt is {
                    FORM_ADDRX => {
                        off = b.uint()
                    }
                    FORM_ADDRX1 => {
                        off = b.uint8() as uint64
                    }
                    FORM_ADDRX2 => {
                        off = b.uint16() as uint64
                    }
                    FORM_ADDRX3 => {
                        off = b.uint24() as uint64
                    }
                    FORM_ADDRX4 => {
                        off = b.uint32() as uint64
                    }
                }
                if b.dwarf.addr == nil {
                    b.error("DW_FORM_addrx with no .debug_addr section")
                }
                if b.err != nil {
                    return nil
                }
                let addr_base = u.addr_base() as int64
                let mutable err: Error = nil
                (val, err) = b.dwarf.debug_addr(b.format, addr_base as uint64, off)
                if err != nil {
                    if b.err == nil {
                        b.err = err
                    }
                    return nil
                }
            }
            FORM_DWARF_BLOCK1 => {
                val = b.bytes(b.uint8() as integer)
            }
            FORM_DWARF_BLOCK2 => {
                val = b.bytes(b.uint16() as integer)
            }
            FORM_DWARF_BLOCK4 => {
                val = b.bytes(b.uint32() as integer)
            }
            FORM_DWARF_BLOCK => {
                val = b.bytes(b.uint() as integer)
            }
            FORM_DATA1 => {
                val = b.uint8() as int64
            }
            FORM_DATA2 => {
                val = b.uint16() as int64
            }
            FORM_DATA4 => {
                val = b.uint32() as int64
            }
            FORM_DATA8 => {
                val = b.uint64() as int64
            }
            FORM_DATA16 => {
                val = b.bytes(16)
            }
            FORM_SDATA => {
                val = b.int()
            }
            FORM_UDATA => {
                val = b.uint() as int64
            }
            FORM_IMPLICIT_CONST => {
                val = a.field[i].val
            }
            FORM_FLAG => {
                val = b.uint8() == 1
            }
            FORM_FLAG_PRESENT => {
                val = true
            }
            FORM_REF_ADDR => {
                let vers = b.format.version()
                if vers == 0 {
                    b.error("unknown version for DW_FORM_ref_addr")
                } else if vers == 2 {
                    val = b.addr() as Offset
                } else {
                    let (is64, known) = b.format.dwarf64()
                    if not known {
                        b.error("unknown size for DW_FORM_ref_addr")
                    } else if is64 {
                        val = b.uint64() as Offset
                    } else {
                        val = b.uint32() as Offset
                    }
                }
            }
            FORM_REF1 => {
                val = (b.uint8() as Offset) + ubase
            }
            FORM_REF2 => {
                val = (b.uint16() as Offset) + ubase
            }
            FORM_REF4 => {
                val = (b.uint32() as Offset) + ubase
            }
            FORM_REF8 => {
                val = (b.uint64() as Offset) + ubase
            }
            FORM_REF_UDATA => {
                val = (b.uint() as Offset) + ubase
            }
            FORM_STRING => {
                val = b.string()
            }
            FORM_STRP | FORM_LINE_STRP => {
                let mutable off: uint64 = 0
                let (is64, known) = b.format.dwarf64()
                if not known {
                    b.error("unknown size for DW_FORM_strp/line_strp")
                } else if is64 {
                    off = b.uint64()
                } else {
                    off = b.uint32() as uint64
                }
                if off as integer as uint64 != off {
                    b.error("DW_FORM_strp/line_strp offset out of range")
                }
                if b.err != nil {
                    return nil
                }
                let mutable b1 = Buf {}
                if fmt == FORM_STRP {
                    b1 = make_buf(b.dwarf, b.format, "str", 0, b.dwarf.str)
                } else {
                    if b.dwarf.line_str.length() == 0 {
                        b.error("DW_FORM_line_strp with no .debug_line_str section")
                        return nil
                    }
                    b1 = make_buf(b.dwarf, b.format, "line_str", 0, b.dwarf.line_str)
                }
                b1.skip(off as integer)
                val = b1.string()
                if b1.err != nil {
                    b.err = b1.err
                    return nil
                }
            }
            FORM_STRX | FORM_STRX1 | FORM_STRX2 | FORM_STRX3 | FORM_STRX4 => {
                let mutable off: uint64 = 0
                when fmt is {
                    FORM_STRX => {
                        off = b.uint()
                    }
                    FORM_STRX1 => {
                        off = b.uint8() as uint64
                    }
                    FORM_STRX2 => {
                        off = b.uint16() as uint64
                    }
                    FORM_STRX3 => {
                        off = b.uint24() as uint64
                    }
                    FORM_STRX4 => {
                        off = b.uint32() as uint64
                    }
                }
                if b.dwarf.str_offsets.length() == 0 {
                    b.error("DW_FORM_strx with no .debug_str_offsets section")
                }
                let (is64, known) = b.format.dwarf64()
                if not known {
                    b.error("unknown offset size for DW_FORM_strx")
                }
                if b.err != nil {
                    return nil
                }
                if is64 {
                    off *= 8
                } else {
                    off *= 4
                }
                let str_base = u.str_offsets_base() as int64
                val = resolve_strx(str_base as uint64, off)
            }
            FORM_STRP_SUP => {
                let (is64, known) = b.format.dwarf64()
                if not known {
                    b.error("unknown size for DW_FORM_strp_sup")
                } else if is64 {
                    val = b.uint64()
                } else {
                    val = b.uint32()
                }
            }
            FORM_SEC_OFFSET | FORM_GNU_REF_ALT | FORM_GNU_STRP_ALT => {
                let (is64, known) = b.format.dwarf64()
                if not known {
                    b.error("unknown size for form 0x" + strconv::format_int(fmt as int64, 16))
                } else if is64 {
                    val = b.uint64() as int64
                } else {
                    val = b.uint32() as int64
                }
            }
            FORM_EXPRLOC => {
                val = b.bytes(b.uint() as integer)
            }
            FORM_REF_SIG8 => {
                val = b.uint64()
            }
            FORM_REF_SUP4 => {
                val = b.uint32()
            }
            FORM_REF_SUP8 => {
                val = b.uint64()
            }
            FORM_LOCLISTX => {
                val = b.uint()
            }
            FORM_RNGLISTX => {
                let off = b.uint()
                let rnglists_base = u.rng_lists_base() as int64
                val = resolve_rnglistx(rnglists_base as uint64, off)
            }
            _ => {
                b.error("unknown entry attr format 0x" + strconv::format_int(fmt as int64, 16))
            }
        }
        e.field[i].val = val
    }
    if b.err != nil {
        return nil
    }
    return e
}

// A Reader allows reading `Entry` structures from a DWARF “info” section.
// The `Entry` structures are arranged in a tree. The `Reader.next` function
// return successive entries from a pre-order traversal of the tree.
// If an entry has children, its Children field will be true, and the children
// follow, terminated by an `Entry` with `Tag` 0.
export struct Reader {
    b: Buf,
    d: &Data,
    err: Error,
    unit: integer,
    last_unit: boolean,
    last_children: boolean,
    last_sibling: Offset,
    cu: &Entry,
}

// Data.reader returns a new Reader for `Data`.
// The reader is positioned at byte offset 0 in the DWARF “info” section.
export function (d: &Data).reader() -> &Reader {
    let mutable r = &Reader { d: d }
    r.seek(0)
    return r
}

// Reader.address_size returns the size in bytes of addresses in the current compilation
// unit.
export function (r: &Reader).address_size() -> integer {
    return r.d.unit[r.unit].asize
}

// Reader.byte_order returns the byte order in the current compilation unit.
export function (r: &Reader).byte_order() -> binary::ByteOrder {
    return r.b.order
}

// Reader.seek positions the `Reader` at offset off in the encoded entry stream.
// Offset 0 can be used to denote the first entry.
export function (mutable r: &Reader).seek(off: Offset) {
    let mutable d = r.d
    r.err = nil
    r.last_children = false
    if off == 0 {
        if d.unit.length() == 0 {
            return
        }
        let u = &d.unit[0]
        r.unit = 0
        r.b = make_buf(r.d, u, "info", u.off, u.data)
        r.collect_dwarf5_base_offsets(u)
        r.cu = nil
        return
    }
    let i = d.offset_to_unit(off)
    if i == -1 {
        r.err = errors::new("offset out of range")
        return
    }
    if i != r.unit {
        r.cu = nil
    }
    let u = &d.unit[i]
    r.unit = i
    r.b = make_buf(r.d, u, "info", off, u.data[off - u.off..])
    r.collect_dwarf5_base_offsets(u)
}

// Reader.maybe_next_unit advances to the next unit if this one is finished.
function (mutable r: &Reader).maybe_next_unit() {
    while r.b.data.length() == 0 and r.unit + 1 < r.d.unit.length() {
        r.next_unit()
    }
}

// Reader.next_unit advances to the next unit.
function (mutable r: &Reader).next_unit() {
    r.unit += 1
    let u = &r.d.unit[r.unit]
    r.b = make_buf(r.d, u, "info", u.off, u.data)
    r.cu = nil
    r.collect_dwarf5_base_offsets(u)
}

function (mutable r: &Reader).collect_dwarf5_base_offsets(mutable u: &UnitType) {
    if u.vers < 5 or u.unit5 != nil {
        return
    }
    u.unit5 = &Unit5 {}
    {
        let err = r.d.collect_dwarf5_base_offsets(u)
        if err != nil {
            r.err = err
        }
    }
}

// Reader.next reads the next entry from the encoded entry stream.
// It returns nil, nil when it reaches the end of the section.
// It returns an error if the current offset is invalid or the data at the
// offset cannot be decoded as a valid `Entry`.
export function (mutable r: &Reader).next() -> (&Entry, Error) {
    if r.err != nil {
        return (nil, r.err)
    }
    r.maybe_next_unit()
    if r.b.data.length() == 0 {
        return (nil, nil)
    }
    let u = &r.d.unit[r.unit]
    let mutable e = r.b.entry(r.cu, u)
    if r.b.err != nil {
        r.err = r.b.err
        return (nil, r.err)
    }
    r.last_unit = false
    if e != nil {
        r.last_children = e.children
        if r.last_children {
            (r.last_sibling, _) = try_as<Offset>(e.val(ATTR_SIBLING))
        }
        if e.tag == TAG_COMPILE_UNIT or e.tag == TAG_PARTIAL_UNIT {
            r.last_unit = true
            r.cu = e
        }
    } else {
        r.last_children = false
    }
    return (e, nil)
}

// Reader.skip_children skips over the child entries associated with
// the last `Entry` returned by `Reader.next`. If that `Entry` did not have
// children or `Reader.next` has not been called, SkipChildren is a no-op.
export function (mutable r: &Reader).skip_children() {
    if r.err != nil or not r.last_children {
        return
    }
    if r.last_sibling >= r.b.off {
        r.seek(r.last_sibling)
        return
    }
    if r.last_unit and r.unit + 1 < r.d.unit.length() {
        r.next_unit()
        return
    }
    loop {
        let (e, err) = r.next()
        if err != nil or e == nil or e.tag == 0 {
            break
        }
        if e.children {
            r.skip_children()
        }
    }
}

// Reader.clone returns a copy of the reader. This is used by the typeReader
// interface.
function (mutable r: &Reader).clone() -> TypeReader {
    return r.d.reader()
}

// Reader.offset returns the current buffer offset. This is used by the
// typeReader interface.
function (r: &Reader).offset() -> Offset {
    return r.b.off
}

// Reader.seek_pc returns the `Entry` for the compilation unit that includes pc,
// and positions the reader to read the children of that unit.  If pc
// is not covered by any unit, SeekPC returns `err_unknown_pc` and the
// position of the reader is undefined.
// Because compilation units can describe multiple regions of the
// executable, in the worst case SeekPC must search through all the
// ranges in all the compilation units. Each call to SeekPC starts the
// search at the compilation unit of the last call, so in general
// looking up a series of PCs will be faster if they are sorted. If
// the caller wishes to do repeated fast PC lookups, it should build
// an appropriate index using the Ranges method.
export function (mutable r: &Reader).seek_pc(pc: uint64) -> (&Entry, Error) {
    let mutable unit_val = r.unit
    {
        let mutable i = 0
        while i < r.d.unit.length() {
            if unit_val >= r.d.unit.length() {
                unit_val = 0
            }
            r.err = nil
            r.last_children = false
            r.unit = unit_val
            r.cu = nil
            let u = &r.d.unit[unit_val]
            r.b = make_buf(r.d, u, "info", u.off, u.data)
            r.collect_dwarf5_base_offsets(u)
            let (e, mutable err) = r.next()
            if err != nil {
                return (nil, err)
            }
            if e == nil or e.tag == 0 {
                return (nil, err_unknown_pc)
            }
            let mutable ranges: [[uint64; 2]] = nil
            (ranges, err) = r.d.ranges(e)
            if err != nil {
                return (nil, err)
            }
            for pcs in ranges {
                if pcs[0] <= pc and pc < pcs[1] {
                    return (e, nil)
                }
            }
            unit_val += 1
            i += 1
        }
    }
    return (nil, err_unknown_pc)
}

// Data.ranges returns the PC ranges covered by e, a slice of [low,high) pairs.
// Only some entry types, such as `TAG_COMPILE_UNIT` or `TAG_SUBPROGRAM`, have PC
// ranges; for others, this will return nil with no error.
export function (mutable d: &Data).ranges(mutable e: &Entry) -> ([[uint64; 2]], Error) {
    let mutable ret: [[uint64; 2]] = nil
    let (low, low_ok) = try_as<uint64>(e.val(ATTR_LOWPC))
    let mutable high: uint64 = 0
    let mutable high_ok: boolean = false
    let high_field = e.attr_field(ATTR_HIGHPC)
    if high_field != nil {
        when high_field.class is {
            CLASS_ADDRESS => {
                (high, high_ok) = try_as<uint64>(high_field.val)
            }
            CLASS_CONSTANT => {
                let (off, ok) = try_as<int64>(high_field.val)
                if ok {
                    high = low + (off as uint64)
                    high_ok = true
                }
            }
        }
    }
    if low_ok and high_ok {
        ret = ret.appending(([uint64; 2]) { low, high })
    }
    let mutable u: &UnitType = nil
    {
        let uidx = d.offset_to_unit(e.offset)
        if uidx >= 0 and uidx < d.unit.length() {
            u = &d.unit[uidx]
        }
    }
    if u != nil and u.vers >= 5 and d.rng_lists != nil {
        let field = e.attr_field(ATTR_RANGES)
        if field == nil {
            return (ret, nil)
        }
        when field.class is {
            CLASS_RANGE_LIST_PTR => {
                let (ranges, ranges_ok) = try_as<int64>(field.val)
                if not ranges_ok {
                    return (ret, nil)
                }
                let (cu, base, err) = d.base_address_for_entry(e)
                if err != nil {
                    return (nil, err)
                }
                return d.dwarf5_ranges(u, cu, base, ranges, ret)
            }
            CLASS_RNG_LIST => {
                let (rnglist, ok) = try_as<uint64>(field.val)
                if not ok {
                    return (ret, nil)
                }
                let (cu, base, err) = d.base_address_for_entry(e)
                if err != nil {
                    return (nil, err)
                }
                return d.dwarf5_ranges(u, cu, base, rnglist as int64, ret)
            }
            _ => {
                return (ret, nil)
            }
        }
    }
    let (ranges, ranges_ok) = try_as<int64>(e.val(ATTR_RANGES))
    if ranges_ok and d.ranges_field != nil {
        let (_, base, err) = d.base_address_for_entry(e)
        if err != nil {
            return (nil, err)
        }
        return d.dwarf2_ranges(u, base, ranges, ret)
    }
    return (ret, nil)
}

// Data.base_address_for_entry returns the initial base address to be used when
// looking up the range list of entry e.
// DWARF specifies that this should be the lowpc attribute of the enclosing
// compilation unit, however comments in gdb/dwarf2read.c say that some
// versions of GCC use the entrypc attribute, so we check that too.
function (mutable d: &Data).base_address_for_entry(e: &Entry) -> (&Entry, uint64, Error) {
    let mutable cu: &Entry = nil
    if e.tag == TAG_COMPILE_UNIT {
        cu = e
    } else {
        let i = d.offset_to_unit(e.offset)
        if i == -1 {
            return (nil, 0, errors::new("no unit for entry"))
        }
        let u = &d.unit[i]
        let mutable b = make_buf(d, u, "info", u.off, u.data)
        cu = b.entry(nil, u)
        if b.err != nil {
            return (nil, 0, b.err)
        }
    }
    {
        let (cu_entry, cu_entry_ok) = try_as<uint64>(cu.val(ATTR_ENTRYPC))
        if cu_entry_ok {
            return (cu, cu_entry, nil)
        } else {
            {
                let (cu_low, cu_low_ok) = try_as<uint64>(cu.val(ATTR_LOWPC))
                if cu_low_ok {
                    return (cu, cu_low, nil)
                }
            }
        }
    }
    return (cu, 0, nil)
}

function (d: &Data).dwarf2_ranges(mutable u: &UnitType, mutable base: uint64, ranges: int64, mutable ret: [[uint64; 2]]) -> ([[uint64; 2]], Error) {
    if ranges < 0 or ranges > d.ranges_field.length() as int64 {
        return (nil, fmt::errorf("invalid range offset %d (max %d)", ranges, d.ranges_field.length()))
    }
    let mutable buf = make_buf(d, u, "ranges", ranges as Offset, d.ranges_field[ranges..])
    while buf.data.length() > 0 {
        let low = buf.addr()
        let high = buf.addr()
        if low == 0 and high == 0 {
            break
        }
        if low == ~(0 as uint64) >> (((8 - u.addrsize()) * 8) as uint) {
            base = high
        } else {
            ret = ret.appending(([uint64; 2]) { base + low, base + high })
        }
    }
    return (ret, nil)
}

// Data.dwarf5_ranges interprets a debug_rnglists sequence, see DWARFv5 section
// 2.17.3 (page 53).
function (mutable d: &Data).dwarf5_ranges(u: &UnitType, mutable cu: &Entry, mutable base: uint64, ranges: int64, mutable ret: [[uint64; 2]]) -> ([[uint64; 2]], Error) {
    if ranges < 0 or ranges > d.rng_lists.length() as int64 {
        return (nil, fmt::errorf("invalid rnglist offset %d (max %d)", ranges, d.ranges_field.length()))
    }
    let mutable addr_base: int64 = 0
    if cu != nil {
        (addr_base, _) = try_as<int64>(cu.val(ATTR_ADDR_BASE))
    }
    let mutable buf = make_buf(d, u, "rnglists", 0, d.rng_lists)
    buf.skip(ranges as integer)
    loop {
        let opcode = buf.uint8()
        when opcode is {
            RLE_END_OF_LIST => {
                if buf.err != nil {
                    return (nil, buf.err)
                }
                return (ret, nil)
            }
            RLE_BASE_ADDRESSX => {
                let base_idx = buf.uint()
                let mutable err: Error = nil
                (base, err) = d.debug_addr(u, addr_base as uint64, base_idx)
                if err != nil {
                    return (nil, err)
                }
            }
            RLE_STARTX_ENDX => {
                let start_idx = buf.uint()
                let end_idx = buf.uint()
                let (start, mutable err) = d.debug_addr(u, addr_base as uint64, start_idx)
                if err != nil {
                    return (nil, err)
                }
                let mutable end: uint64 = 0
                (end, err) = d.debug_addr(u, addr_base as uint64, end_idx)
                if err != nil {
                    return (nil, err)
                }
                ret = ret.appending(([uint64; 2]) { start, end })
            }
            RLE_STARTX_LENGTH => {
                let start_idx = buf.uint()
                let len = buf.uint()
                let (start, err) = d.debug_addr(u, addr_base as uint64, start_idx)
                if err != nil {
                    return (nil, err)
                }
                ret = ret.appending(([uint64; 2]) { start, start + len })
            }
            RLE_OFFSET_PAIR => {
                let off1 = buf.uint()
                let off2 = buf.uint()
                ret = ret.appending(([uint64; 2]) { base + off1, base + off2 })
            }
            RLE_BASE_ADDRESS => {
                base = buf.addr()
            }
            RLE_START_END => {
                let start = buf.addr()
                let end = buf.addr()
                ret = ret.appending(([uint64; 2]) { start, end })
            }
            RLE_START_LENGTH => {
                let start = buf.addr()
                let len = buf.uint()
                ret = ret.appending(([uint64; 2]) { start, start + len })
            }
        }
    }
}

// Data.debug_addr returns the address at idx in debug_addr
function (d: &Data).debug_addr(format: DataFormat, addr_base: uint64, idx: uint64) -> (uint64, Error) {
    let off = idx * (format.addrsize() as uint64) + addr_base
    if off as integer as uint64 != off {
        return (0, errors::new("offset out of range"))
    }
    let mutable b = make_buf(d, format, "addr", 0, d.addr)
    b.skip(off as integer)
    let val = b.addr()
    if b.err != nil {
        return (0, b.err)
    }
    return (val, nil)
}
