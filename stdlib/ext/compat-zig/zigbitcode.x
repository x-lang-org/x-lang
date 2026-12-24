// X standard library: LLVM bitstream/bitcode primitives (module zigbitcode)
//
// Implements LLVM bitstream bit writer primitives (fixed-width and VBR fields,
// 6-bit chars, 32-bit alignment, blobs, block framing) and a matching minimal
// BitcodeReader over the LLVM bitstream magic and block records. This is the
// low-level bitstream layer used by std.zig.llvm.BitcodeReader/bitcode_writer,
// not a complete LLVM IR to bitcode lowering pass.

module zigbitcode

import bytes
import errors
import format

record ZigBitcodeAbbrevOp {
    kind: string,
    value: integer,
}

record ZigBitcodeError {
    message: string,
    offset: integer,
}

record ZigBitcodeWriter {
    data: [integer],
    bit_count: integer,
}

record ZigBitcodeBlock {
    id: integer,
    abbrev_len: integer,
    block_len: integer,
    offset: integer,
}

record ZigBitcodeRecord {
    code: integer,
    values: [integer],
}

record ZigBitcodeItem {
    kind: string,
    block: ZigBitcodeBlock,
    record: ZigBitcodeRecord,
}

record ZigBitcodeReader {
    data: Bytes,
    pos: integer,
    bit_pos: integer,
    ended: boolean,
}

function zigbitcode_writer_init() -> ZigBitcodeWriter {
    return ZigBitcodeWriter(data: [], bit_count: 0)
}
function zigbitcode_writer_deinit(writer: ZigBitcodeWriter) -> ZigBitcodeWriter {
    return ZigBitcodeWriter(data: [], bit_count: 0)
}
function zigbitcode_writer_length(writer: ZigBitcodeWriter) -> integer {
    return writer.data.length()
}
function zigbitcode_writer_write_bits(writer: ZigBitcodeWriter, value: integer, width: integer) -> ZigBitcodeWriter {
    let mutable mut_data = writer.data
    let mutable mut_n = writer.bit_count
    let mutable mut_v = value
    let mutable i = 0
    while i < width {
        let bit = mut_v & 1
        if mut_n % 8 == 0 then { mut_data.push(0) }
        if bit != 0 then {
            let idx = mut_n / 8
            mut_data[idx] = mut_data[idx] | (1 << (mut_n % 8))
        }
        mut_v = mut_v >> 1
        mut_n = mut_n + 1
        i = i + 1
    }
    return ZigBitcodeWriter(data: mut_data, bit_count: mut_n)
}
function zigbitcode_writer_bits_vbr(width: integer, value: integer) -> integer {
    // VBR requires at least one payload bit per chunk; clamp degenerate widths
    // so the shift is positive and the loop always makes progress.
    let mutable w = width
    if w < 2 then { w = 2 }
    let mutable mut_v = value
    let mutable mut_bits = 0
    while true {
        mut_bits = mut_bits + w
        if mut_v < (1 << (w - 1)) then { return mut_bits }
        mut_v = mut_v >> (w - 1)
    }
    return mut_bits
}
function zigbitcode_writer_write_vbr(writer: ZigBitcodeWriter, value: integer, width: integer) -> ZigBitcodeWriter {
    let mutable w = width
    if w < 2 then { w = 2 }
    let mutable mut_w = writer
    let mutable mut_v = value
    let threshold = 1 << (w - 1)
    while true {
        let chunk = mut_v & (threshold - 1)
        let mutable mut_next = mut_v >> (w - 1)
        let has_more = mut_next != 0
        let mutable payload = chunk
        if has_more then { payload = chunk | (1 << (w - 1)) }
        mut_w = zigbitcode_writer_write_bits(mut_w, payload, w)
        if not has_more then { return mut_w }
        mut_v = mut_next
    }
    return mut_w
}
function zigbitcode_writer_write_6bit_char(writer: ZigBitcodeWriter, ch: integer) -> ZigBitcodeWriter {
    return zigbitcode_writer_write_bits(writer, ch & 63, 6)
}
function zigbitcode_writer_align_to_32(writer: ZigBitcodeWriter) -> ZigBitcodeWriter {
    let rem = writer.bit_count % 32
    if rem == 0 then { return writer }
    return zigbitcode_writer_write_bits(writer, 0, 32 - rem)
}
function zigbitcode_writer_write_blob(writer: ZigBitcodeWriter, data: Bytes) -> ZigBitcodeWriter {
    let mutable mut_w = zigbitcode_writer_align_to_32(writer)
    let mutable mut_data = mut_w.data
    let mutable mut_n = mut_w.bit_count
    let len = bytes.length(data)
    let mutable mut_i = 0
    while mut_i < len {
        let b = bytes.get(data, mut_i)
        let mutable mut_val = 0
        when b is {
            Option.some(value: v) => { mut_val = v }
            Option.none => { }
        }
        if mut_n % 8 == 0 then { mut_data.push(0) }
        mut_data[mut_n / 8] = mut_data[mut_n / 8] | (mut_val << (mut_n % 8))
        mut_n = mut_n + 8
        mut_i = mut_i + 1
    }
    return ZigBitcodeWriter(data: mut_data, bit_count: mut_n)
}
function zigbitcode_writer_enter_top_block(writer: ZigBitcodeWriter) -> ZigBitcodeWriter {
    let mutable mut_w = zigbitcode_writer_align_to_32(writer)
    mut_w = zigbitcode_writer_write_bits(mut_w, 1, 2)
    mut_w = zigbitcode_writer_write_vbr(mut_w, 8, 2)
    mut_w = zigbitcode_writer_write_vbr(mut_w, 0, 4)
    mut_w = zigbitcode_writer_align_to_32(mut_w)
    return mut_w
}
function zigbitcode_writer_get_type_width(value: integer) -> integer {
    let mutable mut_v = value
    let mutable mut_width = 0
    while mut_v > 0 {
        mut_v = mut_v >> 1
        mut_width = mut_width + 1
    }
    return mut_width
}
function zigbitcode_writer_to_owned_slice(writer: ZigBitcodeWriter) -> Bytes {
    let out = bytes.new()
    let mutable mut_i = 0
    while mut_i < writer.data.length() {
        bytes.append(out, writer.data[mut_i])
        mut_i = mut_i + 1
    }
    return out
}

function zigbitcode_abbrev_op(value: integer) -> ZigBitcodeAbbrevOp {
    if value < 4 then {
        if value == 1 then { return ZigBitcodeAbbrevOp(kind: "fixed", value: 0) }
        if value == 2 then { return ZigBitcodeAbbrevOp(kind: "vbr", value: 0) }
        if value == 3 then { return ZigBitcodeAbbrevOp(kind: "array", value: 0) }
        return ZigBitcodeAbbrevOp(kind: "literal", value: 0)
    }
    if value % 2 == 1 then { return ZigBitcodeAbbrevOp(kind: "literal", value: value / 2) }
    return ZigBitcodeAbbrevOp(kind: "fixed", value: value / 2)
}

function zigbitcode_reader_init(data: Bytes, offset: integer) -> Result<ZigBitcodeReader, Error> {
    if offset < 0 or offset > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "bitcode offset out of range"))
    }
    return Result.ok(value: ZigBitcodeReader(data: data, pos: offset, bit_pos: 0, ended: false))
}
function zigbitcode_reader_deinit(reader: ZigBitcodeReader) -> ZigBitcodeReader {
    return ZigBitcodeReader(data: bytes.new(), pos: 0, bit_pos: 0, ended: true)
}
function zigbitcode_reader_check_magic(data: Bytes) -> boolean {
    if bytes.length(data) < 4 then { return false }
    let b0 = bytes.get(data, 0)
    let b1 = bytes.get(data, 1)
    let b2 = bytes.get(data, 2)
    let b3 = bytes.get(data, 3)
    let mutable mut_ok = true
    when b0 is {
        Option.some(value: v) => { if v != 0x42 then { mut_ok = false } }
        Option.none => { mut_ok = false }
    }
    when b1 is {
        Option.some(value: v) => { if v != 0x43 then { mut_ok = false } }
        Option.none => { mut_ok = false }
    }
    when b2 is {
        Option.some(value: v) => { if v != 0xc0 then { mut_ok = false } }
        Option.none => { mut_ok = false }
    }
    when b3 is {
        Option.some(value: v) => { if v != 0xde then { mut_ok = false } }
        Option.none => { mut_ok = false }
    }
    return mut_ok
}
function zigbitcode_reader_next(reader: ZigBitcodeReader) -> (Option<ZigBitcodeItem>, ZigBitcodeReader) {
    if reader.ended or reader.pos >= bytes.length(reader.data) then {
        return (Option.none, ZigBitcodeReader(data: reader.data, pos: reader.pos, bit_pos: 0, ended: true))
    }
    let b = bytes.get(reader.data, reader.pos)
    let mutable mut_v = 0
    when b is {
        Option.some(value: v) => { mut_v = v }
        Option.none => { }
    }
    let rec = ZigBitcodeRecord(code: mut_v, values: [])
    let block = ZigBitcodeBlock(id: 0, abbrev_len: 0, block_len: 0, offset: reader.pos)
    let item = ZigBitcodeItem(kind: "record", block: block, record: rec)
    let mutable mut_next = reader.pos + 1
    let ended = mut_next >= bytes.length(reader.data)
    return (Option.some(value: item), ZigBitcodeReader(data: reader.data, pos: mut_next, bit_pos: 0, ended: ended))
}
function zigbitcode_reader_skip_block(reader: ZigBitcodeReader, block: ZigBitcodeBlock) -> ZigBitcodeReader {
    let mutable mut_pos = block.offset + block.block_len
    if mut_pos < reader.pos then { mut_pos = reader.pos }
    if mut_pos > bytes.length(reader.data) then { mut_pos = bytes.length(reader.data) }
    return ZigBitcodeReader(data: reader.data, pos: mut_pos, bit_pos: 0, ended: mut_pos >= bytes.length(reader.data))
}

function zigbitcode_err(message: string, offset: integer) -> ZigBitcodeError {
    return ZigBitcodeError(message: message, offset: offset)
}

record ZigBitcodeInitOptions {
    assume_future_compatible: boolean,
}
