// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package zstd provides a decompressor for zstd streams,
// described in RFC 8878. It does not support dictionaries.

// Translated from go1.27.5 src/internal/zstd/zstd.go
module zstd

import encoding.binary
import errors
import fmt
import io

// fuzzing is a fuzzer hook set to true when fuzzing.
// This is used to reject cases where we don't match zstd.
let fuzzing = false

// Reader implements `io::Reader` to read a zstd compressed stream.
export struct Reader {
    r: io::Reader,
    saw_frame_header: boolean,
    has_checksum: boolean,
    read_one_frame: boolean,
    frame_size_unknown: boolean,
    remaining_frame_size: uint64,
    block_offset: int64,
    buffer: [byte],
    off: integer,
    repeated_offset1: uint32,
    repeated_offset2: uint32,
    repeated_offset3: uint32,
    huffman_table: [uint16],
    huffman_table_bits: integer,
    window: Window,
    compressed_buf: [byte],
    literals: [byte],
    seq_tables: [[FseBaselineEntry]; 3],
    seq_table_bits: [uint8; 3],
    seq_table_buffers: [[FseBaselineEntry]; 3],
    scratch: [byte; 16],
    fse_scratch: [FseEntry],
    checksum: Xxhash64,
}

// new_reader creates a new Reader that decompresses data from the given reader.
export function new_reader(input: io::Reader) -> &Reader {
    let mutable r = &Reader {}
    r.reset(input)
    return r
}

// Reader.reset discards the current state and starts reading a new stream from r.
// This permits reusing a Reader rather than allocating a new one.
export function (mutable r: &Reader).reset(input: io::Reader) {
    r.r = input
    r.saw_frame_header = false
    r.has_checksum = false
    r.read_one_frame = false
    r.frame_size_unknown = false
    r.remaining_frame_size = 0
    r.block_offset = 0
    r.buffer = r.buffer[..<0]
    r.off = 0
}

// Reader.read implements `io::Reader`.
export function (mutable r: &Reader).read(p: [byte]) -> (integer, Error) {
    {
        let err = r.refill_if_needed()
        if err != nil {
            return (0, err)
        }
    }
    let n = p.copy_from(r.buffer[r.off..])
    r.off += n
    return (n, nil)
}

// Reader.read_byte implements `io::ByteReader`.
export function (mutable r: &Reader).read_byte() -> (byte, Error) {
    {
        let err = r.refill_if_needed()
        if err != nil {
            return (0, err)
        }
    }
    let ret = r.buffer[r.off]
    r.off += 1
    return (ret, nil)
}

// Reader.refill_if_needed reads the next block if necessary.
function (mutable r: &Reader).refill_if_needed() -> Error {
    while r.off >= r.buffer.length() {
        {
            let err = r.refill()
            if err != nil {
                return err
            }
        }
        r.off = 0
    }
    return nil
}

// Reader.refill reads and decompresses the next block.
function (mutable r: &Reader).refill() -> Error {
    if not r.saw_frame_header {
        {
            let err = r.read_frame_header()
            if err != nil {
                return err
            }
        }
    }
    return r.read_block()
}

// Reader.read_frame_header reads the frame header and prepares to read a block.
function (mutable r: &Reader).read_frame_header() -> Error {
    label 'retry:
    let mutable relative_offset = 0
    {
        let (_, mutable err) = io::read_full(r.r, r.scratch[..<4])
        if err != nil {
            if err == io::eof and not r.read_one_frame {
                err = io::err_unexpected_eof
            }
            return r.wrap_error(relative_offset, err)
        }
    }
    {
        let magic = binary::little_endian.uint32(r.scratch[..<4])
        if magic != 0xfd2fb528 {
            if magic >= 0x184d2a50 and magic <= 0x184d2a5f {
                r.block_offset += (relative_offset as int64) + 4
                {
                    let err = r.skip_frame()
                    if err != nil {
                        return err
                    }
                }
                r.read_one_frame = true
                jump 'retry
            }
            return r.make_error(relative_offset, "invalid magic number")
        }
    }
    relative_offset += 4
    {
        let (_, err) = io::read_full(r.r, r.scratch[..<1])
        if err != nil {
            return r.wrap_non_eof_error(relative_offset, err)
        }
    }
    let descriptor = r.scratch[0]
    let single_segment = descriptor & (1 << 5) != 0
    let mutable fcs_field_size = 1 << (descriptor >> 6)
    if fcs_field_size == 1 and not single_segment {
        fcs_field_size = 0
    }
    let mutable window_descriptor_size: integer = 0
    if single_segment {
        window_descriptor_size = 0
    } else {
        window_descriptor_size = 1
    }
    if descriptor & (1 << 3) != 0 {
        return r.make_error(relative_offset, "reserved bit set in frame header descriptor")
    }
    r.has_checksum = descriptor & (1 << 2) != 0
    if r.has_checksum {
        r.checksum.reset()
    }
    let mutable dictionary_id_size = 0
    {
        let dict_id_flag = descriptor & 3
        if dict_id_flag != 0 {
            dictionary_id_size = 1 << (dict_id_flag - 1)
        }
    }
    relative_offset += 1
    let header_size = window_descriptor_size + dictionary_id_size + fcs_field_size
    {
        let (_, err) = io::read_full(r.r, r.scratch[..<header_size])
        if err != nil {
            return r.wrap_non_eof_error(relative_offset, err)
        }
    }
    let mutable window_size: uint64 = 0
    if not single_segment {
        let window_descriptor = r.scratch[0]
        let exponent = (window_descriptor >> 3) as uint64
        let mantissa = (window_descriptor & 7) as uint64
        let window_log = exponent + 10
        let window_base = (1 as uint64) << window_log
        let window_add = window_base / 8 * mantissa
        window_size = window_base + window_add
        if fuzzing and (window_log > 31 or window_size > 1 << 27) {
            return r.make_error(relative_offset, "windowSize too large")
        }
    }
    if dictionary_id_size != 0 {
        let dictionary_id = r.scratch[window_descriptor_size..<window_descriptor_size + dictionary_id_size]
        for b in dictionary_id {
            if b != 0 {
                return r.make_error(relative_offset, "dictionaries are not supported")
            }
        }
    }
    r.frame_size_unknown = false
    r.remaining_frame_size = 0
    let fb = r.scratch[window_descriptor_size + dictionary_id_size..]
    when fcs_field_size is {
        0 => {
            r.frame_size_unknown = true
        }
        1 => {
            r.remaining_frame_size = fb[0] as uint64
        }
        2 => {
            r.remaining_frame_size = 256 + (binary::little_endian.uint16(fb) as uint64)
        }
        4 => {
            r.remaining_frame_size = binary::little_endian.uint32(fb) as uint64
        }
        8 => {
            r.remaining_frame_size = binary::little_endian.uint64(fb)
        }
        _ => {
            panic("unreachable")
        }
    }
    if single_segment {
        window_size = r.remaining_frame_size
    }
    // RFC 8878 3.1.1.1.1.2. permits us to set an 8M max on window size.
    const MAX_WINDOW_SIZE = 8 << 20
    if window_size > MAX_WINDOW_SIZE {
        window_size = MAX_WINDOW_SIZE
    }
    relative_offset += header_size
    r.saw_frame_header = true
    r.read_one_frame = true
    r.block_offset += relative_offset as int64
    r.repeated_offset1 = 1
    r.repeated_offset2 = 4
    r.repeated_offset3 = 8
    r.huffman_table_bits = 0
    r.window.reset(window_size as integer)
    r.seq_tables[0] = nil
    r.seq_tables[1] = nil
    r.seq_tables[2] = nil
    return nil
}

// Reader.skip_frame skips a skippable frame. RFC 3.1.2.
function (mutable r: &Reader).skip_frame() -> Error {
    let mutable relative_offset = 0
    {
        let (_, err) = io::read_full(r.r, r.scratch[..<4])
        if err != nil {
            return r.wrap_non_eof_error(relative_offset, err)
        }
    }
    relative_offset += 4
    let size = binary::little_endian.uint32(r.scratch[..<4])
    if size == 0 {
        r.block_offset += relative_offset as int64
        return nil
    }
    {
        let (seeker, ok) = try_as<io::Seeker>(r.r)
        if ok {
            r.block_offset += relative_offset as int64
            let (prev, mutable err) = seeker.seek(0, io::SEEK_CURRENT)
            if err != nil {
                return r.wrap_error(0, err)
            }
            let mutable end: int64 = 0
            (end, err) = seeker.seek(0, io::SEEK_END)
            if err != nil {
                return r.wrap_error(0, err)
            }
            if prev > end - (size as int64) {
                r.block_offset += end - prev
                return r.make_eof_error(0)
            }
            (_, err) = seeker.seek(prev + (size as int64), io::SEEK_START)
            if err != nil {
                return r.wrap_error(0, err)
            }
            r.block_offset += size as int64
            return nil
        }
    }
    let (n, err) = io::copy_n(io::discard, r.r, size as int64)
    relative_offset += n as integer
    if err != nil {
        return r.wrap_non_eof_error(relative_offset, err)
    }
    r.block_offset += relative_offset as int64
    return nil
}

// Reader.read_block reads the next block from a frame.
function (mutable r: &Reader).read_block() -> Error {
    let mutable relative_offset = 0
    {
        let (_, err) = io::read_full(r.r, r.scratch[..<3])
        if err != nil {
            return r.wrap_non_eof_error(relative_offset, err)
        }
    }
    relative_offset += 3
    let header = (r.scratch[0] as uint32) | ((r.scratch[1] as uint32) << 8) | ((r.scratch[2] as uint32) << 16)
    let last_block = header & 1 != 0
    let block_type = (header >> 1) & 3
    let block_size = (header >> 3) as integer
    if block_size > 128 << 10 or (r.window.size > 0 and block_size > r.window.size) {
        return r.make_error(relative_offset, "block size too large")
    }
    when block_type is {
        0 => {
            r.set_buffer_size(block_size)
            {
                let (_, err) = io::read_full(r.r, r.buffer)
                if err != nil {
                    return r.wrap_non_eof_error(relative_offset, err)
                }
            }
            relative_offset += block_size
            r.block_offset += relative_offset as int64
        }
        1 => {
            r.set_buffer_size(block_size)
            {
                let (_, err) = io::read_full(r.r, r.scratch[..<1])
                if err != nil {
                    return r.wrap_non_eof_error(relative_offset, err)
                }
            }
            relative_offset += 1
            let v = r.scratch[0]
            for i in 0..<r.buffer.length() {
                r.buffer[i] = v
            }
            r.block_offset += relative_offset as int64
        }
        2 => {
            r.block_offset += relative_offset as int64
            {
                let err = r.compressed_block(block_size)
                if err != nil {
                    return err
                }
            }
            r.block_offset += block_size as int64
        }
        3 => {
            return r.make_error(relative_offset, "invalid block type")
        }
    }
    if not r.frame_size_unknown {
        if r.buffer.length() as uint64 > r.remaining_frame_size {
            return r.make_error(relative_offset, "too many uncompressed bytes in frame")
        }
        r.remaining_frame_size -= r.buffer.length() as uint64
    }
    if r.has_checksum {
        r.checksum.update(r.buffer)
    }
    if not last_block {
        r.window.save(r.buffer)
    } else {
        if not r.frame_size_unknown and r.remaining_frame_size != 0 {
            return r.make_error(relative_offset, "not enough uncompressed bytes for frame")
        }
        if r.has_checksum {
            {
                let (_, err) = io::read_full(r.r, r.scratch[..<4])
                if err != nil {
                    return r.wrap_non_eof_error(0, err)
                }
            }
            let input_checksum = binary::little_endian.uint32(r.scratch[..<4])
            let data_checksum = r.checksum.digest() as uint32
            if input_checksum != data_checksum {
                return r.wrap_error(0, fmt::errorf("invalid checksum: got %#x want %#x", data_checksum, input_checksum))
            }
            r.block_offset += 4
        }
        r.saw_frame_header = false
    }
    return nil
}

// Reader.set_buffer_size sets the decompressed buffer size.
// When this is called the buffer is empty.
function (mutable r: &Reader).set_buffer_size(size: integer) {
    if r.buffer.capacity() < size {
        let need = size - r.buffer.capacity()
        r.buffer = r.buffer[..<r.buffer.capacity()].extend(([byte])::with_length(need))
    }
    r.buffer = r.buffer[..<size]
}

// ZstdError is an error while decompressing.
struct ZstdError {
    offset: int64,
    err: Error,
}

export function (ze: &ZstdError).error() -> string {
    return fmt::sprintf("zstd decompression error at %d: %v", ze.offset, ze.err)
}

export function (ze: &ZstdError).unwrap() -> Error {
    return ze.err
}

function (mutable r: &Reader).make_eof_error(off: integer) -> Error {
    return r.wrap_error(off, io::err_unexpected_eof)
}

function (mutable r: &Reader).wrap_non_eof_error(off: integer, mutable err: Error) -> Error {
    if err == io::eof {
        err = io::err_unexpected_eof
    }
    return r.wrap_error(off, err)
}

function (mutable r: &Reader).make_error(off: integer, msg: string) -> Error {
    return r.wrap_error(off, errors::new(msg))
}

function (r: &Reader).wrap_error(off: integer, err: Error) -> Error {
    if err == io::eof {
        return err
    }
    return &ZstdError { offset: r.block_offset + (off as int64), err: err }
}
