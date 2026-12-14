// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/dict_decoder.go
module flate

// DictDecoder implements the LZ77 sliding dictionary as used in decompression.
// LZ77 decompresses data through sequences of two forms of commands:
// - Literal insertions: Runs of one or more symbols are inserted into the data
// stream as is. This is accomplished through the writeByte method for a
// single symbol, or combinations of writeSlice/writeMark for multiple symbols.
// Any valid stream must start with a literal insertion if no preset dictionary
// is used.
// - Backward copies: Runs of one or more symbols are copied from previously
// emitted data. Backward copies come as the tuple (dist, length) where dist
// determines how far back in the stream to copy from and length determines how
// many bytes to copy. Note that it is valid for the length to be greater than
// the distance. Since LZ77 uses forward copies, that situation is used to
// perform a form of run-length encoding on repeated runs of symbols.
// The writeCopy and tryWriteCopy are used to implement this command.
// For performance reasons, this implementation performs little to no sanity
// checks about the arguments. As such, the invariants documented for each
// method call must be respected.
struct DictDecoder {
    hist: [byte],
    wr_pos: integer,
    rd_pos: integer,
    full: boolean,
}

// DictDecoder.init initializes dictDecoder to have a sliding window dictionary of the given
// size. If a preset dict is provided, it will initialize the dictionary with
// the contents of dict.
function (mutable dd: &DictDecoder).init(size: integer, mutable dict: [byte]) {
    *dd = DictDecoder { hist: dd.hist }
    if dd.hist.capacity() < size {
        dd.hist = ([byte])::with_length(size)
    }
    dd.hist = dd.hist[..<size]
    if dict.length() > dd.hist.length() {
        dict = dict[dict.length() - dd.hist.length()..]
    }
    dd.wr_pos = dd.hist.copy_from(dict)
    if dd.wr_pos == dd.hist.length() {
        dd.wr_pos = 0
        dd.full = true
    }
    dd.rd_pos = dd.wr_pos
}

// DictDecoder.hist_size reports the total amount of historical data in the dictionary.
function (dd: &DictDecoder).hist_size() -> integer {
    if dd.full {
        return dd.hist.length()
    }
    return dd.wr_pos
}

// DictDecoder.avail_read reports the number of bytes that can be flushed by readFlush.
function (dd: &DictDecoder).avail_read() -> integer {
    return dd.wr_pos - dd.rd_pos
}

// DictDecoder.avail_write reports the available amount of output buffer space.
function (dd: &DictDecoder).avail_write() -> integer {
    return dd.hist.length() - dd.wr_pos
}

// DictDecoder.write_slice returns a slice of the available buffer to write data to.
// This invariant will be kept: s.length() <= availWrite()
function (dd: &DictDecoder).write_slice() -> [byte] {
    return dd.hist[dd.wr_pos..]
}

// DictDecoder.write_mark advances the writer pointer by cnt.
// This invariant must be kept: 0 <= cnt <= availWrite()
function (mutable dd: &DictDecoder).write_mark(cnt: integer) {
    dd.wr_pos += cnt
}

// DictDecoder.write_byte writes a single byte to the dictionary.
// This invariant must be kept: 0 < availWrite()
function (mutable dd: &DictDecoder).write_byte(c: byte) {
    dd.hist[dd.wr_pos] = c
    dd.wr_pos += 1
}

// DictDecoder.write_copy copies a string at a given (dist, length) to the output.
// This returns the number of bytes copied and may be less than the requested
// length if the available space in the output buffer is too small.
// This invariant must be kept: 0 < dist <= histSize()
function (mutable dd: &DictDecoder).write_copy(dist: integer, length: integer) -> integer {
    let dst_base = dd.wr_pos
    let mutable dst_pos = dst_base
    let mutable src_pos = dst_pos - dist
    let end_pos = min(dst_pos + length, dd.hist.length())
    if src_pos < 0 {
        src_pos += dd.hist.length()
        dst_pos += dd.hist[dst_pos..<end_pos].copy_from(dd.hist[src_pos..])
        src_pos = 0
    }
    while dst_pos < end_pos {
        dst_pos += dd.hist[dst_pos..<end_pos].copy_from(dd.hist[src_pos..<dst_pos])
    }
    dd.wr_pos = dst_pos
    return dst_pos - dst_base
}

// DictDecoder.try_write_copy tries to copy a string at a given (distance, length) to the
// output. This specialized version is optimized for short distances.
// This method is designed to be inlined for performance reasons.
// This invariant must be kept: 0 < dist <= histSize()
function (mutable dd: &DictDecoder).try_write_copy(dist: integer, length: integer) -> integer {
    let mutable dst_pos = dd.wr_pos
    let end_pos = dst_pos + length
    if dst_pos < dist or end_pos > dd.hist.length() {
        return 0
    }
    let dst_base = dst_pos
    let src_pos = dst_pos - dist
    while dst_pos < end_pos {
        dst_pos += dd.hist[dst_pos..<end_pos].copy_from(dd.hist[src_pos..<dst_pos])
    }
    dd.wr_pos = dst_pos
    return dst_pos - dst_base
}

// DictDecoder.read_flush returns a slice of the historical buffer that is ready to be
// emitted to the user. The data returned by readFlush must be fully consumed
// before calling any other dictDecoder methods.
function (mutable dd: &DictDecoder).read_flush() -> [byte] {
    let to_read = dd.hist[dd.rd_pos..<dd.wr_pos]
    dd.rd_pos = dd.wr_pos
    if dd.wr_pos == dd.hist.length() {
        (dd.wr_pos, dd.rd_pos) = (0, 0)
        dd.full = true
    }
    return to_read
}
