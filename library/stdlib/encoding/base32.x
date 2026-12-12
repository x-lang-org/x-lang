module std.encoding.base32

import std.platform.c
import std.errors

// Package base32 implements base32 encoding as specified by RFC 4648.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/encoding/base32/base32.go
//         (test tables: src/encoding/base32/base32_test.go)
// API map:
//   StdPadding                     -> base32.PadStd         ('=', 61)
//   NoPadding                      -> base32.PadNone        (-1)
//   Encoding                       -> class base32_Encoding
//   NewEncoding                    -> base32.new_encoding
//   Encoding.WithPadding           -> Encoding.with_padding
//   StdEncoding                    -> base32.StdEncoding
//   HexEncoding                    -> base32.HexEncoding
//   Encoding.Encode                -> Encoding.encode        (dst, dst_offset, src) -> n
//   Encoding.AppendEncode          -> Encoding.append_encode
//   Encoding.EncodeToString        -> Encoding.encode_to_string
//   Encoding.Decode                -> Encoding.decode        (dst, dst_offset, src)
//   Encoding.AppendDecode          -> Encoding.append_decode
//   Encoding.DecodeString          -> Encoding.decode_string
//   Encoding.EncodedLen            -> Encoding.encoded_len
//   Encoding.DecodedLen            -> Encoding.decoded_len
//   CorruptInputError              -> the result's `offset` field plus an
//                                     errors_Error carrying Go's message
//   NewEncoder, NewDecoder         -> deferred: they need io.Reader / io.Writer
//
// Deviations:
//   * Go's []byte is an [integer] array in X (one element per byte, 0..255).
//     Arrays cannot be sliced, so Encode/Decode take a destination offset
//     instead of writing from dst[0]; the Append* forms return the extended
//     buffer, exactly like Go.
//   * Go returns (int, error) / ([]byte, error); X has no tuples, so the
//     decoders return result classes (base32_DecodeResult /
//     base32_StringResult) whose `err` field is null on success.
//     CorruptInputError is an integer offset, exposed as `offset` (-1 when
//     there is no error), and `err` holds an errors_Error whose text is Go's
//     "illegal base32 data at input byte N".
//   * Encoding.decode (Go's unexported helper) returns a third value, `end`
//     (padding was seen).  It is exposed as the `end` field of
//     base32_DecodeResult so Go's TestDecode assertion on it can be ported;
//     Go's exported Decode simply drops it.
//   * Go's 32-bit fast path in decode() (eight valid symbols -> arithmetic)
//     is omitted: it is a pure optimization and produces the same bytes as
//     the quantum loop for every input it accepts.
//   * stripNewlines' 8-byte SWAR path is omitted; the byte-at-a-time loop in
//     Go is the specification and is used for every input.
//   * panic is not available in xllvm, so NewEncoding's precondition panics
//     (alphabet not 32 bytes, duplicate symbols, CR/LF) are not reported: the
//     constructor keeps the first occurrence of a byte and pads a short
//     alphabet with zero bytes.  WithPadding's invalid-padding panic and
//     EncodedLen's overflow panic are likewise unreported.
//   * The buffered stream Encoder/Decoder state machines (NewEncoder,
//     NewDecoder, readEncodedData, newlineFilteringReader) are deferred with
//     the io.Reader/io.Writer interfaces; their block arithmetic is what the
//     direct Encode/Decode calls already exercise.
//   * Every package symbol carries the `base32_` prefix because the manifest
//     registers the package under its last dotted component (`base32`), and
//     the sema hook looks up `base32.<Name>` in the flattened module.

export const base32_PadStd: integer = 61
export const base32_PadNone: integer = 0 - 1

const base32_std_alphabet: string = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
const base32_hex_alphabet: string = "0123456789ABCDEFGHIJKLMNOPQRSTUV"

// ---- result classes -------------------------------------------------------

export class base32_DecodeResult {
    /// Number of bytes written to dst before stopping.
    public let mutable value: integer
    /// Null on success.
    public let mutable err: errors_Error
    /// Byte offset of the corrupt input, -1 when err is null.
    public let mutable offset: integer
    /// True when the input ended with padding.
    public let mutable end: boolean
    public new(n: integer, e: errors_Error, at: integer, was_end: boolean) {
        this.value = n
        this.err = e
        this.offset = at
        this.end = was_end
    }
}

export class base32_StringResult {
    /// The decoded bytes, truncated to the bytes decoded before an error.
    public let mutable value: [integer]
    /// Null on success.
    public let mutable err: errors_Error
    /// Byte offset of the corrupt input, -1 when err is null.
    public let mutable offset: integer
    public new(v: [integer], e: errors_Error, at: integer) {
        this.value = v
        this.err = e
        this.offset = at
    }
}

// base32_CoreResult is the unexported decode helper's triple: bytes written,
// whether padding ended the input, and the CorruptInputError offset (-1 when
// the input is fine).
class base32_CoreResult {
    public let mutable n: integer
    public let mutable end: boolean
    public let mutable err_at: integer
    public new(written: integer, was_end: boolean, at: integer) {
        this.n = written
        this.end = was_end
        this.err_at = at
    }
}

// ---- helpers --------------------------------------------------------------

function base32_byte_at(s: string, i: integer) -> integer {
    return (s[i] as integer) & 0xFF
}

function base32_offset(buffer: *(), n: integer) -> *() {
    return ((buffer as integer) + n) as *()
}

function base32_utoa(v: integer) -> string {
    let x = v
    if x < 0 {
        x = 0 - x
    }
    let digits = "0123456789"
    let out = ""
    if x == 0 {
        out = "0"
    }
    while x > 0 {
        let d = x % 10
        out = digits.substring(d, d + 1) + out
        x = x / 10
    }
    return out
}

// base32_corrupt_error builds the errors_Error standing in for Go's
// CorruptInputError(offset): "illegal base32 data at input byte N".
export function base32_corrupt_error(offset: integer) -> errors_Error {
    return errors_Error("illegal base32 data at input byte " + base32_utoa(offset))
}

// base32_strip_newlines returns src without CR/LF, matching Go's
// stripNewlines (0x0d and 0x0a are the only bytes removed).
function base32_strip_newlines(src: [integer]) -> [integer] {
    let out: [integer] = []
    let n = src.length()
    let i = 0
    while i < n {
        let b = src[i] & 0xFF
        if b != 13 && b != 10 {
            out.push(b)
        }
        i = i + 1
    }
    return out
}

// ---- Encoding -------------------------------------------------------------

// An Encoding is a radix-32 encoding scheme defined by a 32-character
// alphabet.  `alphabet` maps a symbol index to its byte value and
// `decode_map` maps a byte value to its symbol index (0xff when invalid).
export class base32_Encoding {
    public let mutable alphabet: [integer]
    public let mutable decode_map: [integer]
    public let mutable pad_char: integer

    public new(alpha: [integer], dmap: [integer], pad: integer) {
        this.alphabet = alpha
        this.decode_map = dmap
        this.pad_char = pad
    }

    /// WithPadding returns an encoding identical to this one except with a
    /// different padding character (or NoPadding to disable padding).
    public function with_padding(padding: integer) -> base32_Encoding {
        return base32_Encoding(this.alphabet, this.decode_map, padding)
    }

    /// EncodedLen returns the length in bytes of the base32 encoding of an
    /// input buffer of length n.
    public function encoded_len(n: integer) -> integer {
        if this.pad_char == base32_PadNone {
            return n / 5 * 8 + (n % 5 * 8 + 4) / 5
        }
        return (n + 4) / 5 * 8
    }

    /// DecodedLen returns the maximum length in bytes of the decoded data
    /// corresponding to n bytes of base32-encoded data.
    public function decoded_len(n: integer) -> integer {
        if this.pad_char == base32_PadNone {
            return n / 8 * 5 + n % 8 * 5 / 8
        }
        return n / 8 * 5
    }

    /// Encode writes EncodedLen(len(src)) bytes of dst starting at
    /// dst_offset and returns the number of bytes written.  The encoding pads
    /// the output to a multiple of 8 bytes.
    public function encode(dst: [integer], dst_offset: integer, src: [integer]) -> integer {
        let n = src.length()
        if n == 0 {
            return 0
        }
        let i = 0
        let o = dst_offset
        while n - i >= 5 {
            // Two 32-bit loads: hi is the first four bytes, lo adds the fifth.
            let hi = ((src[i] & 0xFF) << 24) | ((src[i + 1] & 0xFF) << 16)
                | ((src[i + 2] & 0xFF) << 8) | (src[i + 3] & 0xFF)
            let lo = ((hi << 8) & 0xFFFFFFFF) | (src[i + 4] & 0xFF)
            dst[o] = this.alphabet[(hi >> 27) & 0x1F]
            dst[o + 1] = this.alphabet[(hi >> 22) & 0x1F]
            dst[o + 2] = this.alphabet[(hi >> 17) & 0x1F]
            dst[o + 3] = this.alphabet[(hi >> 12) & 0x1F]
            dst[o + 4] = this.alphabet[(hi >> 7) & 0x1F]
            dst[o + 5] = this.alphabet[(hi >> 2) & 0x1F]
            dst[o + 6] = this.alphabet[(lo >> 5) & 0x1F]
            dst[o + 7] = this.alphabet[lo & 0x1F]
            i = i + 5
            o = o + 8
        }

        let rem = n - i
        if rem == 0 {
            return o - dst_offset
        }

        // Encode the remaining bytes in reverse order, exactly like Go's
        // fallthrough chain: each case also runs the later ones.
        let val = 0
        if rem == 4 {
            val = val | (src[i + 3] & 0xFF)
            dst[o + 6] = this.alphabet[(val << 3) & 0x1F]
            dst[o + 5] = this.alphabet[(val >> 2) & 0x1F]
        }
        if rem == 4 || rem == 3 {
            val = val | ((src[i + 2] & 0xFF) << 8)
            dst[o + 4] = this.alphabet[(val >> 7) & 0x1F]
        }
        if rem == 4 || rem == 3 || rem == 2 {
            val = val | ((src[i + 1] & 0xFF) << 16)
            dst[o + 3] = this.alphabet[(val >> 12) & 0x1F]
            dst[o + 2] = this.alphabet[(val >> 17) & 0x1F]
        }
        val = val | ((src[i] & 0xFF) << 24)
        dst[o + 1] = this.alphabet[(val >> 22) & 0x1F]
        dst[o] = this.alphabet[(val >> 27) & 0x1F]

        // Pad the final quantum.
        if this.pad_char != base32_PadNone {
            let n_pad = (rem * 8 / 5) + 1
            let k = n_pad
            while k < 8 {
                dst[o + k] = this.pad_char & 0xFF
                k = k + 1
            }
            return o + 8 - dst_offset
        }
        // Unpadded: 2, 4, 5 and 7 symbols for 1, 2, 3 and 4 source bytes.
        let wrote = 2
        if rem == 2 {
            wrote = 4
        } else if rem == 3 {
            wrote = 5
        } else if rem == 4 {
            wrote = 7
        }
        return o + wrote - dst_offset
    }

    /// AppendEncode appends the base32 encoding of src to dst and returns the
    /// extended buffer.
    public function append_encode(dst: [integer], src: [integer]) -> [integer] {
        let n = this.encoded_len(src.length())
        let tmp: [integer] = []
        let i = 0
        while i < n {
            tmp.push(0)
            i = i + 1
        }
        this.encode(tmp, 0, src)
        i = 0
        while i < n {
            dst.push(tmp[i])
            i = i + 1
        }
        return dst
    }

    /// EncodeToString returns the base32 encoding of src.
    public function encode_to_string(src: [integer]) -> string {
        let n = this.encoded_len(src.length())
        let tmp: [integer] = []
        let i = 0
        while i < n {
            tmp.push(0)
            i = i + 1
        }
        this.encode(tmp, 0, src)
        let buffer = c.calloc(n + 1, 1)
        i = 0
        while i < n {
            c.memset(base32_offset(buffer, i), tmp[i] & 0xFF, 1)
            i = i + 1
        }
        return buffer as string
    }

    /// Decode decodes src into DecodedLen(len(src)) bytes of dst starting at
    /// dst_offset and returns the number of bytes written.  Newline characters
    /// (\r and \n) are ignored.  On malformed input it returns the bytes
    /// decoded before the error and a CorruptInputError.
    public function decode(dst: [integer], dst_offset: integer, src: [integer]) -> base32_DecodeResult {
        let buf = base32_strip_newlines(src)
        let q = base32_decode_core(this, dst, dst_offset, buf)
        if q.err_at >= 0 {
            return base32_DecodeResult(q.n, base32_corrupt_error(q.err_at), q.err_at, q.end)
        }
        return base32_DecodeResult(q.n, null, 0 - 1, q.end)
    }

    /// AppendDecode appends the base32 decoding of src to dst and returns the
    /// extended buffer.  If the input is malformed, it returns the partially
    /// decoded src and an error.  Newline characters (\r and \n) are ignored.
    public function append_decode(dst: [integer], src: [integer]) -> base32_StringResult {
        let buf = base32_strip_newlines(src)
        // The stripped input is at most as long as the source, so decoding
        // into a buffer of that size always has room for DecodedLen bytes.
        let tmp: [integer] = []
        let size = buf.length()
        let i = 0
        while i < size {
            tmp.push(0)
            i = i + 1
        }
        let q = base32_decode_core(this, tmp, 0, buf)
        i = 0
        while i < q.n {
            dst.push(tmp[i])
            i = i + 1
        }
        if q.err_at >= 0 {
            return base32_StringResult(dst, base32_corrupt_error(q.err_at), q.err_at)
        }
        return base32_StringResult(dst, null, 0 - 1)
    }

    /// DecodeString returns the bytes represented by the base32 string s.
    /// New line characters (\r and \n) are ignored.
    public function decode_string(s: string) -> base32_StringResult {
        let src: [integer] = []
        let n = string_length(s)
        let i = 0
        while i < n {
            src.push(base32_byte_at(s, i))
            i = i + 1
        }
        return this.append_decode([], src)
    }
}

// ---- decoder state machine ------------------------------------------------

// base32_decode_core decodes src, which Go's decode() assumes has already had
// its newlines stripped.  It is a direct transcription of Go's quantum loop
// (without the 32-bit fast path).  `dst` must already hold DecodedLen bytes
// from dst_offset; the caller sizes it.
function base32_decode_core(enc: base32_Encoding, dst: [integer], dst_offset: integer, src: [integer]) -> base32_CoreResult {
    let olen = src.length()
    let si = 0
    let n = 0
    let dsti = dst_offset
    let end = false

    while si < olen && !end {
        let dbuf: [integer] = [0, 0, 0, 0, 0, 0, 0, 0]
        let dlen = 8
        let j = 0

        while j < 8 {
            if si == olen {
                if enc.pad_char != base32_PadNone {
                    // We have reached the end and are missing padding.
                    // Go: CorruptInputError(olen - len(src) - j); `si` is the
                    // number of bytes consumed, so olen - len(src) == si.
                    return base32_CoreResult(n, false, si - j)
                }
                // The end, and no padding is expected.
                dlen = j
                end = true
                break
            }
            let in_b = src[si] & 0xFF
            si = si + 1
            let rem = olen - si
            if in_b == (enc.pad_char & 0xFF) && j >= 2 && rem < 8 {
                // We have reached the end and there is padding.
                if rem + j < 8 - 1 {
                    // Not enough padding.
                    return base32_CoreResult(n, false, olen)
                }
                let k = 0
                while k < 8 - 1 - j {
                    if rem > k && (src[si + k] & 0xFF) != (enc.pad_char & 0xFF) {
                        // Incorrect padding.
                        return base32_CoreResult(n, false, olen - rem + k - 1)
                    }
                    k = k + 1
                }
                dlen = j
                end = true
                // 7, 5 and 2 are not valid padding lengths, so 1, 3 and 6 are
                // not valid dlen values.
                if dlen == 1 || dlen == 3 || dlen == 6 {
                    return base32_CoreResult(n, false, olen - rem - 1)
                }
                break
            }
            dbuf[j] = enc.decode_map[in_b]
            if dbuf[j] == 0xFF {
                return base32_CoreResult(n, false, olen - rem - 1)
            }
            j = j + 1
        }

        // Pack 8 x 5-bit source blocks into a 5-byte destination quantum.
        // The chain is Go's switch fallthrough, written out.
        if dlen == 8 {
            dst[dsti + 4] = ((dbuf[6] << 5) | dbuf[7]) & 0xFF
            n = n + 1
        }
        if dlen == 8 || dlen == 7 {
            dst[dsti + 3] = ((dbuf[4] << 7) | (dbuf[5] << 2) | (dbuf[6] >> 3)) & 0xFF
            n = n + 1
        }
        if dlen == 8 || dlen == 7 || dlen == 5 {
            dst[dsti + 2] = ((dbuf[3] << 4) | (dbuf[4] >> 1)) & 0xFF
            n = n + 1
        }
        if dlen == 8 || dlen == 7 || dlen == 5 || dlen == 4 {
            dst[dsti + 1] = ((dbuf[1] << 6) | (dbuf[2] << 1) | (dbuf[3] >> 4)) & 0xFF
            n = n + 1
        }
        if dlen == 8 || dlen == 7 || dlen == 5 || dlen == 4 || dlen == 2 {
            dst[dsti] = ((dbuf[0] << 3) | (dbuf[1] >> 2)) & 0xFF
            n = n + 1
        }
        dsti = dsti + 5
    }
    return base32_CoreResult(n, end, 0 - 1)
}

// ---- constructors and encodings -------------------------------------------

// NewEncoding returns a new padded Encoding defined by the given alphabet,
// which must be a 32-byte string.  (The panics Go raises on a malformed
// alphabet are not available in xllvm; see the header.)
export function base32_new_encoding(alphabet: string) -> base32_Encoding {
    let alpha: [integer] = []
    let n = string_length(alphabet)
    let i = 0
    while i < 32 {
        let b = 0
        if i < n {
            b = base32_byte_at(alphabet, i)
        }
        alpha.push(b)
        i = i + 1
    }
    let dmap: [integer] = []
    i = 0
    while i < 256 {
        dmap.push(0xFF)
        i = i + 1
    }
    i = 0
    while i < 32 {
        let b = alpha[i]
        // Go panics on CR/LF and on duplicates; keep the first occurrence.
        if b != 10 && b != 13 {
            if dmap[b] == 0xFF {
                dmap[b] = i
            }
        }
        i = i + 1
    }
    return base32_Encoding(alpha, dmap, base32_PadStd)
}

function base32_make_raw(alphabet: string) -> base32_Encoding {
    return base32_new_encoding(alphabet).with_padding(base32_PadNone)
}

/// StdEncoding is the standard base32 encoding, as defined in RFC 4648.
export let base32_StdEncoding = base32_new_encoding(base32_std_alphabet)

/// HexEncoding is the "Extended Hex Alphabet" defined in RFC 4648.  It is
/// typically used in DNS.
export let base32_HexEncoding = base32_new_encoding(base32_hex_alphabet)

/// RawStdEncoding is StdEncoding with NoPadding (X convenience alias for
/// StdEncoding.WithPadding(NoPadding); Go has no such package variable).
export let base32_RawStdEncoding = base32_make_raw(base32_std_alphabet)

/// RawHexEncoding is HexEncoding with NoPadding (X convenience alias).
export let base32_RawHexEncoding = base32_make_raw(base32_hex_alphabet)
