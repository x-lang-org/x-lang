// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/decodemeta/decode.go
module decodemeta

import encoding.binary
import fmt
import internal.coverage
import internal.coverage.slicereader
import internal.coverage.stringtab
import io
import os

export struct CoverageMetaDataDecoder {
    r: &slicereader::Reader,
    hdr: coverage::MetaSymbolHeader,
    strtab: &stringtab::Reader,
    tmp: [byte],
    debug: boolean,
}

export function new_coverage_meta_data_decoder(b: [byte], readonly: boolean) -> (&CoverageMetaDataDecoder, Error) {
    let slr = slicereader::new_reader(b, readonly)
    let mutable x = &CoverageMetaDataDecoder { r: slr, tmp: ([byte])::with_capacity(256) }
    {
        let err = x.read_header()
        if err != nil {
            return (nil, err)
        }
    }
    {
        let err = x.read_string_table()
        if err != nil {
            return (nil, err)
        }
    }
    return (x, nil)
}

function (mutable d: &CoverageMetaDataDecoder).read_header() -> Error {
    {
        let err = binary::read(d.r, binary::little_endian, &d.hdr)
        if err != nil {
            return err
        }
    }
    if d.debug {
        fmt::fprintf(os::stderr, "=-= after readHeader: %+v\n", d.hdr)
    }
    return nil
}

function (mutable d: &CoverageMetaDataDecoder).read_string_table() -> Error {
    let string_table_location = (coverage::COV_META_HEADER_SIZE + 4 * d.hdr.num_funcs) as int64
    {
        let (_, err) = d.r.seek(string_table_location, io::SEEK_START)
        if err != nil {
            return err
        }
    }
    d.strtab = stringtab::new_reader(d.r)
    d.strtab.read()
    return nil
}

export function (mutable d: &CoverageMetaDataDecoder).package_path() -> string {
    return d.strtab.get(d.hdr.pkg_path)
}

export function (mutable d: &CoverageMetaDataDecoder).package_name() -> string {
    return d.strtab.get(d.hdr.pkg_name)
}

export function (mutable d: &CoverageMetaDataDecoder).module_path() -> string {
    return d.strtab.get(d.hdr.module_path)
}

export function (d: &CoverageMetaDataDecoder).num_funcs() -> uint32 {
    return d.hdr.num_funcs
}

// CoverageMetaDataDecoder.read_func reads the coverage meta-data for the function with index
// 'findex', filling it into the FuncDesc pointed to by 'f'.
export function (mutable d: &CoverageMetaDataDecoder).read_func(fidx: uint32, mutable f: &coverage::FuncDesc) -> Error {
    if fidx >= d.hdr.num_funcs {
        return fmt::errorf("illegal function index")
    }
    let func_offset_location = (coverage::COV_META_HEADER_SIZE + 4 * fidx) as int64
    {
        let (_, err) = d.r.seek(func_offset_location, io::SEEK_START)
        if err != nil {
            return err
        }
    }
    let foff = d.r.read_uint32()
    if foff < func_offset_location as uint32 or foff > d.hdr.length {
        return fmt::errorf("malformed func offset %d", foff)
    }
    let floc = foff as int64
    {
        let (_, err) = d.r.seek(floc, io::SEEK_START)
        if err != nil {
            return err
        }
    }
    let num_units = d.r.read_uleb128() as uint32
    let fnameidx = d.r.read_uleb128() as uint32
    let fileidx = d.r.read_uleb128() as uint32
    f.srcfile = d.strtab.get(fileidx)
    f.funcname = d.strtab.get(fnameidx)
    f.units = f.units[..<0]
    if f.units.capacity() < num_units as integer {
        f.units = ([coverage::CoverableUnit])::with_capacity(num_units)
    }
    {
        let mutable k = 0 as uint32
        while k < num_units {
            f.units = f.units.appending(coverage::CoverableUnit {
                st_line: d.r.read_uleb128() as uint32,
                st_col: d.r.read_uleb128() as uint32,
                en_line: d.r.read_uleb128() as uint32,
                en_col: d.r.read_uleb128() as uint32,
                nx_stmts: d.r.read_uleb128() as uint32,
            })
            k += 1
        }
    }
    let lit = d.r.read_uleb128()
    f.lit = lit != 0
    return nil
}
