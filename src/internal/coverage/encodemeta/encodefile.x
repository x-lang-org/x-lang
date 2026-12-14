// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/encodemeta/encodefile.go
module encodemeta

import bufio
import encoding.binary
import fmt
import hash.fnv
import internal.coverage
import internal.coverage.stringtab
import io
import os
import unsafe

export struct CoverageMetaFileWriter {
    stab: stringtab::Writer,
    mfname: string,
    w: &bufio::Writer,
    tmp: [byte],
    debug: boolean,
}

export function new_coverage_meta_file_writer(mfname: string, w: io::Writer) -> &CoverageMetaFileWriter {
    let mutable r = &CoverageMetaFileWriter { mfname: mfname, w: bufio::new_writer(w), tmp: ([byte])::with_length(64) }
    r.stab.init_writer()
    r.stab.lookup("")
    return r
}

export function (mutable m: &CoverageMetaFileWriter).write(final_hash: [byte; 16], blobs: [[byte]], mode: coverage::CounterMode, granularity: coverage::CounterGranularity) -> Error {
    let mhsz = unsafe::sizeof(coverage::MetaFileHeader {}) as uint64
    let st_size = m.stab.size()
    let st_offset = mhsz + ((16 * blobs.length()) as uint64)
    let preamble_length = st_offset + (st_size as uint64)
    if m.debug {
        fmt::fprintf(os::stderr, "=+= sizeof(MetaFileHeader)=%d\n", mhsz)
        fmt::fprintf(os::stderr, "=+= preambleLength=%d stSize=%d\n", preamble_length, st_size)
    }
    let mutable tlen = preamble_length
    {
        let mutable i = 0
        while i < blobs.length() {
            tlen += blobs[i].length() as uint64
            i += 1
        }
    }
    let mh = coverage::MetaFileHeader {
        magic: coverage::cov_meta_magic,
        version: coverage::META_FILE_VERSION,
        total_length: tlen,
        entries: blobs.length() as uint64,
        meta_file_hash: final_hash,
        str_tab_offset: st_offset as uint32,
        str_tab_length: st_size,
        c_mode: mode,
        c_granularity: granularity,
    }
    let mutable err: Error = nil
    {
        err = binary::write(m.w, binary::little_endian, mh)
        if err != nil {
            return fmt::errorf("error writing %s: %v", m.mfname, err)
        }
    }
    if m.debug {
        fmt::fprintf(os::stderr, "=+= len(blobs) is %d\n", mh.entries)
    }
    let mutable off = preamble_length
    let mutable off2 = mhsz
    let buf = ([byte])::with_length(8)
    for blob in blobs {
        binary::little_endian.put_uint64(buf, off)
        {
            (_, err) = m.w.write(buf)
            if err != nil {
                return fmt::errorf("error writing %s: %v", m.mfname, err)
            }
        }
        if m.debug {
            fmt::fprintf(os::stderr, "=+= pkg offset %d 0x%x\n", off, off)
        }
        off += blob.length() as uint64
        off2 += 8
    }
    for blob in blobs {
        let bl = blob.length() as uint64
        binary::little_endian.put_uint64(buf, bl)
        {
            (_, err) = m.w.write(buf)
            if err != nil {
                return fmt::errorf("error writing %s: %v", m.mfname, err)
            }
        }
        if m.debug {
            fmt::fprintf(os::stderr, "=+= pkg len %d 0x%x\n", bl, bl)
        }
        off2 += 8
    }
    {
        err = m.stab.write(m.w)
        if err != nil {
            return err
        }
    }
    for (k, blob) in blobs {
        if m.debug {
            let h = fnv::new128a()
            h.write(blob)
            fmt::fprintf(os::stderr, "=+= writing blob %d len %d at off=%d hash %s\n", k, blob.length(), off2, fmt::sprintf("%x", h.sum(nil)))
        }
        {
            (_, err) = m.w.write(blob)
            if err != nil {
                return fmt::errorf("error writing %s: %v", m.mfname, err)
            }
        }
        if m.debug {
            fmt::fprintf(os::stderr, "=+= wrote package payload of %d bytes\n", blob.length())
        }
        off2 += blob.length() as uint64
    }
    {
        err = m.w.flush()
        if err != nil {
            return fmt::errorf("error writing %s: %v", m.mfname, err)
        }
    }
    return nil
}
