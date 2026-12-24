// X standard library: LZMA decoder primitives and stream state helpers from
// std.compress.lzma (module zlzmaalg).  Implements the real LZMA range
// decoder, bit-tree/len decoders, circular dictionary, header parsing, and
// decoder/decompressor buffer ownership.  Full compressed LZMA symbol
// decoding is layered above these primitives.

module zlzmaalg

import bytes
import errors
import math

record ZigLzmaProperties {
    lc: integer,
    lp: integer,
    pb: integer,
}

record ZigLzmaParams {
    properties: ZigLzmaProperties,
    dict_size: integer,
    unpacked_size: Option<integer>,
}

record ZigLzmaRangeDecoder {
    data: Bytes,
    pos: integer,
    range: integer,
    code: integer,
    n_read: integer,
}

record ZigLzmaBitTree {
    probs: [integer],
    num_bits: integer,
}

record ZigLzmaLenDecoder {
    choice: integer,
    choice2: integer,
    low_probs: [integer],
    mid_probs: [integer],
    high_probs: [integer],
}

record ZigLzmaCircularBuffer {
    buf: [integer],
    dict_size: integer,
    mem_limit: integer,
    cursor: integer,
    len: integer,
    output: Bytes,
}

record ZigLzmaVec2d {
    data: [integer],
    cols: integer,
}

record ZigLzmaDecode {
    properties: ZigLzmaProperties,
    literal_probs: ZigLzmaVec2d,
    pos_slot_decoder: [integer],
    align_decoder: [integer],
    pos_decoders: [integer],
    is_match: [integer],
    is_rep: [integer],
    is_rep_g0: [integer],
    is_rep_g1: [integer],
    is_rep_g2: [integer],
    is_rep_0long: [integer],
    state: integer,
    reps: [integer],
    len_decoder: ZigLzmaLenDecoder,
    rep_len_decoder: ZigLzmaLenDecoder,
}

record ZigLzmaDecompress {
    params: ZigLzmaParams,
    buffer: Bytes,
    input: Bytes,
    pos: integer,
    range_decoder: ZigLzmaRangeDecoder,
    decode: ZigLzmaDecode,
    unpacked_size: Option<integer>,
}

function if_fix_bit(value: boolean) -> integer {
    if value then { return 1 }
    return 0
}
function zlzmaalg_byte(data: Bytes, offset: integer) -> integer {
    when bytes.get(data, offset) is {
        Option.some(value: b) => { return b }
        Option.none => { return 0 }
    }
    return 0
}
function zlzmaalg_u32_be(data: Bytes, offset: integer) -> integer {
    return (zlzmaalg_byte(data, offset) << 24) | (zlzmaalg_byte(data, offset + 1) << 16) | (zlzmaalg_byte(data, offset + 2) << 8) | zlzmaalg_byte(data, offset + 3)
}
function zlzmaalg_u32_le(data: Bytes, offset: integer) -> integer {
    return zlzmaalg_byte(data, offset) | (zlzmaalg_byte(data, offset + 1) << 8) | (zlzmaalg_byte(data, offset + 2) << 16) | (zlzmaalg_byte(data, offset + 3) << 24)
}
function zlzmaalg_u64_le(data: Bytes, offset: integer) -> integer {
    let lo = zlzmaalg_u32_le(data, offset)
    let hi = zlzmaalg_u32_le(data, offset + 4)
    return math.wrapping_add(lo, math.wrapping_mul(hi, 4294967296))
}
function zlzmaalg_invalid(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function zlzmaalg_range_init_at(data: Bytes, offset: integer) -> Result<ZigLzmaRangeDecoder, Error> {
    if offset + 5 > bytes.length(data) then {
        return Result.error(problem: zlzmaalg_invalid("LZMA range coder header truncated"))
    }
    if zlzmaalg_byte(data, offset) != 0 then {
        return Result.error(problem: zlzmaalg_invalid("invalid LZMA range coder marker"))
    }
    let code = zlzmaalg_u32_be(data, offset + 1)
    let dec = ZigLzmaRangeDecoder(data: data, pos: offset + 5, range: 4294967295, code: code, n_read: 5)
    return Result.ok(value: dec)
}
function zlzmaalg_range_init(data: Bytes) -> Result<ZigLzmaRangeDecoder, Error> {
    return zlzmaalg_range_init_at(data, 0)
}
function zlzmaalg_range_init_counting(data: Bytes, offset: integer) -> Result<ZigLzmaRangeDecoder, Error> {
    return zlzmaalg_range_init_at(data, offset)
}
function zlzmaalg_range_is_finished(dec: ZigLzmaRangeDecoder) -> boolean {
    return dec.code == 0
}

function zlzmaalg_range_normalize(dec: ZigLzmaRangeDecoder) -> Result<ZigLzmaRangeDecoder, Error> {
    let mutable mut_dec = dec
    if mut_dec.range < 16777216 then {
        if mut_dec.pos >= bytes.length(mut_dec.data) then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "LZMA range coder input ended"))
        }
        let next_byte = zlzmaalg_byte(mut_dec.data, mut_dec.pos)
        mut_dec.range = (mut_dec.range << 8) & 4294967295
        mut_dec.code = ((mut_dec.code << 8) ^ next_byte) & 4294967295
        mut_dec.pos = mut_dec.pos + 1
        mut_dec.n_read = mut_dec.n_read + 1
    }
    return Result.ok(value: mut_dec)
}

function zlzmaalg_range_decode_bit(dec: ZigLzmaRangeDecoder, prob: integer) -> Result<(boolean, integer, ZigLzmaRangeDecoder), Error> {
    let bound = (dec.range >> 11) * prob
    let mutable mut_dec = ZigLzmaRangeDecoder(data: dec.data, pos: dec.pos, range: dec.range, code: dec.code, n_read: dec.n_read)
    let mutable mut_prob = prob
    let mutable mut_bit = false
    if mut_dec.code < bound then {
        mut_prob = prob + ((2048 - prob) >> 5)
        mut_dec.range = bound
        mut_bit = false
    } else {
        mut_prob = prob - (prob >> 5)
        mut_dec.code = mut_dec.code - bound
        mut_dec.range = mut_dec.range - bound
        mut_bit = true
    }
    let norm = zlzmaalg_range_normalize(mut_dec)
    when norm is {
        Result.ok(value: nd) => { return Result.ok(value: (mut_bit, mut_prob, nd)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: zlzmaalg_invalid("unreachable"))
}

function zlzmaalg_range_get(dec: ZigLzmaRangeDecoder, count: integer) -> Result<(integer, ZigLzmaRangeDecoder), Error> {
    let mutable mut_dec = dec
    let mutable mut_result = 0
    let mutable i = 0
    while i < count {
        mut_dec.range = mut_dec.range >> 1
        let mutable mut_bit = false
        if mut_dec.code >= mut_dec.range then {
            mut_dec.code = mut_dec.code - mut_dec.range
            mut_bit = true
        }
        let norm = zlzmaalg_range_normalize(mut_dec)
        when norm is {
            Result.ok(value: nd) => { mut_dec = nd }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let bit_int = if_fix_bit(mut_bit)
        mut_result = (mut_result << 1) | bit_int
        i = i + 1
    }
    return Result.ok(value: (mut_result, mut_dec))
}

function zlzmaalg_parse_tree(dec: ZigLzmaRangeDecoder, num_bits: integer, probs: [integer], offset: integer) -> Result<(integer, [integer], ZigLzmaRangeDecoder), Error> {
    let mutable mut_probs = probs
    let mutable mut_dec = dec
    let mutable mut_tmp = 1
    let mutable i = 0
    while i < num_bits {
        let idx = offset + mut_tmp
        let mutable mut_p = 1024
        if idx >= 0 and idx < mut_probs.length() then { mut_p = mut_probs[idx] }
        let res = zlzmaalg_range_decode_bit(mut_dec, mut_p)
        when res is {
            Result.ok(value: triple) => {
                let (bit, new_prob, nd) = triple
                mut_dec = nd
                if idx >= 0 and idx < mut_probs.length() then { mut_probs[idx] = new_prob }
                mut_tmp = (mut_tmp << 1) | if_fix_bit(bit)
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i = i + 1
    }
    return Result.ok(value: (mut_tmp - (1 << num_bits), mut_probs, mut_dec))
}

function zlzmaalg_parse_reverse_bit_tree(dec: ZigLzmaRangeDecoder, num_bits: integer, probs: [integer], offset: integer) -> Result<(integer, [integer], ZigLzmaRangeDecoder), Error> {
    let mutable mut_probs = probs
    let mutable mut_dec = dec
    let mutable mut_tmp = 1
    let mutable mut_result = 0
    let mutable i = 0
    while i < num_bits {
        let idx = offset + mut_tmp
        let mutable mut_p = 1024
        if idx >= 0 and idx < mut_probs.length() then { mut_p = mut_probs[idx] }
        let res = zlzmaalg_range_decode_bit(mut_dec, mut_p)
        when res is {
            Result.ok(value: triple) => {
                let (bit, new_prob, nd) = triple
                mut_dec = nd
                if idx >= 0 and idx < mut_probs.length() then { mut_probs[idx] = new_prob }
                let b = if_fix_bit(bit)
                mut_tmp = (mut_tmp << 1) | b
                mut_result = mut_result | (b << i)
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i = i + 1
    }
    return Result.ok(value: (mut_result, mut_probs, mut_dec))
}

function zlzmaalg_bittree_init(num_bits: integer) -> ZigLzmaBitTree {
    let count = 1 << num_bits
    let mutable mut_probs: [integer] = []
    let mutable i = 0
    while i < count {
        mut_probs.push(1024)
        i = i + 1
    }
    return ZigLzmaBitTree(probs: mut_probs, num_bits: num_bits)
}
function zlzmaalg_bittree_reset(tree: ZigLzmaBitTree) -> ZigLzmaBitTree {
    return zlzmaalg_bittree_init(tree.num_bits)
}
function zlzmaalg_bittree_parse_reverse(tree: ZigLzmaBitTree, dec: ZigLzmaRangeDecoder) -> Result<(integer, ZigLzmaBitTree, ZigLzmaRangeDecoder), Error> {
    let res = zlzmaalg_parse_reverse_bit_tree(dec, tree.num_bits, tree.probs, 0)
    when res is {
        Result.ok(value: triple) => {
            let (value, new_probs, nd) = triple
            return Result.ok(value: (value, ZigLzmaBitTree(probs: new_probs, num_bits: tree.num_bits), nd))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: zlzmaalg_invalid("unreachable"))
}

function zlzmaalg_fill_probs(count: integer, value: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < count {
        mut_out.push(value)
        i = i + 1
    }
    return mut_out
}
function zlzmaalg_len_decoder_init() -> ZigLzmaLenDecoder {
    return ZigLzmaLenDecoder(choice: 1024, choice2: 1024, low_probs: zlzmaalg_fill_probs(128, 1024), mid_probs: zlzmaalg_fill_probs(128, 1024), high_probs: zlzmaalg_fill_probs(256, 1024))
}
function zlzmaalg_len_decoder_reset(ld: ZigLzmaLenDecoder) -> ZigLzmaLenDecoder {
    return zlzmaalg_len_decoder_init()
}
function zlzmaalg_len_decoder_decode(ld: ZigLzmaLenDecoder, dec: ZigLzmaRangeDecoder, pos_state: integer) -> Result<(integer, ZigLzmaLenDecoder, ZigLzmaRangeDecoder), Error> {
    let res1 = zlzmaalg_range_decode_bit(dec, ld.choice)
    let mutable mut_ld = ld
    let mutable mut_dec = dec
    let mutable mut_value = 0
    let mutable mut_done = false
    when res1 is {
        Result.ok(value: t1) => {
            let (bit1, prob1, d1) = t1
            mut_ld.choice = prob1
            mut_dec = d1
            if not bit1 then {
                let tree = zlzmaalg_parse_tree(mut_dec, 3, mut_ld.low_probs, pos_state * 8)
                when tree is {
                    Result.ok(value: t2) => {
                        let (val2, lp, d2) = t2
                        mut_ld.low_probs = lp
                        mut_dec = d2
                        mut_value = val2
                        mut_done = true
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not mut_done then {
        let res2 = zlzmaalg_range_decode_bit(mut_dec, mut_ld.choice2)
        when res2 is {
            Result.ok(value: t3) => {
                let (bit2, prob2, d3) = t3
                mut_ld.choice2 = prob2
                mut_dec = d3
                if not bit2 then {
                    let tree2 = zlzmaalg_parse_tree(mut_dec, 3, mut_ld.mid_probs, pos_state * 8)
                    when tree2 is {
                        Result.ok(value: t4) => {
                            let (val4, mp, d4) = t4
                            mut_ld.mid_probs = mp
                            mut_dec = d4
                            mut_value = val4 + 8
                            mut_done = true
                        }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                } else {
                    let tree3 = zlzmaalg_parse_tree(mut_dec, 8, mut_ld.high_probs, 0)
                    when tree3 is {
                        Result.ok(value: t5) => {
                            let (val5, hp, d5) = t5
                            mut_ld.high_probs = hp
                            mut_dec = d5
                            mut_value = val5 + 16
                            mut_done = true
                        }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: (mut_value, mut_ld, mut_dec))
}

function zlzmaalg_circular_init(dict_size: integer, mem_limit: integer) -> ZigLzmaCircularBuffer {
    let empty: [integer] = []
    return ZigLzmaCircularBuffer(buf: empty, dict_size: dict_size, mem_limit: mem_limit, cursor: 0, len: 0, output: bytes.new())
}
function zlzmaalg_circular_get(cb: ZigLzmaCircularBuffer, index: integer) -> integer {
    if index >= 0 and index < cb.buf.length() then { return cb.buf[index] }
    return 0
}
function zlzmaalg_circular_set(cb: ZigLzmaCircularBuffer, index: integer, value: integer) -> Result<ZigLzmaCircularBuffer, Error> {
    if index < 0 or index >= cb.mem_limit then {
        return Result.error(problem: zlzmaalg_invalid("LZMA circular buffer index out of range"))
    }
    let mutable mut_buf = cb.buf
    while mut_buf.length() <= index { mut_buf.push(0) }
    mut_buf[index] = value
    return Result.ok(value: ZigLzmaCircularBuffer(buf: mut_buf, dict_size: cb.dict_size, mem_limit: cb.mem_limit, cursor: cb.cursor, len: cb.len, output: cb.output))
}
function zlzmaalg_circular_last_or(cb: ZigLzmaCircularBuffer, lit: integer) -> integer {
    if cb.len == 0 or cb.dict_size <= 0 then { return lit }
    let idx = (cb.dict_size + cb.cursor - 1) % cb.dict_size
    return zlzmaalg_circular_get(cb, idx)
}
function zlzmaalg_circular_last_n(cb: ZigLzmaCircularBuffer, dist: integer) -> Result<integer, Error> {
    if dist <= 0 or dist > cb.dict_size or dist > cb.len then {
        return Result.error(problem: zlzmaalg_invalid("LZMA match distance exceeds dictionary"))
    }
    let idx = (cb.dict_size + cb.cursor - dist) % cb.dict_size
    return Result.ok(value: zlzmaalg_circular_get(cb, idx))
}
function zlzmaalg_circular_append_literal(cb: ZigLzmaCircularBuffer, lit: integer) -> Result<ZigLzmaCircularBuffer, Error> {
    let set_res = zlzmaalg_circular_set(cb, cb.cursor, lit)
    let mutable mut_cb = cb
    when set_res is {
        Result.ok(value: nc) => { mut_cb = nc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    mut_cb.cursor = mut_cb.cursor + 1
    mut_cb.len = mut_cb.len + 1
    bytes.append(mut_cb.output, lit & 255)
    if mut_cb.cursor == mut_cb.dict_size then { mut_cb.cursor = 0 }
    return Result.ok(value: mut_cb)
}
function zlzmaalg_circular_append_lz(cb: ZigLzmaCircularBuffer, len: integer, dist: integer) -> Result<ZigLzmaCircularBuffer, Error> {
    if len < 0 then {
        return Result.error(problem: zlzmaalg_invalid("LZMA LZ length must be non-negative"))
    }
    if dist <= 0 or dist > cb.dict_size or dist > cb.len then {
        return Result.error(problem: zlzmaalg_invalid("LZMA LZ distance exceeds dictionary"))
    }
    let mutable mut_cb = cb
    let mutable mut_offset = (cb.dict_size + cb.cursor - dist) % cb.dict_size
    let mutable i = 0
    while i < len {
        let x = zlzmaalg_circular_get(mut_cb, mut_offset)
        let ap = zlzmaalg_circular_append_literal(mut_cb, x)
        when ap is {
            Result.ok(value: nx) => { mut_cb = nx }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        mut_offset = mut_offset + 1
        if mut_offset == mut_cb.dict_size then { mut_offset = 0 }
        i = i + 1
    }
    return Result.ok(value: mut_cb)
}
function zlzmaalg_circular_finish(cb: ZigLzmaCircularBuffer) -> Bytes {
    return cb.output
}
function zlzmaalg_circular_deinit(cb: ZigLzmaCircularBuffer) -> ZigLzmaCircularBuffer {
    return zlzmaalg_circular_init(cb.dict_size, cb.mem_limit)
}

function zlzmaalg_params_read_header(data: Bytes, offset: integer) -> Result<(ZigLzmaParams, integer), Error> {
    if offset + 13 > bytes.length(data) then {
        return Result.error(problem: zlzmaalg_invalid("LZMA header truncated"))
    }
    let props = zlzmaalg_byte(data, offset)
    if props >= 225 then {
        return Result.error(problem: zlzmaalg_invalid("invalid LZMA properties byte"))
    }
    let lc = props % 9
    let rest = props / 9
    let lp = rest % 5
    let pb = rest / 5
    let dict_provided = zlzmaalg_u32_le(data, offset + 1)
    let mutable mut_dict = dict_provided
    if mut_dict < 4096 then { mut_dict = 4096 }
    let unpacked_raw = zlzmaalg_u64_le(data, offset + 5)
    let mutable mut_size = Option.some(value: unpacked_raw)
    if unpacked_raw == -1 then { mut_size = Option.none }
    let p = ZigLzmaParams(properties: ZigLzmaProperties(lc: lc, lp: lp, pb: pb), dict_size: mut_dict, unpacked_size: mut_size)
    return Result.ok(value: (p, offset + 13))
}

function zlzmaalg_vec2d_init(value: integer, w: integer, h: integer) -> Result<ZigLzmaVec2d, Error> {
    if w < 0 or h < 0 then { return Result.error(problem: zlzmaalg_invalid("negative Vec2d dimension")) }
    let total = w * h
    let mutable mut_data: [integer] = []
    let mutable i = 0
    while i < total {
        mut_data.push(value)
        i = i + 1
    }
    return Result.ok(value: ZigLzmaVec2d(data: mut_data, cols: h))
}
function zlzmaalg_vec2d_fill(v: ZigLzmaVec2d, value: integer) -> ZigLzmaVec2d {
    let mutable mut_data = v.data
    let mutable i = 0
    while i < mut_data.length() {
        mut_data[i] = value
        i = i + 1
    }
    return ZigLzmaVec2d(data: mut_data, cols: v.cols)
}
function zlzmaalg_vec2d_deinit(v: ZigLzmaVec2d) -> ZigLzmaVec2d {
    let empty: [integer] = []
    return ZigLzmaVec2d(data: empty, cols: 0)
}

function zlzmaalg_decode_init(lc: integer, lp: integer, pb: integer) -> Result<ZigLzmaDecode, Error> {
    if lc < 0 or lc > 8 or lp < 0 or lp > 4 or pb < 0 or pb > 4 then {
        return Result.error(problem: zlzmaalg_invalid("invalid LZMA lc/lp/pb"))
    }
    let lv = zlzmaalg_vec2d_init(1024, 1 << (lc + lp), 768)
    let mutable mut_lp = ZigLzmaVec2d(data: [], cols: 0)
    when lv is {
        Result.ok(value: v) => { mut_lp = v }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let reps: [integer] = [0, 0, 0, 0]
    return Result.ok(value: ZigLzmaDecode(properties: ZigLzmaProperties(lc: lc, lp: lp, pb: pb), literal_probs: mut_lp, pos_slot_decoder: zlzmaalg_fill_probs(256, 1024), align_decoder: zlzmaalg_fill_probs(16, 1024), pos_decoders: zlzmaalg_fill_probs(115, 1024), is_match: zlzmaalg_fill_probs(192, 1024), is_rep: zlzmaalg_fill_probs(12, 1024), is_rep_g0: zlzmaalg_fill_probs(12, 1024), is_rep_g1: zlzmaalg_fill_probs(12, 1024), is_rep_g2: zlzmaalg_fill_probs(12, 1024), is_rep_0long: zlzmaalg_fill_probs(192, 1024), state: 0, reps: reps, len_decoder: zlzmaalg_len_decoder_init(), rep_len_decoder: zlzmaalg_len_decoder_init()))
}
function zlzmaalg_decode_reset_state(dec: ZigLzmaDecode, lc: integer, lp: integer, pb: integer) -> Result<ZigLzmaDecode, Error> {
    if lc < 0 or lc > 8 or lp < 0 or lp > 4 or pb < 0 or pb > 4 then {
        return Result.error(problem: zlzmaalg_invalid("invalid LZMA lc/lp/pb"))
    }
    let mutable mut_lit = dec.literal_probs
    if dec.properties.lc + dec.properties.lp != lc + lp then {
        let lv = zlzmaalg_vec2d_init(1024, 1 << (lc + lp), 768)
        when lv is {
            Result.ok(value: v) => { mut_lit = v }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else {
        let mutable d = mut_lit.data
        let mutable i = 0
        while i < d.length() { d[i] = 1024; i = i + 1 }
        mut_lit = ZigLzmaVec2d(data: d, cols: mut_lit.cols)
    }
    let reps: [integer] = [0, 0, 0, 0]
    return Result.ok(value: ZigLzmaDecode(properties: ZigLzmaProperties(lc: lc, lp: lp, pb: pb), literal_probs: mut_lit, pos_slot_decoder: zlzmaalg_fill_probs(256, 1024), align_decoder: zlzmaalg_fill_probs(16, 1024), pos_decoders: zlzmaalg_fill_probs(115, 1024), is_match: zlzmaalg_fill_probs(192, 1024), is_rep: zlzmaalg_fill_probs(12, 1024), is_rep_g0: zlzmaalg_fill_probs(12, 1024), is_rep_g1: zlzmaalg_fill_probs(12, 1024), is_rep_g2: zlzmaalg_fill_probs(12, 1024), is_rep_0long: zlzmaalg_fill_probs(192, 1024), state: 0, reps: reps, len_decoder: zlzmaalg_len_decoder_init(), rep_len_decoder: zlzmaalg_len_decoder_init()))
}
function zlzmaalg_decode_empty() -> ZigLzmaDecode {
    let empty: [integer] = []
    return ZigLzmaDecode(properties: ZigLzmaProperties(lc: 0, lp: 0, pb: 0), literal_probs: ZigLzmaVec2d(data: empty, cols: 0), pos_slot_decoder: empty, align_decoder: empty, pos_decoders: empty, is_match: empty, is_rep: empty, is_rep_g0: empty, is_rep_g1: empty, is_rep_g2: empty, is_rep_0long: empty, state: 0, reps: empty, len_decoder: ZigLzmaLenDecoder(choice: 0, choice2: 0, low_probs: empty, mid_probs: empty, high_probs: empty), rep_len_decoder: ZigLzmaLenDecoder(choice: 0, choice2: 0, low_probs: empty, mid_probs: empty, high_probs: empty))
}
function zlzmaalg_decode_deinit(dec: ZigLzmaDecode) -> ZigLzmaDecode {
    let empty: [integer] = []
    return ZigLzmaDecode(properties: ZigLzmaProperties(lc: 0, lp: 0, pb: 0), literal_probs: ZigLzmaVec2d(data: empty, cols: 0), pos_slot_decoder: empty, align_decoder: empty, pos_decoders: empty, is_match: empty, is_rep: empty, is_rep_g0: empty, is_rep_g1: empty, is_rep_g2: empty, is_rep_0long: empty, state: 0, reps: empty, len_decoder: ZigLzmaLenDecoder(choice: 0, choice2: 0, low_probs: empty, mid_probs: empty, high_probs: empty), rep_len_decoder: ZigLzmaLenDecoder(choice: 0, choice2: 0, low_probs: empty, mid_probs: empty, high_probs: empty))
}

function zlzmaalg_decompress_init_params(input: Bytes, buffer: Bytes, params: ZigLzmaParams) -> Result<ZigLzmaDecompress, Error> {
    let rdec_res = zlzmaalg_range_init(input)
    let mutable mut_rdec = ZigLzmaRangeDecoder(data: input, pos: 0, range: 0, code: 0, n_read: 0)
    when rdec_res is {
        Result.ok(value: rd) => { mut_rdec = rd }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let dec_res = zlzmaalg_decode_init(params.properties.lc, params.properties.lp, params.properties.pb)
    let mutable mut_dec = zlzmaalg_decode_empty()
    when dec_res is {
        Result.ok(value: d) => { mut_dec = d }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: ZigLzmaDecompress(params: params, buffer: buffer, input: input, pos: mut_rdec.pos, range_decoder: mut_rdec, decode: mut_dec, unpacked_size: params.unpacked_size))
}
function zlzmaalg_decompress_init_options(input: Bytes, buffer: Bytes) -> Result<ZigLzmaDecompress, Error> {
    let hdr = zlzmaalg_params_read_header(input, 0)
    let mutable mut_params = ZigLzmaParams(properties: ZigLzmaProperties(lc: 0, lp: 0, pb: 0), dict_size: 4096, unpacked_size: Option.none)
    let mutable mut_offset = 0
    when hdr is {
        Result.ok(value: pair) => {
            let (p, off) = pair
            mut_params = p
            mut_offset = off
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let rdec_res = zlzmaalg_range_init_at(input, mut_offset)
    let mutable mut_rdec = ZigLzmaRangeDecoder(data: input, pos: mut_offset, range: 0, code: 0, n_read: 0)
    when rdec_res is {
        Result.ok(value: rd) => { mut_rdec = rd }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let dec_res = zlzmaalg_decode_init(mut_params.properties.lc, mut_params.properties.lp, mut_params.properties.pb)
    let mutable mut_dec = zlzmaalg_decode_empty()
    when dec_res is {
        Result.ok(value: d) => { mut_dec = d }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: ZigLzmaDecompress(params: mut_params, buffer: buffer, input: input, pos: mut_rdec.pos, range_decoder: mut_rdec, decode: mut_dec, unpacked_size: mut_params.unpacked_size))
}
function zlzmaalg_decompress_take_buffer(d: ZigLzmaDecompress) -> (Bytes, ZigLzmaDecompress) {
    let taken = d.buffer
    let empty = bytes.new()
    let nd = ZigLzmaDecompress(params: d.params, buffer: empty, input: d.input, pos: d.pos, range_decoder: d.range_decoder, decode: d.decode, unpacked_size: d.unpacked_size)
    return (taken, nd)
}
function zlzmaalg_decompress_deinit(d: ZigLzmaDecompress) -> ZigLzmaDecompress {
    let empty = bytes.new()
    let mutable mut_rdec = d.range_decoder
    let mutable mut_dec = d.decode
    let nd = ZigLzmaDecompress(params: d.params, buffer: empty, input: empty, pos: 0, range_decoder: mut_rdec, decode: mut_dec, unpacked_size: Option.none)
    return nd
}

record ZigLzmaLinearBuffer {
    data: [integer],
    output: Bytes,
    len: integer,
    dict_size: integer,
    mem_limit: integer,
}

function zlzmaalg_linear_init(dict_size: integer, mem_limit: integer) -> ZigLzmaLinearBuffer {
    let empty: [integer] = []
    return ZigLzmaLinearBuffer(data: empty, output: bytes.new(), len: 0, dict_size: dict_size, mem_limit: mem_limit)
}
function zlzmaalg_linear_reset_dict(buf: ZigLzmaLinearBuffer) -> ZigLzmaLinearBuffer {
    let empty: [integer] = []
    return ZigLzmaLinearBuffer(data: empty, output: buf.output, len: 0, dict_size: buf.dict_size, mem_limit: buf.mem_limit)
}
function zlzmaalg_linear_finish(buf: ZigLzmaLinearBuffer) -> Bytes {
    return buf.output
}
function zlzmaalg_linear_last_or(buf: ZigLzmaLinearBuffer, lit: integer) -> integer {
    if buf.len == 0 or buf.data.length() == 0 then { return lit }
    return buf.data[buf.data.length() - 1]
}
function zlzmaalg_linear_last_n(buf: ZigLzmaLinearBuffer, dist: integer) -> Result<integer, Error> {
    if dist <= 0 or dist > buf.data.length() then {
        return Result.error(problem: zlzmaalg_invalid("LZMA match distance exceeds dictionary"))
    }
    if buf.dict_size > 0 and dist > buf.dict_size then {
        return Result.error(problem: zlzmaalg_invalid("LZMA match distance exceeds dictionary"))
    }
    return Result.ok(value: buf.data[buf.data.length() - dist])
}
function zlzmaalg_linear_append_literal(buf: ZigLzmaLinearBuffer, byte: integer) -> Result<ZigLzmaLinearBuffer, Error> {
    if buf.mem_limit > 0 and buf.len >= buf.mem_limit then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "LZMA accumulation memory limit exceeded"))
    }
    let mutable mut_data = buf.data
    let mutable mut_out = buf.output
    let b = byte & 255
    mut_data.push(b)
    bytes.append(mut_out, b)
    return Result.ok(value: ZigLzmaLinearBuffer(data: mut_data, output: mut_out, len: buf.len + 1, dict_size: buf.dict_size, mem_limit: buf.mem_limit))
}
function zlzmaalg_linear_append_lz(buf: ZigLzmaLinearBuffer, length: integer, dist: integer) -> Result<ZigLzmaLinearBuffer, Error> {
    if length < 0 then {
        return Result.error(problem: zlzmaalg_invalid("LZMA LZ length must be non-negative"))
    }
    if dist <= 0 or dist > buf.data.length() then {
        return Result.error(problem: zlzmaalg_invalid("LZMA LZ distance exceeds dictionary"))
    }
    if buf.dict_size > 0 and dist > buf.dict_size then {
        return Result.error(problem: zlzmaalg_invalid("LZMA LZ distance exceeds dictionary"))
    }
    if buf.mem_limit > 0 and buf.len + length > buf.mem_limit then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "LZMA accumulation memory limit exceeded"))
    }
    let mutable mut_data = buf.data
    let mutable mut_out = buf.output
    let mutable mut_i = 0
    while mut_i < length {
        let idx = mut_data.length() - dist
        if idx < 0 or idx >= mut_data.length() then {
            return Result.error(problem: zlzmaalg_invalid("LZMA LZ distance exceeds dictionary"))
        }
        let x = mut_data[idx] & 255
        mut_data.push(x)
        bytes.append(mut_out, x)
        mut_i = mut_i + 1
    }
    return Result.ok(value: ZigLzmaLinearBuffer(data: mut_data, output: mut_out, len: buf.len + length, dict_size: buf.dict_size, mem_limit: buf.mem_limit))
}

function zlzmaalg_decode_prob(rd_in: ZigLzmaRangeDecoder, probs: [integer], idx: integer) -> Result<(boolean, ZigLzmaRangeDecoder), Error> {
    let mutable mut_p = 1024
    if idx >= 0 and idx < probs.length() then { mut_p = probs[idx] }
    let res = zlzmaalg_range_decode_bit(rd_in, mut_p)
    when res is {
        Result.ok(value: triple) => {
            let (bit, new_prob, nrd) = triple
            let mutable mut_probs = probs
            if idx >= 0 and idx < mut_probs.length() then { mut_probs[idx] = new_prob }
            return Result.ok(value: (bit, nrd))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: zlzmaalg_invalid("range decode failed"))
}

function zlzmaalg_decode_tree(rd_in: ZigLzmaRangeDecoder, num_bits: integer, probs: [integer], offset: integer) -> Result<(integer, ZigLzmaRangeDecoder), Error> {
    let mutable mut_rd = rd_in
    let mutable mut_tmp = 1
    let mutable mut_i = 0
    while mut_i < num_bits {
        let idx = offset + mut_tmp
        let rb = zlzmaalg_decode_prob(mut_rd, probs, idx)
        let mutable mut_bit = 0
        when rb is {
            Result.ok(value: p) => {
                let (bit, nrd) = p
                mut_bit = if_fix_bit(bit)
                mut_rd = nrd
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        mut_tmp = (mut_tmp << 1) | mut_bit
        mut_i = mut_i + 1
    }
    return Result.ok(value: (mut_tmp - (1 << num_bits), mut_rd))
}

function zlzmaalg_decode_reverse_tree(rd_in: ZigLzmaRangeDecoder, num_bits: integer, probs: [integer], offset: integer) -> Result<(integer, ZigLzmaRangeDecoder), Error> {
    let mutable mut_rd = rd_in
    let mutable mut_tmp = 1
    let mutable mut_result = 0
    let mutable mut_i = 0
    while mut_i < num_bits {
        let idx = offset + mut_tmp
        let rb = zlzmaalg_decode_prob(mut_rd, probs, idx)
        let mutable mut_bit = 0
        when rb is {
            Result.ok(value: p) => {
                let (bit, nrd) = p
                mut_bit = if_fix_bit(bit)
                mut_rd = nrd
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        mut_tmp = (mut_tmp << 1) | mut_bit
        mut_result = mut_result | (mut_bit << mut_i)
        mut_i = mut_i + 1
    }
    return Result.ok(value: (mut_result, mut_rd))
}

function zlzmaalg_decode_distance(rd_in: ZigLzmaRangeDecoder, length: integer, pos_slot_probs: [integer], align_probs: [integer], pos_decoders: [integer]) -> Result<(integer, ZigLzmaRangeDecoder), Error> {
    let mutable mut_len_state = length
    if length > 3 then { mut_len_state = 3 }
    let slot_res = zlzmaalg_decode_tree(rd_in, 6, pos_slot_probs, mut_len_state * 64)
    let mutable mut_rd = rd_in
    let mutable mut_pos_slot = 0
    when slot_res is {
        Result.ok(value: p) => { let (v, nrd) = p; mut_pos_slot = v; mut_rd = nrd }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if mut_pos_slot < 4 then {
        return Result.ok(value: (mut_pos_slot, mut_rd))
    }
    let num_direct_bits = (mut_pos_slot >> 1) - 1
    let mutable mut_result = (2 ^ (mut_pos_slot & 1)) << num_direct_bits
    if mut_pos_slot < 14 then {
        let rev_res = zlzmaalg_decode_reverse_tree(mut_rd, num_direct_bits, pos_decoders, mut_result - mut_pos_slot)
        when rev_res is {
            Result.ok(value: p) => { let (v, nrd) = p; mut_result = mut_result + v; mut_rd = nrd }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else {
        let direct_res = zlzmaalg_range_get(mut_rd, num_direct_bits - 4)
        when direct_res is {
            Result.ok(value: p) => { let (v, nrd) = p; mut_result = mut_result + (v << 4); mut_rd = nrd }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let align_res = zlzmaalg_decode_reverse_tree(mut_rd, 4, align_probs, 0)
        when align_res is {
            Result.ok(value: p) => { let (v, nrd) = p; mut_result = mut_result + v; mut_rd = nrd }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: (mut_result & 4294967295, mut_rd))
}

function zlzmaalg_decode_process(d_in: ZigLzmaDecode, rd_in: ZigLzmaRangeDecoder, buf_in: ZigLzmaLinearBuffer) -> Result<(ZigLzmaDecode, ZigLzmaRangeDecoder, ZigLzmaLinearBuffer, string), Error> {
    let mutable mut_d = d_in
    let mutable mut_rd = rd_in
    let mutable mut_buf = buf_in
    let pos_state = mut_buf.len & ((1 << mut_d.properties.pb) - 1)
    let match_idx = (mut_d.state << 4) + pos_state
    let is_match_res = zlzmaalg_decode_prob(mut_rd, mut_d.is_match, match_idx)
    let mutable mut_is_match = false
    when is_match_res is {
        Result.ok(value: p) => { let (b, nrd) = p; mut_is_match = b; mut_rd = nrd }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not mut_is_match then {
        let prev_byte = zlzmaalg_linear_last_or(mut_buf, 0)
        let lit_state = ((mut_buf.len & ((1 << mut_d.properties.lp) - 1)) << mut_d.properties.lc) + (prev_byte >> (8 - mut_d.properties.lc))
        let probs = mut_d.literal_probs.data
        let row = lit_state * mut_d.literal_probs.cols
        let mutable mut_result = 1
        if mut_d.state >= 7 then {
            let mb_res = zlzmaalg_linear_last_n(mut_buf, mut_d.reps[0] + 1)
            let mutable mut_match_byte = 0
            when mb_res is {
                Result.ok(value: v) => { mut_match_byte = v }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let mutable mut_mb_loop = true
            while mut_result < 256 and mut_mb_loop {
                let match_bit = (mut_match_byte >> 7) & 1
                mut_match_byte = mut_match_byte << 1
                let bit_res = zlzmaalg_decode_prob(mut_rd, probs, row + ((1 + match_bit) << 8) + mut_result)
                let mutable mut_b = 0
                when bit_res is {
                    Result.ok(value: p) => { let (b, nrd) = p; mut_b = if_fix_bit(b); mut_rd = nrd }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                mut_result = (mut_result << 1) | mut_b
                if match_bit != mut_b then { mut_mb_loop = false }
            }
        }
        while mut_result < 256 {
            let bit_res = zlzmaalg_decode_prob(mut_rd, probs, row + mut_result)
            let mutable mut_b = 0
            when bit_res is {
                Result.ok(value: p) => { let (b, nrd) = p; mut_b = if_fix_bit(b); mut_rd = nrd }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            mut_result = (mut_result << 1) | mut_b
        }
        let byte = mut_result - 256
        let ap = zlzmaalg_linear_append_literal(mut_buf, byte)
        when ap is {
            Result.ok(value: nb) => { mut_buf = nb }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if mut_d.state < 4 then { mut_d.state = 0 }
        else if mut_d.state < 10 then { mut_d.state = mut_d.state - 3 }
        else { mut_d.state = mut_d.state - 6 }
        return Result.ok(value: (mut_d, mut_rd, mut_buf, "more"))
    }
    let rep_res = zlzmaalg_decode_prob(mut_rd, mut_d.is_rep, mut_d.state)
    let mutable mut_is_rep = false
    when rep_res is {
        Result.ok(value: p) => { let (b, nrd) = p; mut_is_rep = b; mut_rd = nrd }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable mut_len = 0
    if mut_is_rep then {
        let g0_res = zlzmaalg_decode_prob(mut_rd, mut_d.is_rep_g0, mut_d.state)
        let mutable mut_g0 = false
        when g0_res is {
            Result.ok(value: p) => { let (b, nrd) = p; mut_g0 = b; mut_rd = nrd }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let mutable mut_short_rep = false
        if not mut_g0 then {
            let r0_res = zlzmaalg_decode_prob(mut_rd, mut_d.is_rep_0long, (mut_d.state << 4) + pos_state)
            let mutable mut_r0 = false
            when r0_res is {
                Result.ok(value: p) => { let (b, nrd) = p; mut_r0 = b; mut_rd = nrd }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if not mut_r0 then {
                mut_short_rep = true
            }
        } else {
            let g1_res = zlzmaalg_decode_prob(mut_rd, mut_d.is_rep_g1, mut_d.state)
            let mutable mut_g1 = false
            when g1_res is {
                Result.ok(value: p) => { let (b, nrd) = p; mut_g1 = b; mut_rd = nrd }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let mutable mut_idx = 1
            if mut_g1 then {
                let g2_res = zlzmaalg_decode_prob(mut_rd, mut_d.is_rep_g2, mut_d.state)
                let mutable mut_g2 = false
                when g2_res is {
                    Result.ok(value: p) => { let (b, nrd) = p; mut_g2 = b; mut_rd = nrd }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if not mut_g2 then { mut_idx = 2 } else { mut_idx = 3 }
            }
            let mutable mut_rep_arr = mut_d.reps
            let dist_val = mut_rep_arr[mut_idx]
            let mutable mut_ri = mut_idx
            while mut_ri > 0 {
                mut_rep_arr[mut_ri] = mut_rep_arr[mut_ri - 1]
                mut_ri = mut_ri - 1
            }
            mut_rep_arr[0] = dist_val
            mut_d.reps = mut_rep_arr
        }
        if mut_short_rep then {
            if mut_d.state < 7 then { mut_d.state = 9 } else { mut_d.state = 11 }
            let dist = mut_d.reps[0] + 1
            let lz = zlzmaalg_linear_append_lz(mut_buf, 1, dist)
            when lz is {
                Result.ok(value: nb) => { mut_buf = nb }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            return Result.ok(value: (mut_d, mut_rd, mut_buf, "more"))
        }
        let len_res = zlzmaalg_len_decoder_decode(mut_d.rep_len_decoder, mut_rd, pos_state)
        when len_res is {
            Result.ok(value: t) => {
                let (v, nld, nrd) = t
                mut_len = v
                mut_d.rep_len_decoder = nld
                mut_rd = nrd
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if mut_d.state < 7 then { mut_d.state = 8 } else { mut_d.state = 11 }
    } else {
        let mutable mut_rep_arr = mut_d.reps
        mut_rep_arr[3] = mut_rep_arr[2]
        mut_rep_arr[2] = mut_rep_arr[1]
        mut_rep_arr[1] = mut_rep_arr[0]
        mut_d.reps = mut_rep_arr
        let len_res = zlzmaalg_len_decoder_decode(mut_d.len_decoder, mut_rd, pos_state)
        when len_res is {
            Result.ok(value: t) => {
                let (v, nld, nrd) = t
                mut_len = v
                mut_d.len_decoder = nld
                mut_rd = nrd
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if mut_d.state < 7 then { mut_d.state = 7 } else { mut_d.state = 10 }
        let dist_res = zlzmaalg_decode_distance(mut_rd, mut_len, mut_d.pos_slot_decoder, mut_d.align_decoder, mut_d.pos_decoders)
        when dist_res is {
            Result.ok(value: p) => {
                let (dv, nrd) = p
                mut_rd = nrd
                let mutable mut_rep_arr2 = mut_d.reps
                mut_rep_arr2[0] = dv
                mut_d.reps = mut_rep_arr2
                if dv == 4294967295 then {
                    if zlzmaalg_range_is_finished(mut_rd) then {
                        return Result.ok(value: (mut_d, mut_rd, mut_buf, "finished"))
                    }
                    return Result.error(problem: zlzmaalg_invalid("CorruptInput"))
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    mut_len = mut_len + 2
    let dist = mut_d.reps[0] + 1
    let lz = zlzmaalg_linear_append_lz(mut_buf, mut_len, dist)
    when lz is {
        Result.ok(value: nb) => { mut_buf = nb }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: (mut_d, mut_rd, mut_buf, "more"))
}

function zlzmaalg_decompress(input: Bytes, offset: integer, params: ZigLzmaParams, max_output: integer = 0) -> Result<(Bytes, integer), Error> {
    let rdec_res = zlzmaalg_range_init_at(input, offset)
    let mutable mut_rd = ZigLzmaRangeDecoder(data: input, pos: offset, range: 0, code: 0, n_read: 0)
    when rdec_res is {
        Result.ok(value: rd) => { mut_rd = rd }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let dec_res = zlzmaalg_decode_init(params.properties.lc, params.properties.lp, params.properties.pb)
    let mutable mut_dec = zlzmaalg_decode_empty()
    when dec_res is {
        Result.ok(value: d) => { mut_dec = d }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable mut_buf = zlzmaalg_linear_init(params.dict_size, max_output)
    let mutable mut_done = false
    let mutable mut_guard = 0
    while not mut_done {
        mut_guard = mut_guard + 1
        if mut_guard > 100000000 then {
            return Result.error(problem: zlzmaalg_invalid("LZMA decode step limit exceeded"))
        }
        when params.unpacked_size is {
            Option.some(value: target) => {
                if mut_buf.len >= target then { mut_done = true }
            }
            Option.none => {
                if zlzmaalg_range_is_finished(mut_rd) then { mut_done = true }
            }
        }
        if not mut_done then {
            let pr = zlzmaalg_decode_process(mut_dec, mut_rd, mut_buf)
            when pr is {
                Result.ok(value: quad) => {
                    let (nd, nrd, nbuf, status) = quad
                    mut_dec = nd
                    mut_rd = nrd
                    mut_buf = nbuf
                    if status == "finished" then { mut_done = true }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        when params.unpacked_size is {
            Option.some(value: target) => {
                if mut_buf.len > target then {
                    return Result.error(problem: zlzmaalg_invalid("DecompressedSizeMismatch"))
                }
            }
            Option.none => { }
        }
    }
    let out = zlzmaalg_linear_finish(mut_buf)
    when params.unpacked_size is {
        Option.some(value: target) => {
            if bytes.length(out) != target then {
                return Result.error(problem: zlzmaalg_invalid("DecompressedSizeMismatch"))
            }
        }
        Option.none => { }
    }
    return Result.ok(value: (out, mut_rd.pos))
}

function zlzmaalg_decompress_alone(input: Bytes, max_output: integer = 0) -> Result<(Bytes, integer), Error> {
    let hdr = zlzmaalg_params_read_header(input, 0)
    let mutable mut_params = ZigLzmaParams(properties: ZigLzmaProperties(lc: 0, lp: 0, pb: 0), dict_size: 4096, unpacked_size: Option.none)
    let mutable mut_offset = 0
    when hdr is {
        Result.ok(value: pair) => {
            let (p, off) = pair
            mut_params = p
            mut_offset = off
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return zlzmaalg_decompress(input, mut_offset, mut_params, max_output)
}
