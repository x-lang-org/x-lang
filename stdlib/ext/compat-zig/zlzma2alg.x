// X standard library: LZMA2 accumulation buffer, uncompressed-chunk decoder,
// and XZ stream header/buffer ownership helpers (module zlzma2alg).

module zlzma2alg

import bytes
import crypto
import errors
import hash
import zlzmaalg

record ZigLzma2AccumBuffer {
    buf: [integer],
    memlimit: integer,
    len: integer,
}

record ZigLzma2Decode {
    lzma_decode: ZigLzmaDecode,
}

record ZigXzDecompress {
    data: Bytes,
    buffer: Bytes,
    check_type: integer,
    pos: integer,
}

function zlzma2alg_invalid(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function zlzma2alg_accum_init(memlimit: integer) -> ZigLzma2AccumBuffer {
    let empty: [integer] = []
    return ZigLzma2AccumBuffer(buf: empty, memlimit: memlimit, len: 0)
}
function zlzma2alg_accum_append_byte(cb: ZigLzma2AccumBuffer, byte: integer) -> Result<ZigLzma2AccumBuffer, Error> {
    let mutable mut_buf = cb.buf
    mut_buf.push(byte & 255)
    return Result.ok(value: ZigLzma2AccumBuffer(buf: mut_buf, memlimit: cb.memlimit, len: cb.len + 1))
}
function zlzma2alg_accum_reset(cb: ZigLzma2AccumBuffer) -> (ZigLzma2AccumBuffer, Bytes) {
    let out = bytes.new()
    let mutable mut_out = out
    let mutable i = 0
    while i < cb.buf.length() {
        bytes.append(mut_out, cb.buf[i])
        i = i + 1
    }
    let empty: [integer] = []
    return (ZigLzma2AccumBuffer(buf: empty, memlimit: cb.memlimit, len: 0), mut_out)
}
function zlzma2alg_accum_last_or(cb: ZigLzma2AccumBuffer, lit: integer) -> integer {
    if cb.buf.length() == 0 then { return lit }
    return cb.buf[cb.buf.length() - 1]
}
function zlzma2alg_accum_last_n(cb: ZigLzma2AccumBuffer, dist: integer) -> Result<integer, Error> {
    let n = cb.buf.length()
    if dist <= 0 or dist > n then { return Result.error(problem: zlzma2alg_invalid("LZMA2 distance exceeds accumulated buffer")) }
    return Result.ok(value: cb.buf[n - dist])
}
function zlzma2alg_accum_append_literal(cb: ZigLzma2AccumBuffer, lit: integer) -> Result<ZigLzma2AccumBuffer, Error> {
    if cb.len >= cb.memlimit then {
        return Result.error(problem: zlzma2alg_invalid("LZMA2 accumulation memory limit exceeded"))
    }
    let mutable mut_buf = cb.buf
    mut_buf.push(lit & 255)
    return Result.ok(value: ZigLzma2AccumBuffer(buf: mut_buf, memlimit: cb.memlimit, len: cb.len + 1))
}
function zlzma2alg_accum_append_lz(cb: ZigLzma2AccumBuffer, len: integer, dist: integer) -> Result<ZigLzma2AccumBuffer, Error> {
    let initial_len = cb.buf.length()
    if len < 0 then { return Result.error(problem: zlzma2alg_invalid("LZMA2 LZ length must be non-negative")) }
    if dist <= 0 or dist > initial_len then { return Result.error(problem: zlzma2alg_invalid("LZMA2 LZ distance exceeds buffer")) }
    if cb.len >= cb.memlimit or cb.len + len > cb.memlimit then {
        return Result.error(problem: zlzma2alg_invalid("LZMA2 accumulation memory limit exceeded"))
    }
    let mutable mut_buf = cb.buf
    let mutable i = 0
    while i < len {
        let idx = mut_buf.length() - dist
        let v = mut_buf[idx]
        mut_buf.push(v)
        i = i + 1
    }
    return Result.ok(value: ZigLzma2AccumBuffer(buf: mut_buf, memlimit: cb.memlimit, len: cb.len + len))
}
function zlzma2alg_accum_finish(cb: ZigLzma2AccumBuffer) -> (ZigLzma2AccumBuffer, Bytes) {
    let out = bytes.new()
    let mutable mut_out = out
    let mutable i = 0
    while i < cb.buf.length() {
        bytes.append(mut_out, cb.buf[i])
        i = i + 1
    }
    let empty: [integer] = []
    return (ZigLzma2AccumBuffer(buf: empty, memlimit: cb.memlimit, len: cb.len), mut_out)
}
function zlzma2alg_accum_deinit(cb: ZigLzma2AccumBuffer) -> ZigLzma2AccumBuffer {
    return zlzma2alg_accum_init(cb.memlimit)
}

function zlzma2alg_decode_init() -> ZigLzma2Decode {
    let res = zlzmaalg.decode_init(0, 0, 0)
    let mutable mut_dec = zlzmaalg.decode_empty()
    when res is {
        Result.ok(value: d) => { mut_dec = d }
        Result.error(problem: e) => { let ignored = e.code }
    }
    return ZigLzma2Decode(lzma_decode: mut_dec)
}
function zlzma2alg_decode_deinit(d: ZigLzma2Decode) -> ZigLzma2Decode {
    return zlzma2alg_decode_init()
}
function zlzma2alg_byte(data: Bytes, offset: integer) -> integer {
    when bytes.get(data, offset) is {
        Option.some(value: b) => { return b }
        Option.none => { return 0 }
    }
    return 0
}

function zlzma2alg_read_u16_be(data: Bytes, offset: integer) -> integer {
    return (zlzma2alg_byte(data, offset) << 8) + zlzma2alg_byte(data, offset + 1)
}
function zlzma2alg_read_u32_le(data: Bytes, offset: integer) -> integer {
    return zlzma2alg_byte(data, offset) | (zlzma2alg_byte(data, offset + 1) << 8) | (zlzma2alg_byte(data, offset + 2) << 16) | (zlzma2alg_byte(data, offset + 3) << 24)
}
function zlzma2alg_read_varint(data: Bytes, pos_in: integer, limit: integer) -> Result<(integer, integer), Error> {
    let mutable mut_pos = pos_in
    let mutable mut_value = 0
    let mutable mut_shift = 0
    let mutable mut_done = false
    let mutable mut_count = 0
    while not mut_done {
        if mut_pos >= limit or mut_count >= 10 then {
            return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
        }
        let b = zlzma2alg_byte(data, mut_pos)
        mut_pos = mut_pos + 1
        mut_count = mut_count + 1
        let part = b & 127
        if mut_shift >= 63 and part != 0 then {
            return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
        }
        mut_value = mut_value | (part << mut_shift)
        if (b & 128) == 0 then {
            mut_done = true
        } else {
            mut_shift = mut_shift + 7
            if mut_shift > 63 then {
                return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
            }
        }
    }
    return Result.ok(value: (mut_value, mut_pos))
}

function zlzma2alg_decode_decompress(d: ZigLzma2Decode, data: Bytes, offset: integer, max_output: integer = 0) -> Result<(ZigLzma2Decode, Bytes, integer), Error> {
    let buf_init = zlzmaalg.linear_init(0, max_output)
    let mutable mut_buf = buf_init
    let mutable mut_ld = d.lzma_decode
    let mutable mut_pos = offset
    let mutable mut_stopped = false
    let mutable mut_guard = 0
    while not mut_stopped {
        mut_guard = mut_guard + 1
        if mut_guard > 1000000 then {
            return Result.error(problem: zlzma2alg_invalid("LZMA2 chunk limit exceeded"))
        }
        if mut_pos >= bytes.length(data) then {
            return Result.error(problem: zlzma2alg_invalid("LZMA2 stream input truncated"))
        }
        let status = zlzma2alg_byte(data, mut_pos)
        mut_pos = mut_pos + 1
        if status == 0 then {
            mut_stopped = true
        } else if status == 1 or status == 2 then {
            if mut_pos + 2 > bytes.length(data) then {
                return Result.error(problem: zlzma2alg_invalid("LZMA2 uncompressed chunk header truncated"))
            }
            let size = zlzma2alg_read_u16_be(data, mut_pos) + 1
            mut_pos = mut_pos + 2
            if mut_pos + size > bytes.length(data) then {
                return Result.error(problem: zlzma2alg_invalid("LZMA2 uncompressed chunk data truncated"))
            }
            if status == 1 then {
                mut_buf = zlzmaalg.linear_reset_dict(mut_buf)
            }
            let mutable i = 0
            while i < size {
                if max_output > 0 and bytes.length(mut_buf.output) >= max_output then {
                    return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "LZMA2 accumulation memory limit exceeded"))
                }
                let ap = zlzmaalg.linear_append_literal(mut_buf, zlzma2alg_byte(data, mut_pos + i))
                when ap is {
                    Result.ok(value: nb) => { mut_buf = nb }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                i = i + 1
            }
            mut_pos = mut_pos + size
        } else if (status & 128) != 0 then {
            let reset_bits = (status >> 5) & 3
            let reset_dict = reset_bits == 3
            let reset_state = reset_bits != 0
            let reset_props = reset_bits >= 2
            if mut_pos + 2 > bytes.length(data) then {
                return Result.error(problem: zlzma2alg_invalid("LZMA2 compressed chunk header truncated"))
            }
            let unpacked_size = (((status & 31) << 16) | zlzma2alg_read_u16_be(data, mut_pos)) + 1
            mut_pos = mut_pos + 2
            if mut_pos + 2 > bytes.length(data) then {
                return Result.error(problem: zlzma2alg_invalid("LZMA2 compressed chunk header truncated"))
            }
            let packed_size = zlzma2alg_read_u16_be(data, mut_pos) + 1
            mut_pos = mut_pos + 2
            if reset_dict then {
                mut_buf = zlzmaalg.linear_reset_dict(mut_buf)
            }
            if reset_props then {
                if mut_pos >= bytes.length(data) then {
                    return Result.error(problem: zlzma2alg_invalid("LZMA2 properties byte truncated"))
                }
                let props = zlzma2alg_byte(data, mut_pos)
                mut_pos = mut_pos + 1
                if props >= 225 then {
                    return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
                }
                let lc = props % 9
                let rest = props / 9
                let lp = rest % 5
                let pb = rest / 5
                if lc + lp > 4 then {
                    return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
                }
                let rr = zlzmaalg.decode_reset_state(mut_ld, lc, lp, pb)
                when rr is {
                    Result.ok(value: nd) => { mut_ld = nd }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            } else if reset_state then {
                let rr = zlzmaalg.decode_reset_state(mut_ld, mut_ld.properties.lc, mut_ld.properties.lp, mut_ld.properties.pb)
                when rr is {
                    Result.ok(value: nd) => { mut_ld = nd }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            let chunk_start = mut_pos
            if chunk_start + packed_size > bytes.length(data) then {
                return Result.error(problem: zlzma2alg_invalid("LZMA2 compressed chunk data truncated"))
            }
            let chunk_data = bytes.slice(data, chunk_start, chunk_start + packed_size)
            let rd_res = zlzmaalg.range_init_at(chunk_data, 0)
            let mutable mut_rd = ZigLzmaRangeDecoder(data: chunk_data, pos: 0, range: 0, code: 0, n_read: 0)
            when rd_res is {
                Result.ok(value: rd) => { mut_rd = rd }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let expected_unpacked_size = mut_buf.len + unpacked_size
            let mutable mut_finished = false
            let mutable mut_steps = 0
            while mut_buf.len < expected_unpacked_size and not mut_finished {
                mut_steps = mut_steps + 1
                if mut_steps > 100000000 then {
                    return Result.error(problem: zlzma2alg_invalid("LZMA2 decode step limit exceeded"))
                }
                if max_output > 0 and bytes.length(mut_buf.output) >= max_output then {
                    return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "LZMA2 accumulation memory limit exceeded"))
                }
                let pr = zlzmaalg.decode_process(mut_ld, mut_rd, mut_buf)
                when pr is {
                    Result.ok(value: quad) => {
                        let (nd, nrd, nbuf, pstatus) = quad
                        mut_ld = nd
                        mut_rd = nrd
                        mut_buf = nbuf
                        if max_output > 0 and bytes.length(mut_buf.output) > max_output then {
                            return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "LZMA2 accumulation memory limit exceeded"))
                        }
                        if pstatus == "finished" then { mut_finished = true }
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            if mut_buf.len != expected_unpacked_size then {
                return Result.error(problem: zlzma2alg_invalid("DecompressedSizeMismatch"))
            }
            if mut_rd.pos != packed_size then {
                return Result.error(problem: zlzma2alg_invalid("CompressedSizeMismatch"))
            }
            mut_pos = chunk_start + packed_size
        } else {
            return Result.error(problem: zlzma2alg_invalid("invalid LZMA2 control byte"))
        }
    }
    let out = zlzmaalg.linear_finish(mut_buf)
    return Result.ok(value: (ZigLzma2Decode(lzma_decode: mut_ld), out, mut_pos - offset))
}

function zlzma2alg_verify_crc64_le(data: Bytes, pos: integer, out: Bytes) -> boolean {
    let h = hash.crc64(out)
    let mutable i = 0
    while i < 8 {
        let expected = zlzma2alg_byte(data, pos + i)
        let actual = hash.shift_right_logical(h, 8 * i) & 255
        if expected != actual then { return false }
        i = i + 1
    }
    return true
}

function zlzma2alg_xz_decompress(data: Bytes, max_output: integer = 0) -> Result<Bytes, Error> {
    let total_len = bytes.length(data)
    let mutable mut_total = bytes.new()
    let mutable mut_pos = 0
    if total_len == 0 then {
        return Result.error(problem: zlzma2alg_invalid("XZ stream header truncated"))
    }
    while mut_pos < total_len {
        if mut_pos + 12 > total_len then {
            return Result.error(problem: zlzma2alg_invalid("XZ stream header truncated"))
        }
        if zlzma2alg_byte(data, mut_pos) != 253 or zlzma2alg_byte(data, mut_pos + 1) != 55 or zlzma2alg_byte(data, mut_pos + 2) != 122 or zlzma2alg_byte(data, mut_pos + 3) != 88 or zlzma2alg_byte(data, mut_pos + 4) != 90 or zlzma2alg_byte(data, mut_pos + 5) != 0 then {
            return Result.error(problem: zlzma2alg_invalid("invalid XZ magic bytes"))
        }
        if zlzma2alg_byte(data, mut_pos + 6) != 0 or (zlzma2alg_byte(data, mut_pos + 7) & 240) != 0 then {
            return Result.error(problem: zlzma2alg_invalid("reserved XZ stream flag set"))
        }
        let flag_start = mut_pos + 6
        let flags_slice = bytes.slice(data, flag_start, flag_start + 2)
        let expected_crc = hash.crc32(flags_slice)
        let stored_crc = zlzma2alg_read_u32_le(data, mut_pos + 8)
        if stored_crc != expected_crc then {
            return Result.error(problem: zlzma2alg_invalid("WrongChecksum"))
        }
        let check_type = zlzma2alg_byte(data, mut_pos + 7)
        if check_type != 0 and check_type != 1 and check_type != 4 and check_type != 10 then {
            return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "UnsupportedCheck"))
        }
        mut_pos = mut_pos + 12
        let mutable mut_block_count = 0
        let mutable mut_in_blocks = true
        while mut_in_blocks {
            if mut_pos >= total_len then {
                return Result.error(problem: zlzma2alg_invalid("XZ block header truncated"))
            }
            let first_byte = zlzma2alg_byte(data, mut_pos)
            if first_byte == 0 then {
                mut_in_blocks = false
            } else {
                mut_block_count = mut_block_count + 1
                if mut_block_count > 1000000 then {
                    return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
                }
                let header_size = (first_byte + 1) * 4
                if mut_pos + header_size > total_len then {
                    return Result.error(problem: zlzma2alg_invalid("XZ block header truncated"))
                }
                let header_body_end = mut_pos + header_size - 4
                let header_crc_stored = zlzma2alg_read_u32_le(data, header_body_end)
                let header_for_crc = bytes.slice(data, mut_pos, header_body_end)
                if header_crc_stored != hash.crc32(header_for_crc) then {
                    return Result.error(problem: zlzma2alg_invalid("WrongChecksum"))
                }
                let flags = zlzma2alg_byte(data, mut_pos + 1)
                if (flags & 60) != 0 then {
                    return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
                }
                let filter_count = (flags & 3) + 1
                if filter_count > 1 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "Unsupported"))
                }
                let has_packed = (flags & 64) != 0
                let has_unpacked = (flags & 128) != 0
                let mutable mut_hpos = mut_pos + 2
                let mutable mut_declared_packed = 0
                let mutable mut_declared_unpacked = 0
                if has_packed then {
                    let r = zlzma2alg_read_varint(data, mut_hpos, header_body_end)
                    when r is {
                        Result.ok(value: p) => { let (v, np) = p; mut_declared_packed = v; mut_hpos = np }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
                if has_unpacked then {
                    let r = zlzma2alg_read_varint(data, mut_hpos, header_body_end)
                    when r is {
                        Result.ok(value: p) => { let (v, np) = p; mut_declared_unpacked = v; mut_hpos = np }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
                let fid_res = zlzma2alg_read_varint(data, mut_hpos, header_body_end)
                let mutable mut_filter_id = 0
                when fid_res is {
                    Result.ok(value: p) => { let (v, np) = p; mut_filter_id = v; mut_hpos = np }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if mut_filter_id != 33 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "Unsupported"))
                }
                let ps_res = zlzma2alg_read_varint(data, mut_hpos, header_body_end)
                let mutable mut_props_size = 0
                when ps_res is {
                    Result.ok(value: p) => { let (v, np) = p; mut_props_size = v; mut_hpos = np }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if mut_props_size != 1 then {
                    return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
                }
                if mut_hpos >= header_body_end then {
                    return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
                }
                let lzma2_props = zlzma2alg_byte(data, mut_hpos)
                if lzma2_props > 40 then {
                    return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
                }
                mut_hpos = mut_hpos + 1
                let mutable mut_pad = mut_hpos
                while mut_pad < header_body_end {
                    if zlzma2alg_byte(data, mut_pad) != 0 then {
                        return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
                    }
                    mut_pad = mut_pad + 1
                }
                let data_start = mut_pos + header_size
                let l2_init = zlzma2alg_decode_init()
                let dec_res = zlzma2alg_decode_decompress(l2_init, data, data_start, max_output)
                let mutable mut_block_out = bytes.new()
                let mutable mut_packed_read = 0
                when dec_res is {
                    Result.ok(value: t) => {
                        let (nd, out, consumed) = t
                        mut_block_out = out
                        mut_packed_read = consumed
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if has_packed and mut_declared_packed != mut_packed_read then {
                    return Result.error(problem: zlzma2alg_invalid("CompressedSizeMismatch"))
                }
                if has_unpacked and mut_declared_unpacked != bytes.length(mut_block_out) then {
                    return Result.error(problem: zlzma2alg_invalid("DecompressedSizeMismatch"))
                }
                mut_pos = data_start + mut_packed_read
                let padding = (4 - ((header_size + mut_packed_read) % 4)) % 4
                if mut_pos + padding > total_len then {
                    return Result.error(problem: zlzma2alg_invalid("XZ block padding truncated"))
                }
                let mutable pi = 0
                while pi < padding {
                    if zlzma2alg_byte(data, mut_pos + pi) != 0 then {
                        return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
                    }
                    pi = pi + 1
                }
                mut_pos = mut_pos + padding
                if check_type == 1 then {
                    if mut_pos + 4 > total_len then {
                        return Result.error(problem: zlzma2alg_invalid("XZ block check truncated"))
                    }
                    let declared = zlzma2alg_read_u32_le(data, mut_pos)
                    if declared != hash.crc32(mut_block_out) then {
                        return Result.error(problem: zlzma2alg_invalid("WrongChecksum"))
                    }
                    mut_pos = mut_pos + 4
                } else if check_type == 4 then {
                    if mut_pos + 8 > total_len then {
                        return Result.error(problem: zlzma2alg_invalid("XZ block check truncated"))
                    }
                    if not zlzma2alg_verify_crc64_le(data, mut_pos, mut_block_out) then {
                        return Result.error(problem: zlzma2alg_invalid("WrongChecksum"))
                    }
                    mut_pos = mut_pos + 8
                } else if check_type == 10 then {
                    if mut_pos + 32 > total_len then {
                        return Result.error(problem: zlzma2alg_invalid("XZ block check truncated"))
                    }
                    let computed = crypto.sha256(mut_block_out)
                    let stored = bytes.slice(data, mut_pos, mut_pos + 32)
                    if not bytes.equal(computed, stored) then {
                        return Result.error(problem: zlzma2alg_invalid("WrongChecksum"))
                    }
                    mut_pos = mut_pos + 32
                }
                let mutable bi = 0
                while bi < bytes.length(mut_block_out) {
                    when bytes.get(mut_block_out, bi) is {
                        Option.some(value: b) => { bytes.append(mut_total, b) }
                        Option.none => { let ignored = bi }
                    }
                    bi = bi + 1
                }
                if max_output > 0 and bytes.length(mut_total) > max_output then {
                    return Result.error(problem: zlzma2alg_invalid("DecompressedSizeMismatch"))
                }
            }
        }
        let index_start = mut_pos
        if mut_pos >= total_len or zlzma2alg_byte(data, mut_pos) != 0 then {
            return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
        }
        mut_pos = mut_pos + 1
        let rc_res = zlzma2alg_read_varint(data, mut_pos, total_len)
        let mutable mut_record_count = 0
        when rc_res is {
            Result.ok(value: p) => { let (v, np) = p; mut_record_count = v; mut_pos = np }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if mut_record_count != mut_block_count then {
            return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
        }
        let mutable mut_rec_i = 0
        while mut_rec_i < mut_record_count {
            let r1 = zlzma2alg_read_varint(data, mut_pos, total_len)
            when r1 is {
                Result.ok(value: p) => { let (v, np) = p; mut_pos = np }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let r2 = zlzma2alg_read_varint(data, mut_pos, total_len)
            when r2 is {
                Result.ok(value: p) => { let (v, np) = p; mut_pos = np }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            mut_rec_i = mut_rec_i + 1
        }
        let index_padding = (4 - ((mut_pos - index_start) % 4)) % 4
        let mutable ip = 0
        while ip < index_padding {
            if zlzma2alg_byte(data, mut_pos + ip) != 0 then {
                return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
            }
            ip = ip + 1
        }
        mut_pos = mut_pos + index_padding
        if mut_pos + 4 > total_len then {
            return Result.error(problem: zlzma2alg_invalid("XZ index truncated"))
        }
        let index_crc_stored = zlzma2alg_read_u32_le(data, mut_pos)
        let index_crc_slice = bytes.slice(data, index_start, mut_pos)
        if index_crc_stored != hash.crc32(index_crc_slice) then {
            return Result.error(problem: zlzma2alg_invalid("WrongChecksum"))
        }
        mut_pos = mut_pos + 4
        let index_size = mut_pos - index_start
        if mut_pos + 12 > total_len then {
            return Result.error(problem: zlzma2alg_invalid("XZ footer truncated"))
        }
        let footer_crc_stored = zlzma2alg_read_u32_le(data, mut_pos)
        let footer_crc_slice = bytes.slice(data, mut_pos + 4, mut_pos + 10)
        if footer_crc_stored != hash.crc32(footer_crc_slice) then {
            return Result.error(problem: zlzma2alg_invalid("WrongChecksum"))
        }
        let backward_size = (zlzma2alg_read_u32_le(data, mut_pos + 4) + 1) * 4
        if backward_size != index_size then {
            return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
        }
        if zlzma2alg_byte(data, mut_pos + 8) != zlzma2alg_byte(data, flag_start) or zlzma2alg_byte(data, mut_pos + 9) != zlzma2alg_byte(data, flag_start + 1) then {
            return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
        }
        if zlzma2alg_byte(data, mut_pos + 10) != 89 or zlzma2alg_byte(data, mut_pos + 11) != 90 then {
            return Result.error(problem: zlzma2alg_invalid("CorruptInput"))
        }
        mut_pos = mut_pos + 12
    }
    return Result.ok(value: mut_total)
}
function zlzma2alg_xz_init(data: Bytes, buffer: Bytes) -> Result<ZigXzDecompress, Error> {
    if bytes.length(data) < 12 then {
        return Result.error(problem: zlzma2alg_invalid("XZ stream header truncated"))
    }
    if zlzma2alg_byte(data, 0) != 253 or zlzma2alg_byte(data, 1) != 55 or zlzma2alg_byte(data, 2) != 122 or zlzma2alg_byte(data, 3) != 88 or zlzma2alg_byte(data, 4) != 90 or zlzma2alg_byte(data, 5) != 0 then {
        return Result.error(problem: zlzma2alg_invalid("invalid XZ magic bytes"))
    }
    let flags = bytes.slice(data, 6, 8)
    let expected_crc = hash.crc32(flags)
    let stored_crc = zlzma2alg_byte(data, 8) | (zlzma2alg_byte(data, 9) << 8) | (zlzma2alg_byte(data, 10) << 16) | (zlzma2alg_byte(data, 11) << 24)
    if stored_crc != expected_crc then {
        return Result.error(problem: zlzma2alg_invalid("XZ stream flags CRC mismatch"))
    }
    if zlzma2alg_byte(data, 6) != 0 or (zlzma2alg_byte(data, 7) & 240) != 0 then {
        return Result.error(problem: zlzma2alg_invalid("reserved XZ stream flag set"))
    }
    let check_type = zlzma2alg_byte(data, 7)
    if check_type != 0 and check_type != 1 and check_type != 4 and check_type != 10 then {
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "UnsupportedCheck"))
    }
    return Result.ok(value: ZigXzDecompress(data: data, buffer: buffer, check_type: check_type, pos: 12))
}
function zlzma2alg_xz_take_buffer(d: ZigXzDecompress) -> (Bytes, ZigXzDecompress) {
    let taken = d.buffer
    let empty = bytes.new()
    return (taken, ZigXzDecompress(data: d.data, buffer: empty, check_type: d.check_type, pos: d.pos))
}
function zlzma2alg_xz_deinit(d: ZigXzDecompress) -> ZigXzDecompress {
    let empty = bytes.new()
    return ZigXzDecompress(data: empty, buffer: empty, check_type: 0, pos: 0)
}
