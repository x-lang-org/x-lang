module std.encoding.base64

import std.platform.c
import std.errors

// Package base64 implements base64 encoding as specified by RFC 4648.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/encoding/base64/base64.go
// API map:
//   StdPadding                     -> base64.PadStd         ('=', 61)
//   NoPadding                      -> base64.PadNone        (-1)
//   Encoding                       -> class base64_Encoding
//   NewEncoding                    -> base64.new_encoding
//   Encoding.WithPadding           -> Encoding.with_padding
//   Encoding.Strict                -> Encoding.strict
//   StdEncoding                    -> base64.StdEncoding
//   URLEncoding                    -> base64.URLEncoding
//   RawStdEncoding                 -> base64.RawStdEncoding
//   RawURLEncoding                 -> base64.RawURLEncoding
//   Encoding.Encode                -> Encoding.encode        (dst, dst_offset, src)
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
//     decoders return result classes (base64_DecodeResult / base64_StringResult)
//     whose `err` field is null on success.  CorruptInputError is an integer
//     offset, exposed as `offset` (-1 when there is no error), and `err` holds
//     an errors_Error whose text is Go's
//     "illegal base64 data at input byte N".
//   * Every package symbol carries the `base64_` prefix because the
//     manifest registers the package under its last dotted component
//     (`base64`), and the sema hook looks up `base64.<Name>` in the
//     flattened module.
//   * Go's CorruptInputError is a distinct type; here callers compare
//     `offset` (the value Go's tests compare) instead of the error type.
//   * The decoder's 32/64-bit assemble fast paths are omitted: they are pure
//     optimization and Go requires both paths to agree, so decoding only
//     through decodeQuantum is behaviorally identical.
//   * panic is not available in xllvm, so the precondition panics of
//     NewEncoding (alphabet not 64 bytes, duplicate symbols, CR/LF) and
//     WithPadding (invalid or in-alphabet padding) are not reported: the
//     constructor keeps the first occurrence of a byte and pads a short
//     alphabet with zero bytes.  EncodedLen's overflow panic is likewise
//     unreported.

export const base64_PadStd: integer = 61
export const base64_PadNone: integer = 0 - 1

const base64_std_alphabet: string = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
const base64_url_alphabet: string = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

// ---- result classes -------------------------------------------------------

export class base64_DecodeResult {
    /// Number of bytes written to dst before stopping.
    public let mutable value: integer
    /// Null on success.
    public let mutable err: errors_Error
    /// Byte offset of the corrupt input, -1 when err is null.
    public let mutable offset: integer
    public new(n: integer, e: errors_Error, at: integer) {
        this.value = n
        this.err = e
        this.offset = at
    }
}

export class base64_StringResult {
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

// base64_Quantum is one decoded quantum: the next source index, the number of
// bytes produced (0..3) and those bytes, plus the CorruptInputError offset
// (-1 when the quantum is fine).  Returning the bytes lets Decode write into
// a destination and AppendDecode push into a buffer without duplicating the
// state machine.
class base64_Quantum {
    public let mutable si: integer
    public let mutable count: integer
    public let mutable b0: integer
    public let mutable b1: integer
    public let mutable b2: integer
    public let mutable err_at: integer
    public new(nsi: integer, c: integer, x: integer, y: integer, z: integer, e: integer) {
        this.si = nsi
        this.count = c
        this.b0 = x
        this.b1 = y
        this.b2 = z
        this.err_at = e
    }
}

// ---- helpers --------------------------------------------------------------

function base64_byte_at(s: string, i: integer) -> integer {
    return (s[i] as integer) & 0xFF
}

function base64_offset(buffer: *(), n: integer) -> *() {
    return ((buffer as integer) + n) as *()
}

function base64_utoa(v: integer) -> string {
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

// base64_corrupt_error builds the errors_Error standing in for Go's
// CorruptInputError(offset): "illegal base64 data at input byte N".
export function base64_corrupt_error(offset: integer) -> errors_Error {
    return errors_Error("illegal base64 data at input byte " + base64_utoa(offset))
}

// ---- Encoding -------------------------------------------------------------

// An Encoding is a radix-64 encoding scheme defined by a 64-character
// alphabet.  `alphabet` maps a symbol index to its byte value and
// `decode_map` maps a byte value to its symbol index (0xff when invalid).
export class base64_Encoding {
    public let mutable alphabet: [integer]
    public let mutable decode_map: [integer]
    public let mutable pad_char: integer
    public let mutable is_strict: boolean

    public new(alpha: [integer], dmap: [integer], pad: integer, strict_mode: boolean) {
        this.alphabet = alpha
        this.decode_map = dmap
        this.pad_char = pad
        this.is_strict = strict_mode
    }

    /// WithPadding returns an encoding identical to this one except with a
    /// different padding character (or NoPadding to disable padding).
    public function with_padding(padding: integer) -> base64_Encoding {
        return base64_Encoding(this.alphabet, this.decode_map, padding, this.is_strict)
    }

    /// Strict returns an encoding identical to this one with strict decoding
    /// enabled: trailing padding bits must be zero (RFC 4648 section 3.5).
    public function strict() -> base64_Encoding {
        return base64_Encoding(this.alphabet, this.decode_map, this.pad_char, true)
    }

    /// EncodedLen returns the length in bytes of the encoding of n bytes.
    public function encoded_len(n: integer) -> integer {
        if this.pad_char == base64_PadNone {
            // Minimum number of 6-bit characters.
            return n / 3 * 4 + (n % 3 * 8 + 5) / 6
        }
        // Minimum number of 4-character quanta, 3 bytes each.
        return (n + 2) / 3 * 4
    }

    /// DecodedLen returns the maximum length in bytes of the decoded data
    /// corresponding to n bytes of base64-encoded data.
    public function decoded_len(n: integer) -> integer {
        if this.pad_char == base64_PadNone {
            // Unpadded data may end with a partial block of 2-3 characters.
            return n / 4 * 3 + n % 4 * 6 / 8
        }
        // Padded base64 is always a multiple of 4 characters.
        return n / 4 * 3
    }

    /// Encode writes EncodedLen(len(src)) bytes of dst starting at
    /// dst_offset and returns the number of bytes written.
    public function encode(dst: [integer], dst_offset: integer, src: [integer]) -> integer {
        let n = src.length()
        let i = 0
        let o = dst_offset
        while i + 2 < n {
            // Convert 3 x 8-bit source bytes into 4 symbols.
            let val = ((src[i] & 0xFF) << 16) | ((src[i + 1] & 0xFF) << 8) | (src[i + 2] & 0xFF)
            dst[o] = this.alphabet[(val >> 18) & 0x3F]
            dst[o + 1] = this.alphabet[(val >> 12) & 0x3F]
            dst[o + 2] = this.alphabet[(val >> 6) & 0x3F]
            dst[o + 3] = this.alphabet[val & 0x3F]
            i = i + 3
            o = o + 4
        }
        let rem = n - i
        if rem == 1 {
            let val = (src[i] & 0xFF) << 16
            dst[o] = this.alphabet[(val >> 18) & 0x3F]
            dst[o + 1] = this.alphabet[(val >> 12) & 0x3F]
            if this.pad_char != base64_PadNone {
                dst[o + 2] = this.pad_char & 0xFF
                dst[o + 3] = this.pad_char & 0xFF
                return o + 4 - dst_offset
            }
            return o + 2 - dst_offset
        } else if rem == 2 {
            let val = ((src[i] & 0xFF) << 16) | ((src[i + 1] & 0xFF) << 8)
            dst[o] = this.alphabet[(val >> 18) & 0x3F]
            dst[o + 1] = this.alphabet[(val >> 12) & 0x3F]
            dst[o + 2] = this.alphabet[(val >> 6) & 0x3F]
            if this.pad_char != base64_PadNone {
                dst[o + 3] = this.pad_char & 0xFF
                return o + 4 - dst_offset
            }
            return o + 3 - dst_offset
        }
        return o - dst_offset
    }

    /// AppendEncode appends the base64 encoding of src to dst and returns the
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

    /// EncodeToString returns the base64 encoding of src.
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
            c.memset(base64_offset(buffer, i), tmp[i] & 0xFF, 1)
            i = i + 1
        }
        return buffer as string
    }

    /// Decode decodes src into DecodedLen(len(src)) bytes of dst starting at
    /// dst_offset and returns the number of bytes written.  On malformed input
    /// it returns the bytes decoded before the error and a CorruptInputError.
    public function decode(dst: [integer], dst_offset: integer, src: [integer]) -> base64_DecodeResult {
        let n = src.length()
        let si = 0
        let out = 0
        while si < n {
            let q = base64_decode_quantum(this, src, si)
            si = q.si
            let k = 0
            while k < q.count {
                if k == 0 {
                    dst[dst_offset + out] = q.b0
                } else if k == 1 {
                    dst[dst_offset + out + 1] = q.b1
                } else {
                    dst[dst_offset + out + 2] = q.b2
                }
                k = k + 1
            }
            out = out + q.count
            if q.err_at >= 0 {
                return base64_DecodeResult(out, base64_corrupt_error(q.err_at), q.err_at)
            }
        }
        return base64_DecodeResult(out, null, 0 - 1)
    }

    /// AppendDecode appends the decoding of src to dst and returns the
    /// extended buffer.  If the input is malformed it returns the partially
    /// decoded src and an error.
    public function append_decode(dst: [integer], src: [integer]) -> base64_StringResult {
        let n = src.length()
        let si = 0
        while si < n {
            let q = base64_decode_quantum(this, src, si)
            si = q.si
            if q.count > 0 {
                dst.push(q.b0)
            }
            if q.count > 1 {
                dst.push(q.b1)
            }
            if q.count > 2 {
                dst.push(q.b2)
            }
            if q.err_at >= 0 {
                return base64_StringResult(dst, base64_corrupt_error(q.err_at), q.err_at)
            }
        }
        return base64_StringResult(dst, null, 0 - 1)
    }

    /// DecodeString returns the bytes represented by the base64 string s.
    /// New line characters (\r and \n) are ignored.
    public function decode_string(s: string) -> base64_StringResult {
        let src: [integer] = []
        let n = string_length(s)
        let i = 0
        while i < n {
            src.push(base64_byte_at(s, i))
            i = i + 1
        }
        return this.append_decode([], src)
    }
}

// ---- decoder state machine ------------------------------------------------

// base64_decode_quantum decodes up to 4 base64 bytes starting at si in src.
// It mirrors Go's Encoding.decodeQuantum: newlines are skipped, padding ends
// the quantum, and `err_at` is CorruptInputError's offset (-1 when fine).
function base64_decode_quantum(enc: base64_Encoding, src: [integer], si_start: integer) -> base64_Quantum {
    let dbuf: [integer] = [0, 0, 0, 0]
    let n = src.length()
    let si = si_start
    let err_at = 0 - 1
    let dlen = 4
    let stop = false
    let j = 0

    while j < 4 && !stop {
        if si == n {
            if j == 0 {
                // Nothing left at all.
                return base64_Quantum(si, 0, 0, 0, 0, 0 - 1)
            }
            if j == 1 || enc.pad_char != base64_PadNone {
                // A lone character, or a short quantum that needs padding.
                return base64_Quantum(si, 0, 0, 0, 0, si - j)
            }
            dlen = j
            stop = true
        } else {
            let in_b = src[si] & 0xFF
            si = si + 1
            let out = enc.decode_map[in_b]
            if out != 0xFF {
                dbuf[j] = out
                j = j + 1
            } else if in_b == 10 || in_b == 13 {
                // CR and LF are ignored anywhere in the input.
            } else if in_b != enc.pad_char {
                return base64_Quantum(si, 0, 0, 0, 0, si - 1)
            } else {
                // We have reached the padding that ends the input.
                if j == 0 || j == 1 {
                    // Incorrect padding.
                    return base64_Quantum(si, 0, 0, 0, 0, si - 1)
                }
                if j == 2 {
                    // "==" is expected; the first "=" was already consumed.
                    // Skip over newlines.
                    while si < n && (src[si] == 10 || src[si] == 13) {
                        si = si + 1
                    }
                    if si == n {
                        // Not enough padding.
                        return base64_Quantum(si, 0, 0, 0, 0, n)
                    }
                    if (src[si] & 0xFF) != enc.pad_char {
                        // Incorrect padding.
                        return base64_Quantum(si, 0, 0, 0, 0, si - 1)
                    }
                    si = si + 1
                }
                // Skip over newlines.
                while si < n && (src[si] == 10 || src[si] == 13) {
                    si = si + 1
                }
                if si < n {
                    // Trailing garbage.
                    err_at = si
                }
                dlen = j
                stop = true
            }
        }
    }

    // Convert 4 x 6-bit source bytes into 3 bytes.  The switch/fallthrough in
    // Go zeroes dbuf[2] for a full quantum and dbuf[1] after the 3-byte case,
    // which is what the strict checks below must see.
    let val = (dbuf[0] << 18) | (dbuf[1] << 12) | (dbuf[2] << 6) | dbuf[3]
    let high = (val >> 16) & 0xFF
    let mid = (val >> 8) & 0xFF
    let low = val & 0xFF
    let c0 = 0
    let c1 = 0
    let c2 = 0

    if dlen == 4 {
        c2 = low
        low = 0
    }
    if dlen == 4 || dlen == 3 {
        c1 = mid
        if enc.is_strict && low != 0 {
            return base64_Quantum(si, 0, 0, 0, 0, si - 1)
        }
        mid = 0
    }
    if dlen >= 2 {
        c0 = high
        if enc.is_strict && (mid != 0 || low != 0) {
            return base64_Quantum(si, 0, 0, 0, 0, si - 2)
        }
    }
    return base64_Quantum(si, dlen - 1, c0, c1, c2, err_at)
}

// ---- constructors and encodings -------------------------------------------

// NewEncoding returns a new padded Encoding defined by the given alphabet,
// which must be a 64-byte string.  (The panics Go raises on a malformed
// alphabet are not available in xllvm; see the header.)
export function base64_new_encoding(alphabet: string) -> base64_Encoding {
    let alpha: [integer] = []
    let n = string_length(alphabet)
    let i = 0
    while i < 64 {
        let b = 0
        if i < n {
            b = base64_byte_at(alphabet, i)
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
    while i < 64 {
        let b = alpha[i]
        // Go panics on CR/LF and on duplicates; keep the first occurrence.
        if b != 10 && b != 13 {
            if dmap[b] == 0xFF {
                dmap[b] = i
            }
        }
        i = i + 1
    }
    return base64_Encoding(alpha, dmap, base64_PadStd, false)
}

function base64_make_raw(alphabet: string) -> base64_Encoding {
    return base64_new_encoding(alphabet).with_padding(base64_PadNone)
}

/// StdEncoding is the standard base64 encoding defined in RFC 4648.
export let base64_StdEncoding = base64_new_encoding(base64_std_alphabet)

/// URLEncoding is the alternate RFC 4648 encoding with - and _ substituted
/// for + and /.
export let base64_URLEncoding = base64_new_encoding(base64_url_alphabet)

/// RawStdEncoding is the standard raw, unpadded base64 encoding.
export let base64_RawStdEncoding = base64_make_raw(base64_std_alphabet)

/// RawURLEncoding is the unpadded alternate base64 encoding.
export let base64_RawURLEncoding = base64_make_raw(base64_url_alphabet)
