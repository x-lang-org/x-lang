// LZW compression/decompression (compress/lzw): variable-width LSB-first
// code packing compatible with TIFF/GIF style streams.

module lzw

import bytes
import errors

constant LZW_LSB = 0
constant LZW_MSB = 1

record LzwReader {
    data: Bytes,
    order: integer,
    lit_width: integer,
    position: integer,
    bit_buffer: integer,
    bit_count: integer,
    clear_code: integer,
    eoi_code: integer,
    next_code: integer,
    width: integer,
    dictionary: [[integer]],
    output: Bytes,
    done: boolean,
    closed: boolean,
}

record LzwWriter {
    order: integer,
    lit_width: integer,
    width: integer,
    next_code: integer,
    overflow: integer,
    bit_buffer: integer,
    bit_count: integer,
    saved_code: integer,
    started: boolean,
    closed: boolean,
    output: Bytes,
    emitted: integer,
    table_keys: [integer],
    table_values: [integer],
}

function lzw_lsb_reader(data: Bytes, order: integer, lit_width: integer) -> LzwReader {
    let clear = 1 << lit_width
    let eoi = clear + 1
    return LzwReader(
        data: data, order: order, lit_width: lit_width, position: 0,
        bit_buffer: 0, bit_count: 0, clear_code: clear, eoi_code: eoi,
        next_code: eoi + 1, width: lit_width + 1,
        dictionary: [], output: bytes.new(), done: false, closed: false)
}

function lzw_read_code(mutable reader: LzwReader) -> Result<integer, Error> {
    let total = bytes.length(reader.data)
    while reader.bit_count < reader.width {
        if reader.position >= total then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "lzw: unexpected end of input"))
        }
        let byte_value = _runtime_bytes_get(reader.data, reader.position) & 255
        reader.position += 1
        if reader.order == 0 then {
            reader.bit_buffer = reader.bit_buffer | (byte_value << reader.bit_count)
        } else {
            reader.bit_buffer = (reader.bit_buffer << 8) | byte_value
        }
        reader.bit_count += 8
    }
    let mask = (1 << reader.width) - 1
    let mutable code = 0
    if reader.order == 0 then {
        code = reader.bit_buffer & mask
        reader.bit_buffer = reader.bit_buffer >> reader.width
    } else {
        let shift = reader.bit_count - reader.width
        code = (reader.bit_buffer >> shift) & mask
        if shift == 0 then { reader.bit_buffer = 0 } else { reader.bit_buffer = reader.bit_buffer & ((1 << shift) - 1) }
    }
    reader.bit_count -= reader.width
    return Result.ok(value: code)
}

function lzw_decode_all(data: Bytes, order: integer = 0, lit_width: integer = 8, max_output: integer = 67108864) -> Result<Bytes, Error> {
    if order != LZW_LSB and order != LZW_MSB then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "lzw: unknown order"))
    }
    if lit_width < 2 or lit_width > 8 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "lzw: litWidth " + string(lit_width) + " out of range"))
    }
    if max_output < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "lzw: max_output must not be negative"))
    }
    let mutable reader = lzw_lsb_reader(data, order, lit_width)
    let clear_code = reader.clear_code
    let eoi_code = reader.eoi_code
    let mutable suffix: [integer] = []
    let mutable prefix: [integer] = []
    let mutable z = 0
    while z < 4096 {
        suffix.push(0)
        prefix.push(0)
        z += 1
    }
    // hi starts at eoi_code (Go's decoder sets hi = clear+1 = eof and bumps
    // before each decode step); `limit` mirrors the decoder's max code.
    let mutable hi = eoi_code
    let mutable width = lit_width + 1
    let mutable overflow = 1 << width
    let mutable last = -1
    let out = bytes.new()
    let mutable running = true
    while running {
        let code_result = lzw_read_code(reader)
        let mutable code = 0
        when code_result is {
            Result.ok(value: c) => { code = c }
            Result.error(problem: e) => {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "lzw: unexpected EOF"))
            }
        }
        if code < clear_code then {
            if bytes.length(out) >= max_output then {
                return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "lzw: decompressed output exceeds max_output"))
            }
            bytes.append(out, code)
            if last != -1 then {
                suffix[hi] = code
                prefix[hi] = last
            }
        } else if code == clear_code then {
            width = 1 + lit_width
            reader.width = width
            hi = eoi_code
            overflow = 1 << width
            last = -1
            continue
        } else if code == eoi_code then {
            running = false
            break
        } else if code <= hi then {
            let mutable expansion: [integer] = []
            let mutable c = code
            let mutable head = -1
            if code == hi and last == -1 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "lzw: invalid code"))
            }
            if code == hi and last != -1 then {
                let mutable walk = last
                while walk >= clear_code {
                    walk = prefix[walk]
                }
                head = walk
                c = last
            }
            let mutable tail: [integer] = []
            while c >= clear_code {
                tail.push(suffix[c])
                c = prefix[c]
            }
            expansion.push(c)
            let mutable t = tail.length() - 1
            while t >= 0 {
                expansion.push(tail[t])
                t -= 1
            }
            if head >= 0 then {
                expansion.push(head)
            }
            if bytes.length(out) + expansion.length() > max_output then {
                return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "lzw: decompressed output exceeds max_output"))
            }
            let mutable j = 0
            while j < expansion.length() {
                bytes.append(out, expansion[j])
                j += 1
            }
            if last != -1 then {
                suffix[hi] = c
                prefix[hi] = last
            }
        } else {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "lzw: invalid code"))
        }
        last = code
        hi += 1
        if hi >= overflow then {
            if width == 12 then {
                last = -1
                hi -= 1
            } else {
                width += 1
                reader.width = width
                overflow = 1 << width
            }
        }
    }
    return Result.ok(value: out)
}

function lzw_decode(data: Bytes, order: integer = 0, lit_width: integer = 8, max_output: integer = 67108864) -> Result<Bytes, Error> {
    return lzw_decode_all(data, order, lit_width, max_output)
}

function lzw_new_reader(data: Bytes, order: integer = 0, lit_width: integer = 8) -> Result<LzwReader, Error> {
    if order != LZW_LSB and order != LZW_MSB then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "lzw: unknown order"))
    }
    if lit_width < 2 or lit_width > 8 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "lzw: litWidth " + string(lit_width) + " out of range"))
    }
    return Result.ok(value: lzw_lsb_reader(data, order, lit_width))
}

function lzw_reader_close(mutable reader: LzwReader) -> unit {
    reader.closed = true
    reader.done = true
}

function lzw_reader_read(reader: LzwReader, max_output: integer = 67108864) -> Result<Bytes, Error> {
    let mutable r = reader
    if r.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "lzw: reader is closed"))
    }
    if r.done then {
        return Result.ok(value: bytes.new())
    }
    let decoded = lzw_decode_all(r.data, r.order, r.lit_width, max_output)
    when decoded is {
        Result.ok(value: out) => {
            r.output = out
            r.done = true
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "lzw: decode failed"))
}

function lzw_reader_reset(reader: LzwReader, data: Bytes) -> LzwReader {
    let fresh = lzw_lsb_reader(data, reader.order, reader.lit_width)
    let mutable r = reader
    r.data = fresh.data
    r.position = 0
    r.bit_buffer = 0
    r.bit_count = 0
    r.clear_code = fresh.clear_code
    r.eoi_code = fresh.eoi_code
    r.next_code = fresh.next_code
    r.width = fresh.width
    r.dictionary = []
    r.output = bytes.new()
    r.done = false
    r.closed = false
    return r
}

function lzw_new_writer(order: integer, lit_width: integer) -> LzwWriter {
    let mutable writer = LzwWriter(order: order, lit_width: lit_width, width: lit_width + 1, next_code: 0, overflow: 0, bit_buffer: 0, bit_count: 0, saved_code: -1, started: false, closed: false, output: bytes.new(), emitted: 0, table_keys: [], table_values: [])
    let clear = 1 << lit_width
    writer.next_code = clear + 1
    writer.overflow = clear << 1
    let mutable i = 0
    while i < 16384 {
        writer.table_keys.push(-1)
        writer.table_values.push(-1)
        i += 1
    }
    return writer
}

function lzw_table_hash(key: integer) -> integer {
    return ((key >> 12) ^ key) & 16383
}

function lzw_emit_code(mutable writer: LzwWriter, code: integer) {
    let mask = (1 << writer.width) - 1
    if writer.order == LZW_LSB then {
        writer.bit_buffer = writer.bit_buffer | ((code & mask) << writer.bit_count)
        writer.bit_count += writer.width
        while writer.bit_count >= 8 {
            bytes.append(writer.output, writer.bit_buffer & 255)
            writer.bit_buffer = writer.bit_buffer >> 8
            writer.bit_count -= 8
        }
    } else {
        writer.bit_buffer = (writer.bit_buffer << writer.width) | (code & mask)
        writer.bit_count += writer.width
        while writer.bit_count >= 8 {
            let shift = writer.bit_count - 8
            bytes.append(writer.output, (writer.bit_buffer >> shift) & 255)
            if shift == 0 then { writer.bit_buffer = 0 } else { writer.bit_buffer = writer.bit_buffer & ((1 << shift) - 1) }
            writer.bit_count -= 8
        }
    }
}

function lzw_inc_hi(mutable writer: LzwWriter) -> Result<unit, Error> {
    writer.next_code += 1
    if writer.next_code == writer.overflow then {
        writer.width += 1
        writer.overflow = writer.overflow << 1
    }
    if writer.next_code == 4095 then {
        let clear = 1 << writer.lit_width
        lzw_emit_code(writer, clear)
        writer.width = writer.lit_width + 1
        writer.next_code = clear + 1
        writer.overflow = clear << 1
        let mutable i = 0
        while i < 16384 {
            writer.table_keys[i] = -1
            writer.table_values[i] = -1
            i += 1
        }
        return Result.error(problem: errors.new(kind: ErrorKind.other, message: "lzw: out of codes"))
    }
    return Result.ok(value: ())
}

function lzw_writer_write(mutable writer: LzwWriter, data: Bytes) -> Result<Bytes, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "lzw: writer is closed"))
    }
    if writer.order != LZW_LSB and writer.order != LZW_MSB then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "lzw: unknown order"))
    }
    if writer.lit_width < 2 or writer.lit_width > 8 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "lzw: litWidth " + string(writer.lit_width) + " out of range"))
    }
    let total = bytes.length(data)
    if total == 0 then {
        return Result.ok(value: bytes.new())
    }
    let max_lit = (1 << writer.lit_width) - 1
    let mutable p = 0
    if max_lit != 255 then {
        let mutable check_pos = 0
        while check_pos < total {
            let b = _runtime_bytes_get(data, check_pos) & 255
            if b > max_lit then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "lzw: input byte too large for the litWidth"))
            }
            check_pos += 1
        }
    }
    let mutable code = writer.saved_code
    if not writer.started then {
        let clear = 1 << writer.lit_width
        lzw_emit_code(writer, clear)
        writer.started = true
        code = _runtime_bytes_get(data, 0) & 255
        p = 1
    }
    while p < total {
        let literal = _runtime_bytes_get(data, p) & 255
        let key = (code << 8) | literal
        let mutableslot = lzw_table_hash(key)
        let mutable slot = mutableslot
        let mutable found = false
        let mutable continuing = true
        while continuing {
            let t = writer.table_values[slot]
            if t < 0 then {
                continuing = false
            } else if writer.table_keys[slot] == key then {
                code = t
                found = true
                continuing = false
            } else {
                slot = (slot + 1) & 16383
            }
        }
        if found then {
            p += 1
        } else {
            lzw_emit_code(writer, code)
            code = literal
            p += 1
            let inc = lzw_inc_hi(writer)
            when inc is {
                Result.ok(value: _) => {
                    let mutableslot2 = lzw_table_hash(key)
                    let mutable insert_slot = mutableslot2
                    let mutable placing = true
                    while placing {
                        if writer.table_values[insert_slot] < 0 then {
                            writer.table_keys[insert_slot] = key
                            writer.table_values[insert_slot] = writer.next_code
                            placing = false
                        } else {
                            insert_slot = (insert_slot + 1) & 16383
                        }
                    }
                }
                Result.error(problem: e) => {
                    if e.message == "lzw: out of codes" then {
                        // Dictionary was reset; skip insertion for this key.
                    } else {
                        return Result.error(problem: e)
                    }
                }
            }
        }
    }
    writer.saved_code = code
    let chunk = bytes.slice(writer.output, writer.emitted, bytes.length(writer.output))
    writer.emitted = bytes.length(writer.output)
    return Result.ok(value: chunk)
}

function lzw_writer_close(mutable writer: LzwWriter) -> Result<Bytes, Error> {
    if writer.closed then {
        return Result.ok(value: bytes.new())
    }
    let mutable closed_ok = true
    writer.closed = closed_ok
    if writer.saved_code >= 0 then {
        lzw_emit_code(writer, writer.saved_code)
        let inc = lzw_inc_hi(writer)
        when inc is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => {
                if e.message == "lzw: out of codes" then {
                    // Dictionary reset by a clear code; continue closing.
                } else {
                    return Result.error(problem: e)
                }
            }
        }
    } else {
        let clear = 1 << writer.lit_width
        lzw_emit_code(writer, clear)
    }
    let eof = (1 << writer.lit_width) + 1
    lzw_emit_code(writer, eof)
    if writer.bit_count > 0 then {
        if writer.order == LZW_MSB then {
            bytes.append(writer.output, (writer.bit_buffer << (8 - writer.bit_count)) & 255)
        } else {
            bytes.append(writer.output, writer.bit_buffer & 255)
        }
        writer.bit_buffer = 0
        writer.bit_count = 0
    }
    let chunk = bytes.slice(writer.output, writer.emitted, bytes.length(writer.output))
    writer.emitted = bytes.length(writer.output)
    return Result.ok(value: chunk)
}

function lzw_writer_reset(mutable writer: LzwWriter, order: integer, lit_width: integer) -> LzwWriter {
    let fresh = lzw_new_writer(order, lit_width)
    writer.order = fresh.order
    writer.lit_width = fresh.lit_width
    writer.width = fresh.width
    writer.next_code = fresh.next_code
    writer.overflow = fresh.overflow
    writer.bit_buffer = 0
    writer.bit_count = 0
    writer.saved_code = -1
    writer.started = false
    writer.closed = false
    writer.output = fresh.output
    writer.table_keys = fresh.table_keys
    writer.table_values = fresh.table_values
    writer.emitted = 0
    return writer
}
