// X standard library: deflate bit-writer and packed-header helpers from
// std.compress.flate.Compress internals (module zflatealg).

module zflatealg

import bytes
import math

record ZigFlateBitWriter {
    data: Bytes,
    buffered: integer,
    buffered_n: integer,
}

function zflatealg_bitwriter_new() -> ZigFlateBitWriter {
    return ZigFlateBitWriter(data: bytes.new(), buffered: 0, buffered_n: 0)
}
function zflatealg_write_bits(w: ZigFlateBitWriter, bits: integer, n: integer) -> ZigFlateBitWriter {
    let mutable mut_buf = w.buffered
    let mutable mut_n = w.buffered_n
    let mutable mut_data = w.data
    let mutable mut_bits = bits & ((1 << n) - 1)
    let mutable mut_remaining = n
    let mutable guard = 0
    while mut_remaining > 0 and guard < 64 {
        let space = 8 - mut_n
        let mutable mut_take = space
        if mut_remaining < space then { mut_take = mut_remaining }
        let mask = (1 << mut_take) - 1
        mut_buf = mut_buf | ((mut_bits & mask) << mut_n)
        mut_n = mut_n + mut_take
        mut_bits = mut_bits >> mut_take
        mut_remaining = mut_remaining - mut_take
        if mut_n == 8 then {
            bytes.append(mut_data, mut_buf & 255)
            mut_buf = 0
            mut_n = 0
        }
        guard = guard + 1
    }
    return ZigFlateBitWriter(data: mut_data, buffered: mut_buf, buffered_n: mut_n)
}
function zflatealg_write_bits_n(w: ZigFlateBitWriter, bits: integer, n: integer) -> ZigFlateBitWriter {
    if n <= 0 then { return w }
    if n <= 56 then { return zflatealg_write_bits(w, bits, n) }
    let low = zflatealg_write_bits(w, bits & 0xffffffff, 32)
    return zflatealg_write_bits(low, math.wrapping_shr(bits, 32), n - 32)
}
function zflatealg_byte_align(w: ZigFlateBitWriter) -> ZigFlateBitWriter {
    let mutable mut_data = w.data
    if w.buffered_n != 0 then {
        bytes.append(mut_data, w.buffered & 255)
    }
    return ZigFlateBitWriter(data: mut_data, buffered: 0, buffered_n: 0)
}
function zflatealg_byte_align_blocks(w: ZigFlateBitWriter) -> ZigFlateBitWriter {
    if w.buffered_n == 0 then { return w }
    if (w.buffered_n & 1) == 0 then {
        // Emit empty non-final fixed blocks: each advances alignment by two bits.
        let splat = (8 - w.buffered_n) >> 1
        let bits = splat * 10
        let pattern = zflatealg_block_header_int(false, 1)
        let splatted = (((pattern << 20) | (pattern << 10)) | pattern) >> (30 - bits)
        return zflatealg_write_bits(w, splatted, bits)
    }
    // Emit an empty stored deflate block: BFINAL=0, BTYPE=00, pad, LEN=0, NLEN=0xFFFF.
    let w1 = zflatealg_write_bits(w, 0, 3)
    let w2 = zflatealg_byte_align(w1)
    let mutable mut_data = w2.data
    bytes.append(mut_data, 0)
    bytes.append(mut_data, 0)
    bytes.append(mut_data, 255)
    bytes.append(mut_data, 255)
    return ZigFlateBitWriter(data: mut_data, buffered: 0, buffered_n: 0)
}
function zflatealg_bitwriter_finish(w: ZigFlateBitWriter) -> ZigFlateBitWriter {
    return zflatealg_byte_align_blocks(w)
}

function zflatealg_block_header_int(final: boolean, kind: integer) -> integer {
    let mutable mut_v = (kind & 3) << 1
    if final then { mut_v = mut_v | 1 }
    return mut_v
}
function zflatealg_dynamic_int(final: boolean, kind: integer, hlit: integer, hdist: integer, hclen: integer) -> integer {
    return zflatealg_block_header_int(final, kind) | ((hlit & 31) << 3) | ((hdist & 31) << 8) | ((hclen & 15) << 13)
}
function zflatealg_optional_u15_int(value: integer, is_null: boolean) -> integer {
    let mutable mut_v = value & 32767
    if is_null then { mut_v = mut_v | 32768 }
    return mut_v
}
function zflatealg_packed_container_val(raw: boolean, other: integer) -> string {
    if raw then { return "raw" }
    if other == 0 then { return "gzip" }
    return "zlib"
}
function zflatealg_node_smaller(a_depth: integer, a_freq: integer, b_depth: integer, b_freq: integer) -> boolean {
    let a = (a_freq << 16) | (a_depth & 65535)
    let b = (b_freq << 16) | (b_depth & 65535)
    return a < b
}

constant ZFLATEALG_CODEGEN_ORDER_0 = 16
constant ZFLATEALG_CODEGEN_ORDER_1 = 17
constant ZFLATEALG_CODEGEN_ORDER_2 = 18
constant ZFLATEALG_CODEGEN_ORDER_3 = 0
constant ZFLATEALG_CODEGEN_ORDER_4 = 8
constant ZFLATEALG_CODEGEN_ORDER_5 = 7
constant ZFLATEALG_CODEGEN_ORDER_6 = 9
constant ZFLATEALG_CODEGEN_ORDER_7 = 6
constant ZFLATEALG_CODEGEN_ORDER_8 = 10
constant ZFLATEALG_CODEGEN_ORDER_9 = 5
constant ZFLATEALG_CODEGEN_ORDER_10 = 11
constant ZFLATEALG_CODEGEN_ORDER_11 = 4
constant ZFLATEALG_CODEGEN_ORDER_12 = 12
constant ZFLATEALG_CODEGEN_ORDER_13 = 3
constant ZFLATEALG_CODEGEN_ORDER_14 = 13
constant ZFLATEALG_CODEGEN_ORDER_15 = 2
constant ZFLATEALG_CODEGEN_ORDER_16 = 14
constant ZFLATEALG_CODEGEN_ORDER_17 = 1
constant ZFLATEALG_CODEGEN_ORDER_18 = 15

function zflatealg_codegen_order(index: integer) -> integer {
    if index == 0 then { return 16 }
    if index == 1 then { return 17 }
    if index == 2 then { return 18 }
    if index == 3 then { return 0 }
    if index == 4 then { return 8 }
    if index == 5 then { return 7 }
    if index == 6 then { return 9 }
    if index == 7 then { return 6 }
    if index == 8 then { return 10 }
    if index == 9 then { return 5 }
    if index == 10 then { return 11 }
    if index == 11 then { return 4 }
    if index == 12 then { return 12 }
    if index == 13 then { return 3 }
    if index == 14 then { return 13 }
    if index == 15 then { return 2 }
    if index == 16 then { return 14 }
    if index == 17 then { return 1 }
    return 15
}

function zflatealg_write_clen(w: ZigFlateBitWriter, hclen: integer, clen_bits: [integer], clen_codes: [integer], values: [integer], extras: [integer]) -> ZigFlateBitWriter {
    let mutable mut_w = w
    let mutable i = 0
    while i < 4 and i < clen_bits.length() {
        let sym = zflatealg_codegen_order(i)
        let mutable mut_bits = 0
        if sym < clen_bits.length() then { mut_bits = clen_bits[sym] }
        mut_w = zflatealg_write_bits_n(mut_w, mut_bits, 3)
        i = i + 1
    }
    i = 0
    while i < hclen {
        let sym = zflatealg_codegen_order(4 + i)
        let mutable mut_bits = 0
        if sym < clen_bits.length() then { mut_bits = clen_bits[sym] }
        mut_w = zflatealg_write_bits_n(mut_w, mut_bits, 3)
        i = i + 1
    }
    i = 0
    while i < values.length() {
        let value = values[i]
        let mutable mut_code = 0
        if value >= 0 and value < clen_codes.length() then { mut_code = clen_codes[value] }
        let mutable mut_code_bits = 0
        if value >= 0 and value < clen_bits.length() then { mut_code_bits = clen_bits[value] }
        let mutable mut_extra = 0
        if i < extras.length() then { mut_extra = extras[i] }
        mut_w = zflatealg_write_bits_n(mut_w, mut_code, mut_code_bits)
        let mutable mut_extra_bits = 0
        if value == 16 then { mut_extra_bits = 2 }
        else if value == 17 then { mut_extra_bits = 3 }
        else if value == 18 then { mut_extra_bits = 7 }
        if mut_extra_bits > 0 then { mut_w = zflatealg_write_bits_n(mut_w, mut_extra, mut_extra_bits) }
        i = i + 1
    }
    return mut_w
}

function zflatealg_huffman_finish(w: ZigFlateBitWriter) -> ZigFlateBitWriter {
    let w1 = zflatealg_byte_align_blocks(w)
    return zflatealg_byte_align(w1)
}
