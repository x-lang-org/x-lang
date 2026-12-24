// X standard library: GIF LZW helper (module gifcodec)
//
// A clean clear-code-per-literal GIF LZW encoder: each pixel is emitted as a
// fixed-width literal after a clear code, so no dictionary state crosses
// literals.  Decoders that strictly follow the LZW growth table may widen the
// code size after the clear code when they add the first dictionary entry;
// this encoder therefore mirrors the decoder rule exactly.

module gifcodec

import bytes

function gifcodec_lzw_encode(data: Bytes, min_code: integer) -> Bytes {
    let clear_code = 1 << min_code
    let eoi_code = clear_code + 1
    let out = bytes.new()
    let mutable bit_buffer = 0
    let mutable bit_count = 0
    // A clear code precedes every literal, so the decoder resets its
    // dictionary after each literal: no width growth ever occurs.
    let width = min_code + 1
    let total = bytes.length(data)
    let mutable i = 0
    while i < total {
        let value = _runtime_bytes_get(data, i) & 255
        let mask = (1 << width) - 1
        bit_buffer = bit_buffer | ((clear_code & mask) << bit_count)
        bit_count += width
        while bit_count >= 8 {
            bytes.append(out, bit_buffer & 255)
            bit_buffer = bit_buffer >> 8
            bit_count -= 8
        }
        bit_buffer = bit_buffer | ((value & mask) << bit_count)
        bit_count += width
        while bit_count >= 8 {
            bytes.append(out, bit_buffer & 255)
            bit_buffer = bit_buffer >> 8
            bit_count -= 8
        }
        i += 1
    }
    let mask3 = (1 << width) - 1
    bit_buffer = bit_buffer | ((eoi_code & mask3) << bit_count)
    bit_count += width
    while bit_count > 0 {
        bytes.append(out, bit_buffer & 255)
        bit_buffer = bit_buffer >> 8
        bit_count -= 8
    }
    return out
}
