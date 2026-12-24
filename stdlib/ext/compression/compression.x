// X standard library: DEFLATE, zlib and gzip compression (module compression)
//
// The DEFLATE implementation is self-contained X code following RFC 1951 and
// supports stored, fixed-Huffman and dynamic-Huffman blocks while inflating.
// Compression uses LZ77 matching with fixed Huffman codes (level 0 emits
// stored blocks; levels 1-9 use the same greedy matcher).  zlib (RFC 1950)
// and gzip (RFC 1952) wrap the raw DEFLATE stream with their standard headers,
// checksums and length fields.  Corrupt or truncated input returns
// invalid_data; decompression output is bounded by max_output to limit
// compression-bomb expansion.

module compression

import bytes
import errors
import hash

record BitReader {
    data: Bytes,
    length: integer,
    byte_pos: integer,
    bit_buf: integer,
    bit_count: integer,
}

record BitWriter {
    data: Bytes,
    bit_buf: integer,
    bit_count: integer,
}

record HuffmanTable {
    counts: [integer],
    symbols: [integer],
    max_bits: integer,
}

function compression_data_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function compression_input_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function compression_limit_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.out_of_range, message: message)
}

// ---------------------------------------------------------------- bit I/O

function compression_br_new(data: Bytes) -> BitReader {
    return BitReader(
        data: data,
        length: bytes.length(data),
        byte_pos: 0,
        bit_buf: 0,
        bit_count: 0)
}

function compression_br_read_bits(mutable reader: BitReader, count: integer) -> Result<integer, Error> {
    if count < 0 or count > 16 then {
        return Result.error(problem: compression_data_error("compression: invalid bit count"))
    }
    if count == 0 then {
        return Result.ok(value: 0)
    }
    let mutable value = reader.bit_buf
    let mutable bits = reader.bit_count
    while bits < count {
        if reader.byte_pos >= reader.length then {
            return Result.error(problem: compression_data_error("compression: unexpected end of compressed data"))
        }
        let byte = _runtime_bytes_get(reader.data, reader.byte_pos)
        reader.byte_pos += 1
        value = value | (byte << bits)
        bits += 8
    }
    let mask = (1 << count) - 1
    let result = value & mask
    reader.bit_buf = value >> count
    reader.bit_count = bits - count
    return Result.ok(value: result)
}

function compression_br_align(mutable reader: BitReader) {
    reader.bit_buf = 0
    reader.bit_count = 0
}

function compression_bw_new() -> BitWriter {
    return BitWriter(data: bytes.new(), bit_buf: 0, bit_count: 0)
}

function compression_bw_write_bits(mutable writer: BitWriter, value: integer, count: integer) {
    if count <= 0 then {
        return
    }
    if count > 16 then {
        _runtime_fail("compression: internal bit writer count is too large")
    }
    let mask = (1 << count) - 1
    writer.bit_buf = writer.bit_buf | ((value & mask) << writer.bit_count)
    writer.bit_count += count
    while writer.bit_count >= 8 {
        bytes.append(writer.data, writer.bit_buf & 255)
        writer.bit_buf = writer.bit_buf >> 8
        writer.bit_count -= 8
    }
}

function compression_bw_align(mutable writer: BitWriter) {
    if writer.bit_count > 0 then {
        bytes.append(writer.data, writer.bit_buf & 255)
        writer.bit_buf = 0
        writer.bit_count = 0
    }
}

function compression_reverse_bits(value: integer, count: integer) -> integer {
    let mask = (1 << count) - 1
    let mutable source = value & mask
    let mutable result = 0
    let mutable index = 0
    while index < count {
        result = (result << 1) | (source & 1)
        source = source >> 1
        index += 1
    }
    return result
}

// ------------------------------------------------------------- Huffman trees

function compression_build_huffman(lengths: [integer], max_allowed: integer) -> Result<HuffmanTable, Error> {
    let mutable max_bits = 0
    let mutable index = 0
    while index < lengths.length() {
        let length = lengths[index]
        if length < 0 or length > max_allowed then {
            return Result.error(problem: compression_data_error("compression: invalid Huffman code length"))
        }
        if length > max_bits then {
            max_bits = length
        }
        index += 1
    }
    let mutable counts: [integer] = []
    index = 0
    while index <= max_bits {
        counts.push(0)
        index += 1
    }
    index = 0
    while index < lengths.length() {
        let length = lengths[index]
        if length > 0 then {
            counts[length] = counts[length] + 1
        }
        index += 1
    }
    let mutable left = 1
    let mutable length_index = 1
    while length_index <= max_bits {
        left = (left << 1) - counts[length_index]
        if left < 0 then {
            return Result.error(problem: compression_data_error("compression: over-subscribed Huffman code"))
        }
        length_index += 1
    }
    let mutable offsets: [integer] = []
    index = 0
    while index <= max_bits {
        offsets.push(0)
        index += 1
    }
    let mutable total = 0
    length_index = 1
    while length_index <= max_bits {
        offsets[length_index] = total
        total += counts[length_index]
        length_index += 1
    }
    let mutable symbols: [integer] = []
    index = 0
    while index < total {
        symbols.push(0)
        index += 1
    }
    let mutable next = offsets
    index = 0
    while index < lengths.length() {
        let length = lengths[index]
        if length > 0 then {
            let position = next[length]
            symbols[position] = index
            next[length] = position + 1
        }
        index += 1
    }
    return Result.ok(value: HuffmanTable(counts: counts, symbols: symbols, max_bits: max_bits))
}

function compression_decode_symbol(mutable reader: BitReader, table: HuffmanTable) -> Result<integer, Error> {
    if table.max_bits <= 0 then {
        return Result.error(problem: compression_data_error("compression: empty Huffman tree"))
    }
    let mutable code = 0
    let mutable first = 0
    let mutable symbol_index = 0
    let mutable length = 1
    while length <= table.max_bits {
        let bit_result = compression_br_read_bits(reader, 1)
        let mutable bit = 0
        when bit_result is {
            Result.ok(value: value) => { bit = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        code = (code << 1) | bit
        let count = table.counts[length]
        if code >= first and code - first < count then {
            return Result.ok(value: table.symbols[symbol_index + (code - first)])
        }
        symbol_index += count
        first = (first + count) << 1
        length += 1
    }
    return Result.error(problem: compression_data_error("compression: invalid Huffman code"))
}

function compression_fixed_literal_lengths() -> [integer] {
    let mutable lengths: [integer] = []
    let mutable symbol = 0
    while symbol <= 287 {
        if symbol <= 143 then {
            lengths.push(8)
        } else if symbol <= 255 then {
            lengths.push(9)
        } else if symbol <= 279 then {
            lengths.push(7)
        } else {
            lengths.push(8)
        }
        symbol += 1
    }
    return lengths
}

function compression_fixed_distance_lengths() -> [integer] {
    let mutable lengths: [integer] = []
    let mutable index = 0
    while index < 32 {
        lengths.push(5)
        index += 1
    }
    return lengths
}

// ----------------------------------------------------- lengths and distances

function compression_length_bases() -> [integer] {
    return [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
}

function compression_length_extras() -> [integer] {
    return [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
}

function compression_distance_bases() -> [integer] {
    return [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577]
}

function compression_distance_extras() -> [integer] {
    return [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
}

function compression_fixed_write_symbol(mutable writer: BitWriter, symbol: integer) {
    let mutable code = 0
    let mutable length = 0
    if symbol <= 143 then {
        code = 48 + symbol
        length = 8
    } else if symbol <= 255 then {
        code = 400 + (symbol - 144)
        length = 9
    } else if symbol <= 279 then {
        code = symbol - 256
        length = 7
    } else {
        code = 192 + (symbol - 280)
        length = 8
    }
    compression_bw_write_bits(writer, compression_reverse_bits(code, length), length)
}

function compression_write_length(mutable writer: BitWriter, length: integer) {
    let bases = compression_length_bases()
    let extras = compression_length_extras()
    let mutable index = 0
    while index < bases.length() - 1 and length >= bases[index + 1] {
        index += 1
    }
    compression_fixed_write_symbol(writer, 257 + index)
    let extra_count = extras[index]
    if extra_count > 0 then {
        compression_bw_write_bits(writer, length - bases[index], extra_count)
    }
}

function compression_write_distance(mutable writer: BitWriter, distance: integer) {
    let bases = compression_distance_bases()
    let extras = compression_distance_extras()
    let mutable index = 0
    while index < bases.length() - 1 and distance >= bases[index + 1] {
        index += 1
    }
    compression_bw_write_bits(writer, compression_reverse_bits(index, 5), 5)
    let extra_count = extras[index]
    if extra_count > 0 then {
        compression_bw_write_bits(writer, distance - bases[index], extra_count)
    }
}

// -------------------------------------------------------------- inflating

function compression_inflate_codes(mutable reader: BitReader, literal_table: HuffmanTable, distance_table: HuffmanTable, mutable out: Bytes, max_output: integer) -> Result<unit, Error> {
    let length_bases = compression_length_bases()
    let length_extras = compression_length_extras()
    let distance_bases = compression_distance_bases()
    let distance_extras = compression_distance_extras()
    while true {
        let symbol_result = compression_decode_symbol(reader, literal_table)
        let mutable symbol = 0
        when symbol_result is {
            Result.ok(value: value) => { symbol = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if symbol < 256 then {
            if bytes.length(out) >= max_output then {
                return Result.error(problem: compression_limit_error("compression: decompressed output exceeds max_output"))
            }
            bytes.append(out, symbol)
        } else if symbol == 256 then {
            return Result.ok(value: ())
        } else {
            if symbol > 285 then {
                return Result.error(problem: compression_data_error("compression: invalid length symbol"))
            }
            let length_index = symbol - 257
            let mutable match_length = length_bases[length_index]
            let length_extra = length_extras[length_index]
            if length_extra > 0 then {
                let bits_result = compression_br_read_bits(reader, length_extra)
                when bits_result is {
                    Result.ok(value: value) => { match_length += value }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            let distance_symbol_result = compression_decode_symbol(reader, distance_table)
            let mutable distance_symbol = 0
            when distance_symbol_result is {
                Result.ok(value: value) => { distance_symbol = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if distance_symbol > 29 then {
                return Result.error(problem: compression_data_error("compression: invalid distance symbol"))
            }
            let mutable distance = distance_bases[distance_symbol]
            let distance_extra = distance_extras[distance_symbol]
            if distance_extra > 0 then {
                let bits_result = compression_br_read_bits(reader, distance_extra)
                when bits_result is {
                    Result.ok(value: value) => { distance += value }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            if distance <= 0 or distance > bytes.length(out) then {
                return Result.error(problem: compression_data_error("compression: match distance exceeds produced output"))
            }
            if bytes.length(out) + match_length > max_output then {
                return Result.error(problem: compression_limit_error("compression: decompressed output exceeds max_output"))
            }
            let mutable copied = 0
            while copied < match_length {
                let source_index = bytes.length(out) - distance
                bytes.append(out, _runtime_bytes_get(out, source_index))
                copied += 1
            }
        }
    }
}

function compression_inflate_stored(mutable reader: BitReader, mutable out: Bytes, max_output: integer) -> Result<unit, Error> {
    compression_br_align(reader)
    if reader.byte_pos + 4 > reader.length then {
        return Result.error(problem: compression_data_error("compression: truncated stored block header"))
    }
    let len = _runtime_bytes_get(reader.data, reader.byte_pos) | (_runtime_bytes_get(reader.data, reader.byte_pos + 1) << 8)
    let nlen = _runtime_bytes_get(reader.data, reader.byte_pos + 2) | (_runtime_bytes_get(reader.data, reader.byte_pos + 3) << 8)
    reader.byte_pos += 4
    if (len ^ 65535) != nlen then {
        return Result.error(problem: compression_data_error("compression: stored block length check failed"))
    }
    if reader.byte_pos + len > reader.length then {
        return Result.error(problem: compression_data_error("compression: truncated stored block"))
    }
    if bytes.length(out) + len > max_output then {
        return Result.error(problem: compression_limit_error("compression: decompressed output exceeds max_output"))
    }
    let mutable index = 0
    while index < len {
        bytes.append(out, _runtime_bytes_get(reader.data, reader.byte_pos + index))
        index += 1
    }
    reader.byte_pos += len
    return Result.ok(value: ())
}

function compression_inflate_dynamic(mutable reader: BitReader, mutable out: Bytes, max_output: integer) -> Result<unit, Error> {
    let hlit_result = compression_br_read_bits(reader, 5)
    let mutable hlit_value = 0
    when hlit_result is {
        Result.ok(value: value) => { hlit_value = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let hdist_result = compression_br_read_bits(reader, 5)
    let mutable hdist_value = 0
    when hdist_result is {
        Result.ok(value: value) => { hdist_value = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let hclen_result = compression_br_read_bits(reader, 4)
    let mutable hclen_value = 0
    when hclen_result is {
        Result.ok(value: value) => { hclen_value = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let hlit = hlit_value + 257
    let hdist = hdist_value + 1
    let hclen = hclen_value + 4
    let order = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]
    let mutable code_lengths: [integer] = []
    let mutable index = 0
    while index < 19 {
        code_lengths.push(0)
        index += 1
    }
    index = 0
    while index < hclen {
        let length_result = compression_br_read_bits(reader, 3)
        when length_result is {
            Result.ok(value: value) => { code_lengths[order[index]] = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        index += 1
    }
    let table_result = compression_build_huffman(code_lengths, 7)
    let mutable code_table = HuffmanTable(counts: [], symbols: [], max_bits: 0)
    when table_result is {
        Result.ok(value: table) => { code_table = table }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let total = hlit + hdist
    let mutable lengths: [integer] = []
    while lengths.length() < total {
        let symbol_result = compression_decode_symbol(reader, code_table)
        let mutable symbol = 0
        when symbol_result is {
            Result.ok(value: value) => { symbol = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if symbol <= 15 then {
            lengths.push(symbol)
        } else if symbol == 16 then {
            if lengths.length() == 0 then {
                return Result.error(problem: compression_data_error("compression: repeat code without a previous length"))
            }
            let extra_result = compression_br_read_bits(reader, 2)
            let mutable extra = 0
            when extra_result is {
                Result.ok(value: value) => { extra = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let repeat = extra + 3
            if lengths.length() + repeat > total then {
                return Result.error(problem: compression_data_error("compression: code length repeat exceeds table size"))
            }
            let previous = lengths[lengths.length() - 1]
            let mutable repeat_index = 0
            while repeat_index < repeat {
                lengths.push(previous)
                repeat_index += 1
            }
        } else if symbol == 17 then {
            let extra_result = compression_br_read_bits(reader, 3)
            let mutable extra = 0
            when extra_result is {
                Result.ok(value: value) => { extra = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let repeat = extra + 3
            if lengths.length() + repeat > total then {
                return Result.error(problem: compression_data_error("compression: zero repeat exceeds table size"))
            }
            let mutable repeat_index = 0
            while repeat_index < repeat {
                lengths.push(0)
                repeat_index += 1
            }
        } else if symbol == 18 then {
            let extra_result = compression_br_read_bits(reader, 7)
            let mutable extra = 0
            when extra_result is {
                Result.ok(value: value) => { extra = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let repeat = extra + 11
            if lengths.length() + repeat > total then {
                return Result.error(problem: compression_data_error("compression: zero repeat exceeds table size"))
            }
            let mutable repeat_index = 0
            while repeat_index < repeat {
                lengths.push(0)
                repeat_index += 1
            }
        } else {
            return Result.error(problem: compression_data_error("compression: invalid code length symbol"))
        }
    }
    let literal_lengths = lengths[from 0 until hlit]
    let distance_lengths = lengths[from hlit until total]
    if literal_lengths[256] == 0 then {
        return Result.error(problem: compression_data_error("compression: dynamic block has no end-of-block code"))
    }
    let literal_tree_result = compression_build_huffman(literal_lengths, 15)
    let mutable literal_table = HuffmanTable(counts: [], symbols: [], max_bits: 0)
    when literal_tree_result is {
        Result.ok(value: table) => { literal_table = table }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let distance_tree_result = compression_build_huffman(distance_lengths, 15)
    let mutable distance_table = HuffmanTable(counts: [], symbols: [], max_bits: 0)
    when distance_tree_result is {
        Result.ok(value: table) => { distance_table = table }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return compression_inflate_codes(reader, literal_table, distance_table, out, max_output)
}

// ------------------------------------------------------------- deflating

function compression_hash3(data: Bytes, position: integer) -> integer {
    let b0 = _runtime_bytes_get(data, position)
    let b1 = _runtime_bytes_get(data, position + 1)
    let b2 = _runtime_bytes_get(data, position + 2)
    return (((b0 * 251) + b1) * 251 + b2) & 32767
}

function compression_insert_hash(data: Bytes, position: integer, mutable head: [integer], mutable previous: [integer]) {
    if position + 2 >= bytes.length(data) then {
        return
    }
    let hash_value = compression_hash3(data, position)
    let slot = position & 32767
    previous[slot] = head[hash_value]
    head[hash_value] = position
}

function compression_deflate_fixed(data: Bytes) -> Bytes {
    let total = bytes.length(data)
    let mutable writer = compression_bw_new()
    compression_bw_write_bits(writer, 1, 1)
    compression_bw_write_bits(writer, 1, 2)
    let mutable head: [integer] = []
    let mutable previous: [integer] = []
    let mutable table_index = 0
    while table_index < 32768 {
        head.push(-1)
        previous.push(-1)
        table_index += 1
    }
    let mutable position = 0
    while position < total {
        let mutable best_length = 0
        let mutable best_distance = 0
        if position + 2 < total then {
            let hash_value = compression_hash3(data, position)
            let mutable candidate = head[hash_value]
            let mutable chain = 0
            let limit = total - position
            let mutable longest = limit
            if longest > 258 then {
                longest = 258
            }
            while candidate >= 0 and position - candidate <= 32768 and chain < 64 {
                let mutable match_length = 0
                while match_length < longest and _runtime_bytes_get(data, candidate + match_length) == _runtime_bytes_get(data, position + match_length) {
                    match_length += 1
                }
                if match_length >= 3 and match_length > best_length then {
                    best_length = match_length
                    best_distance = position - candidate
                    if best_length == 258 then {
                        break
                    }
                }
                candidate = previous[candidate & 32767]
                chain += 1
            }
            compression_insert_hash(data, position, head, previous)
        }
        if best_length >= 3 then {
            compression_write_length(writer, best_length)
            compression_write_distance(writer, best_distance)
            let mutable offset = 1
            while offset < best_length {
                compression_insert_hash(data, position + offset, head, previous)
                offset += 1
            }
            position += best_length
        } else {
            compression_fixed_write_symbol(writer, _runtime_bytes_get(data, position))
            position += 1
        }
    }
    compression_fixed_write_symbol(writer, 256)
    compression_bw_align(writer)
    return writer.data
}

function compression_deflate_stored(data: Bytes) -> Bytes {
    let total = bytes.length(data)
    let mutable writer = compression_bw_new()
    let mutable offset = 0
    if total == 0 then {
        compression_bw_write_bits(writer, 1, 1)
        compression_bw_write_bits(writer, 0, 2)
        compression_bw_align(writer)
        bytes.append(writer.data, 0)
        bytes.append(writer.data, 0)
        bytes.append(writer.data, 255)
        bytes.append(writer.data, 255)
        return writer.data
    }
    while offset < total {
        let remaining = total - offset
        let mutable chunk = remaining
        if chunk > 65535 then {
            chunk = 65535
        }
        let is_final = offset + chunk == total
        let mutable final_bit = 0
        if is_final then {
            final_bit = 1
        }
        compression_bw_write_bits(writer, final_bit, 1)
        compression_bw_write_bits(writer, 0, 2)
        compression_bw_align(writer)
        bytes.append(writer.data, chunk & 255)
        bytes.append(writer.data, (chunk >> 8) & 255)
        let nchunk = chunk ^ 65535
        bytes.append(writer.data, nchunk & 255)
        bytes.append(writer.data, (nchunk >> 8) & 255)
        bytes.append_bytes(writer.data, bytes.slice(data, offset, offset + chunk))
        offset += chunk
    }
    return writer.data
}

function compression_deflate(data: Bytes, level: integer = 6) -> Result<Bytes, Error> {
    if level < 0 or level > 9 then {
        return Result.error(problem: compression_input_error("compression.deflate: level must be between 0 and 9"))
    }
    if level == 0 then {
        return Result.ok(value: compression_deflate_stored(data))
    }
    return Result.ok(value: compression_deflate_fixed(data))
}

function compression_inflate_counted(data: Bytes, max_output: integer = 67108864) -> Result<(Bytes, integer), Error> {
    if max_output < 0 then {
        return Result.error(problem: compression_input_error("compression.inflate: max_output must not be negative"))
    }
    let mutable reader = compression_br_new(data)
    let out = bytes.new()
    let mutable last_block = 0
    while last_block == 0 {
        let final_result = compression_br_read_bits(reader, 1)
        let mutable final_bit = 0
        when final_result is {
            Result.ok(value: value) => { final_bit = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let type_result = compression_br_read_bits(reader, 2)
        let mutable block_type = 0
        when type_result is {
            Result.ok(value: value) => { block_type = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        last_block = final_bit
        if block_type == 0 then {
            let stored_result = compression_inflate_stored(reader, out, max_output)
            when stored_result is {
                Result.ok(value: ignored) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else if block_type == 1 then {
            let literal_result = compression_build_huffman(compression_fixed_literal_lengths(), 15)
            let mutable literal_table = HuffmanTable(counts: [], symbols: [], max_bits: 0)
            when literal_result is {
                Result.ok(value: table) => { literal_table = table }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let distance_result = compression_build_huffman(compression_fixed_distance_lengths(), 15)
            let mutable distance_table = HuffmanTable(counts: [], symbols: [], max_bits: 0)
            when distance_result is {
                Result.ok(value: table) => { distance_table = table }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let codes_result = compression_inflate_codes(reader, literal_table, distance_table, out, max_output)
            when codes_result is {
                Result.ok(value: ignored) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else if block_type == 2 then {
            let dynamic_result = compression_inflate_dynamic(reader, out, max_output)
            when dynamic_result is {
                Result.ok(value: ignored) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else {
            return Result.error(problem: compression_data_error("compression: reserved DEFLATE block type"))
        }
    }
    // Any leftover bits in `bit_buf` are padding from the last consumed byte;
    // `byte_pos` therefore points at the first byte after the DEFLATE stream.
    return Result.ok(value: (out, reader.byte_pos))
}

function compression_inflate(data: Bytes, max_output: integer = 67108864) -> Result<Bytes, Error> {
    let inflated = compression_inflate_counted(data, max_output)
    when inflated is {
        Result.ok(value: pair) => {
            let (out, consumed) = pair
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: compression_data_error("compression: inflate failed"))
}

// --------------------------------------------------------- zlib and gzip

function compression_read_u32_be(data: Bytes, offset: integer) -> integer {
    let b0 = _runtime_bytes_get(data, offset)
    let b1 = _runtime_bytes_get(data, offset + 1)
    let b2 = _runtime_bytes_get(data, offset + 2)
    let b3 = _runtime_bytes_get(data, offset + 3)
    return (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
}

function compression_read_u32_le(data: Bytes, offset: integer) -> integer {
    let b0 = _runtime_bytes_get(data, offset)
    let b1 = _runtime_bytes_get(data, offset + 1)
    let b2 = _runtime_bytes_get(data, offset + 2)
    let b3 = _runtime_bytes_get(data, offset + 3)
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

function compression_append_u32_be(out: Bytes, value: integer) {
    bytes.append(out, (value >> 24) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function compression_append_u32_le(out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 24) & 255)
}

function compression_zlib_compress(data: Bytes, level: integer = 6) -> Result<Bytes, Error> {
    if level < 0 or level > 9 then {
        return Result.error(problem: compression_input_error("compression.zlib_compress: level must be between 0 and 9"))
    }
    let compressed = compression_deflate(data, level)
    when compressed is {
        Result.ok(value: raw) => {
            let out = bytes.new()
            let cmf = 120
            let mutable flevel = 2
            if level == 0 then {
                flevel = 0
            } else if level <= 3 then {
                flevel = 1
            } else if level >= 7 then {
                flevel = 3
            }
            let mutable flg = flevel << 6
            let remainder = ((cmf << 8) | flg) % 31
            if remainder != 0 then {
                flg = flg + (31 - remainder)
            }
            bytes.append(out, cmf)
            bytes.append(out, flg)
            bytes.append_bytes(out, raw)
            compression_append_u32_be(out, hash.adler32(data))
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function compression_zlib_decompress(data: Bytes, max_output: integer = 67108864) -> Result<Bytes, Error> {
    let total = bytes.length(data)
    if total < 6 then {
        return Result.error(problem: compression_data_error("compression.zlib_decompress: input is too short"))
    }
    let cmf = _runtime_bytes_get(data, 0)
    let flg = _runtime_bytes_get(data, 1)
    if (cmf & 15) != 8 then {
        return Result.error(problem: compression_data_error("compression.zlib_decompress: unsupported compression method"))
    }
    if ((cmf >> 4) & 15) > 7 then {
        return Result.error(problem: compression_data_error("compression.zlib_decompress: window size is too large"))
    }
    if ((cmf << 8) | flg) % 31 != 0 then {
        return Result.error(problem: compression_data_error("compression.zlib_decompress: header check failed"))
    }
    if (flg & 32) != 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.unsupported,
            message: "compression.zlib_decompress: preset dictionaries are not supported"))
    }
    let raw = bytes.slice(data, 2, total - 4)
    let inflated = compression_inflate(raw, max_output)
    when inflated is {
        Result.ok(value: out) => {
            let expected = compression_read_u32_be(data, total - 4)
            if hash.adler32(out) != expected then {
                return Result.error(problem: compression_data_error("compression.zlib_decompress: checksum mismatch"))
            }
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function compression_gzip_compress(data: Bytes, level: integer = 6) -> Result<Bytes, Error> {
    if level < 0 or level > 9 then {
        return Result.error(problem: compression_input_error("compression.gzip_compress: level must be between 0 and 9"))
    }
    let compressed = compression_deflate(data, level)
    when compressed is {
        Result.ok(value: raw) => {
            let out = bytes.new()
            bytes.append(out, 31)
            bytes.append(out, 139)
            bytes.append(out, 8)
            bytes.append(out, 0)
            bytes.append(out, 0)
            bytes.append(out, 0)
            bytes.append(out, 0)
            bytes.append(out, 0)
            bytes.append(out, 0)
            bytes.append(out, 255)
            bytes.append_bytes(out, raw)
            compression_append_u32_le(out, hash.crc32(data))
            compression_append_u32_le(out, bytes.length(data) & 4294967295)
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function compression_gzip_skip_zero_terminated(data: Bytes, position: integer, limit: integer) -> Result<integer, Error> {
    let mutable pos = position
    while pos < limit {
        if _runtime_bytes_get(data, pos) == 0 then {
            return Result.ok(value: pos + 1)
        }
        pos += 1
    }
    return Result.error(problem: compression_data_error("compression.gzip_decompress: truncated header string"))
}

function compression_gzip_header_end(data: Bytes, member_start: integer, total: integer) -> Result<integer, Error> {
    if total - member_start < 18 then {
        return Result.error(problem: compression_data_error("compression.gzip_decompress: input is too short"))
    }
    if _runtime_bytes_get(data, member_start) != 31 or _runtime_bytes_get(data, member_start + 1) != 139 then {
        return Result.error(problem: compression_data_error("compression.gzip_decompress: bad gzip magic"))
    }
    if _runtime_bytes_get(data, member_start + 2) != 8 then {
        return Result.error(problem: compression_data_error("compression.gzip_decompress: unsupported compression method"))
    }
    let flags = _runtime_bytes_get(data, member_start + 3)
    if (flags & 224) != 0 then {
        return Result.error(problem: compression_data_error("compression.gzip_decompress: reserved flags are set"))
    }
    let trailer_floor = total - 8
    let mutable position = member_start + 10
    if (flags & 4) != 0 then {
        if position + 2 > trailer_floor then {
            return Result.error(problem: compression_data_error("compression.gzip_decompress: truncated extra field"))
        }
        let extra_length = _runtime_bytes_get(data, position) | (_runtime_bytes_get(data, position + 1) << 8)
        position += 2
        if position + extra_length > trailer_floor then {
            return Result.error(problem: compression_data_error("compression.gzip_decompress: truncated extra field"))
        }
        position += extra_length
    }
    if (flags & 8) != 0 then {
        let skipped = compression_gzip_skip_zero_terminated(data, position, trailer_floor)
        when skipped is {
            Result.ok(value: next) => { position = next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if (flags & 16) != 0 then {
        let skipped = compression_gzip_skip_zero_terminated(data, position, trailer_floor)
        when skipped is {
            Result.ok(value: next) => { position = next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if (flags & 2) != 0 then {
        if position + 2 > trailer_floor then {
            return Result.error(problem: compression_data_error("compression.gzip_decompress: truncated header CRC"))
        }
        let expected_header_crc = _runtime_bytes_get(data, position) | (_runtime_bytes_get(data, position + 1) << 8)
        let actual_header_crc = hash.crc32(bytes.slice(data, member_start, position)) & 65535
        if expected_header_crc != actual_header_crc then {
            return Result.error(problem: compression_data_error("compression.gzip_decompress: header CRC mismatch"))
        }
        position += 2
    }
    if position > trailer_floor then {
        return Result.error(problem: compression_data_error("compression.gzip_decompress: header overlaps trailer"))
    }
    return Result.ok(value: position)
}

function compression_gzip_decompress_mode(data: Bytes, max_output: integer, multistream: boolean) -> Result<Bytes, Error> {
    if max_output < 0 then {
        return Result.error(problem: compression_input_error("compression.gzip_decompress: max_output must not be negative"))
    }
    let total = bytes.length(data)
    if total < 18 then {
        return Result.error(problem: compression_data_error("compression.gzip_decompress: input is too short"))
    }
    let out = bytes.new()
    let mutable offset = 0
    let mutable keep_reading = true
    while keep_reading {
        let header_end_result = compression_gzip_header_end(data, offset, total)
        let mutable position = 0
        when header_end_result is {
            Result.ok(value: header_end) => { position = header_end }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let remaining = max_output - bytes.length(out)
        if remaining < 0 then {
            return Result.error(problem: compression_limit_error("compression: decompressed output exceeds max_output"))
        }
        let raw = bytes.slice(data, position, total)
        let inflated = compression_inflate_counted(raw, remaining)
        let mutable member_out = bytes.new()
        let mutable consumed = 0
        when inflated is {
            Result.ok(value: pair) => {
                let (decoded, used) = pair
                member_out = decoded
                consumed = used
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let member_end = position + consumed
        if member_end + 8 > total then {
            return Result.error(problem: compression_data_error("compression.gzip_decompress: truncated gzip trailer"))
        }
        let expected_crc = compression_read_u32_le(data, member_end)
        let expected_size = compression_read_u32_le(data, member_end + 4)
        if hash.crc32(member_out) != expected_crc then {
            return Result.error(problem: compression_data_error("compression.gzip_decompress: CRC32 mismatch"))
        }
        if (bytes.length(member_out) & 4294967295) != expected_size then {
            return Result.error(problem: compression_data_error("compression.gzip_decompress: size mismatch"))
        }
        bytes.append_bytes(out, member_out)
        offset = member_end + 8
        if not multistream or offset >= total then {
            keep_reading = false
        }
    }
    return Result.ok(value: out)
}

function compression_gzip_decompress(data: Bytes, max_output: integer = 67108864) -> Result<Bytes, Error> {
    return compression_gzip_decompress_mode(data, max_output, true)
}
