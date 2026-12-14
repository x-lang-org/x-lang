// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/dwarf/typeunit.go
module dwarf

import fmt
import strconv

// The typeUnit format is a single type with a signature. It holds
// the same data as a compilation unit.
struct TypeUnit {
    unit: UnitType,
    toff: Offset,
    name: string,
    cache: Type,
}

function (self_recv: &TypeUnit).addr_base() -> uint64 {
    return self_recv.unit.addr_base()
}

function (self_recv: &TypeUnit).addrsize() -> integer {
    return self_recv.unit.addrsize()
}

function (self_recv: &TypeUnit).dwarf64() -> (boolean, boolean) {
    return self_recv.unit.dwarf64()
}

function (self_recv: &TypeUnit).loc_lists_base() -> uint64 {
    return self_recv.unit.loc_lists_base()
}

function (self_recv: &TypeUnit).rng_lists_base() -> uint64 {
    return self_recv.unit.rng_lists_base()
}

function (self_recv: &TypeUnit).str_offsets_base() -> uint64 {
    return self_recv.unit.str_offsets_base()
}

function (self_recv: &TypeUnit).version() -> integer {
    return self_recv.unit.version()
}

// Parse a .debug_types section.
function (mutable d: &Data).parse_types(name: string, types: [byte]) -> Error {
    let mutable b = make_buf(d, UnknownFormat {}, name, 0, types)
    while b.data.length() > 0 {
        let base = b.off
        let (n, dwarf64) = b.unit_length()
        if n != n as uint32 as Offset {
            b.error("type unit length overflow")
            return b.err
        }
        let hdroff = b.off
        let vers = b.uint16() as integer
        if vers != 4 {
            b.error("unsupported DWARF version " + strconv::itoa(vers))
            return b.err
        }
        let mutable ao: uint64 = 0
        if not dwarf64 {
            ao = b.uint32() as uint64
        } else {
            ao = b.uint64()
        }
        let (atable, err) = d.parse_abbrev(ao, vers)
        if err != nil {
            return err
        }
        let asize = b.uint8()
        let sig = b.uint64()
        let mutable toff: uint32 = 0
        if not dwarf64 {
            toff = b.uint32()
        } else {
            let to64 = b.uint64()
            if to64 != to64 as uint32 as uint64 {
                b.error("type unit type offset overflow")
                return b.err
            }
            toff = to64 as uint32
        }
        let boff = b.off
        d.type_sigs[sig] = &TypeUnit { unit: UnitType {
            base: base,
            off: boff,
            data: b.bytes((n - (b.off - hdroff)) as integer),
            atable: atable,
            asize: asize as integer,
            vers: vers,
            is64: dwarf64,
        }, toff: toff as Offset, name: name }
        if b.err != nil {
            return b.err
        }
    }
    return nil
}

// Return the type for a type signature.
function (mutable d: &Data).sig_to_type(sig: uint64) -> (Type, Error) {
    let mutable tu = d.type_sigs[sig]
    if tu == nil {
        return (nil, fmt::errorf("no type unit with signature %v", sig))
    }
    if tu.cache != nil {
        return (tu.cache, nil)
    }
    let b = make_buf(d, tu, tu.name, tu.unit.off, tu.unit.data)
    let r = &TypeUnitReader { d: d, tu: tu, b: b }
    let (t, err) = d.read_type(tu.name, r, tu.toff, ({Offset: Type})::new(), nil)
    if err != nil {
        return (nil, err)
    }
    tu.cache = t
    return (t, nil)
}

// TypeUnitReader is a typeReader for a tagTypeUnit.
struct TypeUnitReader {
    d: &Data,
    tu: &TypeUnit,
    b: Buf,
    err: Error,
}

// TypeUnitReader.seek to a new position in the type unit.
export function (mutable tur: &TypeUnitReader).seek(off: Offset) {
    tur.err = nil
    let doff = off - tur.tu.unit.off
    if doff < 0 or doff >= tur.tu.unit.data.length() as Offset {
        tur.err = fmt::errorf("%s: offset %d out of range; max %d", tur.tu.name, doff, tur.tu.unit.data.length())
        return
    }
    tur.b = make_buf(tur.d, tur.tu, tur.tu.name, off, tur.tu.unit.data[doff..])
}

// TypeUnitReader.address_size returns the size in bytes of addresses in the current type unit.
export function (tur: &TypeUnitReader).address_size() -> integer {
    return tur.tu.unit.asize
}

// TypeUnitReader.next reads the next `Entry` from the type unit.
export function (mutable tur: &TypeUnitReader).next() -> (&Entry, Error) {
    if tur.err != nil {
        return (nil, tur.err)
    }
    if tur.tu.unit.data.length() == 0 {
        return (nil, nil)
    }
    let e = tur.b.entry(nil, &tur.tu.unit)
    if tur.b.err != nil {
        tur.err = tur.b.err
        return (nil, tur.err)
    }
    return (e, nil)
}

// TypeUnitReader.clone returns a new reader for the type unit.
function (tur: &TypeUnitReader).clone() -> TypeReader {
    return &TypeUnitReader { d: tur.d, tu: tur.tu, b: make_buf(tur.d, tur.tu, tur.tu.name, tur.tu.unit.off, tur.tu.unit.data) }
}

// TypeUnitReader.offset returns the current offset.
function (tur: &TypeUnitReader).offset() -> Offset {
    return tur.b.off
}
