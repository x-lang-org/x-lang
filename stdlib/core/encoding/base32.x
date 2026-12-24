// Go encoding/base32 semantics: standard/hex/custom alphabets, Go padding and
// CorruptInputError offset rules, partial output, and streaming records.
//
// Implements RFC 4648 Base32 with the standard and extended-hex alphabets,
// optional padding (case-sensitive decoding, matching Go), and
// Go's encoding/base32 capability surface (Encoding, EncodedLen/DecodedLen,
// NewEncoding, WithPadding, AppendEncode/AppendDecode, CorruptInputError
// byte offsets and partial output).
//
// Semantics follow Go encoding/base32:
//   * base32_new_encoding(alphabet) validates 32 unique bytes with no CR/LF
//     and returns Result (invalid_input error on malformed input).
//   * base32_with_padding(enc, pad) accepts -1 or a byte 0..255 that is not
//     CR/LF and not present in the alphabet; invalid padding panics.
//   * base32_decode ignores CR and LF, accepts padding only at the end of a
//     final quantum, rejects wrong/insufficient padding and any extra data
//     after padding (Go's `end` flag), and reports Go's CorruptInputError
//     offset in Error.code with the Go message text.  Like Go, decoding does
//     not reject non-zero unused trailing bits (padded or unpadded).
//   * base32_decode_partial returns the partial decoded bytes and error
//     offset (-1 on success), mirroring Decode's (n, err).

module base32

import bytes
import errors

constant BASE32_STD_PADDING = 61
constant BASE32_NO_PADDING = -1
constant BASE32_STD_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
constant BASE32_HEX_ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUV"

record Base32Encoding {
    alphabet: string,
    pad: integer,
}

function base32_std_encoding() -> Base32Encoding {
    return Base32Encoding(alphabet: BASE32_STD_ALPHABET, pad: BASE32_STD_PADDING)
}

function base32_hex_encoding() -> Base32Encoding {
    return Base32Encoding(alphabet: BASE32_HEX_ALPHABET, pad: BASE32_STD_PADDING)
}

function base32_new_encoding(alphabet: string) -> Result<Base32Encoding, Error> {
    let raw = bytes.from_string(alphabet)
    if bytes.length(raw) != 32 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "encoding alphabet is not 32-bytes long"))
    }
    let mutable seen: [boolean] = []
    let mutable i = 0
    while i < 256 {
        seen.push(false)
        i += 1
    }
    i = 0
    while i < 32 {
        let b = _runtime_bytes_get(raw, i) & 255
        if b == 10 or b == 13 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "encoding alphabet contains newline character"))
        }
        if seen[b] then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "encoding alphabet includes duplicate symbols"))
        }
        seen[b] = true
        i += 1
    }
    return Result.ok(value: Base32Encoding(alphabet: alphabet, pad: BASE32_STD_PADDING))
}

function base32_with_padding(enc: Base32Encoding, pad: integer) -> Base32Encoding {
    if pad < -1 or pad > 255 or pad == 10 or pad == 13 then {
        _runtime_fail("invalid padding")
    }
    if pad != -1 then {
        let raw = bytes.from_string(enc.alphabet)
        let mutable i = 0
        while i < 32 {
            if (_runtime_bytes_get(raw, i) & 255) == pad then {
                _runtime_fail("padding contained in alphabet")
            }
            i += 1
        }
    }
    return Base32Encoding(alphabet: enc.alphabet, pad: pad)
}

function base32_encode_value(enc: Base32Encoding, index: integer) -> character {
    return enc.alphabet[index]
}

function base32_byte_for_value(enc: Base32Encoding, index: integer) -> integer {
    let raw = bytes.from_string(enc.alphabet)
    return _runtime_bytes_get(raw, index) & 255
}

function base32_decode_value(enc: Base32Encoding, ch: character) -> integer {
    let code = ch as integer
    if code >= 256 then { return -1 }
    let raw = bytes.from_string(enc.alphabet)
    let mutable i = 0
    while i < 32 {
        if (_runtime_bytes_get(raw, i) & 255) == code then {
            return i
        }
        i += 1
    }
    if code >= 97 and code <= 122 then {
        let upper = code - 32
        i = 0
        while i < 32 {
            if (_runtime_bytes_get(raw, i) & 255) == upper then {
                return i
            }
            i += 1
        }
    }
    return -1
}

function base32_encoded_len(enc: Base32Encoding, length: integer) -> integer {
    if length < 0 then {
        return 0
    }
    if enc.pad == BASE32_NO_PADDING then {
        return (length / 5) * 8 + ((length % 5) * 8 + 4) / 5
    }
    return ((length + 4) / 5) * 8
}

function base32_decoded_len(enc: Base32Encoding, length: integer) -> integer {
    if length < 0 then {
        return 0
    }
    if enc.pad == BASE32_NO_PADDING then {
        return (length / 8) * 5 + ((length % 8) * 5) / 8
    }
    return (length / 8) * 5
}

function base32_encode(enc: Base32Encoding, data: Bytes) -> string {
    let out = bytes.new()
    let count = _runtime_bytes_length(data)
    let mutable index = 0
    while index + 5 <= count {
        let b0 = _runtime_bytes_get(data, index) & 255
        let b1 = _runtime_bytes_get(data, index + 1) & 255
        let b2 = _runtime_bytes_get(data, index + 2) & 255
        let b3 = _runtime_bytes_get(data, index + 3) & 255
        let b4 = _runtime_bytes_get(data, index + 4) & 255
        bytes.append(out, base32_byte_for_value(enc, b0 >> 3))
        bytes.append(out, base32_byte_for_value(enc, ((b0 & 7) << 2) | (b1 >> 6)))
        bytes.append(out, base32_byte_for_value(enc, (b1 >> 1) & 31))
        bytes.append(out, base32_byte_for_value(enc, ((b1 & 1) << 4) | (b2 >> 4)))
        bytes.append(out, base32_byte_for_value(enc, ((b2 & 15) << 1) | (b3 >> 7)))
        bytes.append(out, base32_byte_for_value(enc, (b3 >> 2) & 31))
        bytes.append(out, base32_byte_for_value(enc, ((b3 & 3) << 3) | (b4 >> 5)))
        bytes.append(out, base32_byte_for_value(enc, b4 & 31))
        index += 5
    }
    let remaining = count - index
    if remaining > 0 then {
        let b0 = _runtime_bytes_get(data, index) & 255
        let mutable b1 = 0
        let mutable b2 = 0
        let mutable b3 = 0
        if remaining >= 2 then { b1 = _runtime_bytes_get(data, index + 1) & 255 }
        if remaining >= 3 then { b2 = _runtime_bytes_get(data, index + 2) & 255 }
        if remaining >= 4 then { b3 = _runtime_bytes_get(data, index + 3) & 255 }
        let digits: [integer] = [b0 >> 3, ((b0 & 7) << 2) | (b1 >> 6), (b1 >> 1) & 31,
            ((b1 & 1) << 4) | (b2 >> 4), ((b2 & 15) << 1) | (b3 >> 7), (b3 >> 2) & 31,
            (b3 & 3) << 3, 0]
        let emitted = (remaining * 8 + 4) / 5
        let mutable j = 0
        while j < emitted {
            bytes.append(out, base32_byte_for_value(enc, digits[j]))
            j += 1
        }
        if enc.pad != BASE32_NO_PADDING then {
            let pad_byte = enc.pad & 255
            j = emitted
            while j < 8 {
                bytes.append(out, pad_byte)
                j += 1
            }
        }
    }
    let converted = bytes.to_string(out)
    when converted is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { _runtime_fail("base32.encode: encoded bytes are not valid UTF-8") }
    }
    return ""
}

// Decodes one base32 quantum from newline-stripped raw bytes, mirroring Go's
// encoding/base32 decode loop.  Returns (bytes produced, next offset, error
// offset, mode) with mode 0 = clean end of input (no bytes), mode 1 = fatal
// corruption (no bytes) and mode 2 = successful quantum.  On successful
// padding, decoding stops (Go's end flag) and any trailing bytes are ignored.
function base32_decode_quantum(enc: Base32Encoding, src: Bytes, start: integer) -> (Bytes, integer, integer, integer) {
    let n = bytes.length(src)
    let mutable si = start
    let mutable dbuf: [integer] = [0, 0, 0, 0, 0, 0, 0, 0]
    let mutable dlen = 8
    let mutable j = 0
    let mutable finished = false
    let mutable mode = 0
    let mutable err_offset = -1
    let has_pad = enc.pad != BASE32_NO_PADDING
    let pad_byte = enc.pad & 255
    while not finished and j < 8 {
        if si == n then {
            if has_pad then {
                mode = 1
                err_offset = n - j
                finished = true
            } else {
                dlen = j
                mode = 2
                finished = true
            }
        } else {
            let input = _runtime_bytes_get(src, si) & 255
            si += 1
            let remaining = n - si
            if has_pad and input == pad_byte and j >= 2 and remaining < 8 then {
                if remaining + j < 7 then {
                    mode = 1
                    err_offset = n
                    finished = true
                } else {
                    let mutable k = 0
                    let mutable bad = -1
                    while k < 7 - j {
                        if k < remaining and (_runtime_bytes_get(src, si + k) & 255) != pad_byte then {
                            bad = si + k - 1
                        }
                        k += 1
                    }
                    if bad >= 0 then {
                        mode = 1
                        err_offset = bad
                        finished = true
                    } else if j == 1 or j == 3 or j == 6 then {
                        mode = 1
                        err_offset = si - 1
                        finished = true
                    } else {
                        dlen = j
                        mode = 4
                        finished = true
                    }
                }
            } else {
                let mapped = base32_decode_input(enc, input)
                if mapped < 0 then {
                    mode = 1
                    err_offset = si - 1
                    finished = true
                } else {
                    dbuf[j] = mapped
                    j += 1
                }
            }
        }
    }
    if not finished and j == 8 then {
        dlen = 8
        mode = 2
    }
    if mode == 0 or mode == 1 then {
        return (bytes.new(), si, err_offset, mode)
    }
    let out = bytes.new()
    if dlen == 8 then {
        let b0 = (dbuf[0] << 3) | (dbuf[1] >> 2)
        let b1 = ((dbuf[1] & 3) << 6) | (dbuf[2] << 1) | (dbuf[3] >> 4)
        let b2 = ((dbuf[3] & 15) << 4) | (dbuf[4] >> 1)
        let b3 = ((dbuf[4] & 1) << 7) | (dbuf[5] << 2) | (dbuf[6] >> 3)
        let b4 = ((dbuf[6] & 7) << 5) | dbuf[7]
        bytes.append(out, b0)
        bytes.append(out, b1)
        bytes.append(out, b2)
        bytes.append(out, b3)
        bytes.append(out, b4)
    } else if dlen == 7 then {
        bytes.append(out, (dbuf[0] << 3) | (dbuf[1] >> 2))
        bytes.append(out, ((dbuf[1] & 3) << 6) | (dbuf[2] << 1) | (dbuf[3] >> 4))
        bytes.append(out, ((dbuf[3] & 15) << 4) | (dbuf[4] >> 1))
        bytes.append(out, ((dbuf[4] & 1) << 7) | (dbuf[5] << 2) | (dbuf[6] >> 3))
    } else if dlen == 5 then {
        bytes.append(out, (dbuf[0] << 3) | (dbuf[1] >> 2))
        bytes.append(out, ((dbuf[1] & 3) << 6) | (dbuf[2] << 1) | (dbuf[3] >> 4))
        bytes.append(out, ((dbuf[3] & 15) << 4) | (dbuf[4] >> 1))
    } else if dlen == 4 then {
        bytes.append(out, (dbuf[0] << 3) | (dbuf[1] >> 2))
        bytes.append(out, ((dbuf[1] & 3) << 6) | (dbuf[2] << 1) | (dbuf[3] >> 4))
    } else if dlen == 2 then {
        bytes.append(out, (dbuf[0] << 3) | (dbuf[1] >> 2))
    }
    return (out, si, -1, mode)
}

function base32_decode_input(enc: Base32Encoding, code: integer) -> integer {
    if code >= 256 then { return -1 }
    let raw = bytes.from_string(enc.alphabet)
    let mutable i = 0
    while i < 32 {
        if (_runtime_bytes_get(raw, i) & 255) == code then {
            return i
        }
        i += 1
    }
    return -1
}

function base32_strip_newlines(src: Bytes) -> Bytes {
    let out = bytes.new()
    let n = bytes.length(src)
    let mutable i = 0
    while i < n {
        let b = _runtime_bytes_get(src, i) & 255
        if b != 10 and b != 13 then {
            bytes.append(out, b)
        }
        i += 1
    }
    return out
}

function base32_decode_bytes(enc: Base32Encoding, text: string) -> (Bytes, integer) {
    let stripped = base32_strip_newlines(bytes.from_string(text))
    let original_len = bytes.length(stripped)
    let out = bytes.new()
    let mutable si = 0
    let mutable err_offset = -1
    let mutable done = false
    while not done and si < original_len {
        let (chunk, next_si, chunk_err, mode) = base32_decode_quantum(enc, stripped, si)
        if mode == 1 then {
            err_offset = chunk_err
            done = true
        } else if mode == 0 then {
            done = true
        } else {
            bytes.append_bytes(out, chunk)
            si = next_si
            if mode == 4 then {
                // A completed padding quantum ends decoding (Go's end flag);
                // any trailing bytes are ignored.
                done = true
            }
        }
    }
    return (out, err_offset)
}

function base32_corrupt_error(offset: integer) -> Error {
    return errors.new(
        kind: ErrorKind.invalid_data,
        message: "illegal base32 data at input byte " + string(offset),
        code: offset)
}

function base32_decode_partial(enc: Base32Encoding, text: string) -> (Bytes, integer) {
    return base32_decode_bytes(enc, text)
}

function base32_decode(enc: Base32Encoding, text: string) -> Result<Bytes, Error> {
    let (out, err_offset) = base32_decode_bytes(enc, text)
    if err_offset >= 0 then {
        return Result.error(problem: base32_corrupt_error(err_offset))
    }
    return Result.ok(value: out)
}

function base32_append_encode(enc: Base32Encoding, out: Bytes, data: Bytes) -> Bytes {
    let text = base32_encode(enc, data)
    let raw = bytes.from_string(text)
    bytes.append_bytes(out, raw)
    return out
}

function base32_append_decode(enc: Base32Encoding, out: Bytes, text: string) -> Result<Bytes, Error> {
    let (decoded, err_offset) = base32_decode_bytes(enc, text)
    bytes.append_bytes(out, decoded)
    if err_offset >= 0 then {
        return Result.error(problem: base32_corrupt_error(err_offset))
    }
    return Result.ok(value: out)
}

function base32_decode_string(enc: Base32Encoding, text: string) -> Result<string, Error> {
    when base32_decode(enc, text) is {
        Result.ok(value: decoded) => {
            when bytes.to_string(decoded) is {
                Result.ok(value: s) => { return Result.ok(value: s) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "base32.decode_string: decode failed"))
}

// Streaming encoder/decoder records mirroring Go's encoding/base32
// NewEncoder/NewDecoder (io.Writer/io.Reader style over explicit records).
record Base32Encoder {
    encoding: Base32Encoding,
    buffer: Bytes,
    output: string,
    closed: boolean,
}

record Base32Decoder {
    encoding: Base32Encoding,
    buffer: Bytes,
    output: Bytes,
    finished: boolean,
    err_offset: integer,
    ended: boolean,
}

function base32_new_encoder(enc: Base32Encoding) -> Base32Encoder {
    return Base32Encoder(encoding: enc, buffer: bytes.new(), output: "", closed: false)
}

function base32_encoder_write(mutable e: Base32Encoder, data: Bytes) -> Result<integer, Error> {
    if e.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "base32: write to closed encoder"))
    }
    bytes.append_bytes(e.buffer, data)
    let n = bytes.length(e.buffer)
    let mutable consumed = 0
    let mutable out = e.output
    while consumed + 5 <= n {
        let chunk = bytes.slice(e.buffer, consumed, consumed + 5)
        out = out + base32_encode(e.encoding, chunk)
        consumed += 5
    }
    if consumed > 0 then {
        e.buffer = bytes.slice(e.buffer, consumed, n)
    }
    e.output = out
    return Result.ok(value: bytes.length(data))
}

function base32_encoder_close(mutable e: Base32Encoder) -> Result<string, Error> {
    if e.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "base32: encoder already closed"))
    }
    if bytes.length(e.buffer) > 0 then {
        e.output = e.output + base32_encode(e.encoding, e.buffer)
        e.buffer = bytes.new()
    }
    e.closed = true
    return Result.ok(value: e.output)
}

function base32_new_decoder(enc: Base32Encoding) -> Base32Decoder {
    return Base32Decoder(encoding: enc, buffer: bytes.new(), output: bytes.new(), finished: false, err_offset: -1, ended: false)
}

function base32_decoder_write(mutable d: Base32Decoder, data: Bytes) -> Result<integer, Error> {
    if d.finished then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "base32: write to finished decoder"))
    }
    if d.err_offset >= 0 then {
        return Result.error(problem: base32_corrupt_error(d.err_offset))
    }
    bytes.append_bytes(d.buffer, data)
    return Result.ok(value: bytes.length(data))
}

// Reads complete pending groups: newline bytes are dropped from the buffer;
// for padded encodings complete 8-character groups are decoded and the first
// padding group ends the stream (further data is an error at close); for
// unpadded encodings complete 8-character groups are decoded and the partial
// remainder is flushed by close.
function base32_decoder_read(mutable d: Base32Decoder) -> Result<Bytes, Error> {
    if d.err_offset >= 0 then {
        return Result.error(problem: base32_corrupt_error(d.err_offset))
    }
    if d.finished then {
        return Result.ok(value: bytes.new())
    }
    let stripped = base32_strip_newlines(d.buffer)
    if d.ended then {
        if bytes.length(stripped) > 0 then {
            d.err_offset = 0
            return Result.error(problem: base32_corrupt_error(0))
        }
        d.buffer = bytes.new()
        return Result.ok(value: bytes.new())
    }
    let out = bytes.new()
    let n = bytes.length(stripped)
    let mutable consumed = 0
    if d.encoding.pad != BASE32_NO_PADDING then {
        while consumed + 8 <= n and not d.ended {
            let group = bytes.slice(stripped, consumed, consumed + 8)
            let text = errors.value_or(bytes.to_string(group), "")
            let (chunk, err) = base32_decode_bytes(d.encoding, text)
            if err >= 0 then {
                d.err_offset = consumed + err
                return Result.error(problem: base32_corrupt_error(consumed + err))
            }
            bytes.append_bytes(out, chunk)
            consumed += 8
            // A padded final group ends decoding.
            if (_runtime_bytes_get(group, 7) & 255) == (d.encoding.pad & 255) then {
                d.ended = true
            }
        }
    } else {
        while consumed + 8 <= n {
            let group = bytes.slice(stripped, consumed, consumed + 8)
            let text = errors.value_or(bytes.to_string(group), "")
            let (chunk, err) = base32_decode_bytes(d.encoding, text)
            if err >= 0 then {
                d.err_offset = consumed + err
                return Result.error(problem: base32_corrupt_error(consumed + err))
            }
            bytes.append_bytes(out, chunk)
            consumed += 8
        }
    }
    d.buffer = bytes.slice(stripped, consumed, n)
    bytes.append_bytes(d.output, out)
    return Result.ok(value: out)
}

function base32_decoder_close(mutable d: Base32Decoder) -> Result<Bytes, Error> {
    if d.finished then {
        if d.err_offset >= 0 then {
            return Result.error(problem: base32_corrupt_error(d.err_offset))
        }
        return Result.ok(value: bytes.new())
    }
    let stripped = base32_strip_newlines(d.buffer)
    let text = errors.value_or(bytes.to_string(stripped), "")
    let (out, err) = base32_decode_bytes(d.encoding, text)
    if err >= 0 then {
        d.err_offset = err
        d.finished = true
        return Result.error(problem: base32_corrupt_error(err))
    }
    if d.ended and bytes.length(stripped) > 0 then {
        d.err_offset = 0
        d.finished = true
        return Result.error(problem: base32_corrupt_error(0))
    }
    bytes.append_bytes(d.output, out)
    d.buffer = bytes.new()
    d.finished = true
    return Result.ok(value: out)
}
