// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/dwarf/unit.go
module dwarf

import sort
import strconv

struct UnitType {
    base: Offset,
    off: Offset,
    data: [byte],
    atable: AbbrevTable,
    unit5: &Unit5,
    asize: integer,
    vers: integer,
    is64: boolean,
    utype: uint8,
}

struct Unit5 {
    addr_base: uint64,
    str_offsets_base: uint64,
    rng_lists_base: uint64,
    loc_lists_base: uint64,
}

function (u: &UnitType).version() -> integer {
    return u.vers
}

function (u: &UnitType).dwarf64() -> (boolean, boolean) {
    return (u.is64, true)
}

function (u: &UnitType).addrsize() -> integer {
    return u.asize
}

function (u: &UnitType).addr_base() -> uint64 {
    if u.unit5 != nil {
        return u.unit5.addr_base
    }
    return 0
}

function (u: &UnitType).str_offsets_base() -> uint64 {
    if u.unit5 != nil {
        return u.unit5.str_offsets_base
    }
    return 0
}

function (u: &UnitType).rng_lists_base() -> uint64 {
    if u.unit5 != nil {
        return u.unit5.rng_lists_base
    }
    return 0
}

function (u: &UnitType).loc_lists_base() -> uint64 {
    if u.unit5 != nil {
        return u.unit5.loc_lists_base
    }
    return 0
}

function (mutable d: &Data).parse_units() -> ([UnitType], Error) {
    let mutable nunit = 0
    let mutable b = make_buf(d, UnknownFormat {}, "info", 0, d.info)
    while b.data.length() > 0 {
        let (len, _) = b.unit_length()
        if len != len as uint32 as Offset {
            b.error("unit length overflow")
            break
        }
        b.skip(len as integer)
        if len > 0 {
            nunit += 1
        }
    }
    if b.err != nil {
        return (nil, b.err)
    }
    b = make_buf(d, UnknownFormat {}, "info", 0, d.info)
    let mutable units = ([UnitType])::with_length(nunit)
    for i in 0..<units.length() {
        let mutable u = &units[i]
        u.base = b.off
        let mutable n: Offset = 0
        if b.err != nil {
            return (nil, b.err)
        }
        while n == 0 {
            (n, u.is64) = b.unit_length()
        }
        let data_off = b.off
        let vers = b.uint16()
        if vers < 2 or vers > 5 {
            b.error("unsupported DWARF version " + strconv::itoa(vers as integer))
            break
        }
        u.vers = vers as integer
        if vers >= 5 {
            u.utype = b.uint8()
            u.asize = b.uint8() as integer
        }
        let mutable abbrev_off: uint64 = 0
        if u.is64 {
            abbrev_off = b.uint64()
        } else {
            abbrev_off = b.uint32() as uint64
        }
        let (atable, err) = d.parse_abbrev(abbrev_off, u.vers)
        if err != nil {
            if b.err == nil {
                b.err = err
            }
            break
        }
        u.atable = atable
        if vers < 5 {
            u.asize = b.uint8() as integer
        }
        when u.utype is {
            UT_SKELETON | UT_SPLIT_COMPILE => {
                b.uint64()
            }
            UT_TYPE | UT_SPLIT_TYPE => {
                b.uint64()
                if u.is64 {
                    b.uint64()
                } else {
                    b.uint32()
                }
            }
        }
        u.off = b.off
        u.data = b.bytes((n - (b.off - data_off)) as integer)
    }
    if b.err != nil {
        return (nil, b.err)
    }
    return (units, nil)
}

// Data.offset_to_unit returns the index of the unit containing offset off.
// It returns -1 if no unit contains this offset.
function (mutable d: &Data).offset_to_unit(off: Offset) -> integer {
    let next = sort::search(d.unit.length(), function(i: integer) -> boolean {
        return d.unit[i].off > off
    })
    if next == 0 {
        return -1
    }
    let u = &d.unit[next - 1]
    if u.off <= off and off < u.off + (u.data.length() as Offset) {
        return next - 1
    }
    return -1
}

function (d: &Data).collect_dwarf5_base_offsets(mutable u: &UnitType) -> Error {
    if u.unit5 == nil {
        panic("expected unit5 to be set up already")
    }
    let mutable b = make_buf(d, u, "info", u.off, u.data)
    let mutable cu = b.entry(nil, u)
    if cu == nil {
        return b.err
    }
    {
        let (i_addr_base, ok) = try_as<int64>(cu.val(ATTR_ADDR_BASE))
        if ok {
            u.unit5.addr_base = i_addr_base as uint64
        }
    }
    {
        let (i_str_offsets_base, ok) = try_as<int64>(cu.val(ATTR_STR_OFFSETS_BASE))
        if ok {
            u.unit5.str_offsets_base = i_str_offsets_base as uint64
        }
    }
    {
        let (i_rng_lists_base, ok) = try_as<int64>(cu.val(ATTR_RNGLISTS_BASE))
        if ok {
            u.unit5.rng_lists_base = i_rng_lists_base as uint64
        }
    }
    {
        let (i_loc_lists_base, ok) = try_as<int64>(cu.val(ATTR_LOCLISTS_BASE))
        if ok {
            u.unit5.loc_lists_base = i_loc_lists_base as uint64
        }
    }
    return nil
}
