// Go encoding/ascii85 semantics: "z" zero-group shorthand, Go whitespace and
// CorruptInputError offsets, and streaming encoder/decoder records.
//
// Implements Go's encoding/ascii85 surface:
//   * ascii85_encode / ascii85_max_encoded_len (Encode, MaxEncodedLen),
//     with the 'z' shorthand for an all-zero 4-byte group.
//   * ascii85_decode(text, flush=true) returning Result<Bytes, Error>.
//     Matching Go's Decode: bytes <= ' ' are ignored (space and control
//     characters), 'z' is accepted only at a group boundary, digits
//     '!'..'u' accumulate a 32-bit big-endian value with Go's uint32
//     wraparound, and malformed input returns the Go CorruptInputError
//     text "illegal ascii85 data at input byte N" with N stored in
//     Error.code (0-based; flush-time single leftover digit reports
//     len(text)).  On error no partial output is returned, as in Go's
//     Decode.
//   * ascii85_decode_partial(text, flush=true) returns (Bytes, integer)
//     with the same bytes and the offset (-1 when valid).
//   * Stream encoder/decoder records:
//     ascii85_new_encoder, ascii85_encoder_write, ascii85_encoder_close
//     (Go NewEncoder buffering: full 4-byte groups encoded on write,
//     partial group flushed on close), and ascii85_new_decoder,
//     ascii85_decoder_write, ascii85_decoder_read (reads all pending input
//     up to an error or end), ascii85_decoder_close.
//     Legacy helpers ascii85_encode_chunk_to_bytes and
//     ascii85_decoder_decode / ascii85_decoder_read(dec, text) remain for
//     compatibility and delegate to the one-shot functions.

module ascii85

import bytes
import errors

record Ascii85Encoder {
    out: string,
    buf: [integer],
}

record Ascii85Decoder {
    out: Bytes,
    buf: [integer],
    read_mode: boolean,
    is_end: boolean,
    err: integer,
    finished: boolean,
}

function ascii85_max_encoded_len(source_length: integer) -> integer {
    if source_length < 0 then {
        return 0
    }
    return (source_length + 3) / 4 * 5
}

function ascii85_encoded_len(source_length: integer) -> integer {
    return (source_length + 3) / 4 * 5
}

// Go's ascii85 decoder ignores all bytes <= ' ' (32).
function ascii85_is_space(ch: character) -> boolean {
    return (ch as integer) <= 32
}

function ascii85_encode_bytes(data: Bytes) -> Bytes {
    let out = bytes.new()
    let count = bytes.length(data)
    let mutable pos = 0
    while pos < count {
        let remaining = count - pos
        let mutable v = 0
        if remaining >= 4 then {
            v = ((_runtime_bytes_get(data, pos) & 255) << 24) | ((_runtime_bytes_get(data, pos + 1) & 255) << 16) | ((_runtime_bytes_get(data, pos + 2) & 255) << 8) | (_runtime_bytes_get(data, pos + 3) & 255)
        } else if remaining == 3 then {
            v = ((_runtime_bytes_get(data, pos) & 255) << 24) | ((_runtime_bytes_get(data, pos + 1) & 255) << 16) | ((_runtime_bytes_get(data, pos + 2) & 255) << 8)
        } else if remaining == 2 then {
            v = ((_runtime_bytes_get(data, pos) & 255) << 24) | ((_runtime_bytes_get(data, pos + 1) & 255) << 16)
        } else {
            v = (_runtime_bytes_get(data, pos) & 255) << 24
        }
        v = v & 0xFFFFFFFF
        if v == 0 and remaining >= 4 then {
            bytes.append(out, 122)
            pos += 4
        } else {
            let d4 = v % 85
            let q1 = v / 85
            let d3 = q1 % 85
            let q2 = q1 / 85
            let d2 = q2 % 85
            let q3 = q2 / 85
            let d1 = q3 % 85
            let d0 = (q3 / 85) % 85
            let all: [integer] = [d0, d1, d2, d3, d4]
            let mutable m = 5
            if remaining < 4 then {
                m = remaining + 1
            }
            let mutable i = 0
            while i < m {
                bytes.append(out, all[i] + 33)
                i += 1
            }
            if remaining >= 4 then {
                pos += 4
            } else {
                pos = count
            }
        }
    }
    return out
}

function ascii85_encode(data: Bytes) -> string {
    let raw = ascii85_encode_bytes(data)
    when bytes.to_string(raw) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { _runtime_fail("ascii85.encode: encoded bytes are not valid UTF-8") }
    }
    return ""
}

// Decodes raw ascii85 bytes.  Returns (decoded bytes or empty on error,
// error offset or -1).  The rules mirror Go's ascii85.Decode exactly.
function ascii85_decode_raw(raw: Bytes, flush: boolean) -> (Bytes, integer) {
    let n = bytes.length(raw)
    let out = bytes.new()
    let mutable v = 0
    let mutable nb = 0
    let mutable i = 0
    while i < n {
        let b = _runtime_bytes_get(raw, i) & 255
        if b <= 32 then {
            i += 1
        } else if b == 122 and nb == 0 then {
            nb = 5
            v = 0
        } else if b >= 33 and b <= 117 then {
            v = (v * 85 + (b - 33)) & 0xFFFFFFFF
            nb += 1
        } else {
            return (bytes.new(), i)
        }
        if nb == 5 then {
            bytes.append(out, (v >> 24) & 255)
            bytes.append(out, (v >> 16) & 255)
            bytes.append(out, (v >> 8) & 255)
            bytes.append(out, v & 255)
            nb = 0
            v = 0
        }
        i += 1
    }
    if flush and nb > 0 then {
        if nb == 1 then {
            return (bytes.new(), n)
        }
        let mutable j = nb
        while j < 5 {
            v = (v * 85 + 84) & 0xFFFFFFFF
            j += 1
        }
        let mutable k = 0
        while k < nb - 1 {
            bytes.append(out, (v >> 24) & 255)
            v = (v << 8) & 0xFFFFFFFF
            k += 1
        }
    }
    return (out, -1)
}

function ascii85_corrupt_error(offset: integer) -> Error {
    return errors.new(
        kind: ErrorKind.invalid_data,
        message: "illegal ascii85 data at input byte " + string(offset),
        code: offset)
}

function ascii85_decode(text: string, flush: boolean = true) -> Result<Bytes, Error> {
    let (out, err_offset) = ascii85_decode_raw(bytes.from_string(text), flush)
    if err_offset >= 0 then {
        return Result.error(problem: ascii85_corrupt_error(err_offset))
    }
    return Result.ok(value: out)
}

function ascii85_decode_partial(text: string, flush: boolean = true) -> (Bytes, integer) {
    return ascii85_decode_raw(bytes.from_string(text), flush)
}

function ascii85_new_encoder() -> Ascii85Encoder {
    return Ascii85Encoder(out: "", buf: [])
}

function ascii85_encode_chunk_to_bytes(data: Bytes) -> string {
    return ascii85_encode(data)
}

function ascii85_encoder_write(mutable e: Ascii85Encoder, data: Bytes) -> Result<integer, Error> {
    let count = bytes.length(data)
    let mutable i = 0
    let mutable encoded = bytes.from_string(e.out)
    while i < count {
        let b = _runtime_bytes_get(data, i) & 255
        e.buf.push(b)
        i += 1
        if e.buf.length() == 4 then {
            let chunk = bytes.new()
            bytes.append(chunk, e.buf[0])
            bytes.append(chunk, e.buf[1])
            bytes.append(chunk, e.buf[2])
            bytes.append(chunk, e.buf[3])
            bytes.append_bytes(encoded, ascii85_encode_bytes(chunk))
            e.buf = []
        }
    }
    when bytes.to_string(encoded) is {
        Result.ok(value: text) => { e.out = text }
        Result.error(problem: err) => { return Result.error(problem: err) }
    }
    return Result.ok(value: count)
}

function ascii85_encoder_close(mutable e: Ascii85Encoder) -> Result<string, Error> {
    if e.buf.length() > 0 then {
        let chunk = bytes.new()
        let mutable i = 0
        while i < e.buf.length() {
            bytes.append(chunk, e.buf[i])
            i += 1
        }
        bytes.append_string(bytes.new(), "")
        let tail = ascii85_encode(chunk)
        e.out = e.out + tail
        e.buf = []
    }
    return Result.ok(value: e.out)
}

function ascii85_new_decoder() -> Ascii85Decoder {
    return Ascii85Decoder(out: bytes.new(), buf: [], read_mode: false, is_end: false, err: -1, finished: false)
}

function ascii85_decoder_new() -> Ascii85Decoder {
    return ascii85_new_decoder()
}

// Streaming decoder state follows Go's decoder: pending input is kept in
// `buf`, decoded bytes in `out`.  Writes append input; reads decode any full
// groups and keep the remainder for the next call; finish flushes with
// flush=true.
function ascii85_decoder_write(mutable dec: Ascii85Decoder, data: Bytes) -> Result<integer, Error> {
    if dec.finished then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "ascii85: decoder is closed"))
    }
    if dec.err >= 0 then {
        return Result.error(problem: ascii85_corrupt_error(dec.err))
    }
    let count = bytes.length(data)
    let mutable i = 0
    while i < count {
        dec.buf.push(_runtime_bytes_get(data, i) & 255)
        i += 1
    }
    return Result.ok(value: count)
}

function ascii85_decoder_write_text(mutable dec: Ascii85Decoder, text: string) -> Result<integer, Error> {
    return ascii85_decoder_write(dec, bytes.from_string(text))
}

// Decodes as many complete 4-byte groups as possible from the pending buffer,
// leaving the remainder for subsequent writes.  Returns the newly decoded
// bytes (empty if none are ready) or the corrupt-input error.
function ascii85_decoder_read(mutable dec: Ascii85Decoder, _unused_text: string = "") -> Result<Bytes, Error> {
    if dec.err >= 0 then {
        return Result.error(problem: ascii85_corrupt_error(dec.err))
    }
    let pending = bytes.new()
    let mutable i = 0
    while i < dec.buf.length() {
        bytes.append(pending, dec.buf[i])
        i += 1
    }
    // Find the largest prefix that decodes to a whole number of groups: decode
    // with flush=false, which ignores trailing partial input (kept for later).
    let mutable nb = 0
    let mutable v = 0
    let mutable j = 0
    let n = bytes.length(pending)
    let out = bytes.new()
    let mutable stop = false
    while j < n and not stop {
        let b = _runtime_bytes_get(pending, j) & 255
        if b <= 32 then {
            j += 1
        } else if b == 122 and nb == 0 then {
            nb = 5
            v = 0
        } else if b >= 33 and b <= 117 then {
            v = (v * 85 + (b - 33)) & 0xFFFFFFFF
            nb += 1
        } else {
            dec.err = j
            return Result.error(problem: ascii85_corrupt_error(j))
        }
        if nb == 5 then {
            bytes.append(out, (v >> 24) & 255)
            bytes.append(out, (v >> 16) & 255)
            bytes.append(out, (v >> 8) & 255)
            bytes.append(out, v & 255)
            nb = 0
            v = 0
        }
        j += 1
    }
    // Keep only unconsumed suffix bytes (those after the last completed group).
    let mutable keep_from = 0
    if nb > 0 then {
        // Re-scan backward for nb non-whitespace digit bytes.
        let mutable need = nb
        let mutable k = n - 1
        while k >= 0 and need > 0 {
            let b = _runtime_bytes_get(pending, k) & 255
            if b > 32 then { need -= 1 }
            k -= 1
        }
        keep_from = k + 1
    } else {
        keep_from = n
    }
    let mutable new_buf: [integer] = []
    let mutable t = keep_from
    while t < n {
        new_buf.push(_runtime_bytes_get(pending, t) & 255)
        t += 1
    }
    dec.buf = new_buf
    bytes.append_bytes(dec.out, out)
    return Result.ok(value: out)
}

function ascii85_decoder_finish(mutable dec: Ascii85Decoder) -> Result<Bytes, Error> {
    if dec.err >= 0 then {
        return Result.error(problem: ascii85_corrupt_error(dec.err))
    }
    let raw = bytes.new()
    let mutable i = 0
    while i < dec.buf.length() {
        bytes.append(raw, dec.buf[i])
        i += 1
    }
    let (out, err_offset) = ascii85_decode_raw(raw, true)
    if err_offset >= 0 then {
        dec.err = err_offset
        dec.finished = true
        return Result.error(problem: ascii85_corrupt_error(err_offset))
    }
    bytes.append_bytes(dec.out, out)
    dec.buf = []
    dec.is_end = true
    dec.finished = true
    return Result.ok(value: out)
}

function ascii85_decoder_close(mutable dec: Ascii85Decoder) -> Result<Bytes, Error> {
    return ascii85_decoder_finish(dec)
}

// Legacy one-shot helpers retained for compatibility.
function ascii85_decoder_decode(mutable dec: Ascii85Decoder, text: string, flush: boolean = true) -> Result<Bytes, Error> {
    return ascii85_decode(text, flush)
}

function ascii85_decoder_decode_all(mutable dec: Ascii85Decoder, text: string) -> Result<Bytes, Error> {
    let _ = ascii85_decoder_write_text(dec, text)
    return ascii85_decoder_finish(dec)
}
