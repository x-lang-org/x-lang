// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/encodecounter/encode.go
module encodecounter

import bufio
import encoding.binary
import fmt
import internal.coverage
import internal.coverage.slicewriter
import internal.coverage.stringtab
import internal.coverage.uleb128
import io
import maps
import os
import slices

export struct CoverageDataWriter {
    stab: &stringtab::Writer,
    w: &bufio::Writer,
    csh: coverage::CounterSegmentHeader,
    tmp: [byte],
    cflavor: coverage::CounterFlavor,
    segs: uint32,
    debug: boolean,
}

export function new_coverage_data_writer(w: io::Writer, flav: coverage::CounterFlavor) -> &CoverageDataWriter {
    let mutable r = &CoverageDataWriter {
        stab: &stringtab::Writer {},
        w: bufio::new_writer(w),
        tmp: ([byte])::with_length(64),
        cflavor: flav,
    }
    r.stab.init_writer()
    r.stab.lookup("")
    return r
}

// CounterVisitor describes a helper object used during counter file
// writing; when writing counter data files, clients pass a
// CounterVisitor to the write/emit routines, then the expectation is
// that the VisitFuncs method will then invoke the callback "f" with
// data for each function to emit to the file.
export interface CounterVisitor {
    function visit_funcs(f: CounterVisitorFn) -> Error
}

// CounterVisitorFn describes a callback function invoked when writing
// coverage counter data.
export type CounterVisitorFn = (uint32, uint32, [uint32]) -> Error

// CoverageDataWriter.write writes the contents of the count-data file to the writer
// previously supplied to NewCoverageDataWriter. Returns an error
// if something went wrong somewhere with the write.
export function (mutable cfw: &CoverageDataWriter).write(meta_file_hash: [byte; 16], args: {string: string}, visitor: CounterVisitor) -> Error {
    {
        let err = cfw.write_header(meta_file_hash)
        if err != nil {
            return err
        }
    }
    return cfw.append_segment(args, visitor)
}

function pad_to_four_byte_boundary(mutable ws: &slicewriter::WriteSeeker) -> Error {
    let sz = ws.bytes_written().length()
    let zeros: [byte] = [0, 0, 0, 0]
    let rem = (sz as uint32) % 4
    if rem != 0 {
        let pad = zeros[..<4 - rem]
        {
            let (nw, err) = ws.write(pad)
            if err != nil {
                return err
            } else if nw != pad.length() {
                return fmt::errorf("error: short write")
            }
        }
    }
    return nil
}

function (cfw: &CoverageDataWriter).patch_segment_header(mutable ws: &slicewriter::WriteSeeker) -> Error {
    let (off, err) = ws.seek(0, io::SEEK_CURRENT)
    if err != nil {
        return fmt::errorf("error seeking in patchSegmentHeader: %v", err)
    }
    {
        let (_, err) = ws.seek(0, io::SEEK_START)
        if err != nil {
            return fmt::errorf("error seeking in patchSegmentHeader: %v", err)
        }
    }
    if cfw.debug {
        fmt::fprintf(os::stderr, "=-= writing counter segment header: %+v", cfw.csh)
    }
    {
        let err = binary::write(ws, binary::little_endian, cfw.csh)
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = ws.seek(off, io::SEEK_START)
        if err != nil {
            return fmt::errorf("error seeking in patchSegmentHeader: %v", err)
        }
    }
    return nil
}

function (mutable cfw: &CoverageDataWriter).write_segment_preamble(args: {string: string}, mutable ws: &slicewriter::WriteSeeker) -> Error {
    {
        let err = binary::write(ws, binary::little_endian, cfw.csh)
        if err != nil {
            return err
        }
    }
    let hdrsz = ws.bytes_written().length() as uint32
    cfw.stab.freeze()
    {
        let err = cfw.stab.write(ws)
        if err != nil {
            return err
        }
    }
    cfw.csh.str_tab_len = (ws.bytes_written().length() as uint32) - hdrsz
    let akeys = slices::sorted(maps::keys(args))
    let wr_uleb128 = function(v: uint) -> Error {
        cfw.tmp = cfw.tmp[..<0]
        cfw.tmp = uleb128::append_uleb128(cfw.tmp, v)
        {
            let (_, err) = ws.write(cfw.tmp)
            if err != nil {
                return err
            }
        }
        return nil
    }
    {
        let err = wr_uleb128(args.length() as uint)
        if err != nil {
            return err
        }
    }
    for k in akeys {
        let ki = cfw.stab.lookup(k) as uint
        {
            let err = wr_uleb128(ki)
            if err != nil {
                return err
            }
        }
        let v = args[k]
        let vi = cfw.stab.lookup(v) as uint
        {
            let err = wr_uleb128(vi)
            if err != nil {
                return err
            }
        }
    }
    {
        let err = pad_to_four_byte_boundary(ws)
        if err != nil {
            return err
        }
    }
    cfw.csh.args_len = (ws.bytes_written().length() as uint32) - (cfw.csh.str_tab_len + hdrsz)
    return nil
}

// CoverageDataWriter.append_segment appends a new segment to a counter data, with a new
// args section followed by a payload of counter data clauses.
export function (mutable cfw: &CoverageDataWriter).append_segment(args: {string: string}, visitor: CounterVisitor) -> Error {
    cfw.stab = &stringtab::Writer {}
    cfw.stab.init_writer()
    cfw.stab.lookup("")
    let mutable err: Error = nil
    for (k, v) in args {
        cfw.stab.lookup(k)
        cfw.stab.lookup(v)
    }
    let mutable ws = &slicewriter::WriteSeeker {}
    {
        err = cfw.write_segment_preamble(args, ws)
        if err != nil {
            return err
        }
    }
    {
        err = cfw.write_counters(visitor, ws)
        if err != nil {
            return err
        }
    }
    {
        err = cfw.patch_segment_header(ws)
        if err != nil {
            return err
        }
    }
    {
        let err = cfw.write_bytes(ws.bytes_written())
        if err != nil {
            return err
        }
    }
    {
        err = cfw.write_footer()
        if err != nil {
            return err
        }
    }
    {
        let err = cfw.w.flush()
        if err != nil {
            return fmt::errorf("write error: %v", err)
        }
    }
    cfw.stab = nil
    return nil
}

function (cfw: &CoverageDataWriter).write_header(meta_file_hash: [byte; 16]) -> Error {
    let ch = coverage::CounterFileHeader {
        magic: coverage::cov_counter_magic,
        version: coverage::COUNTER_FILE_VERSION,
        meta_hash: meta_file_hash,
        c_flavor: cfw.cflavor,
        big_endian: false,
    }
    {
        let err = binary::write(cfw.w, binary::little_endian, ch)
        if err != nil {
            return err
        }
    }
    return nil
}

function (mutable cfw: &CoverageDataWriter).write_bytes(b: [byte]) -> Error {
    if b.length() == 0 {
        return nil
    }
    let (nw, err) = cfw.w.write(b)
    if err != nil {
        return fmt::errorf("error writing counter data: %v", err)
    }
    if b.length() != nw {
        return fmt::errorf("error writing counter data: short write")
    }
    return nil
}

function (mutable cfw: &CoverageDataWriter).write_counters(visitor: CounterVisitor, mutable ws: &slicewriter::WriteSeeker) -> Error {
    let ctrb = ([byte])::with_length(4)
    let wrval = function(val: uint32) -> Error {
        let mutable buf: [byte] = nil
        let mutable towr: integer = 0
        if cfw.cflavor == coverage::CTR_RAW {
            binary::little_endian.put_uint32(ctrb, val)
            buf = ctrb
            towr = 4
        } else if cfw.cflavor == coverage::CTR_U_LEB128 {
            cfw.tmp = cfw.tmp[..<0]
            cfw.tmp = uleb128::append_uleb128(cfw.tmp, val as uint)
            buf = cfw.tmp
            towr = buf.length()
        } else {
            panic("internal error: bad counter flavor")
        }
        {
            let (sz, err) = ws.write(buf)
            if err != nil {
                return err
            } else if sz != towr {
                return fmt::errorf("writing counters: short write")
            }
        }
        return nil
    }
    let emitter = function(pkid: uint32, funcid: uint32, counters: [uint32]) -> Error {
        cfw.csh.fcn_entries += 1
        {
            let err = wrval(counters.length() as uint32)
            if err != nil {
                return err
            }
        }
        {
            let err = wrval(pkid)
            if err != nil {
                return err
            }
        }
        {
            let err = wrval(funcid)
            if err != nil {
                return err
            }
        }
        for val in counters {
            {
                let err = wrval(val)
                if err != nil {
                    return err
                }
            }
        }
        return nil
    }
    {
        let err = visitor.visit_funcs(emitter)
        if err != nil {
            return err
        }
    }
    return nil
}

function (mutable cfw: &CoverageDataWriter).write_footer() -> Error {
    cfw.segs += 1
    let cf = coverage::CounterFileFooter { magic: coverage::cov_counter_magic, num_segments: cfw.segs }
    {
        let err = binary::write(cfw.w, binary::little_endian, cf)
        if err != nil {
            return err
        }
    }
    return nil
}
