// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/encodemeta/encode.go
module encodemeta

import bytes
import encoding.binary
import fmt
import hash
import hash.fnv
import internal.coverage
import internal.coverage.stringtab
import internal.coverage.uleb128
import io
import os

export struct CoverageMetaDataBuilder {
    stab: stringtab::Writer,
    funcs: [FuncDesc],
    tmp: [byte],
    h: hash::Hash,
    pkgpath: uint32,
    pkgname: uint32,
    modpath: uint32,
    debug: boolean,
    werr: Error,
}

export function new_coverage_meta_data_builder(pkgpath: string, pkgname: string, modulepath: string) -> (&CoverageMetaDataBuilder, Error) {
    if pkgpath == "" {
        return (nil, fmt::errorf("invalid empty package path"))
    }
    let mutable x = &CoverageMetaDataBuilder { tmp: ([byte])::with_capacity(256), h: fnv::new128a() }
    x.stab.init_writer()
    x.stab.lookup("")
    x.pkgpath = x.stab.lookup(pkgpath)
    x.pkgname = x.stab.lookup(pkgname)
    x.modpath = x.stab.lookup(modulepath)
    io::write_string(x.h, pkgpath)
    io::write_string(x.h, pkgname)
    io::write_string(x.h, modulepath)
    return (x, nil)
}

function h32(x: uint32, h: hash::Hash, mutable tmp: [byte]) {
    tmp = tmp[..<0]
    tmp = tmp.appending_all([0, 0, 0, 0])
    binary::little_endian.put_uint32(tmp, x)
    h.write(tmp)
}

struct FuncDesc {
    encoded: [byte],
}

// CoverageMetaDataBuilder.add_func registers a new function with the meta data builder.
export function (mutable b: &CoverageMetaDataBuilder).add_func(mutable f: coverage::FuncDesc) -> uint {
    hash_func_desc_inner(b.h, &f, b.tmp)
    let mutable fd = FuncDesc {}
    b.tmp = b.tmp[..<0]
    b.tmp = uleb128::append_uleb128(b.tmp, f.units.length() as uint)
    b.tmp = uleb128::append_uleb128(b.tmp, b.stab.lookup(f.funcname) as uint)
    b.tmp = uleb128::append_uleb128(b.tmp, b.stab.lookup(f.srcfile) as uint)
    for u in f.units {
        b.tmp = uleb128::append_uleb128(b.tmp, u.st_line as uint)
        b.tmp = uleb128::append_uleb128(b.tmp, u.st_col as uint)
        b.tmp = uleb128::append_uleb128(b.tmp, u.en_line as uint)
        b.tmp = uleb128::append_uleb128(b.tmp, u.en_col as uint)
        b.tmp = uleb128::append_uleb128(b.tmp, u.nx_stmts as uint)
    }
    let mutable lit = 0 as uint
    if f.lit {
        lit = 1
    }
    b.tmp = uleb128::append_uleb128(b.tmp, lit)
    fd.encoded = bytes::clone(b.tmp)
    let rv = b.funcs.length() as uint
    b.funcs = b.funcs.appending(fd)
    return rv
}

function (mutable b: &CoverageMetaDataBuilder).emit_func_offsets(w: io::WriteSeeker, off: int64) -> int64 {
    let n_funcs = b.funcs.length()
    let mutable foff: int64 = coverage::COV_META_HEADER_SIZE + (b.stab.size() as int64) + (n_funcs as int64) * 4
    {
        let mutable idx = 0
        while idx < n_funcs {
            b.wr_uint32(w, foff as uint32)
            foff += b.funcs[idx].encoded.length() as int64
            idx += 1
        }
    }
    return off + (b.funcs.length() as int64) * 4
}

function (b: &CoverageMetaDataBuilder).emit_func(w: io::WriteSeeker, off: int64, f: FuncDesc) -> (int64, Error) {
    let ew = f.encoded.length()
    {
        let (nw, err) = w.write(f.encoded)
        if err != nil {
            return (0, err)
        } else if ew != nw {
            return (0, fmt::errorf("short write emitting coverage meta-data"))
        }
    }
    return (off + (ew as int64), nil)
}

function (mutable b: &CoverageMetaDataBuilder).report_write_error(err: Error) {
    if b.werr == nil {
        b.werr = err
    }
}

function (mutable b: &CoverageMetaDataBuilder).wr_uint32(w: io::WriteSeeker, v: uint32) {
    b.tmp = b.tmp[..<0]
    b.tmp = b.tmp.appending_all([0, 0, 0, 0])
    binary::little_endian.put_uint32(b.tmp, v)
    {
        let (nw, err) = w.write(b.tmp)
        if err != nil {
            b.report_write_error(err)
        } else if nw != 4 {
            b.report_write_error(fmt::errorf("short write"))
        }
    }
}

// CoverageMetaDataBuilder.emit writes the meta-data accumulated so far in this builder to 'w'.
// Returns a hash of the meta-data payload and an error.
export function (mutable b: &CoverageMetaDataBuilder).emit(w: io::WriteSeeker) -> ([byte; 16], Error) {
    let digest: [byte; 16] = ([byte; 16])::zero()
    digest[..].copy_from(b.h.sum(nil))
    let mh = coverage::MetaSymbolHeader {
        pkg_path: b.pkgpath as uint32,
        pkg_name: b.pkgname as uint32,
        module_path: b.modpath as uint32,
        num_files: b.stab.nentries() as uint32,
        num_funcs: b.funcs.length() as uint32,
        meta_hash: digest,
    }
    if b.debug {
        fmt::fprintf(os::stderr, "=-= writing header: %+v\n", mh)
    }
    {
        let err = binary::write(w, binary::little_endian, mh)
        if err != nil {
            return (digest, fmt::errorf("error writing meta-file header: %v", err))
        }
    }
    let mutable off = coverage::COV_META_HEADER_SIZE as int64
    off = b.emit_func_offsets(w, off)
    if b.werr != nil {
        return (digest, b.werr)
    }
    {
        let err = b.stab.write(w)
        if err != nil {
            return (digest, err)
        }
    }
    off += b.stab.size() as int64
    for f in b.funcs {
        let mutable err: Error = nil
        (off, err) = b.emit_func(w, off, f)
        if err != nil {
            return (digest, err)
        }
    }
    let total_length = off as uint32
    {
        let (_, err) = w.seek(0, io::SEEK_START)
        if err != nil {
            return (digest, err)
        }
    }
    b.wr_uint32(w, total_length)
    if b.werr != nil {
        return (digest, b.werr)
    }
    return (digest, nil)
}

// hash_func_desc computes an md5 sum of a coverage.FuncDesc and returns
// a digest for it.
export function hash_func_desc(f: &coverage::FuncDesc) -> [byte; 16] {
    let h = fnv::new128a()
    let tmp = ([byte])::with_capacity(32)
    hash_func_desc_inner(h, f, tmp)
    let r: [byte; 16] = ([byte; 16])::zero()
    r[..].copy_from(h.sum(nil))
    return r
}

// hash_func_desc_inner incorporates a given function 'f' into the hash 'h'.
function hash_func_desc_inner(h: hash::Hash, f: &coverage::FuncDesc, tmp: [byte]) {
    io::write_string(h, f.funcname)
    io::write_string(h, f.srcfile)
    for u in f.units {
        h32(u.st_line, h, tmp)
        h32(u.st_col, h, tmp)
        h32(u.en_line, h, tmp)
        h32(u.en_col, h, tmp)
        h32(u.nx_stmts, h, tmp)
    }
    let mutable lit = 0 as uint32
    if f.lit {
        lit = 1
    }
    h32(lit, h, tmp)
}
