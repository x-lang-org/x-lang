// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/lzw/writer.go
module lzw

import bufio
import errors
import fmt
import io

// A writer is a buffered, flushable writer.
interface Writer_inner extends io::ByteWriter {
    function flush() -> Error
}

// A code is a 12 bit value, stored as a uint32 when encoding to avoid
// type conversions when shifting bits.
const MAX_CODE = (1 << 12) - 1

const INVALID_CODE = (1 << 32) - 1

// There are 1<<12 possible codes, which is an upper bound on the number of
// valid hash table entries at any given point in time. tableSize is 4x that.
const TABLE_SIZE = (4 * 1) << 12

const TABLE_MASK = TABLE_SIZE - 1

// A hash table entry is a uint32. Zero is an invalid entry since the
// lower 12 bits of a valid entry must be a non-literal code.
const INVALID_ENTRY = 0

// Writer is an LZW compressor. It writes the compressed form of the data
// to an underlying writer (see `new_writer`).
export struct Writer {
    w: Writer_inner,
    lit_width: uint,
    order: Order,
    write_field: (&Writer, uint32) -> Error,
    n_bits: uint,
    width: uint,
    bits: uint32,
    hi: uint32,
    overflow: uint32,
    saved_code: uint32,
    err: Error,
    table: [uint32; TABLE_SIZE],
}

// Writer.write_lsb writes the code c for "Least Significant Bits first" data.
function (mutable w: &Writer).write_lsb(c: uint32) -> Error {
    w.bits |= c << w.n_bits
    w.n_bits += w.width
    while w.n_bits >= 8 {
        {
            let err = w.w.write_byte(w.bits as uint8)
            if err != nil {
                return err
            }
        }
        w.bits >>= 8
        w.n_bits -= 8
    }
    return nil
}

// Writer.write_msb writes the code c for "Most Significant Bits first" data.
function (mutable w: &Writer).write_msb(c: uint32) -> Error {
    w.bits |= c << (32 - w.width - w.n_bits)
    w.n_bits += w.width
    while w.n_bits >= 8 {
        {
            let err = w.w.write_byte((w.bits >> 24) as uint8)
            if err != nil {
                return err
            }
        }
        w.bits <<= 8
        w.n_bits -= 8
    }
    return nil
}

// err_out_of_codes is an internal error that means that the writer has run out
// of unused codes and a clear code needs to be sent next.
let err_out_of_codes = errors::new("lzw: out of codes")

// Writer.inc_hi increments e.hi and checks for both overflow and running out of
// unused codes. In the latter case, incHi sends a clear code, resets the
// writer state and returns errOutOfCodes.
function (mutable w: &Writer).inc_hi() -> Error {
    w.hi += 1
    if w.hi == w.overflow {
        w.width += 1
        w.overflow <<= 1
    }
    if w.hi == MAX_CODE {
        let clear = (1 as uint32) << w.lit_width
        {
            let err = w.write_field(w, clear)
            if err != nil {
                return err
            }
        }
        w.width = w.lit_width + 1
        w.hi = clear + 1
        w.overflow = clear << 1
        for i in 0..<w.table.length() {
            w.table[i] = INVALID_ENTRY
        }
        return err_out_of_codes
    }
    return nil
}

// Writer.write writes a compressed representation of p to w's underlying writer.
export function (mutable w: &Writer).write(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if w.err != nil {
        return (0, w.err)
    }
    if p.length() == 0 {
        return (0, nil)
    }
    {
        let max_lit = ((1 << w.lit_width) - 1) as uint8
        if max_lit != 0xff {
            for x in p {
                if x > max_lit {
                    w.err = errors::new("lzw: input byte too large for the litWidth")
                    return (0, w.err)
                }
            }
        }
    }
    n = p.length()
    let mutable code = w.saved_code
    if code == INVALID_CODE {
        let clear = (1 as uint32) << w.lit_width
        {
            let err = w.write_field(w, clear)
            if err != nil {
                return (0, err)
            }
        }
        (code, p) = (p[0] as uint32, p[1..])
    }
    label 'loop:
    for x in p {
        let literal = x as uint32
        let key = (code << 8) | literal
        let mutable hash = ((key >> 12) ^ key) & TABLE_MASK
        {
            let mutable h = hash
            let mutable t = w.table[hash]
            while t != INVALID_ENTRY {
                if key == t >> 12 {
                    code = t & MAX_CODE
                    continue 'loop
                }
                h = (h + 1) & TABLE_MASK
                t = w.table[h]
            }
        }
        {
            w.err = w.write_field(w, code)
            if w.err != nil {
                return (0, w.err)
            }
        }
        code = literal
        {
            let err1 = w.inc_hi()
            if err1 != nil {
                if err1 == err_out_of_codes {
                    continue
                }
                w.err = err1
                return (0, w.err)
            }
        }
        loop {
            if w.table[hash] == INVALID_ENTRY {
                w.table[hash] = (key << 12) | w.hi
                break
            }
            hash = (hash + 1) & TABLE_MASK
        }
    }
    w.saved_code = code
    return (n, nil)
}

// Writer.close closes the `Writer`, flushing any pending output. It does not close
// w's underlying writer.
export function (mutable w: &Writer).close() -> Error {
    if w.err != nil {
        if w.err == err_closed {
            return nil
        }
        return w.err
    }
    w.err = err_closed
    if w.saved_code != INVALID_CODE {
        {
            let err = w.write_field(w, w.saved_code)
            if err != nil {
                return err
            }
        }
        {
            let err = w.inc_hi()
            if err != nil and err != err_out_of_codes {
                return err
            }
        }
    } else {
        let clear = (1 as uint32) << w.lit_width
        {
            let err = w.write_field(w, clear)
            if err != nil {
                return err
            }
        }
    }
    let eof = ((1 as uint32) << w.lit_width) + 1
    {
        let err = w.write_field(w, eof)
        if err != nil {
            return err
        }
    }
    if w.n_bits > 0 {
        if w.order == MSB {
            w.bits >>= 24
        }
        {
            let err = w.w.write_byte(w.bits as uint8)
            if err != nil {
                return err
            }
        }
    }
    return w.w.flush()
}

// Writer.reset clears the `Writer`'s state and allows it to be reused again
// as a new `Writer`.
export function (mutable w: &Writer).reset(dst: io::Writer, order: Order, lit_width: integer) {
    *w = Writer {}
    w.init(dst, order, lit_width)
}

// new_writer creates a new `io::WriteCloser`.
// Writes to the returned `io::WriteCloser` are compressed and written to w.
// It is the caller's responsibility to call Close on the WriteCloser when
// finished writing.
// The number of bits to use for literal codes, litWidth, must be in the
// range [2,8] and is typically 8. Input bytes must be less than 1<<litWidth.
// It is guaranteed that the underlying type of the returned `io::WriteCloser`
// is a *`Writer`.
export function new_writer(w: io::Writer, order: Order, lit_width: integer) -> io::WriteCloser {
    return new_writer_inner(w, order, lit_width)
}

function new_writer_inner(dst: io::Writer, order: Order, lit_width: integer) -> &Writer {
    let mutable w = &Writer {}
    w.init(dst, order, lit_width)
    return w
}

function (mutable w: &Writer).init(dst: io::Writer, order: Order, lit_width: integer) {
    when order is {
        LSB => {
            w.write_field = (&Writer)::write_lsb
        }
        MSB => {
            w.write_field = (&Writer)::write_msb
        }
        _ => {
            w.err = errors::new("lzw: unknown order")
            return
        }
    }
    if lit_width < 2 or 8 < lit_width {
        w.err = fmt::errorf("lzw: litWidth %d out of range", lit_width)
        return
    }
    let (mutable bw, ok) = try_as<Writer_inner>(dst)
    if not ok and dst != nil {
        bw = bufio::new_writer(dst)
    }
    w.w = bw
    let lw = lit_width as uint
    w.order = order
    w.width = 1 + lw
    w.lit_width = lw
    w.hi = (1 << lw) + 1
    w.overflow = 1 << (lw + 1)
    w.saved_code = INVALID_CODE
}
