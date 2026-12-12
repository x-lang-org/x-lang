module std.encoding.ascii85

import std.platform.c
import std.errors

// Package ascii85 implements the ascii85 data encoding as used in the btoa
// tool and Adobe's PostScript and PDF document formats.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/encoding/ascii85/ascii85.go
//         (test tables: src/encoding/ascii85/ascii85_test.go)
// API map:
//   MaxEncodedLen                   -> ascii85.max_encoded_len
//   Encode                          -> ascii85.encode (dst, dst_offset, src) -> n
//   Decode                          -> ascii85.decode (dst, dst_offset, src, flush)
//                                      -> ascii85_DecodeResult(ndst, nsrc, err, offset)
//   CorruptInputError               -> the result's `offset` field plus an
//                                      errors_Error carrying Go's message
//   NewEncoder, NewDecoder          -> deferred: they need io.Writer / io.Reader
//   EncodeToString, DecodeString    -> X convenience wrappers over Encode and
//                                      Decode with flush=true (Go's package has
//                                      no such exports; the names follow the
//                                      base64/base32 siblings)
//
// Deviations:
//   * Go's []byte is an [integer] array in X (one element per byte, 0..255).
//     Arrays cannot be sliced, so Encode/Decode take a destination offset
//     instead of writing from dst[0].  Encode copies each 5-symbol block
//     through a local 5-byte scratch array instead of probing dst[4] on every
//     block; the produced bytes are identical (Go's extra zeroing only touches
//     positions at or beyond the returned length, which no caller reads).
//   * Go returns (int, int, error) from Decode; X has no tuples, so it returns
//     ascii85_DecodeResult whose `err` is null on success and whose `offset`
//     is the CorruptInputError byte (-1 when there is no error).
//   * CorruptInputError is a distinct Go type; callers here compare `offset`
//     (the value Go's tests assert on) instead of the error type.
//   * Go's ascii85 package has no ErrLength sentinel.  The one flush-time
//     length error (a single dangling symbol) is CorruptInputError(len(src)),
//     carrying "illegal ascii85 data at input byte N", exactly as Go's Decode
//     returns it.
//   * Decode does **not** strip "<~" and "~>" wrappers: at this commit Go's
//     Decode documents that the caller must strip them, and its loop treats
//     '<' as a data symbol and '~' as corrupt input.  decode_string preserves
//     that behavior (there is no hidden pre-processing).
//   * uint32 arithmetic in Decode (v*85 + digit, v <<= 8) wraps modulo 2^32 in
//     Go; the 64-bit X integer is masked with & 0xFFFFFFFF at each step.
//   * panic is not available and none is needed: Go's ascii85 has no panic.
//   * Every package symbol carries the `ascii85_` prefix because the manifest
//     registers the package under its last dotted component (`ascii85`), and
//     the sema hook looks up `ascii85.<Name>` in the flattened module.

// ---- result classes -------------------------------------------------------

export class ascii85_DecodeResult {
    /// Number of bytes written to dst.
    public let mutable ndst: integer
    /// Number of source bytes consumed.
    public let mutable nsrc: integer
    /// Null on success.
    public let mutable err: errors_Error
    /// Byte offset of the corrupt input, -1 when err is null.
    public let mutable offset: integer
    public new(nd: integer, ns: integer, e: errors_Error, at: integer) {
        this.ndst = nd
        this.nsrc = ns
        this.err = e
        this.offset = at
    }
}

export class ascii85_StringResult {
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

// ---- helpers --------------------------------------------------------------

function ascii85_byte_at(s: string, i: integer) -> integer {
    return (s[i] as integer) & 0xFF
}

function ascii85_offset(buffer: *(), n: integer) -> *() {
    return ((buffer as integer) + n) as *()
}

function ascii85_utoa(v: integer) -> string {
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

// ascii85_corrupt_error builds the errors_Error standing in for Go's
// CorruptInputError(offset): "illegal ascii85 data at input byte N".
export function ascii85_corrupt_error(offset: integer) -> errors_Error {
    return errors_Error("illegal ascii85 data at input byte " + ascii85_utoa(offset))
}

// ---- encoding -------------------------------------------------------------

/// MaxEncodedLen returns the maximum length of an encoding of n source bytes.
export function ascii85_max_encoded_len(n: integer) -> integer {
    return (n + 3) / 4 * 5
}

/// Encode encodes src into at most MaxEncodedLen(len(src)) bytes of dst
/// starting at dst_offset, returning the actual number of bytes written.
///
/// The encoding handles 4-byte chunks, using a special encoding for the last
/// fragment.  Often, ascii85-encoded data is wrapped in <~ and ~> symbols;
/// Encode does not add these.
export function ascii85_encode(dst: [integer], dst_offset: integer, src: [integer]) -> integer {
    let n = src.length()
    if n == 0 {
        return 0
    }
    let si = 0
    let o = dst_offset
    let written = 0
    while si < n {
        let rem = n - si
        // Unpack up to 4 bytes into v, most significant byte first.
        let v = 0
        if rem >= 4 {
            v = ((src[si] & 0xFF) << 24) | ((src[si + 1] & 0xFF) << 16)
                | ((src[si + 2] & 0xFF) << 8) | (src[si + 3] & 0xFF)
        } else if rem == 3 {
            v = ((src[si] & 0xFF) << 24) | ((src[si + 1] & 0xFF) << 16)
                | ((src[si + 2] & 0xFF) << 8)
        } else if rem == 2 {
            v = ((src[si] & 0xFF) << 24) | ((src[si + 1] & 0xFF) << 16)
        } else {
            v = (src[si] & 0xFF) << 24
        }

        // Special case: zero (!!!!!) shortens to z.
        if v == 0 && rem >= 4 {
            dst[o] = 122
            o = o + 1
            written = written + 1
            si = si + 4
        } else {
            // Otherwise, 5 base-85 digits starting at '!'.
            let digits: [integer] = [0, 0, 0, 0, 0]
            let x = v
            let k = 4
            while k >= 0 {
                digits[k] = 33 + x % 85
                x = x / 85
                k = k - 1
            }
            // If src was short, discard the low destination bytes.
            let m = 5
            if rem < 4 {
                m = rem + 1
            }
            k = 0
            while k < m {
                dst[o + k] = digits[k]
                k = k + 1
            }
            o = o + m
            written = written + m
            if rem < 4 {
                si = si + rem
            } else {
                si = si + 4
            }
        }
    }
    return written
}

/// EncodeToString returns the ascii85 encoding of src (X convenience: Go's
/// ascii85 package exports no string form).
export function ascii85_encode_to_string(src: [integer]) -> string {
    let n = ascii85_max_encoded_len(src.length())
    let tmp: [integer] = []
    let i = 0
    while i < n {
        tmp.push(0)
        i = i + 1
    }
    let got = ascii85_encode(tmp, 0, src)
    let buffer = c.calloc(got + 1, 1)
    i = 0
    while i < got {
        c.memset(ascii85_offset(buffer, i), tmp[i] & 0xFF, 1)
        i = i + 1
    }
    return buffer as string
}

// ---- decoding -------------------------------------------------------------

/// Decode decodes src into dst starting at dst_offset, returning both the
/// number of bytes written and the number consumed from src.  Decode ignores
/// space and control characters in src.  If src contains invalid ascii85
/// data, Decode returns 0, 0 and a CorruptInputError.
///
/// If flush is true, Decode assumes that src represents the end of the input
/// stream and processes it completely rather than wait for the completion of
/// another 32-bit block.
export function ascii85_decode(dst: [integer], dst_offset: integer, src: [integer], flush: boolean) -> ascii85_DecodeResult {
    let n = src.length()
    let v = 0
    let nb = 0
    let ndst = 0
    let nsrc = 0
    let i = 0
    while i < n {
        let b = src[i] & 0xFF
        // The Go loop checks the destination room before every byte.
        if (dst.length() - dst_offset - ndst) < 4 {
            return ascii85_DecodeResult(ndst, nsrc, null, 0 - 1)
        }
        if b <= 32 {
            // Space and control characters are ignored.
        } else if b == 122 && nb == 0 {
            // 'z' is a full block of zeroes.
            nb = 5
            v = 0
        } else if b >= 33 && b <= 117 {
            // '!' through 'u' are the five-bit base-85 digits.
            v = (v * 85 + (b - 33)) & 0xFFFFFFFF
            nb = nb + 1
        } else {
            return ascii85_DecodeResult(0, 0, ascii85_corrupt_error(i), i)
        }
        if nb == 5 {
            nsrc = i + 1
            dst[dst_offset + ndst] = (v >> 24) & 0xFF
            dst[dst_offset + ndst + 1] = (v >> 16) & 0xFF
            dst[dst_offset + ndst + 2] = (v >> 8) & 0xFF
            dst[dst_offset + ndst + 3] = v & 0xFF
            ndst = ndst + 4
            nb = 0
            v = 0
        }
        i = i + 1
    }
    if flush {
        nsrc = n
        if nb > 0 {
            // The number of output bytes in the last fragment is the number
            // of leftover input bytes minus one.
            if nb == 1 {
                return ascii85_DecodeResult(0, 0, ascii85_corrupt_error(n), n)
            }
            let k = nb
            while k < 5 {
                // Assume the worst case digit (84) so the top bits are right.
                v = (v * 85 + 84) & 0xFFFFFFFF
                k = k + 1
            }
            k = 0
            while k < nb - 1 {
                dst[dst_offset + ndst] = (v >> 24) & 0xFF
                v = (v << 8) & 0xFFFFFFFF
                ndst = ndst + 1
                k = k + 1
            }
        }
    }
    return ascii85_DecodeResult(ndst, nsrc, null, 0 - 1)
}

/// DecodeString returns the bytes represented by the ascii85 string s (X
/// convenience: Go's ascii85 package exports no string form).  It is Decode
/// with flush=true; "<~" and "~>" are not stripped, exactly as Go's Decode
/// leaves them to the caller.
export function ascii85_decode_string(s: string) -> ascii85_StringResult {
    let src: [integer] = []
    let n = string_length(s)
    let i = 0
    while i < n {
        src.push(ascii85_byte_at(s, i))
        i = i + 1
    }
    let dst: [integer] = []
    i = 0
    while i < 4 * n + 4 {
        dst.push(0)
        i = i + 1
    }
    let r = ascii85_decode(dst, 0, src, true)
    let out: [integer] = []
    i = 0
    while i < r.ndst {
        out.push(dst[i])
        i = i + 1
    }
    return ascii85_StringResult(out, r.err, r.offset)
}
