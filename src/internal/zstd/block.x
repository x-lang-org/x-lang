// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/zstd/block.go
module zstd

import io

// DEBUG can be set in the source to print debug info using println.
const DEBUG = false

// Reader.compressed_block decompresses a compressed block, storing the decompressed
// data in r.buffer. The blockSize argument is the compressed size.
// RFC 3.1.1.3.
function (mutable r: &Reader).compressed_block(block_size: integer) -> Error {
    if r.compressed_buf.length() >= block_size {
        r.compressed_buf = r.compressed_buf[..<block_size]
    } else {
        let need = block_size - r.compressed_buf.length()
        r.compressed_buf = r.compressed_buf.extend(([byte])::with_length(need))
    }
    {
        let (_, err) = io::read_full(r.r, r.compressed_buf)
        if err != nil {
            return r.wrap_non_eof_error(0, err)
        }
    }
    let data = r.compressed_buf as Block
    let mutable off = 0
    r.buffer = r.buffer[..<0]
    let (litoff, litbuf, mutable err) = r.read_literals(data, off, r.literals[..<0])
    if err != nil {
        return err
    }
    r.literals = litbuf
    off = litoff
    let mutable seq_count: integer = 0
    (seq_count, off, err) = r.init_seqs(data, off)
    if err != nil {
        return err
    }
    if seq_count == 0 {
        if off < data.length() {
            return r.make_error(off, "extraneous data after no sequences")
        }
        r.buffer = r.buffer.extend(litbuf)
        return nil
    }
    return r.exec_seqs(data, off, litbuf, seq_count)
}

// SeqCode is the kind of sequence codes we have to handle.
type SeqCode = integer

const SEQ_LITERAL: SeqCode = 0

const SEQ_OFFSET: SeqCode = 1

const SEQ_MATCH: SeqCode = 2

// SeqCodeInfoData is the information needed to set up seqTables and
// seqTableBits for a particular kind of sequence code.
struct SeqCodeInfoData {
    predef_table: [FseBaselineEntry],
    predef_table_bits: integer,
    max_sym: integer,
    max_bits: integer,
    to_baseline: (&Reader, integer, [FseEntry], [FseBaselineEntry]) -> Error,
}

// seq_code_info is the seqCodeInfoData for each kind of sequence code.
let mutable seq_code_info = ([SeqCodeInfoData; 3]) { SeqCodeInfoData {
    predef_table: predefined_literal_table[..],
    predef_table_bits: 6,
    max_sym: 35,
    max_bits: 9,
    to_baseline: (&Reader)::make_literal_baseline_fse,
}, SeqCodeInfoData {
    predef_table: predefined_offset_table[..],
    predef_table_bits: 5,
    max_sym: 31,
    max_bits: 8,
    to_baseline: (&Reader)::make_offset_baseline_fse,
}, SeqCodeInfoData {
    predef_table: predefined_match_table[..],
    predef_table_bits: 6,
    max_sym: 52,
    max_bits: 9,
    to_baseline: (&Reader)::make_match_baseline_fse,
} }

// Reader.init_seqs reads the Sequences_Section_Header and sets up the FSE
// tables used to read the sequence codes. It returns the number of
// sequences and the new offset. RFC 3.1.1.3.2.1.
function (mutable r: &Reader).init_seqs(data: Block, mutable off: integer) -> (integer, integer, Error) {
    if off >= data.length() {
        return (0, 0, r.make_eof_error(off))
    }
    let seq_hdr = data[off]
    off += 1
    if seq_hdr == 0 {
        return (0, off, nil)
    }
    let mutable seq_count: integer = 0
    if seq_hdr < 128 {
        seq_count = seq_hdr as integer
    } else if seq_hdr < 255 {
        if off >= data.length() {
            return (0, 0, r.make_eof_error(off))
        }
        seq_count = (((seq_hdr as integer) - 128) << 8) + (data[off] as integer)
        off += 1
    } else {
        if off + 1 >= data.length() {
            return (0, 0, r.make_eof_error(off))
        }
        seq_count = (data[off] as integer) + ((data[off + 1] as integer) << 8) + 0x7f00
        off += 2
    }
    if off >= data.length() {
        return (0, 0, r.make_eof_error(off))
    }
    let sym_mode = data[off]
    if sym_mode & 3 != 0 {
        return (0, 0, r.make_error(off, "invalid symbol compression mode"))
    }
    off += 1
    let mutable err: Error = nil
    (off, err) = r.set_seq_table(data, off, SEQ_LITERAL, (sym_mode >> 6) & 3)
    if err != nil {
        return (0, 0, err)
    }
    (off, err) = r.set_seq_table(data, off, SEQ_OFFSET, (sym_mode >> 4) & 3)
    if err != nil {
        return (0, 0, err)
    }
    (off, err) = r.set_seq_table(data, off, SEQ_MATCH, (sym_mode >> 2) & 3)
    if err != nil {
        return (0, 0, err)
    }
    return (seq_count, off, nil)
}

// Reader.set_seq_table uses the Compression_Mode in mode to set up r.seqTables and
// r.seqTableBits for kind. We store these in the Reader because one of
// the modes simply reuses the value from the last block in the frame.
function (mutable r: &Reader).set_seq_table(data: Block, mutable off: integer, kind: SeqCode, mode: byte) -> (integer, Error) {
    let info = &seq_code_info[kind]
    when mode is {
        0 => {
            r.seq_tables[kind] = info.predef_table
            r.seq_table_bits[kind] = info.predef_table_bits as uint8
            return (off, nil)
        }
        1 => {
            if off >= data.length() {
                return (0, r.make_eof_error(off))
            }
            let rle = data[off]
            off += 1
            let entry: [FseEntry] = [FseEntry { sym: rle, bits: 0, base: 0 }]
            if r.seq_table_buffers[kind].capacity() == 0 {
                r.seq_table_buffers[kind] = ([FseBaselineEntry])::with_length(1 << info.max_bits)
            }
            r.seq_table_buffers[kind] = r.seq_table_buffers[kind][..<1]
            {
                let err = info.to_baseline(r, off, entry, r.seq_table_buffers[kind])
                if err != nil {
                    return (0, err)
                }
            }
            r.seq_tables[kind] = r.seq_table_buffers[kind]
            r.seq_table_bits[kind] = 0
            return (off, nil)
        }
        2 => {
            if r.fse_scratch.capacity() < 1 << info.max_bits {
                r.fse_scratch = ([FseEntry])::with_length(1 << info.max_bits)
            }
            r.fse_scratch = r.fse_scratch[..<1 << info.max_bits]
            let (table_bits, roff, err) = r.read_fse(data, off, info.max_sym, info.max_bits, r.fse_scratch)
            if err != nil {
                return (0, err)
            }
            r.fse_scratch = r.fse_scratch[..<1 << table_bits]
            if r.seq_table_buffers[kind].capacity() == 0 {
                r.seq_table_buffers[kind] = ([FseBaselineEntry])::with_length(1 << info.max_bits)
            }
            r.seq_table_buffers[kind] = r.seq_table_buffers[kind][..<1 << table_bits]
            {
                let err = info.to_baseline(r, roff, r.fse_scratch, r.seq_table_buffers[kind])
                if err != nil {
                    return (0, err)
                }
            }
            r.seq_tables[kind] = r.seq_table_buffers[kind]
            r.seq_table_bits[kind] = table_bits as uint8
            return (roff, nil)
        }
        3 => {
            if r.seq_tables[kind].length() == 0 {
                return (0, r.make_error(off, "missing repeat sequence FSE table"))
            }
            return (off, nil)
        }
    }
    panic("unreachable")
}

// Reader.exec_seqs reads and executes the sequences. RFC 3.1.1.3.2.1.2.
function (mutable r: &Reader).exec_seqs(data: Block, off: integer, mutable litbuf: [byte], seq_count: integer) -> Error {
    let (mutable rbr, mutable err) = r.make_reverse_bit_reader(data, data.length() - 1, off)
    if err != nil {
        return err
    }
    let mutable literal_state: uint32 = 0
    (literal_state, err) = rbr.val(r.seq_table_bits[SEQ_LITERAL])
    if err != nil {
        return err
    }
    let mutable offset_state: uint32 = 0
    (offset_state, err) = rbr.val(r.seq_table_bits[SEQ_OFFSET])
    if err != nil {
        return err
    }
    let mutable match_state: uint32 = 0
    (match_state, err) = rbr.val(r.seq_table_bits[SEQ_MATCH])
    if err != nil {
        return err
    }
    let mutable seq = 0
    while seq < seq_count {
        if r.buffer.length() + litbuf.length() > 128 << 10 {
            return rbr.make_error("uncompressed size too big")
        }
        let ptoffset = &r.seq_tables[SEQ_OFFSET][offset_state]
        let ptmatch = &r.seq_tables[SEQ_MATCH][match_state]
        let ptliteral = &r.seq_tables[SEQ_LITERAL][literal_state]
        let (mutable add, mutable err) = rbr.val(ptoffset.basebits)
        if err != nil {
            return err
        }
        let mutable offset = ptoffset.baseline + add
        (add, err) = rbr.val(ptmatch.basebits)
        if err != nil {
            return err
        }
        let match = ptmatch.baseline + add
        (add, err) = rbr.val(ptliteral.basebits)
        if err != nil {
            return err
        }
        let literal = ptliteral.baseline + add
        if ptoffset.basebits > 1 {
            r.repeated_offset3 = r.repeated_offset2
            r.repeated_offset2 = r.repeated_offset1
            r.repeated_offset1 = offset
        } else {
            if literal == 0 {
                offset += 1
            }
            when offset is {
                1 => {
                    offset = r.repeated_offset1
                }
                2 => {
                    offset = r.repeated_offset2
                    r.repeated_offset2 = r.repeated_offset1
                    r.repeated_offset1 = offset
                }
                3 => {
                    offset = r.repeated_offset3
                    r.repeated_offset3 = r.repeated_offset2
                    r.repeated_offset2 = r.repeated_offset1
                    r.repeated_offset1 = offset
                }
                4 => {
                    offset = r.repeated_offset1 - 1
                    r.repeated_offset3 = r.repeated_offset2
                    r.repeated_offset2 = r.repeated_offset1
                    r.repeated_offset1 = offset
                }
            }
        }
        seq += 1
        if seq < seq_count {
            (add, err) = rbr.val(ptliteral.bits)
            if err != nil {
                return err
            }
            literal_state = (ptliteral.base as uint32) + add
            (add, err) = rbr.val(ptmatch.bits)
            if err != nil {
                return err
            }
            match_state = (ptmatch.base as uint32) + add
            (add, err) = rbr.val(ptoffset.bits)
            if err != nil {
                return err
            }
            offset_state = (ptoffset.base as uint32) + add
        }
        if DEBUG {
            println("literal", literal, "offset", offset, "match", match)
        }
        if literal > litbuf.length() as uint32 {
            return rbr.make_error("literal byte overflow")
        }
        if literal > 0 {
            r.buffer = r.buffer.extend(litbuf[..<literal])
            litbuf = litbuf[literal..]
        }
        if match > 0 {
            {
                let err = r.copy_from_window(&rbr, offset, match)
                if err != nil {
                    return err
                }
            }
        }
    }
    r.buffer = r.buffer.extend(litbuf)
    if rbr.cnt != 0 {
        return r.make_error(off, "extraneous data after sequences")
    }
    return nil
}

// Copy match bytes from the decoded output, or the window, at offset.
function (mutable r: &Reader).copy_from_window(mutable rbr: &ReverseBitReader, offset: uint32, mutable match: uint32) -> Error {
    if offset == 0 {
        return rbr.make_error("invalid zero offset")
    }
    let mutable buffer_offset = 0 as uint32
    let len_block = r.buffer.length() as uint32
    if len_block < offset {
        let len_window = r.window.len()
        let mutable copy = offset - len_block
        if copy > len_window {
            return rbr.make_error("offset past window")
        }
        let window_offset = len_window - copy
        if copy > match {
            copy = match
        }
        r.buffer = r.window.append_to(r.buffer, window_offset, window_offset + copy)
        match -= copy
    } else {
        buffer_offset = len_block - offset
    }
    while match > 0 {
        let mutable copy = (r.buffer.length() as uint32) - buffer_offset
        if copy > match {
            copy = match
        }
        r.buffer = r.buffer.extend(r.buffer[buffer_offset..<buffer_offset + copy])
        match -= copy
    }
    return nil
}
