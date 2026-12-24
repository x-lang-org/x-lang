// X standard library: Zstandard frame/header, Huffman, FSE table, literals and
// sequences primitives from std.compress.zstd.Decompress (module zstdalg).
// Implements RFC 8878 header/table parsing and validation; compressed block
// sequence execution is layered above these helpers.

module zstdalg

import bytes
import errors
import hash
import math
import sort

record ZigZstdHeaderDescriptor {
    dictionary_id_flag: integer,
    content_checksum_flag: boolean,
    single_segment_flag: boolean,
    content_size_flag: integer,
}

record ZigZstdHeader {
    descriptor: ZigZstdHeaderDescriptor,
    window_descriptor: Option<integer>,
    dictionary_id: Option<integer>,
    content_size: Option<integer>,
    consumed: integer,
}

record ZigZstdFrame {
    window_size: integer,
    has_checksum: boolean,
    verify_checksum: boolean,
    block_size_max: integer,
    content_size: Option<integer>,
}

record ZigZstdLiteralsHeader {
    block_type: integer,
    size_format: integer,
    regenerated_size: integer,
    compressed_size: Option<integer>,
    consumed: integer,
}

record ZigZstdSequencesHeader {
    sequence_count: integer,
    match_lengths: integer,
    offsets: integer,
    literal_lengths: integer,
    consumed: integer,
}

record ZigZstdFse {
    symbol: integer,
    baseline: integer,
    bits: integer,
}

record ZigZstdHuffmanSymbol {
    symbol: integer,
    prefix: integer,
    weight: integer,
}

record ZigZstdHuffmanTree {
    max_bit_count: integer,
    symbol_count_minus_one: integer,
    nodes: [ZigZstdHuffmanSymbol],
}

record ZigZstdHuffmanQuery {
    is_symbol: boolean,
    symbol: integer,
    index: integer,
}

record ZigZstdBitReader {
    data: Bytes,
    byte_index: integer,
    bit_offset: integer,
}

record ZigZstdReverseBitReader {
    data: Bytes,
    byte_index: integer,
    bit_pos: integer,
}

record ZigZstdFseStates {
    literal_state: integer,
    offset_state: integer,
    match_state: integer,
}

record ZigZstdDecompressState {
    buffer_len: integer,
    window_len: integer,
    verify_checksum: boolean,
    in_frame: boolean,
}

function zstdalg_invalid(kind: ErrorKind, message: string) -> Error {
    return errors.new(kind: kind, message: message)
}
function zstdalg_byte(data: Bytes, offset: integer) -> integer {
    when bytes.get(data, offset) is {
        Option.some(value: b) => { return b }
        Option.none => { return 0 }
    }
    return 0
}
function zstdalg_u32_le(data: Bytes, offset: integer) -> integer {
    return zstdalg_byte(data, offset) | (zstdalg_byte(data, offset + 1) << 8) | (zstdalg_byte(data, offset + 2) << 16) | (zstdalg_byte(data, offset + 3) << 24)
}
function zstdalg_uleb(data: Bytes, offset: integer, count: integer) -> integer {
    let mutable mut_v = 0
    let mutable mut_i = count - 1
    while mut_i >= 0 {
        mut_v = mut_v * 256 + zstdalg_byte(data, offset + mut_i)
        mut_i = mut_i - 1
    }
    return mut_v
}

function zstdalg_magic_kind(magic: integer) -> Option<string> {
    if magic == 4247762216 then { return Option.some(value: "zstandard") }
    if magic >= 407710288 and magic <= 407710303 then { return Option.some(value: "skippable") }
    return Option.none
}
function zstdalg_magic_is_skippable(magic: integer) -> boolean {
    return magic >= 407710288 and magic <= 407710303
}

function zstdalg_header_decode(data: Bytes, offset: integer) -> Result<ZigZstdHeader, Error> {
    if offset + 1 > bytes.length(data) then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "Zstd frame header truncated"))
    }
    let byte0 = zstdalg_byte(data, offset)
    let dict_flag = byte0 & 3
    let checksum = (byte0 & 4) != 0
    let reserved = (byte0 & 8) != 0
    let single = (byte0 & 32) != 0
    let size_flag = (byte0 >> 6) & 3
    if reserved then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "Zstd frame header reserved bit set"))
    }
    let mutable mut_pos = offset + 1
    let mutable mut_window = Option.none
    if not single then {
        if mut_pos >= bytes.length(data) then { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "Zstd window descriptor missing")) }
        mut_window = Option.some(value: zstdalg_byte(data, mut_pos))
        mut_pos = mut_pos + 1
    }
    let mutable mut_dict = Option.none
    if dict_flag > 0 then {
        let mutable mut_size = 1
        if dict_flag == 2 then { mut_size = 2 }
        else if dict_flag == 3 then { mut_size = 4 }
        if mut_pos + mut_size > bytes.length(data) then { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "Zstd dictionary id truncated")) }
        mut_dict = Option.some(value: zstdalg_uleb(data, mut_pos, mut_size))
        mut_pos = mut_pos + mut_size
    }
    let mutable mut_content = Option.none
    if single or size_flag > 0 then {
        let mutable mut_size2 = 1
        if size_flag == 1 then { mut_size2 = 2 }
        else if size_flag == 2 then { mut_size2 = 4 }
        else if size_flag == 3 then { mut_size2 = 8 }
        if mut_pos + mut_size2 > bytes.length(data) then { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "Zstd content size truncated")) }
        let mutable mut_content_size = zstdalg_uleb(data, mut_pos, mut_size2)
        let mutable mut_adjusted = mut_content_size
        if size_flag == 1 then { mut_adjusted = mut_content_size + 256 }
        mut_content = Option.some(value: mut_adjusted)
        mut_pos = mut_pos + mut_size2
    }
    let desc = ZigZstdHeaderDescriptor(dictionary_id_flag: dict_flag, content_checksum_flag: checksum, single_segment_flag: single, content_size_flag: size_flag)
    return Result.ok(value: ZigZstdHeader(descriptor: desc, window_descriptor: mut_window, dictionary_id: mut_dict, content_size: mut_content, consumed: mut_pos - offset))
}

function zstdalg_header_window_size(header: ZigZstdHeader) -> Option<integer> {
    when header.window_descriptor is {
        Option.some(value: descriptor) => {
            let exponent = (descriptor & 248) >> 3
            let mantissa = descriptor & 7
            let window_log = 10 + exponent
            let window_base = 1 << window_log
            let window_add = (window_base / 8) * mantissa
            return Option.some(value: window_base + window_add)
        }
        Option.none => { return header.content_size }
    }
    return Option.none
}

function zstdalg_frame_init(header: ZigZstdHeader, window_size_max: integer, verify_checksum: boolean) -> Result<ZigZstdFrame, Error> {
    if header.descriptor.dictionary_id_flag != 0 then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.unsupported, "DictionaryIdFlagUnsupported"))
    }
    let win_opt = zstdalg_header_window_size(header)
    let mutable mut_win = 0
    when win_opt is {
        Option.some(value: w) => { mut_win = w }
        Option.none => { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "WindowSizeUnknown")) }
    }
    if mut_win > window_size_max then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.out_of_range, "WindowOversize"))
    }
    let mutable mut_block_size = 131072
    if mut_win < mut_block_size then { mut_block_size = mut_win }
    return Result.ok(value: ZigZstdFrame(window_size: mut_win, has_checksum: header.descriptor.content_checksum_flag, verify_checksum: verify_checksum, block_size_max: mut_block_size, content_size: header.content_size))
}

function zstdalg_literals_stream_count(size_format: integer, block_type: integer) -> string {
    if block_type <= 1 then { return "one" }
    if size_format == 0 then { return "one" }
    return "four"
}

function zstdalg_literals_header_decode(data: Bytes, offset: integer) -> Result<ZigZstdLiteralsHeader, Error> {
    if offset + 1 > bytes.length(data) then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsHeader"))
    }
    let byte0 = zstdalg_byte(data, offset)
    let block_type = byte0 & 3
    let size_format = (byte0 >> 2) & 3
    let mutable mut_pos = offset + 1
    let mutable mut_regen = 0
    let mutable mut_comp = Option.none
    if block_type <= 1 then {
        if size_format == 0 or size_format == 2 then {
            mut_regen = byte0 >> 3
        } else if size_format == 1 then {
            if mut_pos >= bytes.length(data) then { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream")) }
            mut_regen = (byte0 >> 4) + (zstdalg_byte(data, mut_pos) << 4)
            mut_pos = mut_pos + 1
        } else {
            if mut_pos + 1 >= bytes.length(data) then { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream")) }
            mut_regen = (byte0 >> 4) + (zstdalg_byte(data, mut_pos) << 4) + (zstdalg_byte(data, mut_pos + 1) << 12)
            mut_pos = mut_pos + 2
        }
    } else {
        if mut_pos + 1 >= bytes.length(data) then { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream")) }
        let byte1 = zstdalg_byte(data, mut_pos)
        let byte2 = zstdalg_byte(data, mut_pos + 1)
        mut_pos = mut_pos + 2
        if size_format <= 1 then {
            mut_regen = (byte0 >> 4) + ((byte1 & 63) << 4)
            mut_comp = Option.some(value: ((byte1 & 192) >> 6) + (byte2 << 2))
        } else if size_format == 2 then {
            if mut_pos >= bytes.length(data) then { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream")) }
            let byte3 = zstdalg_byte(data, mut_pos)
            mut_pos = mut_pos + 1
            mut_regen = (byte0 >> 4) + (byte1 << 4) + ((byte2 & 3) << 12)
            mut_comp = Option.some(value: ((byte2 & 252) >> 2) + (byte3 << 6))
        } else {
            if mut_pos + 1 >= bytes.length(data) then { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream")) }
            let byte3b = zstdalg_byte(data, mut_pos)
            let byte4 = zstdalg_byte(data, mut_pos + 1)
            mut_pos = mut_pos + 2
            mut_regen = (byte0 >> 4) + (byte1 << 4) + ((byte2 & 63) << 12)
            mut_comp = Option.some(value: (byte2 >> 6) + (byte3b << 2) + (byte4 << 10))
        }
    }
    return Result.ok(value: ZigZstdLiteralsHeader(block_type: block_type, size_format: size_format, regenerated_size: mut_regen, compressed_size: mut_comp, consumed: mut_pos - offset))
}

function zstdalg_decode_huffman_literals(streams: [Bytes], tree: ZigZstdHuffmanTree, regenerated_size: integer) -> Result<Bytes, Error> {
    let mutable mut_out = bytes.new()
    if regenerated_size == 0 and streams.length() == 0 then { return Result.ok(value: mut_out) }
    if streams.length() == 0 then { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsSection")) }
    let init_res = zstdalg_reverse_bit_reader_init(streams[0])
    let mutable mut_reader = ZigZstdReverseBitReader(data: streams[0], byte_index: -1, bit_pos: 0)
    when init_res is {
        Result.ok(value: r) => { mut_reader = r }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable mut_stream_index = 0
    let mutable mut_bits_read = 0
    let mutable mut_tree_index = tree.symbol_count_minus_one
    if mut_tree_index < 0 or mut_tree_index >= tree.nodes.length() then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedHuffmanTree"))
    }
    let starting_bit_count = zstdalg_weight_to_bit_count(tree.nodes[mut_tree_index].weight, tree.max_bit_count)
    let mutable mut_bit_count = starting_bit_count
    let mutable mut_out_index = 0
    while mut_out_index < regenerated_size {
        let mutable mut_prefix = 0
        let mutable mut_symbol_found = false
        let mutable mut_bad = false
        while not mut_symbol_found and not mut_bad {
            let mutable mut_new_bits = 0
            let mutable mut_got_bits = false
            while not mut_got_bits {
                let rr = zstdalg_reverse_read_bits(mut_bit_count, mut_reader)
                when rr is {
                    Result.ok(value: p) => {
                        let (v, nr) = p
                        mut_new_bits = v
                        mut_reader = nr
                        mut_got_bits = true
                    }
                    Result.error(problem: e) => {
                        if streams.length() == 4 and mut_stream_index < 3 then {
                            mut_stream_index = mut_stream_index + 1
                            let ir = zstdalg_reverse_bit_reader_init(streams[mut_stream_index])
                            when ir is {
                                Result.ok(value: r) => { mut_reader = r }
                                Result.error(problem: e2) => {
                                    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "UnexpectedEndOfLiteralStream"))
                                }
                            }
                        } else {
                            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "UnexpectedEndOfLiteralStream"))
                        }
                    }
                }
            }
            mut_prefix = (mut_prefix << mut_bit_count) | mut_new_bits
            mut_bits_read = mut_bits_read + mut_bit_count
            let q_res = zstdalg_huffman_query(tree, mut_tree_index, mut_prefix)
            when q_res is {
                Result.ok(value: q) => {
                    if q.is_symbol then {
                        bytes.append(mut_out, q.symbol)
                        mut_bit_count = starting_bit_count
                        mut_bits_read = 0
                        mut_tree_index = tree.symbol_count_minus_one
                        mut_out_index = mut_out_index + 1
                        mut_symbol_found = true
                    } else {
                        mut_tree_index = q.index
                        if mut_tree_index < 0 or mut_tree_index >= tree.nodes.length() then {
                            mut_bad = true
                        } else {
                            let bc = zstdalg_weight_to_bit_count(tree.nodes[mut_tree_index].weight, tree.max_bit_count)
                            mut_bit_count = bc - mut_bits_read
                            if mut_bit_count < 0 then { mut_bad = true }
                        }
                    }
                }
                Result.error(problem: e) => { mut_bad = true }
            }
        }
        if mut_bad then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedHuffmanTree"))
        }
    }
    if streams.length() == 4 then {
        if mut_stream_index != 3 or not zstdalg_reverse_is_empty(mut_reader) then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedCompressedBlock"))
        }
    } else {
        if not zstdalg_reverse_is_empty(mut_reader) then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedCompressedBlock"))
        }
    }
    return Result.ok(value: mut_out)
}

function zstdalg_decode_literals_section(data: Bytes, offset: integer, prev_tree: Option<ZigZstdHuffmanTree>) -> Result<(ZigZstdLiteralsHeader, Bytes, Option<ZigZstdHuffmanTree>, integer), Error> {
    let hr = zstdalg_literals_header_decode(data, offset)
    let mutable mut_hdr = ZigZstdLiteralsHeader(block_type: 0, size_format: 0, regenerated_size: 0, compressed_size: Option.none, consumed: 0)
    when hr is {
        Result.ok(value: h) => { mut_hdr = h }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mut_pos_start = offset + mut_hdr.consumed
    let mutable mut_pos = mut_pos_start
    let mutable mut_out = bytes.new()
    let mutable mut_tree_result = prev_tree
    if mut_hdr.regenerated_size > 131072 then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsSection"))
    }
    if mut_hdr.block_type == 0 then {
        if mut_pos + mut_hdr.regenerated_size > bytes.length(data) then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsSection"))
        }
        let mutable i = 0
        while i < mut_hdr.regenerated_size {
            bytes.append(mut_out, zstdalg_byte(data, mut_pos + i))
            i = i + 1
        }
        mut_pos = mut_pos + mut_hdr.regenerated_size
    } else if mut_hdr.block_type == 1 then {
        if mut_pos >= bytes.length(data) then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
        }
        let b = zstdalg_byte(data, mut_pos)
        mut_pos = mut_pos + 1
        let mutable i2 = 0
        while i2 < mut_hdr.regenerated_size {
            bytes.append(mut_out, b)
            i2 = i2 + 1
        }
    } else {
        let mutable mut_comp_size = 0
        when mut_hdr.compressed_size is {
            Option.some(value: c) => { mut_comp_size = c }
            Option.none => { mut_comp_size = 0 }
        }
        if mut_pos + mut_comp_size > bytes.length(data) then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsSection"))
        }
        let mutable mut_tree: Option<ZigZstdHuffmanTree> = Option.none
        let mutable mut_tree_used = 0
        if mut_hdr.block_type == 2 then {
            let hd = zstdalg_huffman_decode(data, mut_pos)
            when hd is {
                Result.ok(value: p) => {
                    let (tree, used) = p
                    mut_tree = Option.some(value: tree)
                    mut_tree_used = used - mut_pos
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else {
            when prev_tree is {
                Option.some(value: tree) => { mut_tree = Option.some(value: tree) }
                Option.none => {
                    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "TreelessLiteralsFirst"))
                }
            }
            mut_tree_used = 0
        }
        if mut_tree_used > mut_comp_size then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsSection"))
        }
        let total_streams_size = mut_comp_size - mut_tree_used
        let stream_start = mut_pos + mut_tree_used
        if stream_start + total_streams_size > bytes.length(data) then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
        }
        let stream_data = bytes.slice(data, stream_start, stream_start + total_streams_size)
        let mutable mut_streams: [Bytes] = []
        if mut_hdr.size_format == 0 then {
            mut_streams.push(stream_data)
        } else {
            if bytes.length(stream_data) < 6 then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsSection"))
            }
            let s1 = zstdalg_byte(stream_data, 0) + (zstdalg_byte(stream_data, 1) << 8)
            let s2 = zstdalg_byte(stream_data, 2) + (zstdalg_byte(stream_data, 3) << 8)
            let s3 = zstdalg_byte(stream_data, 4) + (zstdalg_byte(stream_data, 5) << 8)
            let p1 = 6
            let p2 = p1 + s1
            let p3 = p2 + s2
            let p4 = p3 + s3
            if p4 > bytes.length(stream_data) then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsSection"))
            }
            mut_streams.push(bytes.slice(stream_data, p1, p2))
            mut_streams.push(bytes.slice(stream_data, p2, p3))
            mut_streams.push(bytes.slice(stream_data, p3, p4))
            mut_streams.push(bytes.slice(stream_data, p4, bytes.length(stream_data)))
        }
        let mutable mut_tree_actual = ZigZstdHuffmanTree(max_bit_count: 0, symbol_count_minus_one: 0, nodes: [])
        when mut_tree is {
            Option.some(value: t) => { mut_tree_actual = t }
            Option.none => { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedHuffmanTree")) }
        }
        let dec_res = zstdalg_decode_huffman_literals(mut_streams, mut_tree_actual, mut_hdr.regenerated_size)
        when dec_res is {
            Result.ok(value: decoded) => { mut_out = decoded }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        mut_tree_result = mut_tree
        mut_pos = mut_pos + mut_comp_size
    }
    return Result.ok(value: (mut_hdr, mut_out, mut_tree_result, mut_pos - offset))
}

function zstdalg_literals_decode(data: Bytes, offset: integer) -> Result<(ZigZstdLiteralsHeader, Bytes, integer), Error> {
    let res = zstdalg_decode_literals_section(data, offset, Option.none)
    when res is {
        Result.ok(value: p) => {
            let (hdr, decoded, tree, consumed) = p
            return Result.ok(value: (hdr, decoded, consumed))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsSection"))
}

function zstdalg_sequences_header_decode(data: Bytes, offset: integer) -> Result<ZigZstdSequencesHeader, Error> {
    if offset >= bytes.length(data) then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
    }
    let byte0 = zstdalg_byte(data, offset)
    if byte0 == 0 then {
        return Result.ok(value: ZigZstdSequencesHeader(sequence_count: 0, match_lengths: 0, offsets: 0, literal_lengths: 0, consumed: 1))
    }
    let mutable mut_pos = offset + 1
    let mutable mut_count = 0
    if byte0 < 128 then {
        mut_count = byte0
    } else if byte0 < 255 then {
        if mut_pos >= bytes.length(data) then { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream")) }
        mut_count = ((byte0 - 128) << 8) + zstdalg_byte(data, mut_pos)
        mut_pos = mut_pos + 1
    } else {
        if mut_pos + 1 >= bytes.length(data) then { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream")) }
        mut_count = zstdalg_byte(data, mut_pos) + (zstdalg_byte(data, mut_pos + 1) << 8) + 32512
        mut_pos = mut_pos + 2
    }
    if mut_pos >= bytes.length(data) then { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream")) }
    let modes = zstdalg_byte(data, mut_pos)
    mut_pos = mut_pos + 1
    if (modes & 3) != 0 then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "ReservedBitSet"))
    }
    return Result.ok(value: ZigZstdSequencesHeader(sequence_count: mut_count, match_lengths: (modes & 12) >> 2, offsets: (modes & 48) >> 4, literal_lengths: (modes >> 6) & 3, consumed: mut_pos - offset))
}

function zstdalg_weight_to_bit_count(weight: integer, max_bit_count: integer) -> integer {
    if weight == 0 then { return 0 }
    return (max_bit_count + 1) - weight
}

function zstdalg_huffman_query(tree: ZigZstdHuffmanTree, index: integer, prefix: integer) -> Result<ZigZstdHuffmanQuery, string> {
    if index < 0 or index >= tree.nodes.length() then {
        return Result.error(problem: "HuffmanTreeIncomplete")
    }
    let node = tree.nodes[index]
    let weight = node.weight
    let mutable mut_i = index
    let mutable mut_cur = node
    let mutable mut_go = true
    while mut_go and mut_cur.weight == weight {
        if mut_cur.prefix == prefix then {
            return Result.ok(value: ZigZstdHuffmanQuery(is_symbol: true, symbol: mut_cur.symbol, index: mut_i))
        }
        if mut_i == 0 then { return Result.error(problem: "HuffmanTreeIncomplete") }
        mut_i = mut_i - 1
        mut_cur = tree.nodes[mut_i]
    }
    return Result.ok(value: ZigZstdHuffmanQuery(is_symbol: false, symbol: 0, index: mut_i))
}

function zstdalg_log2_int(value: integer) -> integer {
    let mutable mut_v = value
    let mutable mut_count = 0
    while mut_v > 1 {
        mut_v = mut_v >> 1
        mut_count = mut_count + 1
    }
    return mut_count
}

function zstdalg_huffman_build(weights: [integer], symbol_count: integer) -> Result<ZigZstdHuffmanTree, Error> {
    let mutable mut_weights = weights
    if symbol_count < 1 or symbol_count > 256 then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedHuffmanTree"))
    }
    let mutable mut_power_sum = 0
    let mutable i = 0
    while i < symbol_count - 1 {
        if mut_weights[i] > 0 and mut_weights[i] < 16 then {
            mut_power_sum = mut_power_sum + ((1 << mut_weights[i]) >> 1)
        }
        i = i + 1
    }
    if mut_power_sum >= 2048 then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedHuffmanTree"))
    }
    let mutable mut_max_bits = 1
    if mut_power_sum != 0 then { mut_max_bits = zstdalg_log2_int(mut_power_sum) + 1 }
    let next_power = 1 << mut_max_bits
    let last_weight = zstdalg_log2_int(next_power - mut_power_sum) + 1
    mut_weights[symbol_count - 1] = last_weight
    let mutable mut_syms: [integer] = []
    let mutable mut_ws: [integer] = []
    i = 0
    while i < symbol_count {
        mut_syms.push(i)
        mut_ws.push(mut_weights[i])
        i = i + 1
    }
    let mutable a = 1
    while a < symbol_count {
        let key_sym = mut_syms[a]
        let key_w = mut_ws[a]
        let mutable mut_j = a
        while mut_j > 0 and mut_ws[mut_j - 1] > key_w {
            mut_syms[mut_j] = mut_syms[mut_j - 1]
            mut_ws[mut_j] = mut_ws[mut_j - 1]
            mut_j = mut_j - 1
        }
        mut_syms[mut_j] = key_sym
        mut_ws[mut_j] = key_w
        a = a + 1
    }
    let mutable mut_nodes: [ZigZstdHuffmanSymbol] = []
    let mutable mut_prefix = 0
    let mutable mut_prefixed_count = 0
    let mutable mut_sorted_index = 0
    while mut_sorted_index < symbol_count {
        let weight0 = mut_ws[mut_sorted_index]
        if weight0 == 0 then {
            mut_sorted_index = mut_sorted_index + 1
        } else {
            let mutable mut_group_done = false
            while not mut_group_done and mut_sorted_index < symbol_count {
                let sym = mut_syms[mut_sorted_index]
                let w = mut_ws[mut_sorted_index]
                if w != weight0 then {
                    mut_prefix = ((mut_prefix - 1) >> (w - weight0)) + 1
                    mut_group_done = true
                } else {
                    mut_nodes.push(ZigZstdHuffmanSymbol(symbol: sym, prefix: mut_prefix, weight: w))
                    mut_prefixed_count = mut_prefixed_count + 1
                    mut_prefix = mut_prefix + 1
                    mut_sorted_index = mut_sorted_index + 1
                }
            }
        }
    }
    return Result.ok(value: ZigZstdHuffmanTree(max_bit_count: mut_max_bits, symbol_count_minus_one: mut_prefixed_count - 1, nodes: mut_nodes))
}

function zstdalg_assign_weights(huff_bits_buffer: Bytes, accuracy_log: integer, entries: [ZigZstdFse]) -> Result<([integer], integer), Error> {
    let init_res = zstdalg_reverse_bit_reader_init(huff_bits_buffer)
    let mutable mut_rbr = ZigZstdReverseBitReader(data: huff_bits_buffer, byte_index: -1, bit_pos: 0)
    when init_res is {
        Result.ok(value: r) => { mut_rbr = r }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable mut_weights: [integer] = []
    let mutable wi = 0
    while wi < 256 { mut_weights.push(0); wi = wi + 1 }
    let es_res = zstdalg_reverse_read_bits(accuracy_log, mut_rbr)
    let mutable mut_even_state = 0
    when es_res is {
        Result.ok(value: p) => { let (v, nr) = p; mut_even_state = v; mut_rbr = nr }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let os_res = zstdalg_reverse_read_bits(accuracy_log, mut_rbr)
    let mutable mut_odd_state = 0
    when os_res is {
        Result.ok(value: p) => { let (v, nr) = p; mut_odd_state = v; mut_rbr = nr }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable mut_i = 0
    let mutable mut_done = false
    let mutable mut_bad = false
    while mut_i < 254 and not mut_done and not mut_bad {
        if mut_even_state < 0 or mut_even_state >= entries.length() then { mut_bad = true }
        else {
            let even_data = entries[mut_even_state]
            let even_bits_res = zstdalg_reverse_read_bits_partial(even_data.bits, mut_rbr)
            let (even_bits, even_read, even_rbr) = even_bits_res
            mut_rbr = even_rbr
            if even_data.symbol < 0 or even_data.symbol > 15 then { mut_bad = true }
            else {
                mut_weights[mut_i] = even_data.symbol
                mut_i = mut_i + 1
                if even_read < even_data.bits then {
                    if mut_odd_state < 0 or mut_odd_state >= entries.length() then { mut_bad = true }
                    else if entries[mut_odd_state].symbol < 0 or entries[mut_odd_state].symbol > 15 then { mut_bad = true }
                    else {
                        mut_weights[mut_i] = entries[mut_odd_state].symbol
                        mut_i = mut_i + 1
                        mut_done = true
                    }
                } else {
                    mut_even_state = even_data.baseline + even_bits
                    if mut_odd_state < 0 or mut_odd_state >= entries.length() then { mut_bad = true }
                    else {
                        let odd_data = entries[mut_odd_state]
                        let odd_bits_res = zstdalg_reverse_read_bits_partial(odd_data.bits, mut_rbr)
                        let (odd_bits, odd_read, odd_rbr) = odd_bits_res
                        mut_rbr = odd_rbr
                        if odd_data.symbol < 0 or odd_data.symbol > 15 then { mut_bad = true }
                        else {
                            mut_weights[mut_i] = odd_data.symbol
                            mut_i = mut_i + 1
                            if odd_read < odd_data.bits then {
                                if mut_i == 255 then { mut_bad = true }
                                else if mut_even_state < 0 or mut_even_state >= entries.length() then { mut_bad = true }
                                else if entries[mut_even_state].symbol < 0 or entries[mut_even_state].symbol > 15 then { mut_bad = true }
                                else {
                                    mut_weights[mut_i] = entries[mut_even_state].symbol
                                    mut_i = mut_i + 1
                                    mut_done = true
                                }
                            } else {
                                mut_odd_state = odd_data.baseline + odd_bits
                            }
                        }
                    }
                }
            }
        }
    }
    if mut_bad or not mut_done then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedHuffmanTree"))
    }
    if not zstdalg_reverse_is_empty(mut_rbr) then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedHuffmanTree"))
    }
    return Result.ok(value: (mut_weights, mut_i + 1))
}

function zstdalg_huffman_decode(data: Bytes, offset: integer) -> Result<(ZigZstdHuffmanTree, integer), Error> {
    if offset >= bytes.length(data) then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
    }
    let header = zstdalg_byte(data, offset)
    if header < 128 then {
        let compressed_size = header
        if offset + 1 + compressed_size > bytes.length(data) then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
        }
        let compressed = bytes.slice(data, offset + 1, offset + 1 + compressed_size)
        let td_res = zstdalg_table_decode(compressed, 0, 6, 256)
        let mutable mut_entries: [ZigZstdFse] = []
        let mutable mut_used = 0
        when td_res is {
            Result.ok(value: p) => { let (e, u) = p; mut_entries = e; mut_used = u }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if mut_used > compressed_size or mut_entries.length() < 2 then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedHuffmanTree"))
        }
        let accuracy_log = zstdalg_log2_int(mut_entries.length())
        let remaining_buffer = bytes.slice(compressed, mut_used, compressed_size)
        let aw_res = zstdalg_assign_weights(remaining_buffer, accuracy_log, mut_entries)
        let mutable mut_weights: [integer] = []
        let mutable mut_symbol_count = 0
        when aw_res is {
            Result.ok(value: p) => { let (w, c) = p; mut_weights = w; mut_symbol_count = c }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if mut_symbol_count < 1 or mut_symbol_count > 256 then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedHuffmanTree"))
        }
        let tree_res = zstdalg_huffman_build(mut_weights, mut_symbol_count)
        when tree_res is {
            Result.ok(value: tree) => { return Result.ok(value: (tree, offset + 1 + compressed_size)) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedHuffmanTree"))
    }
    let encoded_symbol_count = header - 127
    let weight_bytes_count = (encoded_symbol_count + 1) / 2
    if offset + 1 + weight_bytes_count > bytes.length(data) then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
    }
    let mutable mut_weights: [integer] = []
    let mutable i = 0
    while i < 256 { mut_weights.push(0); i = i + 1 }
    i = 0
    while i < weight_bytes_count {
        let b = zstdalg_byte(data, offset + 1 + i)
        mut_weights[2 * i] = b >> 4
        mut_weights[2 * i + 1] = b & 15
        i = i + 1
    }
    let tree_res = zstdalg_huffman_build(mut_weights, encoded_symbol_count + 1)
    when tree_res is {
        Result.ok(value: tree) => { return Result.ok(value: (tree, offset + 1 + weight_bytes_count)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedHuffmanTree"))
}

function zstdalg_bit_reader_new(data: Bytes, offset: integer) -> ZigZstdBitReader {
    return ZigZstdBitReader(data: data, byte_index: offset, bit_offset: 0)
}
function zstdalg_bit_reader_read(bits: integer, br_in: ZigZstdBitReader) -> Result<(integer, ZigZstdBitReader), Error> {
    let mutable mut_br = br_in
    let mutable mut_out = 0
    let mutable i = 0
    while i < bits {
        if mut_br.byte_index >= bytes.length(mut_br.data) then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
        }
        let b = zstdalg_byte(mut_br.data, mut_br.byte_index)
        let bit = (b >> mut_br.bit_offset) & 1
        mut_out = mut_out | (bit << i)
        mut_br.bit_offset = mut_br.bit_offset + 1
        if mut_br.bit_offset == 8 then {
            mut_br.bit_offset = 0
            mut_br.byte_index = mut_br.byte_index + 1
        }
        i = i + 1
    }
    return Result.ok(value: (mut_out, mut_br))
}
function zstdalg_bit_reader_align(br_in: ZigZstdBitReader) -> ZigZstdBitReader {
    let mutable mut_br = br_in
    if mut_br.bit_offset != 0 then {
        mut_br.bit_offset = 0
        mut_br.byte_index = mut_br.byte_index + 1
    }
    return mut_br
}

function zstdalg_table_build(values: [integer], total_probability: integer) -> Result<[ZigZstdFse], Error> {
    if total_probability < 2 or total_probability > 512 then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFseTable"))
    }
    let accuracy_log = zstdalg_log2_int(total_probability)
    let mutable mut_entries: [ZigZstdFse] = []
    let mutable z = 0
    while z < total_probability { mut_entries.push(ZigZstdFse(symbol: 0, baseline: 0, bits: 0)); z = z + 1 }
    let mutable mut_less_than_one = 0
    let mutable i = 0
    while i < values.length() {
        if values[i] == 0 then {
            mut_entries[total_probability - 1 - mut_less_than_one] = ZigZstdFse(symbol: i, baseline: 0, bits: accuracy_log)
            mut_less_than_one = mut_less_than_one + 1
        }
        i = i + 1
    }
    let mutable mut_position = 0
    let mutable mut_symbol = 0
    while mut_symbol < values.length() {
        let value = values[mut_symbol]
        if value > 1 then {
            let probability = value - 1
            let mutable mut_share_dividend = 1
            while mut_share_dividend < probability { mut_share_dividend = mut_share_dividend * 2 }
            if mut_share_dividend > total_probability or total_probability % mut_share_dividend != 0 then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFseTable"))
            }
            let share_size = total_probability / mut_share_dividend
            let double_state_count = mut_share_dividend - probability
            let single_state_count = probability - double_state_count
            let share_size_log = zstdalg_log2_int(share_size)
            let mutable mut_states: [integer] = []
            let mutable k = 0
            while k < probability {
                mut_states.push(mut_position)
                mut_position = mut_position + (total_probability >> 1) + (total_probability >> 3) + 3
                mut_position = mut_position & (total_probability - 1)
                while mut_position >= total_probability - mut_less_than_one {
                    mut_position = mut_position + (total_probability >> 1) + (total_probability >> 3) + 3
                    mut_position = mut_position & (total_probability - 1)
                }
                k = k + 1
            }
            sort.integers(mut_states)
            k = 0
            while k < probability {
                let state_index = mut_states[k]
                if k < double_state_count then {
                    mut_entries[state_index] = ZigZstdFse(symbol: mut_symbol, bits: share_size_log + 1, baseline: single_state_count * share_size + k * 2 * share_size)
                } else {
                    mut_entries[state_index] = ZigZstdFse(symbol: mut_symbol, bits: share_size_log, baseline: (k - double_state_count) * share_size)
                }
                k = k + 1
            }
        }
        mut_symbol = mut_symbol + 1
    }
    return Result.ok(value: mut_entries)
}

function zstdalg_table_decode(data: Bytes, offset: integer, max_accuracy_log: integer, expected_symbol_count: integer) -> Result<([ZigZstdFse], integer), Error> {
    let mutable mut_br = zstdalg_bit_reader_new(data, offset)
    let al_res = zstdalg_bit_reader_read(4, mut_br)
    let mutable mut_acc_biased = 0
    when al_res is {
        Result.ok(value: p1) => { let (v1, nb1) = p1; mut_acc_biased = v1; mut_br = nb1 }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if mut_acc_biased > max_accuracy_log - 5 then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedAccuracyLog"))
    }
    let accuracy_log = mut_acc_biased + 5
    let total_probability = 1 << accuracy_log
    let mutable mut_values: [integer] = []
    let mutable mut_accum = 0
    let mutable mut_guard = 0
    while mut_accum < total_probability and mut_guard < 512 and mut_values.length() < 256 {
        let remaining_plus = total_probability - mut_accum + 1
        let max_bits = zstdalg_log2_int(remaining_plus) + 1
        let small_res = zstdalg_bit_reader_read(max_bits - 1, mut_br)
        let mutable mut_small = 0
        when small_res is {
            Result.ok(value: p5) => { let (v5, nb5) = p5; mut_small = v5; mut_br = nb5 }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let cutoff = (1 << max_bits) - 1 - remaining_plus
        let mutable mut_value = mut_small
        if mut_small >= cutoff then {
            let extra_res = zstdalg_bit_reader_read(1, mut_br)
            let mutable mut_extra = 0
            when extra_res is {
                Result.ok(value: p6) => { let (v6, nb6) = p6; mut_extra = v6; mut_br = nb6 }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let value_read = mut_small + (mut_extra << (max_bits - 1))
            if value_read < (1 << (max_bits - 1)) then { mut_value = value_read }
            else { mut_value = value_read - cutoff }
        }
        if mut_value != 0 then { mut_accum = mut_accum + mut_value - 1 }
        else { mut_accum = mut_accum + 1 }
        mut_values.push(mut_value)
        if mut_value == 1 then {
            let mutable mut_rep_go = true
            while mut_rep_go {
                let rep_res = zstdalg_bit_reader_read(2, mut_br)
                let mutable mut_rep = 0
                when rep_res is {
                    Result.ok(value: p7) => { let (v7, nb7) = p7; mut_rep = v7; mut_br = nb7 }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if mut_rep + mut_values.length() > 256 then {
                    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFseTable"))
                }
                let mutable r = 0
                while r < mut_rep {
                    mut_values.push(1)
                    r = r + 1
                }
                if mut_rep < 3 then { mut_rep_go = false }
            }
        }
        mut_guard = mut_guard + 1
    }
    mut_br = zstdalg_bit_reader_align(mut_br)
    if mut_values.length() < 2 or mut_accum != total_probability or mut_values.length() > expected_symbol_count then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFseTable"))
    }
    let built = zstdalg_table_build(mut_values, total_probability)
    when built is {
        Result.ok(value: entries) => { return Result.ok(value: (entries, mut_br.byte_index - offset)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFseTable"))
}

function zstdalg_reverse_bit_reader_init(data: Bytes) -> Result<ZigZstdReverseBitReader, Error> {
    let mutable mut_rbr = ZigZstdReverseBitReader(data: data, byte_index: bytes.length(data) - 1, bit_pos: 8)
    if bytes.length(data) == 0 then {
        mut_rbr.byte_index = -1
        mut_rbr.bit_pos = 0
        return Result.ok(value: mut_rbr)
    }
    let mutable mut_found = false
    let mutable i = 0
    while i < 8 and not mut_found {
        if mut_rbr.bit_pos <= 0 then {
            mut_rbr.byte_index = mut_rbr.byte_index - 1
            mut_rbr.bit_pos = 8
        }
        if mut_rbr.byte_index < 0 then { break }
        mut_rbr.bit_pos = mut_rbr.bit_pos - 1
        let b = zstdalg_byte(data, mut_rbr.byte_index)
        let bit = (b >> mut_rbr.bit_pos) & 1
        if bit != 0 then { mut_found = true }
        i = i + 1
    }
    if not mut_found then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MissingStartBit"))
    }
    return Result.ok(value: mut_rbr)
}
function zstdalg_reverse_read_bits_partial(bits: integer, rbr_in: ZigZstdReverseBitReader) -> (integer, integer, ZigZstdReverseBitReader) {
    let mutable mut_rbr = rbr_in
    let mutable mut_out = 0
    let mutable mut_count = 0
    let mutable mut_i = 0
    while mut_i < bits {
        if mut_rbr.bit_pos <= 0 then {
            if mut_rbr.byte_index <= 0 then { break }
            mut_rbr.byte_index = mut_rbr.byte_index - 1
            mut_rbr.bit_pos = 8
        }
        mut_rbr.bit_pos = mut_rbr.bit_pos - 1
        let b = zstdalg_byte(mut_rbr.data, mut_rbr.byte_index)
        let bit = (b >> mut_rbr.bit_pos) & 1
        mut_out = (mut_out << 1) | bit
        mut_count = mut_count + 1
        mut_i = mut_i + 1
    }
    return (mut_out, mut_count, mut_rbr)
}
function zstdalg_reverse_read_bits(bits: integer, rbr_in: ZigZstdReverseBitReader) -> Result<(integer, ZigZstdReverseBitReader), Error> {
    let partial = zstdalg_reverse_read_bits_partial(bits, rbr_in)
    let (value, count, next_reader) = partial
    if count < bits then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
    }
    return Result.ok(value: (value, next_reader))
}
function zstdalg_reverse_is_empty(rbr: ZigZstdReverseBitReader) -> boolean {
    return rbr.bit_pos == 0 and rbr.byte_index <= 0
}

function zstdalg_decode_prepare(has_huffman_tree: boolean, literals_block_type: integer, sequence_count: integer) -> Result<boolean, Error> {
    if literals_block_type == 3 and not has_huffman_tree then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "TreelessLiteralsFirst"))
    }
    let mutable mut_has = has_huffman_tree
    if literals_block_type == 2 then { mut_has = true }
    if sequence_count > 0 then { let ignored = 0 }
    return Result.ok(value: mut_has)
}
function zstdalg_decode_read_initial_fse_state(data: Bytes, offset: integer) -> Result<ZigZstdFseStates, Error> {
    let stream = bytes.slice(data, offset, bytes.length(data))
    let init_res = zstdalg_reverse_bit_reader_init(stream)
    let mutable mut_rbr = ZigZstdReverseBitReader(data: stream, byte_index: 0, bit_pos: 0)
    when init_res is {
        Result.ok(value: r) => { mut_rbr = r }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let r1 = zstdalg_reverse_read_bits(9, mut_rbr)
    let mutable mut_lit = 0
    when r1 is {
        Result.ok(value: p1) => { let (v1, n1) = p1; mut_lit = v1; mut_rbr = n1 }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let r2 = zstdalg_reverse_read_bits(8, mut_rbr)
    let mutable mut_off = 0
    when r2 is {
        Result.ok(value: p2) => { let (v2, n2) = p2; mut_off = v2; mut_rbr = n2 }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let r3 = zstdalg_reverse_read_bits(9, mut_rbr)
    let mutable mut_match = 0
    when r3 is {
        Result.ok(value: p3) => { let (v3, n3) = p3; mut_match = v3; mut_rbr = n3 }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: ZigZstdFseStates(literal_state: mut_lit, offset_state: mut_off, match_state: mut_match))
}

function zstdalg_decompress_init(buffer_len: integer, window_len: integer, verify_checksum: boolean) -> Result<ZigZstdDecompressState, Error> {
    if buffer_len != 0 and buffer_len < window_len + 131072 then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_input, "InputBufferUndersize"))
    }
    return Result.ok(value: ZigZstdDecompressState(buffer_len: buffer_len, window_len: window_len, verify_checksum: verify_checksum, in_frame: false))
}

record ZigZstdSeqTable {
    entries: [ZigZstdFse],
    accuracy_log: integer,
    is_rle: boolean,
}

record ZigZstdBlockState {
    huffman_tree: Option<ZigZstdHuffmanTree>,
    literal_table: ZigZstdSeqTable,
    offset_table: ZigZstdSeqTable,
    match_table: ZigZstdSeqTable,
    fse_tables_undefined: boolean,
    repeat_offsets: [integer],
}

function zstdalg_seq_table_empty() -> ZigZstdSeqTable {
    return ZigZstdSeqTable(entries: [], accuracy_log: 0, is_rle: false)
}

function zstdalg_block_state_init() -> ZigZstdBlockState {
    let mutable mut_rep: [integer] = []
    mut_rep.push(1)
    mut_rep.push(4)
    mut_rep.push(8)
    return ZigZstdBlockState(huffman_tree: Option.none, literal_table: zstdalg_seq_table_empty(), offset_table: zstdalg_seq_table_empty(), match_table: zstdalg_seq_table_empty(), fse_tables_undefined: true, repeat_offsets: mut_rep)
}

function zstdalg_literal_info(code: integer) -> (integer, integer) {
    if code < 16 then { return (code, 0) }
    if code <= 19 then { return (16 + (code - 16) * 2, 1) }
    if code <= 21 then { return (24 + (code - 20) * 4, 2) }
    if code <= 23 then { return (32 + (code - 22) * 8, 3) }
    if code == 24 then { return (48, 4) }
    if code == 25 then { return (64, 6) }
    if code == 26 then { return (128, 7) }
    if code >= 27 and code <= 35 then { return (256 << (code - 27), code - 19) }
    return (0, 0)
}

function zstdalg_match_info(code: integer) -> (integer, integer) {
    if code < 32 then { return (code + 3, 0) }
    if code == 32 then { return (35, 1) }
    if code == 33 then { return (37, 1) }
    if code == 34 then { return (39, 1) }
    if code == 35 then { return (41, 1) }
    if code == 36 then { return (43, 2) }
    if code == 37 then { return (47, 2) }
    if code == 38 then { return (51, 3) }
    if code == 39 then { return (59, 3) }
    if code == 40 then { return (67, 4) }
    if code == 41 then { return (83, 4) }
    if code == 42 then { return (99, 5) }
    if code == 43 then { return (131, 7) }
    if code == 44 then { return (259, 8) }
    if code == 45 then { return (515, 9) }
    if code == 46 then { return (1027, 10) }
    if code == 47 then { return (2051, 11) }
    if code == 48 then { return (4099, 12) }
    if code == 49 then { return (8195, 13) }
    if code == 50 then { return (16387, 14) }
    if code == 51 then { return (32771, 15) }
    if code == 52 then { return (65539, 16) }
    return (0, 0)
}

function zstdalg_seq_table_default(kind: string) -> ZigZstdSeqTable {
    let mutable mut_values: [integer] = []
    let mutable mut_total = 64
    if kind == "literal" then {
        let values = [5, 4, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 3, 3, 4, 3, 2, 2, 2, 2, 2, 0, 0, 0, 0]
        let mutable i = 0
        while i < values.length() { mut_values.push(values[i]); i = i + 1 }
        mut_total = 64
    } else if kind == "match" then {
        let values = [2, 5, 4, 3, 3, 3, 3, 3, 3, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 0, 0, 0, 0, 0, 0, 0]
        let mutable i = 0
        while i < values.length() { mut_values.push(values[i]); i = i + 1 }
        mut_total = 64
    } else {
        let values = [2, 2, 2, 2, 2, 2, 3, 3, 3, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 0, 0, 0, 0, 0]
        let mutable i = 0
        while i < values.length() { mut_values.push(values[i]); i = i + 1 }
        mut_total = 32
    }
    let built = zstdalg_table_build(mut_values, mut_total)
    let mutable mut_entries: [ZigZstdFse] = []
    when built is {
        Result.ok(value: entries) => { mut_entries = entries }
        Result.error(problem: e) => { let ignored = e.code }
    }
    return ZigZstdSeqTable(entries: mut_entries, accuracy_log: zstdalg_log2_int(mut_total), is_rle: false)
}

function zstdalg_seq_table_read(kind: string, mode: integer, data: Bytes, pos: integer, block_end: integer, prev: ZigZstdSeqTable, undefined_tables: boolean) -> Result<(ZigZstdSeqTable, integer), Error> {
    let mutable mut_max_acc = 9
    let mutable mut_expected = 36
    if kind == "match" then {
        mut_expected = 53
    } else if kind == "offset" then {
        mut_max_acc = 8
        mut_expected = 32
    }
    if mode == 0 then {
        return Result.ok(value: (zstdalg_seq_table_default(kind), pos))
    }
    if mode == 1 then {
        if pos >= block_end then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
        }
        let sym = zstdalg_byte(data, pos)
        let mutable mut_entries: [ZigZstdFse] = []
        mut_entries.push(ZigZstdFse(symbol: sym, baseline: 0, bits: 0))
        let tbl = ZigZstdSeqTable(entries: mut_entries, accuracy_log: 0, is_rle: true)
        return Result.ok(value: (tbl, pos + 1))
    }
    if mode == 2 then {
        let bounded = bytes.slice(data, pos, block_end)
        let td_res = zstdalg_table_decode(bounded, 0, mut_max_acc, mut_expected)
        when td_res is {
            Result.ok(value: p) => {
                let (entries, consumed) = p
                if consumed <= 0 or pos + consumed > block_end or entries.length() < 2 then {
                    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFseTable"))
                }
                let acc = zstdalg_log2_int(entries.length())
                let tbl = ZigZstdSeqTable(entries: entries, accuracy_log: acc, is_rle: false)
                return Result.ok(value: (tbl, pos + consumed))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if mode == 3 then {
        if undefined_tables then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "RepeatModeFirst"))
        }
        return Result.ok(value: (prev, pos))
    }
    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFseTable"))
}

function zstdalg_seq_table_get_code(tbl: ZigZstdSeqTable, state: integer) -> integer {
    if tbl.is_rle then {
        if tbl.entries.length() > 0 then { return tbl.entries[0].symbol }
        return 0
    }
    if state < 0 or state >= tbl.entries.length() then { return -1 }
    return tbl.entries[state].symbol
}

function zstdalg_seq_table_update(tbl: ZigZstdSeqTable, state: integer, rbr_in: ZigZstdReverseBitReader) -> Result<(integer, ZigZstdReverseBitReader), Error> {
    if tbl.is_rle then { return Result.ok(value: (0, rbr_in)) }
    if state < 0 or state >= tbl.entries.length() then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFseBits"))
    }
    let entry = tbl.entries[state]
    let rr = zstdalg_reverse_read_bits(entry.bits, rbr_in)
    when rr is {
        Result.ok(value: p) => {
            let (bits_val, nr) = p
            let next_state = entry.baseline + bits_val
            if next_state < 0 or next_state >= tbl.entries.length() then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFseBits"))
            }
            return Result.ok(value: (next_state, nr))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFseBits"))
}

function zstdalg_use_repeat_offset(mutable rep: [integer], index: integer) -> integer {
    if index == 1 then {
        let t = rep[0]
        rep[0] = rep[1]
        rep[1] = t
    } else if index == 2 then {
        let t0 = rep[0]
        rep[0] = rep[2]
        rep[2] = t0
        let t1 = rep[1]
        rep[1] = rep[2]
        rep[2] = t1
    }
    return rep[0]
}

function zstdalg_decode_compressed_block(block: Bytes, frame: ZigZstdFrame, state_in: ZigZstdBlockState, history: Bytes) -> Result<(ZigZstdBlockState, Bytes), Error> {
    let base_len = bytes.length(history)
    let mutable mut_rep: [integer] = []
    let mutable mut_r = 0
    while mut_r < state_in.repeat_offsets.length() {
        mut_rep.push(state_in.repeat_offsets[mut_r])
        mut_r = mut_r + 1
    }
    let lit_res = zstdalg_decode_literals_section(block, 0, state_in.huffman_tree)
    let mutable mut_lit_hdr = ZigZstdLiteralsHeader(block_type: 0, size_format: 0, regenerated_size: 0, compressed_size: Option.none, consumed: 0)
    let mutable mut_literals = bytes.new()
    let mutable mut_tree = state_in.huffman_tree
    let mutable mut_pos = 0
    when lit_res is {
        Result.ok(value: p) => {
            let (h, l, t, c) = p
            mut_lit_hdr = h
            mut_literals = l
            mut_tree = t
            mut_pos = c
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if mut_pos > bytes.length(block) then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsSection"))
    }
    let sh_res = zstdalg_sequences_header_decode(block, mut_pos)
    let mutable mut_sh = ZigZstdSequencesHeader(sequence_count: 0, match_lengths: 0, offsets: 0, literal_lengths: 0, consumed: 0)
    when sh_res is {
        Result.ok(value: h) => { mut_sh = h; mut_pos = mut_pos + h.consumed }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable mut_lit_tbl = state_in.literal_table
    let mutable mut_off_tbl = state_in.offset_table
    let mutable mut_match_tbl = state_in.match_table
    let mutable mut_undefined = state_in.fse_tables_undefined
    if mut_sh.sequence_count > 0 then {
        let lt = zstdalg_seq_table_read("literal", mut_sh.literal_lengths, block, mut_pos, bytes.length(block), mut_lit_tbl, mut_undefined)
        when lt is {
            Result.ok(value: p) => { let (t, np) = p; mut_lit_tbl = t; mut_pos = np }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let ot = zstdalg_seq_table_read("offset", mut_sh.offsets, block, mut_pos, bytes.length(block), mut_off_tbl, mut_undefined)
        when ot is {
            Result.ok(value: p) => { let (t, np) = p; mut_off_tbl = t; mut_pos = np }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let mt = zstdalg_seq_table_read("match", mut_sh.match_lengths, block, mut_pos, bytes.length(block), mut_match_tbl, mut_undefined)
        when mt is {
            Result.ok(value: p) => { let (t, np) = p; mut_match_tbl = t; mut_pos = np }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        mut_undefined = false
    }
    if mut_pos > bytes.length(block) then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedCompressedBlock"))
    }
    let seq_slice = bytes.slice(block, mut_pos, bytes.length(block))
    let bs_init = zstdalg_reverse_bit_reader_init(seq_slice)
    let mutable mut_rbr = ZigZstdReverseBitReader(data: seq_slice, byte_index: -1, bit_pos: 0)
    when bs_init is {
        Result.ok(value: r) => { mut_rbr = r }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable mut_out = bytes.new()
    let mutable hcopy = 0
    while hcopy < base_len {
        when bytes.get(history, hcopy) is {
            Option.some(value: hb) => { bytes.append(mut_out, hb) }
            Option.none => { let ignored = hcopy }
        }
        hcopy = hcopy + 1
    }
    let mutable mut_lit_written = 0
    if mut_sh.sequence_count > 0 then {
        let mutable mut_lit_state = 0
        let mutable mut_off_state = 0
        let mutable mut_match_state = 0
        let ls_res = zstdalg_reverse_read_bits(mut_lit_tbl.accuracy_log, mut_rbr)
        when ls_res is {
            Result.ok(value: p) => { let (v, nr) = p; mut_lit_state = v; mut_rbr = nr }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let os_res = zstdalg_reverse_read_bits(mut_off_tbl.accuracy_log, mut_rbr)
        when os_res is {
            Result.ok(value: p) => { let (v, nr) = p; mut_off_state = v; mut_rbr = nr }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let ms_res = zstdalg_reverse_read_bits(mut_match_tbl.accuracy_log, mut_rbr)
        when ms_res is {
            Result.ok(value: p) => { let (v, nr) = p; mut_match_state = v; mut_rbr = nr }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let mutable mut_seq_index = 0
        while mut_seq_index < mut_sh.sequence_count {
            let offset_code = zstdalg_seq_table_get_code(mut_off_tbl, mut_off_state)
            if offset_code < 0 or offset_code > 31 then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "InvalidBitStream"))
            }
            let ob_res = zstdalg_reverse_read_bits(offset_code, mut_rbr)
            let mutable mut_offset_extra = 0
            when ob_res is {
                Result.ok(value: p) => { let (v, nr) = p; mut_offset_extra = v; mut_rbr = nr }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let offset_value = (1 << offset_code) + mut_offset_extra

            let match_code = zstdalg_seq_table_get_code(mut_match_tbl, mut_match_state)
            if match_code < 0 or match_code >= 53 then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "InvalidBitStream"))
            }
            let match_info = zstdalg_match_info(match_code)
            let (match_base, match_extra_bits) = match_info
            let mb_res = zstdalg_reverse_read_bits(match_extra_bits, mut_rbr)
            let mutable mut_match_extra = 0
            when mb_res is {
                Result.ok(value: p) => { let (v, nr) = p; mut_match_extra = v; mut_rbr = nr }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let match_length = match_base + mut_match_extra

            let literal_code = zstdalg_seq_table_get_code(mut_lit_tbl, mut_lit_state)
            if literal_code < 0 or literal_code >= 36 then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "InvalidBitStream"))
            }
            let lit_info = zstdalg_literal_info(literal_code)
            let (lit_base, lit_extra_bits) = lit_info
            let lb_res = zstdalg_reverse_read_bits(lit_extra_bits, mut_rbr)
            let mutable mut_lit_extra = 0
            when lb_res is {
                Result.ok(value: p) => { let (v, nr) = p; mut_lit_extra = v; mut_rbr = nr }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let literal_length = lit_base + mut_lit_extra

            let mutable mut_offset = 0
            if offset_value > 3 then {
                mut_offset = offset_value - 3
                mut_rep[2] = mut_rep[1]
                mut_rep[1] = mut_rep[0]
                mut_rep[0] = mut_offset
            } else if literal_length == 0 then {
                if offset_value == 3 then {
                    mut_offset = mut_rep[0] - 1
                    if mut_offset <= 0 then {
                        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "InvalidBitStream"))
                    }
                    mut_rep[2] = mut_rep[1]
                    mut_rep[1] = mut_rep[0]
                    mut_rep[0] = mut_offset
                } else {
                    mut_offset = zstdalg_use_repeat_offset(mut_rep, offset_value)
                }
            } else {
                mut_offset = zstdalg_use_repeat_offset(mut_rep, offset_value - 1)
            }
            if mut_offset == 0 then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "InvalidBitStream"))
            }
            let sequence_length = literal_length + match_length
            let block_out_before = bytes.length(mut_out) - base_len
            if block_out_before + sequence_length > frame.block_size_max then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedSequence"))
            }
            if mut_lit_written + literal_length > mut_lit_hdr.regenerated_size then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsLength"))
            }
            let mutable li = 0
            while li < literal_length {
                when bytes.get(mut_literals, mut_lit_written + li) is {
                    Option.some(value: b) => { bytes.append(mut_out, b) }
                    Option.none => {
                        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsLength"))
                    }
                }
                li = li + 1
            }
            mut_lit_written = mut_lit_written + literal_length
            if mut_offset > bytes.length(mut_out) then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedSequence"))
            }
            let copy_start = bytes.length(mut_out) - mut_offset
            let mutable mi = 0
            while mi < match_length {
                let src_idx = copy_start + mi
                when bytes.get(mut_out, src_idx) is {
                    Option.some(value: b) => { bytes.append(mut_out, b) }
                    Option.none => {
                        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedSequence"))
                    }
                }
                mi = mi + 1
            }
            if mut_seq_index + 1 < mut_sh.sequence_count then {
                let ul = zstdalg_seq_table_update(mut_lit_tbl, mut_lit_state, mut_rbr)
                when ul is {
                    Result.ok(value: p) => { let (s, nr) = p; mut_lit_state = s; mut_rbr = nr }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                let um = zstdalg_seq_table_update(mut_match_tbl, mut_match_state, mut_rbr)
                when um is {
                    Result.ok(value: p) => { let (s, nr) = p; mut_match_state = s; mut_rbr = nr }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                let uo = zstdalg_seq_table_update(mut_off_tbl, mut_off_state, mut_rbr)
                when uo is {
                    Result.ok(value: p) => { let (s, nr) = p; mut_off_state = s; mut_rbr = nr }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            mut_seq_index = mut_seq_index + 1
        }
    }
    if bytes.length(mut_out) - base_len > frame.block_size_max then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "BlockOversize"))
    }
    if mut_lit_written < mut_lit_hdr.regenerated_size then {
        let remaining_len = mut_lit_hdr.regenerated_size - mut_lit_written
        let mutable ri = 0
        while ri < remaining_len {
            when bytes.get(mut_literals, mut_lit_written + ri) is {
                Option.some(value: b) => { bytes.append(mut_out, b) }
                Option.none => {
                    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedLiteralsLength"))
                }
            }
            ri = ri + 1
        }
        mut_lit_written = mut_lit_hdr.regenerated_size
        if bytes.length(mut_out) - base_len > frame.block_size_max then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "BlockOversize"))
        }
    }
    if not zstdalg_reverse_is_empty(mut_rbr) then {
        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedCompressedBlock"))
    }
    let block_only = bytes.slice(mut_out, base_len, bytes.length(mut_out))
    let new_state = ZigZstdBlockState(huffman_tree: mut_tree, literal_table: mut_lit_tbl, offset_table: mut_off_tbl, match_table: mut_match_tbl, fse_tables_undefined: mut_undefined, repeat_offsets: mut_rep)
    return Result.ok(value: (new_state, block_only))
}

function zstdalg_rotl64(value: integer, count: integer) -> integer {
    if count == 0 then { return value }
    return math.wrapping_shl(value, count) | hash.shift_right_logical(value, 64 - count)
}

function zstdalg_xxh64_round(acc: integer, input: integer) -> integer {
    let p1 = -7046029288634856825
    let p2 = -4417276706812531889
    let v0 = math.wrapping_add(acc, math.wrapping_mul(input, p2))
    let v1 = zstdalg_rotl64(v0, 31)
    return math.wrapping_mul(v1, p1)
}

function zstdalg_xxh64_merge(acc: integer, val: integer) -> integer {
    let p1 = -7046029288634856825
    let p4 = -8796714831421723037
    let h0 = acc ^ zstdalg_xxh64_round(0, val)
    let h1 = math.wrapping_mul(h0, p1)
    return math.wrapping_add(h1, p4)
}

function zstdalg_read64_le(data: Bytes, offset: integer) -> integer {
    let mutable mut_v = 0
    let mutable i = 0
    while i < 8 {
        mut_v = mut_v | (zstdalg_byte(data, offset + i) << (8 * i))
        i = i + 1
    }
    return mut_v
}
function zstdalg_read32_le(data: Bytes, offset: integer) -> integer {
    return zstdalg_byte(data, offset) | (zstdalg_byte(data, offset + 1) << 8) | (zstdalg_byte(data, offset + 2) << 16) | (zstdalg_byte(data, offset + 3) << 24)
}

function zstdalg_xxhash64(data: Bytes, seed: integer) -> integer {
    let p1 = -7046029288634856825
    let p2 = -4417276706812531889
    let p3 = 1609587929392839161
    let p4 = -8796714831421723037
    let p5 = 2870177450012600261
    let len = bytes.length(data)
    let mutable mut_pos = 0
    let mutable mut_h = 0
    if len >= 32 then {
        let mutable mut_v1 = math.wrapping_add(math.wrapping_add(seed, p1), p2)
        let mutable mut_v2 = math.wrapping_add(seed, p2)
        let mutable mut_v3 = seed
        let mutable mut_v4 = math.wrapping_sub(seed, p1)
        while mut_pos + 32 <= len {
            mut_v1 = zstdalg_xxh64_round(mut_v1, zstdalg_read64_le(data, mut_pos))
            mut_v2 = zstdalg_xxh64_round(mut_v2, zstdalg_read64_le(data, mut_pos + 8))
            mut_v3 = zstdalg_xxh64_round(mut_v3, zstdalg_read64_le(data, mut_pos + 16))
            mut_v4 = zstdalg_xxh64_round(mut_v4, zstdalg_read64_le(data, mut_pos + 24))
            mut_pos = mut_pos + 32
        }
        mut_h = math.wrapping_add(math.wrapping_add(zstdalg_rotl64(mut_v1, 1), zstdalg_rotl64(mut_v2, 7)), math.wrapping_add(zstdalg_rotl64(mut_v3, 12), zstdalg_rotl64(mut_v4, 18)))
        mut_h = zstdalg_xxh64_merge(mut_h, mut_v1)
        mut_h = zstdalg_xxh64_merge(mut_h, mut_v2)
        mut_h = zstdalg_xxh64_merge(mut_h, mut_v3)
        mut_h = zstdalg_xxh64_merge(mut_h, mut_v4)
    } else {
        mut_h = math.wrapping_add(seed, p5)
    }
    mut_h = math.wrapping_add(mut_h, len)
    while mut_pos + 8 <= len {
        let k1 = zstdalg_xxh64_round(0, zstdalg_read64_le(data, mut_pos))
        mut_h = mut_h ^ k1
        mut_h = math.wrapping_add(math.wrapping_mul(zstdalg_rotl64(mut_h, 27), p1), p4)
        mut_pos = mut_pos + 8
    }
    if mut_pos + 4 <= len then {
        mut_h = mut_h ^ math.wrapping_mul(zstdalg_read32_le(data, mut_pos), p1)
        mut_h = math.wrapping_add(math.wrapping_mul(zstdalg_rotl64(mut_h, 23), p2), p3)
        mut_pos = mut_pos + 4
    }
    while mut_pos < len {
        mut_h = mut_h ^ math.wrapping_mul(zstdalg_byte(data, mut_pos), p5)
        mut_h = math.wrapping_mul(zstdalg_rotl64(mut_h, 11), p1)
        mut_pos = mut_pos + 1
    }
    mut_h = mut_h ^ hash.shift_right_logical(mut_h, 33)
    mut_h = math.wrapping_mul(mut_h, p2)
    mut_h = mut_h ^ hash.shift_right_logical(mut_h, 29)
    mut_h = math.wrapping_mul(mut_h, p3)
    mut_h = mut_h ^ hash.shift_right_logical(mut_h, 32)
    return mut_h
}

function zstdalg_decompress(data: Bytes, verify_checksum: boolean = false, window_size_max: integer = 8388608) -> Result<Bytes, Error> {
    let mutable mut_out = bytes.new()
    let mutable mut_pos = 0
    let total_len = bytes.length(data)
    if total_len == 0 then { return Result.ok(value: mut_out) }
    while mut_pos < total_len {
        if mut_pos + 4 > total_len then {
            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "BadMagic"))
        }
        let magic = zstdalg_u32_le(data, mut_pos)
        mut_pos = mut_pos + 4
        let kind_opt = zstdalg_magic_kind(magic)
        let mutable mut_kind = ""
        when kind_opt is {
            Option.some(value: k) => { mut_kind = k }
            Option.none => { return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "BadMagic")) }
        }
        if mut_kind == "skippable" then {
            if mut_pos + 4 > total_len then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
            }
            let skip_len = zstdalg_u32_le(data, mut_pos)
            mut_pos = mut_pos + 4
            if skip_len < 0 or mut_pos + skip_len > total_len then {
                return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
            }
            mut_pos = mut_pos + skip_len
        } else {
            let hdr_res = zstdalg_header_decode(data, mut_pos)
            let mutable mut_hdr = ZigZstdHeader(descriptor: ZigZstdHeaderDescriptor(dictionary_id_flag: 0, content_checksum_flag: false, single_segment_flag: false, content_size_flag: 0), window_descriptor: Option.none, dictionary_id: Option.none, content_size: Option.none, consumed: 0)
            when hdr_res is {
                Result.ok(value: h) => { mut_hdr = h }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            mut_pos = mut_pos + mut_hdr.consumed
            let frame_res = zstdalg_frame_init(mut_hdr, window_size_max, verify_checksum)
            let mutable mut_frame = ZigZstdFrame(window_size: 0, has_checksum: false, verify_checksum: false, block_size_max: 0, content_size: Option.none)
            when frame_res is {
                Result.ok(value: f) => { mut_frame = f }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let frame_out_start = bytes.length(mut_out)
            let mutable mut_block_state = zstdalg_block_state_init()
            let mutable mut_frame_written = 0
            let mutable mut_block_last = false
            let mutable mut_block_guard = 0
            while not mut_block_last {
                mut_block_guard = mut_block_guard + 1
                if mut_block_guard > 1000000 then {
                    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFrame"))
                }
                if mut_pos + 3 > total_len then {
                    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
                }
                let bh = zstdalg_byte(data, mut_pos) | (zstdalg_byte(data, mut_pos + 1) << 8) | (zstdalg_byte(data, mut_pos + 2) << 16)
                mut_pos = mut_pos + 3
                mut_block_last = (bh & 1) != 0
                let btype = (bh >> 1) & 3
                let bsize = bh >> 3
                if bsize > mut_frame.block_size_max then {
                    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "BlockOversize"))
                }
                if btype == 0 then {
                    if mut_pos + bsize > total_len then {
                        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
                    }
                    let mutable bi = 0
                    while bi < bsize {
                        bytes.append(mut_out, zstdalg_byte(data, mut_pos + bi))
                        bi = bi + 1
                    }
                    mut_pos = mut_pos + bsize
                    mut_frame_written = mut_frame_written + bsize
                } else if btype == 1 then {
                    if mut_pos >= total_len then {
                        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
                    }
                    let rb = zstdalg_byte(data, mut_pos)
                    mut_pos = mut_pos + 1
                    let mutable ri = 0
                    while ri < bsize {
                        bytes.append(mut_out, rb)
                        ri = ri + 1
                    }
                    mut_frame_written = mut_frame_written + bsize
                } else if btype == 2 then {
                    if mut_pos + bsize > total_len then {
                        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
                    }
                    let block = bytes.slice(data, mut_pos, mut_pos + bsize)
                    mut_pos = mut_pos + bsize
                    let history = bytes.slice(mut_out, frame_out_start, bytes.length(mut_out))
                    let cb_res = zstdalg_decode_compressed_block(block, mut_frame, mut_block_state, history)
                    when cb_res is {
                        Result.ok(value: p) => {
                            let (ns, block_out) = p
                            mut_block_state = ns
                            let mutable ci = 0
                            while ci < bytes.length(block_out) {
                                when bytes.get(block_out, ci) is {
                                    Option.some(value: b2) => { bytes.append(mut_out, b2) }
                                    Option.none => { let ignored = ci }
                                }
                                ci = ci + 1
                            }
                            mut_frame_written = mut_frame_written + bytes.length(block_out)
                        }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                } else {
                    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "ReservedBlock"))
                }
                when mut_frame.content_size is {
                    Option.some(value: cs) => {
                        if mut_frame_written > cs then {
                            return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFrame"))
                        }
                    }
                    Option.none => { }
                }
            }
            if mut_frame.has_checksum then {
                if mut_pos + 4 > total_len then {
                    return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "EndOfStream"))
                }
                let expected = zstdalg_u32_le(data, mut_pos)
                mut_pos = mut_pos + 4
                if mut_frame.verify_checksum then {
                    let frame_slice = bytes.slice(mut_out, frame_out_start, bytes.length(mut_out))
                    let full_hash = zstdalg_xxhash64(frame_slice, 0)
                    let actual = full_hash & 4294967295
                    if actual != expected then {
                        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "ChecksumFailure"))
                    }
                }
            }
            when mut_frame.content_size is {
                Option.some(value: cs) => {
                    if mut_frame_written != cs then {
                        return Result.error(problem: zstdalg_invalid(ErrorKind.invalid_data, "MalformedFrame"))
                    }
                }
                Option.none => { }
            }
        }
    }
    return Result.ok(value: mut_out)
}
