// X standard library: baseline JPEG decoder/encoder (module jpeg)
//
// Real baseline JPEG decoder and encoder: parses SOI/APPn/DQT/SOF0/DHT/SOS/
// EOI markers, Huffman-decodes baseline DCT blocks, dequantizes and applies
// the 8x8 inverse cosine transform with math.cos, handles 4:4:4, 4:2:2 and
// 4:2:0 chroma subsampling, upsampling and YCbCr->RGB conversion.  The encoder
// emits a baseline sequential JPEG from RGB input with 4:2:0 chroma
// subsampling, standard Annex K quantisation tables and Huffman tables.

module jpeg

import bytes
import errors
import image
import math

constant JPEG_DEFAULT_QUALITY = 75

record JPEGOptions {
    quality: integer,
}

record JPEGFormatError {
    message: string,
}

record JPEGUnsupportedError {
    message: string,
}

function jpeg_format_error_error(problem: JPEGFormatError) -> string {
    return "invalid JPEG format: " + problem.message
}

function jpeg_unsupported_error_error(problem: JPEGUnsupportedError) -> string {
    return "unsupported JPEG feature: " + problem.message
}

function jpeg_u8(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset >= bytes.length(data) then { return 0 }
    return _runtime_bytes_get(data, offset) & 255
}

function jpeg_u16(data: Bytes, offset: integer) -> integer {
    return (jpeg_u8(data, offset) << 8) | jpeg_u8(data, offset + 1)
}

function jpeg_zigzag() -> [integer] {
    return [0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5,
            12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28,
            35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51,
            58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63]
}

function jpeg_std_luma_quant() -> [integer] {
    return [16, 11, 10, 16, 24, 40, 51, 61, 12, 12, 14, 19, 26, 58, 60, 55,
            14, 13, 16, 24, 40, 57, 69, 56, 14, 17, 22, 29, 51, 87, 80, 62,
            18, 22, 37, 56, 68, 109, 103, 77, 24, 35, 55, 64, 81, 104, 113, 92,
            49, 64, 78, 87, 103, 121, 120, 101, 72, 92, 95, 98, 112, 100, 103, 99]
}

function jpeg_std_chroma_quant() -> [integer] {
    return [17, 18, 24, 47, 99, 99, 99, 99, 18, 21, 26, 66, 99, 99, 99, 99,
            24, 26, 56, 99, 99, 99, 99, 99, 47, 66, 99, 99, 99, 99, 99, 99,
            99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99,
            99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99]
}

function jpeg_scale_quant(base: [integer], quality: integer) -> [integer] {
    let mutable q = quality
    if q < 1 then { q = 1 }
    if q > 100 then { q = 100 }
    let mutable scale = 200 - q * 2
    if q < 50 then { scale = 5000 / q }
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 64 {
        let mutable b = 1
        if i < base.length() then { b = base[i] }
        let mutable v = (b * scale + 50) / 100
        if v < 1 then { v = 1 }
        if v > 255 then { v = 255 }
        out.push(v)
        i += 1
    }
    return out
}

function jpeg_std_luma_dc_bits() -> [integer] {
    return [0, 1, 5, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0]
}
function jpeg_std_luma_dc_vals() -> [integer] {
    return [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
}
function jpeg_std_luma_ac_bits() -> [integer] {
    return [0, 2, 1, 3, 3, 2, 4, 3, 5, 5, 4, 4, 0, 0, 1, 125]
}
function jpeg_std_luma_ac_vals() -> [integer] {
    return [1, 2, 3, 0, 4, 17, 5, 18, 33, 49, 65, 6, 19, 81, 97, 7,
            34, 113, 20, 50, 129, 145, 161, 8, 35, 66, 177, 193, 21, 82, 209, 240,
            36, 51, 98, 114, 130, 9, 10, 22, 23, 24, 25, 26, 37, 38, 39, 40,
            41, 42, 52, 53, 54, 55, 56, 57, 58, 67, 68, 69, 70, 71, 72, 73,
            74, 83, 84, 85, 86, 87, 88, 89, 90, 99, 100, 101, 102, 103, 104, 105,
            106, 115, 116, 117, 118, 119, 120, 121, 122, 131, 132, 133, 134, 135, 136, 137,
            138, 146, 147, 148, 149, 150, 151, 152, 153, 154, 162, 163, 164, 165, 166, 167,
            168, 169, 170, 178, 179, 180, 181, 182, 183, 184, 185, 186, 194, 195, 196, 197,
            198, 199, 200, 201, 202, 210, 211, 212, 213, 214, 215, 216, 217, 218, 225, 226,
            227, 228, 229, 230, 231, 232, 233, 234, 241, 242, 243, 244, 245, 246, 247, 248,
            249, 250]
}
function jpeg_std_chroma_dc_bits() -> [integer] {
    return [0, 3, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0]
}
function jpeg_std_chroma_dc_vals() -> [integer] {
    return [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
}
function jpeg_std_chroma_ac_bits() -> [integer] {
    return [0, 2, 1, 2, 4, 4, 3, 4, 7, 5, 4, 4, 0, 1, 2, 119]
}
function jpeg_std_chroma_ac_vals() -> [integer] {
    return [0, 1, 2, 3, 17, 4, 5, 33, 49, 6, 18, 65, 81, 7, 97, 113,
            19, 34, 50, 129, 8, 20, 66, 145, 161, 177, 193, 9, 35, 51, 82, 240,
            21, 98, 114, 209, 10, 22, 36, 52, 225, 37, 241, 23, 24, 25, 26, 38,
            39, 40, 41, 42, 53, 54, 55, 56, 57, 58, 67, 68, 69, 70, 71, 72,
            73, 74, 83, 84, 85, 86, 87, 88, 89, 90, 99, 100, 101, 102, 103, 104,
            105, 106, 115, 116, 117, 118, 119, 120, 121, 122, 130, 131, 132, 133, 134, 135,
            136, 137, 138, 146, 147, 148, 149, 150, 151, 152, 153, 154, 162, 163, 164, 165,
            166, 167, 168, 169, 170, 178, 179, 180, 181, 182, 183, 184, 185, 186, 194, 195,
            196, 197, 198, 199, 200, 201, 202, 210, 211, 212, 213, 214, 215, 216, 217, 218,
            226, 227, 228, 229, 230, 231, 232, 233, 234, 242, 243, 244, 245, 246, 247, 248,
            249, 250]
}

record JPEGHuffman {
    codes: [integer],
    lengths: [integer],
    symbols: [integer],
}

function jpeg_build_huffman(bits: [integer], vals: [integer]) -> JPEGHuffman {
    let mutable codes: [integer] = []
    let mutable lengths: [integer] = []
    let mutable symbols: [integer] = []
    let mutable code = 0
    let mutable k = 0
    let mutable len = 1
    while len <= 16 {
        let count = bits[len - 1]
        let mutable c = 0
        while c < count {
            codes.push(code)
            lengths.push(len)
            if k < vals.length() then { symbols.push(vals[k]) } else { symbols.push(0) }
            k += 1
            code += 1
            c += 1
        }
        code = code << 1
        len += 1
    }
    return JPEGHuffman(codes: codes, lengths: lengths, symbols: symbols)
}

record JPEGBitReader {
    data: Bytes,
    pos: integer,
    bit_buffer: integer,
    bit_count: integer,
    marker_hit: boolean,
    truncated: boolean,
}

function jpeg_bit_reader_new(data: Bytes, pos: integer) -> JPEGBitReader {
    return JPEGBitReader(data: data, pos: pos, bit_buffer: 0, bit_count: 0, marker_hit: false, truncated: false)
}

function jpeg_bit_fill(mutable reader: JPEGBitReader) {
    while reader.bit_count < 8 and not reader.marker_hit and reader.pos < bytes.length(reader.data) {
        let b = jpeg_u8(reader.data, reader.pos)
        if b == 0xFF then {
            let next = jpeg_u8(reader.data, reader.pos + 1)
            if next == 0x00 then {
                reader.pos += 2
                if reader.bit_count == 0 then { reader.bit_buffer = 0 }
                reader.bit_buffer = (reader.bit_buffer << 8) | 0xFF
                reader.bit_count += 8
            } else if next >= 0xD0 and next <= 0xD7 then {
                reader.pos += 2
            } else {
                reader.marker_hit = true
            }
        } else {
            reader.pos += 1
            if reader.bit_count == 0 then { reader.bit_buffer = 0 }
            reader.bit_buffer = (reader.bit_buffer << 8) | b
            reader.bit_count += 8
        }
    }
}

function jpeg_bit_align_restart(mutable reader: JPEGBitReader) {
    reader.bit_count = 0
    reader.bit_buffer = 0
    reader.marker_hit = false
    let total = bytes.length(reader.data)
    let mutable guard = 0
    while guard < 8 and reader.pos + 1 < total and jpeg_u8(reader.data, reader.pos) == 0xFF and jpeg_u8(reader.data, reader.pos + 1) >= 0xD0 and jpeg_u8(reader.data, reader.pos + 1) <= 0xD7 {
        reader.pos += 2
        guard += 1
    }
}

function jpeg_bit_read(mutable reader: JPEGBitReader, count: integer) -> integer {
    let mutable value = 0
    let mutable remaining = count
    while remaining > 0 {
        if reader.bit_count == 0 then {
            jpeg_bit_fill(reader)
            if reader.bit_count == 0 then {
                reader.truncated = true
                return value << remaining
            }
        }
        reader.bit_count -= 1
        let bit = (reader.bit_buffer >> reader.bit_count) & 1
        value = (value << 1) | bit
        remaining -= 1
    }
    return value
}

function jpeg_huffman_decode(mutable reader: JPEGBitReader, table: JPEGHuffman) -> integer {
    let mutable code = 0
    let mutable len = 0
    while len < 16 {
        let bit = jpeg_bit_read(reader, 1)
        code = (code << 1) | bit
        len += 1
        let mutable i = 0
        let total = table.lengths.length()
        while i < total {
            if table.lengths[i] == len and table.codes[i] == code then {
                return table.symbols[i]
            }
            i += 1
        }
    }
    return -1
}

function jpeg_extend(value: integer, bits: integer) -> integer {
    if bits == 0 then { return 0 }
    let threshold = 1 << (bits - 1)
    if value < threshold then {
        return value - ((1 << bits) - 1)
    }
    return value
}

function jpeg_idct(input: [integer], quant: [integer]) -> [float] {
    let mutable coeffs: [float] = []
    let mutable i = 0
    while i < 64 {
        coeffs.push(((input[i] * quant[i]) as float))
        i += 1
    }
    let mutable tmp: [float] = []
    let mutable k = 0
    while k < 64 { tmp.push(0.0); k += 1 }
    let pi = 3.141592653589793
    let mutable row = 0
    while row < 8 {
        let mutable col = 0
        while col < 8 {
            let mutable sum = 0.0
            let mutable x = 0
            while x < 8 {
                let mutable c = 1.0
                if x == 0 then { c = 0.7071067811865476 }
                sum += c * coeffs[row * 8 + x] * math.cos((((2.0 * (col as float)) + 1.0) * (x as float) * pi) / 16.0)
                x += 1
            }
            tmp[row * 8 + col] = sum * 0.5
            col += 1
        }
        row += 1
    }
    let mutable out: [float] = []
    let mutable z = 0
    while z < 64 { out.push(0.0); z += 1 }
    let mutable col2 = 0
    while col2 < 8 {
        let mutable r = 0
        while r < 8 {
            let mutable sum = 0.0
            let mutable y = 0
            while y < 8 {
                let mutable c = 1.0
                if y == 0 then { c = 0.7071067811865476 }
                sum += c * tmp[y * 8 + col2] * math.cos((((2.0 * (r as float)) + 1.0) * (y as float) * pi) / 16.0)
                y += 1
            }
            out[r * 8 + col2] = sum * 0.5
            r += 1
        }
        col2 += 1
    }
    return out
}

function jpeg_clamp(value: float) -> integer {
    let v = value + 128.5
    if v < 0.0 then { return 0 }
    if v > 255.0 then { return 255 }
    return v as integer
}

function jpeg_rgb_from_ycbcr(y: integer, cb: integer, cr: integer) -> (integer, integer, integer) {
    let cbb = cb - 128
    let crr = cr - 128
    let r = y + ((91881 * crr) >> 16)
    let g = y - ((22554 * cbb + 46802 * crr) >> 16)
    let b = y + ((116130 * cbb) >> 16)
    let mutable rr = r
    if rr < 0 then { rr = 0 }
    if rr > 255 then { rr = 255 }
    let mutable gg = g
    if gg < 0 then { gg = 0 }
    if gg > 255 then { gg = 255 }
    let mutable bb = b
    if bb < 0 then { bb = 0 }
    if bb > 255 then { bb = 255 }
    return (rr, gg, bb)
}

function jpeg_decode(data: Bytes) -> Result<ImageRGBA, Error> {
    let total = bytes.length(data)
    if total < 4 or jpeg_u8(data, 0) != 0xFF or jpeg_u8(data, 1) != 0xD8 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: missing SOI marker"))
    }
    let mutable pos = 2
    let mutable width = 0
    let mutable height = 0
    let mutable components = 0
    let mutable quant_sets: [[integer]] = []
    let mutable comp_id: [integer] = []
    let mutable comp_h: [integer] = []
    let mutable comp_v: [integer] = []
    let mutable comp_qt: [integer] = []
    let dummy_bits = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let empty_huff = jpeg_build_huffman(dummy_bits, [])
    let mutable dc_set: [JPEGHuffman] = [jpeg_build_huffman(jpeg_std_luma_dc_bits(), jpeg_std_luma_dc_vals()), jpeg_build_huffman(jpeg_std_chroma_dc_bits(), jpeg_std_chroma_dc_vals())]
    let mutable ac_set: [JPEGHuffman] = [jpeg_build_huffman(jpeg_std_luma_ac_bits(), jpeg_std_luma_ac_vals()), jpeg_build_huffman(jpeg_std_chroma_ac_bits(), jpeg_std_chroma_ac_vals())]
    let mutable qsets: [[integer]] = [jpeg_std_luma_quant(), jpeg_std_chroma_quant()]
    let _ = quant_sets
    let mutable scan_start = -1
    let mutable scan_components = 0
    let mutable scan_dc_tables: [integer] = []
    let mutable scan_ac_tables: [integer] = []
    let mutable scan_component_index: [integer] = []
    let mutable restart_interval = 0
    let mutable progressive = false
    let mutable running = true
    while running and pos < total {
        if jpeg_u8(data, pos) != 0xFF then {
            pos += 1
        } else {
            let marker = jpeg_u8(data, pos + 1)
            pos += 2
            if marker == 0xD9 then {
                running = false
            } else if marker == 0xD8 or marker == 0x01 or (marker >= 0xD0 and marker <= 0xD7) or marker == 0x00 then {
                // standalone
            } else if marker == 0xC0 or marker == 0xC1 or marker == 0xC2 then {
                if pos + 8 > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: truncated SOF segment"))
                }
                let length = jpeg_u16(data, pos)
                if length < 8 or pos + length > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad SOF segment"))
                }
                height = jpeg_u16(data, pos + 3)
                width = jpeg_u16(data, pos + 5)
                components = jpeg_u8(data, pos + 7)
                if components <= 0 or length < 8 + components * 3 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad SOF components"))
                }
                if marker == 0xC2 then { progressive = true }
                let mutable i = 0
                while i < components {
                    let base = pos + 8 + i * 3
                    comp_id.push(jpeg_u8(data, base))
                    let hv = jpeg_u8(data, base + 1)
                    comp_h.push(hv >> 4)
                    comp_v.push(hv & 15)
                    comp_qt.push(jpeg_u8(data, base + 2))
                    i += 1
                }
                pos += length
            } else if marker == 0xC4 then {
                if pos + 2 > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: truncated DHT segment"))
                }
                let length = jpeg_u16(data, pos)
                if length < 2 or pos + length > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad DHT segment"))
                }
                let mutable p = pos + 2
                let end = pos + length
                while p < end {
                    if p + 17 > end then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: truncated Huffman table"))
                    }
                    let tc_th = jpeg_u8(data, p)
                    p += 1
                    let tc = tc_th >> 4
                    let th = tc_th & 15
                    let mutable bits: [integer] = []
                    let mutable count = 0
                    let mutable i = 0
                    while i < 16 {
                        let b = jpeg_u8(data, p)
                        bits.push(b)
                        count += b
                        p += 1
                        i += 1
                    }
                    if p + count > end then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: truncated Huffman values"))
                    }
                    let mutable vals: [integer] = []
                    let mutable j = 0
                    while j < count {
                        vals.push(jpeg_u8(data, p))
                        p += 1
                        j += 1
                    }
                    let table = jpeg_build_huffman(bits, vals)
                    while dc_set.length() <= th { dc_set.push(empty_huff) }
                    while ac_set.length() <= th { ac_set.push(empty_huff) }
                    if tc == 0 then { dc_set[th] = table } else { ac_set[th] = table }
                }
                if p != end then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: malformed DHT segment"))
                }
                pos += length
            } else if marker == 0xDB then {
                if pos + 2 > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: truncated DQT segment"))
                }
                let length = jpeg_u16(data, pos)
                if length < 2 or pos + length > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad DQT segment"))
                }
                let mutable p = pos + 2
                let end = pos + length
                let zzq = jpeg_zigzag()
                while p < end {
                    let pq_tq = jpeg_u8(data, p)
                    p += 1
                    let pq = pq_tq >> 4
                    let tq = pq_tq & 15
                    if pq != 0 and pq != 1 then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad quantization precision"))
                    }
                    let needed = 64 * (pq + 1)
                    if p + needed > end then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: truncated quantization table"))
                    }
                    let mutable table: [integer] = []
                    let mutable i = 0
                    while i < 64 { table.push(0); i += 1 }
                    i = 0
                    while i < 64 {
                        let mutable val = 0
                        if pq == 1 then {
                            val = jpeg_u16(data, p)
                            p += 2
                        } else {
                            val = jpeg_u8(data, p)
                            p += 1
                        }
                        table[zzq[i]] = val
                        i += 1
                    }
                    while qsets.length() <= tq { qsets.push(table) }
                    qsets[tq] = table
                }
                pos += length
            } else if marker == 0xDA then {
                if pos + 2 > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: truncated SOS segment"))
                }
                let length = jpeg_u16(data, pos)
                if length < 6 or pos + length > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad SOS segment"))
                }
                scan_components = jpeg_u8(data, pos + 2)
                if scan_components <= 0 or length < 6 + scan_components * 2 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad scan component count"))
                }
                let mutable i = 0
                while i < scan_components {
                    let base = pos + 3 + i * 2
                    let cs = jpeg_u8(data, base)
                    let mutable found = -1
                    let mutable ci = 0
                    while ci < comp_id.length() {
                        if comp_id[ci] == cs then { found = ci }
                        ci += 1
                    }
                    if found < 0 then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: unknown scan component"))
                    }
                    scan_component_index.push(found)
                    let tables = jpeg_u8(data, base + 1)
                    scan_dc_tables.push(tables >> 4)
                    scan_ac_tables.push(tables & 15)
                    i += 1
                }
                pos += length
                scan_start = pos
                running = false
            } else if marker == 0xDD then {
                if pos + 4 > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: truncated DRI segment"))
                }
                let length = jpeg_u16(data, pos)
                if length != 4 or pos + length > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad DRI segment"))
                }
                restart_interval = jpeg_u16(data, pos + 2)
                pos += length
            } else if (marker >= 0xE0 and marker <= 0xEF) or marker == 0xFE then {
                if pos + 2 > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: truncated segment"))
                }
                let length = jpeg_u16(data, pos)
                if length < 2 or pos + length > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad segment length"))
                }
                pos += length
            } else {
                if pos + 2 > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: truncated segment"))
                }
                let length = jpeg_u16(data, pos)
                if length >= 2 and pos + length <= total then { pos += length } else { running = false }
            }
        }
    }
    if width == 0 or height == 0 or components != 3 then {
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "unsupported JPEG feature: only baseline 3-component scans are supported"))
    }
    if progressive then {
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "unsupported JPEG feature: progressive JPEG"))
    }
    if scan_start < 0 or scan_components != 3 or scan_component_index.length() != 3 then {
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "unsupported JPEG feature: only interleaved 3-component scans are supported"))
    }
    let mutable table_scan_idx = 0
    while table_scan_idx < 3 {
        if scan_dc_tables[table_scan_idx] >= dc_set.length() or scan_ac_tables[table_scan_idx] >= ac_set.length() then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad scan Huffman table selector"))
        }
        table_scan_idx += 1
    }
    let mutable qt_idx = 0
    while qt_idx < 3 {
        if comp_qt[qt_idx] >= qsets.length() then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad quantization table selector"))
        }
        qt_idx += 1
    }
    let mutable mh = comp_h[0]
    let mutable mv = comp_v[0]
    let mutable ci = 1
    while ci < 3 {
        if comp_h[ci] > mh then { mh = comp_h[ci] }
        if comp_v[ci] > mv then { mv = comp_v[ci] }
        ci += 1
    }
    let mcu_w = mh * 8
    let mcu_h = mv * 8
    let mcus_x = (width + mcu_w - 1) / mcu_w
    let mcus_y = (height + mcu_h - 1) / mcu_h
    let mutable cw: [integer] = []
    let mutable ch: [integer] = []
    let mutable plane_data: [[integer]] = []
    let mutable ci2 = 0
    while ci2 < 3 {
        let pw = mcus_x * comp_h[ci2] * 8
        let ph = mcus_y * comp_v[ci2] * 8
        cw.push(pw)
        ch.push(ph)
        let mutable arr: [integer] = []
        let mutable k = 0
        while k < pw * ph { arr.push(128); k += 1 }
        plane_data.push(arr)
        ci2 += 1
    }
    let reader = jpeg_bit_reader_new(data, scan_start)
    let mutable dc_pred = [0, 0, 0]
    let zz = jpeg_zigzag()
    let mutable mcu_index = 0
    let mutable my = 0
    while my < mcus_y {
        let mutable mx = 0
        while mx < mcus_x {
            if restart_interval > 0 and mcu_index > 0 and mcu_index % restart_interval == 0 then {
                jpeg_bit_align_restart(reader)
                dc_pred = [0, 0, 0]
            }
            let mutable sci = 0
            while sci < 3 {
                let cidx = scan_component_index[sci]
                let hcount = comp_h[cidx]
                let vcount = comp_v[cidx]
                let dctable = dc_set[scan_dc_tables[sci]]
                let actable = ac_set[scan_ac_tables[sci]]
                let qtable = qsets[comp_qt[cidx]]
                let mutable block_row = 0
                while block_row < vcount {
                    let mutable block_col = 0
                    while block_col < hcount {
                        let mutable coeffs: [integer] = []
                        let mutable z = 0
                        while z < 64 { coeffs.push(0); z += 1 }
                        let dc_len = jpeg_huffman_decode(reader, dctable)
                        if dc_len < 0 then {
                            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad Huffman code"))
                        }
                        let diff = jpeg_extend(jpeg_bit_read(reader, dc_len), dc_len)
                        dc_pred[cidx] += diff
                        coeffs[0] = dc_pred[cidx]
                        let mutable k = 1
                        while k < 64 {
                            let rs = jpeg_huffman_decode(reader, actable)
                            if rs < 0 then {
                                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad AC Huffman code"))
                            }
                            let run = rs >> 4
                            let size = rs & 15
                            if size == 0 then {
                                if run == 15 then { k += 16 } else { k = 64 }
                            } else {
                                k += run
                                if k < 64 then {
                                    coeffs[zz[k]] = jpeg_extend(jpeg_bit_read(reader, size), size)
                                }
                                k += 1
                            }
                        }
                        let pixels = jpeg_idct(coeffs, qtable)
                        let base_x = (mx * hcount + block_col) * 8
                        let base_y = (my * vcount + block_row) * 8
                        let pw = cw[cidx]
                        let ph = ch[cidx]
                        let mutable py = 0
                        while py < 8 {
                            let mutable px = 0
                            while px < 8 {
                                let tx = base_x + px
                                let ty = base_y + py
                                if tx >= 0 and tx < pw and ty >= 0 and ty < ph then {
                                    plane_data[cidx][ty * pw + tx] = jpeg_clamp(pixels[py * 8 + px])
                                }
                                px += 1
                            }
                            py += 1
                        }
                        block_col += 1
                    }
                    block_row += 1
                }
                sci += 1
            }
            mcu_index += 1
            mx += 1
        }
        my += 1
    }
    if reader.truncated then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: truncated entropy data"))
    }
    let out = image.new_rgba(image.rect(0, 0, width, height))
    let mutable y = 0
    while y < height {
        let mutable x = 0
        while x < width {
            let mutable yv = 0
            let mutable cbv = 0
            let mutable crv = 0
            let mutable s = 0
            while s < 3 {
                let sx = (x * comp_h[s]) / mh
                let sy = (y * comp_v[s]) / mv
                let pw = cw[s]
                let ph = ch[s]
                let mutable px = sx
                if px >= pw then { px = pw - 1 }
                let mutable py = sy
                if py >= ph then { py = ph - 1 }
                let val = plane_data[s][py * pw + px]
                if s == 0 then { yv = val } else if s == 1 then { cbv = val } else { crv = val }
                s += 1
            }
            let (r, g, b) = jpeg_rgb_from_ycbcr(yv, cbv, crv)
            image.rgba_set(out, x, y, image.rgba_color(r, g, b, 255))
            x += 1
        }
        y += 1
    }
    return Result.ok(value: out)
}

function jpeg_decode_config(data: Bytes) -> Result<ImageConfig, Error> {
    let total = bytes.length(data)
    if total < 4 or jpeg_u8(data, 0) != 0xFF or jpeg_u8(data, 1) != 0xD8 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: missing SOI marker"))
    }
    let mutable pos = 2
    while pos + 4 <= total {
        if jpeg_u8(data, pos) != 0xFF then {
            pos += 1
        } else {
            let marker = jpeg_u8(data, pos + 1)
            if marker == 0xD8 or marker == 0x01 or (marker >= 0xD0 and marker <= 0xD7) then {
                pos += 2
            } else if marker == 0xD9 or marker == 0xDA then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: missing SOF"))
            } else {
                let length = jpeg_u16(data, pos + 2)
                if length < 2 or pos + 2 + length > total then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad segment length"))
                }
                if marker == 0xC0 or marker == 0xC1 or marker == 0xC2 then {
                    if length < 8 then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: bad SOF length"))
                    }
                    let height = jpeg_u16(data, pos + 5)
                    let width = jpeg_u16(data, pos + 7)
                    return Result.ok(value: ImageConfig(width: width, height: height, color_type: 2))
                }
                pos += 2 + length
            }
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid JPEG format: missing SOF"))
}

function jpeg_write_bits(mutable out: Bytes, mutable state: [integer], value: integer, count: integer) {
    let mutable i = count - 1
    while i >= 0 {
        let bit = (value >> i) & 1
        let buf = state[0]
        let cnt = state[1]
        let new_buf = (buf << 1) | bit
        let new_cnt = cnt + 1
        if new_cnt == 8 then {
            bytes.append(out, new_buf & 255)
            if (new_buf & 255) == 255 then { bytes.append(out, 0) }
            state[0] = 0
            state[1] = 0
        } else {
            state[0] = new_buf
            state[1] = new_cnt
        }
        i -= 1
    }
}

function jpeg_huffman_encode_code(table: JPEGHuffman, symbol: integer) -> (integer, integer) {
    let mutable i = 0
    while i < table.symbols.length() {
        if table.symbols[i] == symbol then {
            return (table.codes[i], table.lengths[i])
        }
        i += 1
    }
    return (0, 0)
}

function jpeg_fdct(input: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < 64 { out.push(0.0); i += 1 }
    let pi = 3.141592653589793
    let mutable tmp: [float] = []
    let mutable z = 0
    while z < 64 { tmp.push(0.0); z += 1 }
    let mutable row = 0
    while row < 8 {
        let mutable u = 0
        while u < 8 {
            let mutable sum = 0.0
            let mutable x = 0
            while x < 8 {
                sum += input[row * 8 + x] * math.cos((((2.0 * (x as float)) + 1.0) * (u as float) * pi) / 16.0)
                x += 1
            }
            let mutable c = 0.5
            if u == 0 then { c = 0.3535533905932738 }
            tmp[row * 8 + u] = sum * c
            u += 1
        }
        row += 1
    }
    let mutable col = 0
    while col < 8 {
        let mutable v = 0
        while v < 8 {
            let mutable sum = 0.0
            let mutable y = 0
            while y < 8 {
                sum += tmp[y * 8 + col] * math.cos((((2.0 * (y as float)) + 1.0) * (v as float) * pi) / 16.0)
                y += 1
            }
            let mutable c = 0.5
            if v == 0 then { c = 0.3535533905932738 }
            out[v * 8 + col] = sum * c
            v += 1
        }
        col += 1
    }
    return out
}

function jpeg_category(value: integer) -> integer {
    let mutable v = value
    if v < 0 then { v = -v }
    let mutable bits = 0
    while v > 0 {
        bits += 1
        v = v >> 1
    }
    return bits
}

function jpeg_amplitude_bits(value: integer, bits: integer) -> integer {
    if value >= 0 then { return value }
    return value + ((1 << bits) - 1)
}

function jpeg_encode_block(
    mutable out: Bytes,
    mutable bit_state: [integer],
    block: [float],
    quant: [integer],
    dc_table: JPEGHuffman,
    ac_table: JPEGHuffman,
    previous_dc: integer) -> integer {
    let zz = jpeg_zigzag()
    let mutable coeffs: [integer] = []
    let mutable i = 0
    while i < 64 {
        let idx = zz[i]
        let q = quant[idx]
        let scaled = block[idx] / (q as float)
        let mutable rounded = 0
        if scaled >= 0.0 then { rounded = (scaled + 0.5) as integer }
        else { rounded = (scaled - 0.5) as integer }
        coeffs.push(rounded)
        i += 1
    }
    let dc_diff = coeffs[0] - previous_dc
    let dc_bits = jpeg_category(dc_diff)
    let (dc_code, dc_len) = jpeg_huffman_encode_code(dc_table, dc_bits)
    jpeg_write_bits(out, bit_state, dc_code, dc_len)
    if dc_bits > 0 then {
        jpeg_write_bits(out, bit_state, jpeg_amplitude_bits(dc_diff, dc_bits), dc_bits)
    }
    let mutable last_nonzero = 63
    while last_nonzero > 0 and coeffs[last_nonzero] == 0 {
        last_nonzero -= 1
    }
    let mutable k = 1
    while k <= last_nonzero {
        let mutable run = 0
        while k <= last_nonzero and coeffs[k] == 0 {
            run += 1
            k += 1
        }
        while run >= 16 {
            let (zrl_code, zrl_len) = jpeg_huffman_encode_code(ac_table, 240)
            jpeg_write_bits(out, bit_state, zrl_code, zrl_len)
            run -= 16
        }
        if k <= last_nonzero then {
            let val = coeffs[k]
            let size = jpeg_category(val)
            let symbol = (run << 4) | size
            let (ac_code, ac_len) = jpeg_huffman_encode_code(ac_table, symbol)
            jpeg_write_bits(out, bit_state, ac_code, ac_len)
            jpeg_write_bits(out, bit_state, jpeg_amplitude_bits(val, size), size)
        }
        k += 1
    }
    if last_nonzero < 63 then {
        let (eob_code, eob_len) = jpeg_huffman_encode_code(ac_table, 0)
        jpeg_write_bits(out, bit_state, eob_code, eob_len)
    }
    return coeffs[0]
}

function jpeg_append_u16_be(out: Bytes, value: integer) {
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function jpeg_encode_impl(img: ImageRGBA, quality: integer, restart_interval: integer) -> Result<Bytes, Error> {
    let width = image.rect_dx(img.rect)
    let height = image.rect_dy(img.rect)
    if width <= 0 or height <= 0 or width > 65535 or height > 65535 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jpeg: invalid image dimensions"))
    }
    let mutable restart = restart_interval
    if restart < 0 then { restart = 0 }
    if restart > 65535 then { restart = 65535 }
    let lq = jpeg_scale_quant(jpeg_std_luma_quant(), quality)
    let cq = jpeg_scale_quant(jpeg_std_chroma_quant(), quality)
    let out = bytes.new()
    bytes.append(out, 0xFF)
    bytes.append(out, 0xD8)
    bytes.append(out, 0xFF)
    bytes.append(out, 0xE0)
    jpeg_append_u16_be(out, 16)
    bytes.append_string(out, "JFIF")
    bytes.append(out, 0)
    bytes.append(out, 1)
    bytes.append(out, 1)
    bytes.append(out, 0)
    jpeg_append_u16_be(out, 1)
    jpeg_append_u16_be(out, 1)
    bytes.append(out, 0)
    bytes.append(out, 0)
    let zz = jpeg_zigzag()
    let mutable i = 0
    while i < 2 {
        let q = lq
        let mutable qtable = q
        if i == 1 then { qtable = cq }
        bytes.append(out, 0xFF)
        bytes.append(out, 0xDB)
        jpeg_append_u16_be(out, 67)
        bytes.append(out, i)
        let mutable k = 0
        while k < 64 {
            bytes.append(out, qtable[zz[k]] & 255)
            k += 1
        }
        i += 1
    }
    bytes.append(out, 0xFF)
    bytes.append(out, 0xC0)
    jpeg_append_u16_be(out, 17)
    bytes.append(out, 8)
    jpeg_append_u16_be(out, height)
    jpeg_append_u16_be(out, width)
    bytes.append(out, 3)
    bytes.append(out, 1)
    bytes.append(out, 0x22)
    bytes.append(out, 0)
    bytes.append(out, 2)
    bytes.append(out, 0x11)
    bytes.append(out, 1)
    bytes.append(out, 3)
    bytes.append(out, 0x11)
    bytes.append(out, 1)
    let t0 = jpeg_std_luma_dc_bits()
    let t1 = jpeg_std_luma_ac_bits()
    let t2 = jpeg_std_chroma_dc_bits()
    let t3 = jpeg_std_chroma_ac_bits()
    let v0 = jpeg_std_luma_dc_vals()
    let v1 = jpeg_std_luma_ac_vals()
    let v2 = jpeg_std_chroma_dc_vals()
    let v3 = jpeg_std_chroma_ac_vals()
    let mutable ti = 0
    while ti < 4 {
        let mutable hdr = 0
        let mutable bits = t0
        let mutable vals = v0
        if ti == 1 then { hdr = 0x10; bits = t1; vals = v1 }
        else if ti == 2 then { hdr = 0x01; bits = t2; vals = v2 }
        else if ti == 3 then { hdr = 0x11; bits = t3; vals = v3 }
        bytes.append(out, 0xFF)
        bytes.append(out, 0xC4)
        jpeg_append_u16_be(out, 2 + 1 + 16 + vals.length())
        bytes.append(out, hdr)
        let mutable bi = 0
        while bi < 16 { bytes.append(out, bits[bi]); bi += 1 }
        let mutable vi = 0
        while vi < vals.length() { bytes.append(out, vals[vi]); vi += 1 }
        ti += 1
    }
    if restart > 0 then {
        bytes.append(out, 0xFF)
        bytes.append(out, 0xDD)
        jpeg_append_u16_be(out, 4)
        jpeg_append_u16_be(out, restart)
    }
    bytes.append(out, 0xFF)
    bytes.append(out, 0xDA)
    jpeg_append_u16_be(out, 12)
    bytes.append(out, 3)
    bytes.append(out, 1); bytes.append(out, 0x00)
    bytes.append(out, 2); bytes.append(out, 0x11)
    bytes.append(out, 3); bytes.append(out, 0x11)
    bytes.append(out, 0); bytes.append(out, 63); bytes.append(out, 0)
    let dc0 = jpeg_build_huffman(t0, v0)
    let ac0 = jpeg_build_huffman(t1, v1)
    let dc1 = jpeg_build_huffman(t2, v2)
    let ac1 = jpeg_build_huffman(t3, v3)
    let mcus_x = (width + 15) / 16
    let mcus_y = (height + 15) / 16
    let mutable prev_y = 0
    let mutable prev_cb = 0
    let mutable prev_cr = 0
    let mutable bit_state: [integer] = [0, 0]
    let mutable mcu_index = 0
    let total_mcus = mcus_x * mcus_y
    let mutable rst_index = 0
    let mutable my = 0
    while my < mcus_y {
        let mutable mx = 0
        while mx < mcus_x {
            let mutable by0 = 0
            while by0 < 2 {
                let mutable bx0 = 0
                while bx0 < 2 {
                    let mutable yblock: [float] = []
                    let mutable yi = 0
                    while yi < 64 { yblock.push(0.0); yi += 1 }
                    let mutable py = 0
                    while py < 8 {
                        let mutable px = 0
                        while px < 8 {
                            let gx = mx * 16 + bx0 * 8 + px
                            let gy = my * 16 + by0 * 8 + py
                            let mutable r = 0
                            let mutable g = 0
                            let mutable b = 0
                            if gx < width and gy < height then {
                                let c = image.rgba_at(img, img.rect.min_x + gx, img.rect.min_y + gy)
                                r = c.r; g = c.g; b = c.b
                            }
                            let yy = ((19595 * r + 38470 * g + 7471 * b + 32768) >> 16) - 128
                            yblock[py * 8 + px] = (yy as float)
                            px += 1
                        }
                        py += 1
                    }
                    prev_y = jpeg_encode_block(out, bit_state, jpeg_fdct(yblock), lq, dc0, ac0, prev_y)
                    bx0 += 1
                }
                by0 += 1
            }
            let mutable cbblock: [float] = []
            let mutable crblock: [float] = []
            let mutable c2 = 0
            while c2 < 64 { cbblock.push(0.0); crblock.push(0.0); c2 += 1 }
            let mutable py3 = 0
            while py3 < 8 {
                let mutable px3 = 0
                while px3 < 8 {
                    let mutable sumcb = 0
                    let mutable sumcr = 0
                    let mutable sy = 0
                    while sy < 2 {
                        let mutable sx = 0
                        while sx < 2 {
                            let gx = mx * 16 + px3 * 2 + sx
                            let gy = my * 16 + py3 * 2 + sy
                            let mutable r = 0
                            let mutable g = 0
                            let mutable b = 0
                            if gx < width and gy < height then {
                                let c = image.rgba_at(img, img.rect.min_x + gx, img.rect.min_y + gy)
                                r = c.r; g = c.g; b = c.b
                            }
                            sumcb += ((-11056 * r - 21712 * g + 32768 * b + 8421376) >> 16) - 128
                            sumcr += ((32768 * r - 27440 * g - 5328 * b + 8421376) >> 16) - 128
                            sx += 1
                        }
                        sy += 1
                    }
                    cbblock[py3 * 8 + px3] = ((sumcb / 4) as float)
                    crblock[py3 * 8 + px3] = ((sumcr / 4) as float)
                    px3 += 1
                }
                py3 += 1
            }
            prev_cb = jpeg_encode_block(out, bit_state, jpeg_fdct(cbblock), cq, dc1, ac1, prev_cb)
            prev_cr = jpeg_encode_block(out, bit_state, jpeg_fdct(crblock), cq, dc1, ac1, prev_cr)
            mcu_index += 1
            if restart > 0 and mcu_index < total_mcus and mcu_index % restart == 0 then {
                let cnt = bit_state[1]
                if cnt > 0 then {
                    let pad = 8 - cnt
                    let padded = (bit_state[0] << pad) | ((1 << pad) - 1)
                    bytes.append(out, padded & 255)
                    if (padded & 255) == 255 then { bytes.append(out, 0) }
                }
                bit_state[0] = 0
                bit_state[1] = 0
                bytes.append(out, 0xFF)
                bytes.append(out, 0xD0 + (rst_index & 7))
                rst_index += 1
                prev_y = 0
                prev_cb = 0
                prev_cr = 0
            }
            mx += 1
        }
        my += 1
    }
    let cnt = bit_state[1]
    if cnt > 0 then {
        let pad = 8 - cnt
        let padded = (bit_state[0] << pad) | ((1 << pad) - 1)
        bytes.append(out, padded & 255)
        if (padded & 255) == 255 then { bytes.append(out, 0) }
    }
    bytes.append(out, 0xFF)
    bytes.append(out, 0xD9)
    return Result.ok(value: out)
}

record JPEGEncodeOptions {
    quality: integer,
    restart_interval: integer,
}

function jpeg_encode_options_default() -> JPEGEncodeOptions {
    return JPEGEncodeOptions(quality: JPEG_DEFAULT_QUALITY, restart_interval: 0)
}

function jpeg_encode_with_options(img: ImageRGBA, options: JPEGEncodeOptions) -> Result<Bytes, Error> {
    return jpeg_encode_impl(img, options.quality, options.restart_interval)
}

function jpeg_encode_with_restart(img: ImageRGBA, quality: integer = JPEG_DEFAULT_QUALITY, restart_interval: integer = 0) -> Result<Bytes, Error> {
    return jpeg_encode_impl(img, quality, restart_interval)
}

function jpeg_encode(img: ImageRGBA, quality: integer = JPEG_DEFAULT_QUALITY) -> Result<Bytes, Error> {
    return jpeg_encode_impl(img, quality, 0)
}

// Byte-oriented stream reader capability over a JPEG byte buffer (Go's
// jpeg.Reader is the decoder's byte reader over the compressed stream).
record JPEGReader {
    data: Bytes,
    pos: integer,
}

function jpeg_reader_new(data: Bytes) -> JPEGReader {
    return JPEGReader(data: data, pos: 0)
}

function jpeg_reader_read(reader: JPEGReader, max_bytes: integer) -> Bytes {
    let total = bytes.length(reader.data)
    if reader.pos >= total then { return bytes.new() }
    let mutable end = reader.pos + max_bytes
    if end > total then { end = total }
    return bytes.slice(reader.data, reader.pos, end)
}

function jpeg_reader_read_byte(reader: JPEGReader) -> integer {
    return jpeg_u8(reader.data, reader.pos)
}

function jpeg_reader_advance(mutable reader: JPEGReader, count: integer) {
    reader.pos += count
    let total = bytes.length(reader.data)
    if reader.pos > total then { reader.pos = total }
}
