// BZip2 stream container and decompression helpers (compress/bzip2
// compatibility): validates the "BZh" stream header and block size digit and
// decodes complete bzip2 streams using Huffman coding, move-to-front,
// run-length coding, inverse Burrows-Wheeler transform and CRC checks.

module bzip2

import bytes
import errors

constant BZIP2_BLOCK_MAGIC = 0x314159265359
constant BZIP2_FINAL_MAGIC = 0x177245385090

record Bzip2StructuralError {
    message: string,
}

record Bzip2Reader {
    data: Bytes,
    position: integer,
    block_size: integer,
    header: boolean,
}

record Bzip2BitReader {
    data: Bytes,
    length: integer,
    pos: integer,
    buf: integer,
    bits: integer,
    ok: boolean,
    error_message: string,
}

record Bzip2HuffmanNode {
    left: integer,
    right: integer,
    left_value: integer,
    right_value: integer,
}

record Bzip2HuffmanTree {
    nodes: [Bzip2HuffmanNode],
}

record Bzip2Code {
    code: integer,
    code_len: integer,
    value: integer,
}

record Bzip2NodeResult {
    ok: boolean,
    index: integer,
    message: string,
}

record Bzip2Block {
    data: Bytes,
    crc: integer,
}

function bzip2_structural_error_message(e: Bzip2StructuralError) -> string {
    return e.message
}

function bzip2_u8(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset >= bytes.length(data) then { return 0 }
    return _runtime_bytes_get(data, offset) & 255
}

function bzip2_check_header(data: Bytes) -> Result<integer, Error> {
    if bytes.length(data) < 4 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: input too short"))
    }
    if bzip2_u8(data, 0) != 66 or bzip2_u8(data, 1) != 90 or bzip2_u8(data, 2) != 104 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: bad magic"))
    }
    let level = bzip2_u8(data, 3) - 48
    if level < 1 or level > 9 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: bad block size"))
    }
    return Result.ok(value: level)
}

function bzip2_new_reader(data: Bytes) -> Result<Bzip2Reader, Error> {
    let header = bzip2_check_header(data)
    when header is {
        Result.ok(value: level) => {
            return Result.ok(value: Bzip2Reader(data: data, position: 4, block_size: level, header: true))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: bad header"))
}

// ---------------------------------------------------------------- bit reader
// bzip2 reads bits most-significant-first within each byte.

function bzip2_br_new(data: Bytes) -> Bzip2BitReader {
    return Bzip2BitReader(data: data, length: bytes.length(data), pos: 0, buf: 0, bits: 0, ok: true, error_message: "")
}

function bzip2_br_fail(mutable reader: Bzip2BitReader, message: string) {
    reader.ok = false
    reader.error_message = message
}

function bzip2_br_read_bits(mutable reader: Bzip2BitReader, count: integer) -> integer {
    if not reader.ok then { return 0 }
    if count <= 0 then { return 0 }
    if count > 56 then {
        bzip2_br_fail(reader, "bzip2: invalid bit count")
        return 0
    }
    while reader.bits < count {
        if reader.pos >= reader.length then {
            bzip2_br_fail(reader, "bzip2: unexpected end of compressed data")
            return 0
        }
        let b = _runtime_bytes_get(reader.data, reader.pos) & 255
        reader.pos += 1
        reader.buf = (reader.buf << 8) | b
        reader.bits += 8
    }
    let shift = reader.bits - count
    let mask = (1 << count) - 1
    let result = (reader.buf >> shift) & mask
    reader.bits = shift
    if shift == 0 then {
        reader.buf = 0
    } else {
        reader.buf = reader.buf & ((1 << shift) - 1)
    }
    return result
}

function bzip2_br_align(mutable reader: Bzip2BitReader) {
    reader.buf = 0
    reader.bits = 0
}

function bzip2_error_from_reader(reader: Bzip2BitReader) -> Error {
    let mutable message = reader.error_message
    if message.length() == 0 then { message = "bzip2: invalid data" }
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

// ------------------------------------------------------------ move-to-front

function bzip2_mtf_decode(mutable list: [integer], index: integer) -> integer {
    let value = list[index]
    let mutable i = index
    while i > 0 {
        list[i] = list[i - 1]
        i -= 1
    }
    list[0] = value
    return value
}

// --------------------------------------------------------------- Huffman

function bzip2_build_node(mutable tree: Bzip2HuffmanTree, codes: [Bzip2Code], lo: integer, hi: integer, level: integer) -> Bzip2NodeResult {
    if level >= 32 then {
        return Bzip2NodeResult(ok: false, index: -1, message: "bzip2: equal symbols in Huffman tree")
    }
    let test = 1 << (31 - level)
    let mutable split = hi
    let mutable i = lo
    while i < hi {
        if (codes[i].code & test) != 0 then {
            split = i
            break
        }
        i += 1
    }
    if split == lo or split == hi then {
        if hi - lo < 2 then {
            return Bzip2NodeResult(ok: false, index: -1, message: "bzip2: empty Huffman tree")
        }
        if level == 31 then {
            return Bzip2NodeResult(ok: false, index: -1, message: "bzip2: equal symbols in Huffman tree")
        }
        return bzip2_build_node(tree, codes, lo, hi, level + 1)
    }
    tree.nodes.push(Bzip2HuffmanNode(left: -1, right: -1, left_value: 0, right_value: 0))
    let node_index = tree.nodes.length() - 1
    if split - lo == 1 then {
        tree.nodes[node_index].left = -1
        tree.nodes[node_index].left_value = codes[lo].value
    } else {
        let left_result = bzip2_build_node(tree, codes, lo, split, level + 1)
        if not left_result.ok then { return left_result }
        tree.nodes[node_index].left = left_result.index
    }
    if hi - split == 1 then {
        tree.nodes[node_index].right = -1
        tree.nodes[node_index].right_value = codes[split].value
    } else {
        let right_result = bzip2_build_node(tree, codes, split, hi, level + 1)
        if not right_result.ok then { return right_result }
        tree.nodes[node_index].right = right_result.index
    }
    return Bzip2NodeResult(ok: true, index: node_index, message: "")
}

function bzip2_build_huffman(lengths: [integer]) -> Result<Bzip2HuffmanTree, Error> {
    let n = lengths.length()
    if n < 2 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: empty Huffman tree"))
    }
    // Stable sort by (code length ascending, symbol ascending).
    let mutable sorted_lengths: [integer] = []
    let mutable sorted_values: [integer] = []
    let mutable len = 1
    while len <= 20 {
        let mutable v = 0
        while v < n {
            if lengths[v] == len then {
                sorted_lengths.push(len)
                sorted_values.push(v)
            }
            v += 1
        }
        len += 1
    }
    if sorted_lengths.length() != n then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: Huffman length out of range"))
    }
    let mutable codes: [Bzip2Code] = []
    let mutable k = 0
    while k < n {
        codes.push(Bzip2Code(code: 0, code_len: 0, value: 0))
        k += 1
    }
    // Assign canonical codes from the longest code length down, packed into
    // the top bits of a 32-bit word (matching bzip2's canonical tree).
    let mutable code = 0
    let mutable current_length = 32
    let mutable i = n - 1
    while i >= 0 {
        let l = sorted_lengths[i]
        if current_length > l then { current_length = l }
        codes[i] = Bzip2Code(code: code, code_len: current_length, value: sorted_values[i])
        code += 1 << (32 - current_length)
        i -= 1
    }
    // Sort codes by numeric code value.
    let mutable a = 1
    while a < n {
        let key = codes[a]
        let mutable b = a - 1
        while b >= 0 and codes[b].code > key.code {
            codes[b + 1] = codes[b]
            b -= 1
        }
        codes[b + 1] = key
        a += 1
    }
    let mutable tree = Bzip2HuffmanTree(nodes: [])
    let built = bzip2_build_node(tree, codes, 0, n, 0)
    if not built.ok then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: built.message))
    }
    return Result.ok(value: tree)
}

function bzip2_decode_symbol(mutable reader: Bzip2BitReader, tree: Bzip2HuffmanTree) -> integer {
    let mutable node_index = 0
    let count = tree.nodes.length()
    while true {
        if node_index < 0 or node_index >= count then {
            bzip2_br_fail(reader, "bzip2: invalid Huffman tree")
            return -1
        }
        let bit = bzip2_br_read_bits(reader, 1)
        if not reader.ok then { return -1 }
        let node = tree.nodes[node_index]
        let mutable next = node.right
        let mutable leaf_value = node.right_value
        if bit == 1 then {
            next = node.left
            leaf_value = node.left_value
        }
        if next < 0 then { return leaf_value }
        node_index = next
    }
    return -1
}

// ------------------------------------------------------------------- CRC32
// bzip2 uses CRC-32 with polynomial 0x04c11db7 over the uncompressed data.

function bzip2_crc_update(crc: integer, data: Bytes, start: integer, end: integer) -> integer {
    let mutable c = (crc ^ 0xffffffff) & 0xffffffff
    let mutable i = start
    while i < end {
        let b = _runtime_bytes_get(data, i) & 255
        c = (c ^ (b << 24)) & 0xffffffff
        let mutable bit = 0
        while bit < 8 {
            if (c & 0x80000000) != 0 then {
                c = ((c << 1) ^ 0x04c11db7) & 0xffffffff
            } else {
                c = (c << 1) & 0xffffffff
            }
            bit += 1
        }
        i += 1
    }
    return (c ^ 0xffffffff) & 0xffffffff
}

// ------------------------------------------------------------- block decode

function bzip2_decode_block(mutable reader: Bzip2BitReader, block_size: integer) -> Result<Bzip2Block, Error> {
    let want_crc = bzip2_br_read_bits(reader, 32)
    if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
    let randomized = bzip2_br_read_bits(reader, 1)
    if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
    if randomized != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: deprecated randomized files"))
    }
    let orig_ptr = bzip2_br_read_bits(reader, 24)
    if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }

    // Two-level 16x16 bitmap of byte values present in the block.
    let mutable present: [integer] = []
    let mutable z = 0
    while z < 256 {
        present.push(0)
        z += 1
    }
    let in_use16 = bzip2_br_read_bits(reader, 16)
    if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
    let mutable num_symbols = 0
    let mutable range = 0
    while range < 16 {
        if (in_use16 & (1 << (15 - range))) != 0 then {
            let bits = bzip2_br_read_bits(reader, 16)
            if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
            let mutable sym = 0
            while sym < 16 {
                if (bits & (1 << (15 - sym))) != 0 then {
                    present[16 * range + sym] = 1
                    num_symbols += 1
                }
                sym += 1
            }
        }
        range += 1
    }
    if num_symbols == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: no symbols in input"))
    }
    let mutable seq_to_unseq: [integer] = []
    z = 0
    while z < 256 {
        if present[z] != 0 then { seq_to_unseq.push(z) }
        z += 1
    }

    let n_groups = bzip2_br_read_bits(reader, 3)
    if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
    if n_groups < 2 or n_groups > 6 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: invalid number of Huffman trees"))
    }
    let n_selectors = bzip2_br_read_bits(reader, 15)
    if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
    if n_selectors == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: no tree selectors given"))
    }
    let mutable mtf_groups: [integer] = []
    let mutable g = 0
    while g < n_groups {
        mtf_groups.push(g)
        g += 1
    }
    let mutable selectors: [integer] = []
    let mutable sel = 0
    while sel < n_selectors {
        let mutable count = 0
        let mutable running = true
        while running {
            let bit = bzip2_br_read_bits(reader, 1)
            if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
            if bit == 0 then {
                running = false
            } else {
                count += 1
                if count >= n_groups then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: tree index too large"))
                }
            }
        }
        selectors.push(bzip2_mtf_decode(mtf_groups, count))
        sel += 1
    }

    let alpha_size = num_symbols + 2
    let mutable trees: [Bzip2HuffmanTree] = []
    g = 0
    while g < n_groups {
        let mutable lengths: [integer] = []
        let mutable current = bzip2_br_read_bits(reader, 5)
        if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
        let mutable j = 0
        while j < alpha_size {
            let mutable adjusting = true
            while adjusting {
                if current < 1 or current > 20 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: Huffman length out of range"))
                }
                let bit = bzip2_br_read_bits(reader, 1)
                if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
                if bit == 0 then {
                    adjusting = false
                } else {
                    let direction = bzip2_br_read_bits(reader, 1)
                    if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
                    if direction == 1 then { current -= 1 } else { current += 1 }
                }
            }
            lengths.push(current)
            j += 1
        }
        let built = bzip2_build_huffman(lengths)
        when built is {
            Result.ok(value: tree) => { trees.push(tree) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        g += 1
    }
    if selectors[0] >= n_groups then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: tree selector out of range"))
    }

    let mutable mtf = seq_to_unseq
    let mutable counts: [integer] = []
    z = 0
    while z < 256 {
        counts.push(0)
        z += 1
    }
    let mutable tt: [integer] = []
    let mutable selector_index = 1
    let mutable current_tree = trees[selectors[0]]
    let mutable decoded = 0
    let mutable repeat = 0
    let mutable repeat_power = 0
    let mutable done = false
    while not done {
        if decoded == 50 then {
            if selector_index >= n_selectors then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: insufficient selector indices for number of symbols"))
            }
            if selectors[selector_index] >= n_groups then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: tree selector out of range"))
            }
            current_tree = trees[selectors[selector_index]]
            selector_index += 1
            decoded = 0
        }
        let v = bzip2_decode_symbol(reader, current_tree)
        if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
        decoded += 1
        if v < 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: invalid Huffman symbol"))
        }
        if v < 2 then {
            if repeat == 0 then { repeat_power = 1 }
            repeat += repeat_power << v
            repeat_power = repeat_power << 1
            if repeat > 2 * 1024 * 1024 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: repeat count too large"))
            }
        } else {
            if repeat > 0 then {
                if repeat > block_size - tt.length() then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: repeats past end of block"))
                }
                let b = mtf[0]
                let mutable q = 0
                while q < repeat {
                    tt.push(b)
                    q += 1
                }
                counts[b] += repeat
                repeat = 0
            }
            if v == alpha_size - 1 then {
                done = true
            } else {
                let index = v - 1
                if index < 1 or index >= mtf.length() then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: invalid MTF index"))
                }
                let b = bzip2_mtf_decode(mtf, index)
                if tt.length() >= block_size then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: data exceeds block size"))
                }
                tt.push(b)
                counts[b] += 1
            }
        }
    }

    let n = tt.length()
    if orig_ptr >= n then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: origPtr out of bounds"))
    }

    // Inverse Burrows-Wheeler transform using the single-array method.
    let mutable c: [integer] = []
    z = 0
    while z < 256 {
        c.push(0)
        z += 1
    }
    let mutable sum = 0
    z = 0
    while z < 256 {
        let cnt = counts[z]
        c[z] = sum
        sum += cnt
        z += 1
    }
    let mutable i = 0
    while i < n {
        let b = tt[i] & 255
        let pos = c[b]
        tt[pos] = tt[pos] | (i << 8)
        c[b] = pos + 1
        i += 1
    }

    // Traverse the BWT chain and undo the outer run-length encoding (RLE1):
    // four equal bytes followed by a count byte expand to 4+count copies.
    let block_data = bytes.new()
    let mutable start = tt[orig_ptr] >> 8
    let mutable last_byte = -1
    let mutable byte_repeats = 0
    let mutable repeats = 0
    let mutable p = 0
    while p < n {
        let packed = tt[start]
        let b = packed & 255
        start = packed >> 8
        if repeats > 0 then {
            let mutable q = 0
            while q < repeats {
                bytes.append(block_data, last_byte)
                q += 1
            }
            repeats = 0
            last_byte = -1
        }
        if byte_repeats == 3 then {
            repeats = b
            byte_repeats = 0
        } else {
            if last_byte == b then { byte_repeats += 1 } else { byte_repeats = 0 }
            last_byte = b
            bytes.append(block_data, b)
        }
        p += 1
    }
    if repeats > 0 then {
        let mutable q = 0
        while q < repeats {
            bytes.append(block_data, last_byte)
            q += 1
        }
    }

    let computed_crc = bzip2_crc_update(0, block_data, 0, bytes.length(block_data))
    if computed_crc != want_crc then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: block checksum mismatch"))
    }
    return Result.ok(value: Bzip2Block(data: block_data, crc: want_crc))
}

// -------------------------------------------------------------- public API

function bzip2_decompress(data: Bytes) -> Result<Bytes, Error> {
    let mutable reader = bzip2_br_new(data)
    let mutable out = bytes.new()
    let mutable all_done = false
    while not all_done {
        let b0 = bzip2_br_read_bits(reader, 8)
        let b1 = bzip2_br_read_bits(reader, 8)
        let b2 = bzip2_br_read_bits(reader, 8)
        let b3 = bzip2_br_read_bits(reader, 8)
        if not reader.ok then {
            if out.length() > 0 or reader.pos < 4 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: input too short"))
            }
            return Result.error(problem: bzip2_error_from_reader(reader))
        }
        if b0 != 66 or b1 != 90 then {
            if out.length() > 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: bad magic value in continuation file"))
            }
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: bad magic"))
        }
        if b2 != 104 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: non-Huffman entropy encoding"))
        }
        let level = b3 - 48
        if level < 1 or level > 9 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: invalid compression level"))
        }
        let block_size = 100 * 1000 * level
        let mutable file_crc = 0
        let mutable stream_done = false
        while not stream_done {
            let magic = bzip2_br_read_bits(reader, 48)
            if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
            if magic == BZIP2_BLOCK_MAGIC then {
                let block_result = bzip2_decode_block(reader, block_size)
                when block_result is {
                    Result.ok(value: block) => {
                        bytes.append_bytes(out, block.data)
                        file_crc = ((((file_crc << 1) & 0xffffffff) | (file_crc >> 31)) ^ block.crc) & 0xffffffff
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            } else if magic == BZIP2_FINAL_MAGIC then {
                let want_crc = bzip2_br_read_bits(reader, 32)
                if not reader.ok then { return Result.error(problem: bzip2_error_from_reader(reader)) }
                if file_crc != want_crc then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: file checksum mismatch"))
                }
                bzip2_br_align(reader)
                stream_done = true
                if reader.pos >= reader.length then {
                    all_done = true
                }
            } else {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "bzip2: bad magic value found"))
            }
        }
    }
    return Result.ok(value: out)
}
