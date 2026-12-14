// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/unicode/norm/forminfo.go
module norm

import encoding.binary

const QC_INFO_MASK = 0x3F

const HEADER_LEN_MASK = 0x1F

const HEADER_FLAGS_MASK = 0xE0

// Properties provides access to normalization properties of a character.
export struct Properties {
    pos: uint8,
    size_field: uint8,
    ccc_field: uint8,
    tccc: uint8,
    n_lead: uint8,
    flags: QcInfo,
    index: uint16,
}

// functions dispatchable per form
type LookupFunc = (Input, integer) -> Properties

// FormInfo holds Form-specific functions and tables.
struct FormInfo {
    form: Form,
    composing: boolean,
    compatibility: boolean,
    info: LookupFunc,
    next_main: IterFunc,
}

let mutable form_table: [&FormInfo] = [&FormInfo { form: NFC, composing: true, compatibility: false, info: lookup_info_nfc, next_main: next_composed }, &FormInfo { form: NFD, composing: false, compatibility: false, info: lookup_info_nfc, next_main: next_decomposed }, &FormInfo { form: NFKC, composing: true, compatibility: true, info: lookup_info_nfkc, next_main: next_composed }, &FormInfo { form: NFKD, composing: false, compatibility: true, info: lookup_info_nfkc, next_main: next_decomposed }]

// Properties.boundary_before returns true if this character starts a new segment and
// cannot combine with any character on the left.
export function (p: Properties).boundary_before() -> boolean {
    if p.ccc_field == 0 and not p.combines_backward() {
        return true
    }
    return false
}

// Properties.boundary_after returns true if characters cannot combine with or otherwise
// interact with this or previous characters.
export function (p: Properties).boundary_after() -> boolean {
    return p.is_inert()
}

// We pack quick check data in 6 bits:
// 5:    Combines forward  (0 == false, 1 == true)
// 4..3: NFC_QC Yes(00), No (10), or Maybe (11)
// 2:    NFD_QC Yes (0) or No (1). No also means there is a decomposition.
// 1..0: Number of trailing non-starters.
// When all 6 bits are zero, the character is inert, meaning it is never
// influenced by normalization.
type QcInfo = uint8

function (p: Properties).is_yes_c() -> boolean {
    return p.flags & 0x10 == 0
}

function (p: Properties).is_yes_d() -> boolean {
    return p.flags & 0x4 == 0
}

function (p: Properties).combines_forward() -> boolean {
    return p.flags & 0x20 != 0
}

function (p: Properties).combines_backward() -> boolean {
    return p.flags & 0x8 != 0
}

function (p: Properties).has_decomposition() -> boolean {
    return p.flags & 0x4 != 0
}

function (p: Properties).is_inert() -> boolean {
    return p.flags & QC_INFO_MASK == 0 and p.ccc_field == 0
}

function (p: Properties).multi_segment() -> boolean {
    return p.index >= FIRST_MULTI and p.index < END_MULTI
}

function (p: Properties).n_leading_non_starters() -> uint8 {
    return p.n_lead
}

function (p: Properties).n_trailing_non_starters() -> uint8 {
    return (p.flags & 0x03) as uint8
}

// Properties.decomposition returns the decomposition for the underlying character
// or nil if there is none.
export function (p: Properties).decomposition() -> [byte] {
    if p.index == 0 {
        return nil
    }
    let mutable i = p.index
    let mutable n = decomps[i] & HEADER_LEN_MASK
    if n == 31 {
        n = 33
    }
    i += 1
    return decomps[i..<i + (n as uint16)]
}

// Properties.size returns the length of UTF-8 encoding of the character.
export function (p: Properties).size() -> integer {
    return p.size_field as integer
}

// Properties.ccc returns the canonical combining class of the underlying character.
export function (p: Properties).ccc() -> uint8 {
    if p.index >= FIRST_CCC_ZERO_EXCEPT {
        return 0
    }
    return ccc[p.ccc_field]
}

// Properties.lead_ccc returns the CCC of the first character in the decomposition.
// If there is no decomposition, LeadCCC equals CCC.
export function (p: Properties).lead_ccc() -> uint8 {
    return ccc[p.ccc_field]
}

// Properties.trail_ccc returns the CCC of the last character in the decomposition.
// If there is no decomposition, TrailCCC equals CCC.
export function (p: Properties).trail_ccc() -> uint8 {
    return ccc[p.tccc]
}

function build_recomp_map() {
    recomp_map = ({uint32: character})::with_capacity(RECOMP_MAP_PACKED.length() / 8)
    let buf: [byte; 8] = ([byte; 8])::zero()
    {
        let mutable i = 0
        while i < RECOMP_MAP_PACKED.length() {
            buf[..].copy_from(RECOMP_MAP_PACKED[i..<i + 8])
            let key = binary::big_endian.uint32(buf[..<4])
            let val = binary::big_endian.uint32(buf[4..])
            recomp_map[key] = val as character
            i += 8
        }
    }
}

// combine returns the combined character or 0 if it doesn't exist.
// The caller is responsible for calling
// recompMapOnce.Do(buildRecompMap) sometime before this is called.
function combine(a: character, b: character) -> character {
    let key = ((a as uint16 as uint32) << 16) + (b as uint16 as uint32)
    if recomp_map == nil {
        panic("caller error")
    }
    return recomp_map[key]
}

function lookup_info_nfc(mutable b: Input, i: integer) -> Properties {
    let (v, sz) = b.charinfo_nfc(i)
    return comp_info(v, sz)
}

function lookup_info_nfkc(mutable b: Input, i: integer) -> Properties {
    let (v, sz) = b.charinfo_nfkc(i)
    return comp_info(v, sz)
}

// Form.properties returns properties for the first character in s.
export function (f: Form).properties(s: [byte]) -> Properties {
    if f == NFC or f == NFD {
        return comp_info(nfc_data.lookup(s))
    }
    return comp_info(nfkc_data.lookup(s))
}

// Form.properties_string returns properties for the first character in s.
export function (f: Form).properties_string(s: string) -> Properties {
    if f == NFC or f == NFD {
        return comp_info(nfc_data.lookup_string(s))
    }
    return comp_info(nfkc_data.lookup_string(s))
}

// comp_info converts the information contained in v and sz
// to a Properties.  See the comment at the top of the file
// for more information on the format.
function comp_info(mutable v: uint16, sz: integer) -> Properties {
    if v == 0 {
        return Properties { size_field: sz as uint8 }
    } else if v >= 0x8000 {
        let mutable p = Properties { size_field: sz as uint8, ccc_field: v as uint8, tccc: v as uint8, flags: (v >> 8) as QcInfo }
        if p.ccc_field > 0 or p.combines_backward() {
            p.n_lead = (p.flags & 0x3) as uint8
        }
        return p
    }
    let h = decomps[v]
    let f = (((h & HEADER_FLAGS_MASK) as QcInfo) >> 2) | 0x4
    let mutable p = Properties { size_field: sz as uint8, flags: f, index: v }
    if v >= FIRST_CCC {
        let mutable n = (h & HEADER_LEN_MASK) as uint16
        if n == 31 {
            n = 33
        }
        v += n + 1
        let c = decomps[v]
        p.tccc = c >> 2
        p.flags |= (c & 0x3) as QcInfo
        if v >= FIRST_LEADING_CCC {
            p.n_lead = c & 0x3
            if v >= FIRST_STARTER_WITH_N_LEAD {
                p.flags &= 0x03
                p.index = 0
                return p
            }
            p.ccc_field = decomps[v + 1]
        }
    }
    return p
}
