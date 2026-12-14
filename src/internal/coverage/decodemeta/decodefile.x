// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/decodemeta/decodefile.go
module decodemeta

import bufio
import encoding.binary
import fmt
import hash.fnv
import internal.coverage
import internal.coverage.slicereader
import internal.coverage.stringtab
import io
import os

// CoverageMetaFileReader provides state and methods for reading
// a meta-data file from a code coverage run.
export struct CoverageMetaFileReader {
    f: &os::File,
    hdr: coverage::MetaFileHeader,
    tmp: [byte],
    pkg_offsets: [uint64],
    pkg_lengths: [uint64],
    strtab: &stringtab::Reader,
    file_rdr: &bufio::Reader,
    file_view: [byte],
    debug: boolean,
}

// new_coverage_meta_file_reader returns a new helper object for reading
// the coverage meta-data output file 'f'. The param 'fileView' is a
// read-only slice containing the contents of 'f' obtained by mmap'ing
// the file read-only; 'fileView' may be nil, in which case the helper
// will read the contents of the file using regular file Read
// operations.
export function new_coverage_meta_file_reader(f: &os::File, file_view: [byte]) -> (&CoverageMetaFileReader, Error) {
    let mutable r = &CoverageMetaFileReader { f: f, file_view: file_view, tmp: ([byte])::with_length(256) }
    {
        let err = r.read_file_header()
        if err != nil {
            return (nil, err)
        }
    }
    return (r, nil)
}

function (mutable r: &CoverageMetaFileReader).read_file_header() -> Error {
    let mutable err: Error = nil
    r.file_rdr = bufio::new_reader(r.f)
    {
        let err = binary::read(r.file_rdr, binary::little_endian, &r.hdr)
        if err != nil {
            return err
        }
    }
    let m = r.hdr.magic
    let g = coverage::cov_meta_magic
    if m[0] != g[0] or m[1] != g[1] or m[2] != g[2] or m[3] != g[3] {
        return fmt::errorf("invalid meta-data file magic string")
    }
    if r.hdr.version > coverage::META_FILE_VERSION {
        return fmt::errorf("meta-data file with an unknown version %d (expected %d)", r.hdr.version, coverage::META_FILE_VERSION)
    }
    r.pkg_offsets = ([uint64])::with_length(r.hdr.entries)
    {
        let mutable i = 0 as uint64
        while i < r.hdr.entries {
            {
                (r.pkg_offsets[i], err) = r.rd_uint64()
                if err != nil {
                    return err
                }
            }
            if r.pkg_offsets[i] > r.hdr.total_length {
                return fmt::errorf("insane pkg offset %d: %d > totlen %d", i, r.pkg_offsets[i], r.hdr.total_length)
            }
            i += 1
        }
    }
    r.pkg_lengths = ([uint64])::with_length(r.hdr.entries)
    {
        let mutable i = 0 as uint64
        while i < r.hdr.entries {
            {
                (r.pkg_lengths[i], err) = r.rd_uint64()
                if err != nil {
                    return err
                }
            }
            if r.pkg_lengths[i] > r.hdr.total_length {
                return fmt::errorf("insane pkg length %d: %d > totlen %d", i, r.pkg_lengths[i], r.hdr.total_length)
            }
            i += 1
        }
    }
    let b = ([byte])::with_length(r.hdr.str_tab_length)
    let mutable nr: integer = 0
    (nr, err) = r.file_rdr.read(b)
    if err != nil {
        return err
    }
    if nr != r.hdr.str_tab_length as integer {
        return fmt::errorf("error: short read on string table")
    }
    let slr = slicereader::new_reader(b, false)
    r.strtab = stringtab::new_reader(slr)
    r.strtab.read()
    if r.debug {
        fmt::fprintf(os::stderr, "=-= read-in header is: %+v\n", *r)
    }
    return nil
}

function (mutable r: &CoverageMetaFileReader).rd_uint64() -> (uint64, Error) {
    r.tmp = r.tmp[..<0]
    r.tmp = r.tmp.extend(([byte])::with_length(8))
    let (n, err) = r.file_rdr.read(r.tmp)
    if err != nil {
        return (0, err)
    }
    if n != 8 {
        return (0, fmt::errorf("premature end of file on read"))
    }
    let v = binary::little_endian.uint64(r.tmp)
    return (v, nil)
}

// CoverageMetaFileReader.num_packages returns the number of packages for which this file
// contains meta-data.
export function (r: &CoverageMetaFileReader).num_packages() -> uint64 {
    return r.hdr.entries
}

// CoverageMetaFileReader.counter_mode returns the counter mode (set, count, atomic) used
// when building for coverage for the program that produce this
// meta-data file.
export function (r: &CoverageMetaFileReader).counter_mode() -> coverage::CounterMode {
    return r.hdr.c_mode
}

// CoverageMetaFileReader.counter_granularity returns the counter granularity (single counter per
// function, or counter per block) selected when building for coverage
// for the program that produce this meta-data file.
export function (r: &CoverageMetaFileReader).counter_granularity() -> coverage::CounterGranularity {
    return r.hdr.c_granularity
}

// CoverageMetaFileReader.file_hash returns the hash computed for all of the package meta-data
// blobs. Coverage counter data files refer to this hash, and the
// hash will be encoded into the meta-data file name.
export function (r: &CoverageMetaFileReader).file_hash() -> [byte; 16] {
    return r.hdr.meta_file_hash
}

// CoverageMetaFileReader.get_package_decoder requests a decoder object for the package within
// the meta-data file whose index is 'pkIdx'. If the
// CoverageMetaFileReader was set up with a read-only file view, a
// pointer into that file view will be returned, otherwise the buffer
// 'payloadbuf' will be written to (or if it is not of sufficient
// size, a new buffer will be allocated). Return value is the decoder,
// a byte slice with the encoded meta-data, and an error.
export function (mutable r: &CoverageMetaFileReader).get_package_decoder(pk_idx: uint32, payloadbuf: [byte]) -> (&CoverageMetaDataDecoder, [byte], Error) {
    let (pp, mutable err) = r.get_package_payload(pk_idx, payloadbuf)
    if r.debug {
        let h = fnv::new128a()
        h.write(pp)
        fmt::fprintf(os::stderr, "=-= pkidx=%d payload length is %d hash=%s\n", pk_idx, pp.length(), fmt::sprintf("%x", h.sum(nil)))
    }
    if err != nil {
        return (nil, nil, err)
    }
    let mutable mdd: &CoverageMetaDataDecoder = nil
    (mdd, err) = new_coverage_meta_data_decoder(pp, r.file_view != nil)
    if err != nil {
        return (nil, nil, err)
    }
    return (mdd, pp, nil)
}

// CoverageMetaFileReader.get_package_payload returns the raw (encoded) meta-data payload for the
// package with index 'pkIdx'. As with GetPackageDecoder, if the
// CoverageMetaFileReader was set up with a read-only file view, a
// pointer into that file view will be returned, otherwise the buffer
// 'payloadbuf' will be written to (or if it is not of sufficient
// size, a new buffer will be allocated). Return value is the decoder,
// a byte slice with the encoded meta-data, and an error.
export function (mutable r: &CoverageMetaFileReader).get_package_payload(pk_idx: uint32, payloadbuf: [byte]) -> ([byte], Error) {
    if pk_idx as uint64 >= r.hdr.entries {
        return (nil, fmt::errorf("GetPackagePayload: illegal pkg index %d", pk_idx))
    }
    let off = r.pkg_offsets[pk_idx]
    let len = r.pkg_lengths[pk_idx]
    if r.debug {
        fmt::fprintf(os::stderr, "=-= for pk %d, off=%d len=%d\n", pk_idx, off, len)
    }
    if r.file_view != nil {
        return (r.file_view[off..<off + len], nil)
    }
    let mutable payload = payloadbuf[..<0]
    if payload.capacity() < len as integer {
        payload = ([byte])::with_capacity(len)
    }
    payload = payload.extend(([byte])::with_length(len))
    {
        let (_, err) = r.f.seek(off as int64, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    {
        let (_, err) = io::read_full(r.f, payload)
        if err != nil {
            return (nil, err)
        }
    }
    return (payload, nil)
}
