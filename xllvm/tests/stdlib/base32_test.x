// base32 acceptance tests.
//
// The cases are Go's src/encoding/base32/base32_test.go tables: TestEncode,
// TestDecode (including the unexported decode's `end` value), TestDecodeCorrupt,
// TestDecodeCorruptOffset, TestEncodedLen, TestDecodedLen, TestWithCustomPadding,
// TestWithoutPadding, TestDecodeWithPadding, TestDecodeWithWrongPadding,
// TestNewLineCharacters, TestWithPadding and TestBig.  The stream tests
// (TestEncoder, TestEncoderBuffering, TestDecoder, TestDecoderBuffering*,
// TestIssue20044, TestDecoderError, TestReaderEOF, TestDecoderIssue4779,
// TestBufferedDecoding*) are deferred with NewEncoder/NewDecoder because
// xllvm has no io.Reader/io.Writer.
//
// Go compares errors with nil and CorruptInputError(offset); here the result
// classes carry `err` (null on success) and `offset` (-1 on success), so that
// is what this program asserts on.  Byte slices are [integer], printed as
// decimal values separated by spaces.  Every assertion that passes prints
// "ok <check>"; a failure prints "FAIL ..." so the expected-output diff pins
// it.

import std.encoding.base32
import std.strings
import std.strconv
import std.errors

// ---- Go's pairs -- decoded, encoded --------------------------------------
const dec: [[integer]] = [
    [],
    [102],
    [102, 111],
    [102, 111, 111],
    [102, 111, 111, 98],
    [102, 111, 111, 98, 97],
    [102, 111, 111, 98, 97, 114],
    [115, 117, 114, 101, 46],
    [115, 117, 114, 101],
    [115, 117, 114],
    [115, 117],
    [108, 101, 97, 115, 117, 114, 101, 46],
    [101, 97, 115, 117, 114, 101, 46],
    [97, 115, 117, 114, 101, 46],
    [115, 117, 114, 101, 46]
]

const enc: [string] = [
    "",
    "MY======",
    "MZXQ====",
    "MZXW6===",
    "MZXW6YQ=",
    "MZXW6YTB",
    "MZXW6YTBOI======",
    "ON2XEZJO",
    "ON2XEZI=",
    "ON2XE===",
    "ON2Q====",
    "NRSWC43VOJSS4===",
    "MVQXG5LSMUXA====",
    "MFZXK4TFFY======",
    "ON2XEZJO"
]

const big_decoded: string = "Twas brillig, and the slithy toves"
const big_encoded: string = "KR3WC4ZAMJZGS3DMNFTSYIDBNZSCA5DIMUQHG3DJORUHSIDUN53GK4Y="

// ---- helpers --------------------------------------------------------------

function b32_bytes_of(s: string) -> [integer] {
    let out: [integer] = []
    let i = 0
    while i < string_length(s) {
        out.push((s[i] as integer) & 0xFF)
        i = i + 1
    }
    return out
}

function b32_text(a: [integer], off: integer, count: integer) -> string {
    return strings.from_bytes(a, off, count)
}

function b32_list(a: [integer]) -> string {
    let s = "[" + strconv.itoa(a.length()) + "]"
    let i = 0
    while i < a.length() {
        s = s + " " + strconv.itoa(a[i])
        i = i + 1
    }
    return s
}

function b32_same(a: [integer], b: [integer]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    let i = 0
    while i < a.length() {
        if a[i] != b[i] {
            return false
        }
        i = i + 1
    }
    return true
}

// b32_slice copies count elements starting at off out of a.
function b32_slice(a: [integer], off: integer, count: integer) -> [integer] {
    let out: [integer] = []
    let i = 0
    while i < count {
        out.push(a[off + i])
        i = i + 1
    }
    return out
}

function b32_err_text(e: errors_Error) -> string {
    if e == null {
        return "nil"
    }
    return e.error()
}

function b32_flag(b: boolean) -> string {
    return strconv.format_bool(b)
}

function b32_raw(encoding: base32_Encoding, src: [integer]) -> string {
    return encoding.encode_to_string(src)
}

function b32_unpadded(encoding: base32_Encoding, src: [integer]) -> string {
    let full = encoding.encode_to_string(src)
    return strings.trim_right(full, "=")
}

// ---- TestEncode ----------------------------------------------------------

function test_encode() {
    let p = 0
    while p < enc.length() {
        let got = b32_raw(base32.StdEncoding, dec[p])
        if got != enc[p] {
            println("FAIL Encode(" + strconv.quote(strconv.quote(enc[p])) + ") #" + strconv.itoa(p) + " = " + strconv.quote(got) + ", want " + strconv.quote(enc[p]))
        }

        // Encode into an explicit destination after "lead".
        let lead = b32_bytes_of("lead")
        let size = base32.StdEncoding.encoded_len(dec[p].length())
        let start = lead.length()
        let i = 0
        while i < size {
            lead.push(0)
            i = i + 1
        }
        let n = base32.StdEncoding.encode(lead, start, dec[p])
        if n != size || b32_text(lead, start, n) != enc[p] || b32_text(lead, 0, start) != "lead" {
            println("FAIL Encode-into #" + strconv.itoa(p) + " n=" + strconv.itoa(n) + " got " + strconv.quote(b32_text(lead, start, n)))
        }

        // AppendEncode appends after "lead", exactly as Go's test does.
        let app = base32.StdEncoding.append_encode(b32_bytes_of("lead"), dec[p])
        if b32_text(app, 0, app.length()) != "lead" + enc[p] {
            println("FAIL AppendEncode #" + strconv.itoa(p) + " = " + strconv.quote(b32_text(app, 0, app.length())))
        }
        p = p + 1
    }
    println("ok encode " + strconv.itoa(enc.length()) + " pairs")
}

// ---- TestDecode ----------------------------------------------------------

function test_decode() {
    let p = 0
    while p < enc.length() {
        let text = enc[p]
        let src = b32_bytes_of(text)

        // Decode into a destination sized by DecodedLen.
        let dst: [integer] = []
        let size = base32.StdEncoding.decoded_len(src.length())
        let i = 0
        while i < size {
            dst.push(0)
            i = i + 1
        }
        let dr = base32.StdEncoding.decode(dst, 0, src)
        if dr.err != null || dr.value != dec[p].length() {
            println("FAIL Decode(" + strconv.quote(text) + ") #" + strconv.itoa(p) + " n=" + strconv.itoa(dr.value) + ": " + b32_err_text(dr.err))
        } else {
            let cut: [integer] = []
            i = 0
            while i < dr.value {
                cut.push(dst[i])
                i = i + 1
            }
            if !b32_same(cut, dec[p]) {
                println("FAIL Decode(" + strconv.quote(text) + ") #" + strconv.itoa(p) + " = " + b32_list(cut))
            }
        }
        // Go's TestDecode also asserts the unexported `end` flag: it is true
        // exactly when the last symbol is padding.
        if src.length() > 0 {
            let want_end: boolean = (src[src.length() - 1] & 0xFF) == 61
            let got_end: boolean = dr.end
            if !b32_same_flag(got_end, want_end) {
                println("FAIL Decode-end(" + strconv.quote(text) + ") = " + b32_flag(got_end) + ", want " + b32_flag(want_end))
            }
        }

        let ds = base32.StdEncoding.decode_string(text)
        if ds.err != null {
            println("FAIL DecodeString(" + strconv.quote(text) + ") #" + strconv.itoa(p) + ": " + b32_err_text(ds.err))
        } else if !b32_same(ds.value, dec[p]) {
            println("FAIL DecodeString(" + strconv.quote(text) + ") #" + strconv.itoa(p) + " = " + b32_list(ds.value))
        }

        // AppendDecode after "lead".
        let ad = base32.StdEncoding.append_decode(b32_bytes_of("lead"), src)
        if ad.err != null {
            println("FAIL AppendDecode(" + strconv.quote(text) + ") #" + strconv.itoa(p) + ": " + b32_err_text(ad.err))
        } else if ad.value.length() != 4 + dec[p].length() || b32_text(ad.value, 0, 4) != "lead" {
            println("FAIL AppendDecode(" + strconv.quote(text) + ") #" + strconv.itoa(p) + " = " + b32_list(ad.value))
        }

        // Decode into a destination offset, leaving the prefix intact.
        let shifted = b32_bytes_of("lead")
        i = 0
        while i < size {
            shifted.push(0)
            i = i + 1
        }
        let od = base32.StdEncoding.decode(shifted, 4, src)
        if od.err != null || od.value != dec[p].length() || b32_text(shifted, 0, 4) != "lead" {
            println("FAIL Decode-offset(" + strconv.quote(text) + ") #" + strconv.itoa(p))
        } else if !b32_same(b32_slice(shifted, 4, dec[p].length()), dec[p]) {
            println("FAIL Decode-offset content(" + strconv.quote(text) + ") #" + strconv.itoa(p))
        }
        p = p + 1
    }
    println("ok decode " + strconv.itoa(enc.length()) + " pairs")
}

function b32_same_flag(a: boolean, b: boolean) -> boolean {
    if a {
        return b
    }
    return !b
}

// ---- TestDecodeCorrupt ---------------------------------------------------

const corrupt_in: [string] = [
    "",
    "!!!!",
    "x===",
    "AA=A====",
    "AAA=AAAA",
    "MMMMMMMMM",
    "MMMMMM",
    "A=",
    "AA=",
    "AA==",
    "AA===",
    "AAAA=",
    "AAAA==",
    "AAAAA=",
    "AAAAA==",
    "A=======",
    "AA======",
    "AAA=====",
    "AAAA====",
    "AAAAA===",
    "AAAAAA==",
    "AAAAAAA=",
    "AAAAAAAA"
]

// -1 means no corruption.
const corrupt_off: [integer] = [
    -1, 0, 0, 2, 3, 8, 0, 1, 3, 4, 5, 5, 6, 6, 7, 1, -1, 3, -1, -1, 6, -1, -1
]

function test_corrupt() {
    let i = 0
    while i < corrupt_in.length() {
        let src = b32_bytes_of(corrupt_in[i])
        let dst: [integer] = []
        let k = 0
        while k < base32.StdEncoding.decoded_len(src.length()) {
            dst.push(0)
            k = k + 1
        }
        let dr = base32.StdEncoding.decode(dst, 0, src)
        let want = corrupt_off[i]
        if want == -1 {
            if dr.err != null {
                println("FAIL corruption missed in " + strconv.quote(corrupt_in[i]) + " at " + strconv.itoa(dr.offset))
            }
        } else if dr.err == null {
            println("FAIL corruption not detected in " + strconv.quote(corrupt_in[i]))
        } else if dr.offset != want {
            println("FAIL corruption in " + strconv.quote(corrupt_in[i]) + " at offset " + strconv.itoa(dr.offset) + ", want " + strconv.itoa(want))
        } else if strings.index(dr.err.error(), "illegal base32 data at input byte ") < 0 {
            println("FAIL error text " + strconv.quote(dr.err.error()))
        }
        i = i + 1
    }
    println("ok corrupt table " + strconv.itoa(corrupt_in.length()) + " rows")
}

// ---- TestDecodeCorruptOffset --------------------------------------------

function test_corrupt_offset() {
    let valid = ""
    let r = 0
    while r < 5 {
        valid = valid + "MZXW6YTB"
        r = r + 1
    }
    let n = string_length(valid)
    let i = 0
    while i < n {
        let input = b32_bytes_of(valid)
        input[i] = 33 // '!'
        let dst: [integer] = []
        let k = 0
        while k < base32.StdEncoding.decoded_len(n) {
            dst.push(0)
            k = k + 1
        }
        let dr = base32.StdEncoding.decode(dst, 0, input)
        if dr.value != i / 8 * 5 || dr.offset != i {
            println("FAIL corrupt-offset at " + strconv.itoa(i) + " n=" + strconv.itoa(dr.value) + " off=" + strconv.itoa(dr.offset))
        }
        i = i + 1
    }
    println("ok corrupt offset " + strconv.itoa(n) + " positions")
}

// ---- TestEncodedLen / TestDecodedLen -------------------------------------

function test_encoded_len() {
    let raw = base32.StdEncoding.with_padding(base32.PadNone)
    // (kind: 0 padded, 1 raw; n; want)
    let kind: [integer] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]
    let ns: [integer] = [0, 1, 2, 3, 4, 5, 6, 10, 11, 0, 1, 2, 3, 4, 5, 6, 7, 10, 11]
    let want: [integer] = [0, 8, 8, 8, 8, 8, 16, 16, 24, 0, 2, 4, 5, 7, 8, 10, 12, 16, 18]
    let i = 0
    while i < ns.length() {
        let got = 0
        if kind[i] == 0 {
            got = base32.StdEncoding.encoded_len(ns[i])
        } else {
            got = raw.encoded_len(ns[i])
        }
        if got != want[i] {
            println("FAIL EncodedLen(" + strconv.itoa(ns[i]) + ") kind " + strconv.itoa(kind[i]) + " = " + strconv.itoa(got) + ", want " + strconv.itoa(want[i]))
        }
        i = i + 1
    }
    println("ok encoded len " + strconv.itoa(ns.length()) + " rows")
}

function test_decoded_len() {
    let raw = base32.StdEncoding.with_padding(base32.PadNone)
    let kind: [integer] = [0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]
    let ns: [integer] = [0, 8, 16, 24, 0, 2, 4, 5, 7, 8, 10, 12, 16, 18]
    let want: [integer] = [0, 5, 10, 15, 0, 1, 2, 3, 4, 5, 6, 7, 10, 11]
    let i = 0
    while i < ns.length() {
        let got = 0
        if kind[i] == 0 {
            got = base32.StdEncoding.decoded_len(ns[i])
        } else {
            got = raw.decoded_len(ns[i])
        }
        if got != want[i] {
            println("FAIL DecodedLen(" + strconv.itoa(ns[i]) + ") kind " + strconv.itoa(kind[i]) + " = " + strconv.itoa(got) + ", want " + strconv.itoa(want[i]))
        }
        i = i + 1
    }
    println("ok decoded len " + strconv.itoa(ns.length()) + " rows")
}

// ---- TestWithCustomPadding / TestWithoutPadding -------------------------

function test_padding_forms() {
    let p = 0
    while p < enc.length() {
        let default_padding = base32.StdEncoding.encode_to_string(dec[p])
        let custom = base32.StdEncoding.with_padding(64).encode_to_string(dec[p])
        let expected = strings.replace_all(default_padding, "=", "@")
        if expected != custom {
            println("FAIL custom padding #" + strconv.itoa(p) + " got " + strconv.quote(custom) + " want " + strconv.quote(expected))
        }
        let no_pad = base32.StdEncoding.with_padding(base32.PadNone).encode_to_string(dec[p])
        let expected_raw = strings.trim_right(default_padding, "=")
        if expected_raw != no_pad {
            println("FAIL no padding #" + strconv.itoa(p) + " got " + strconv.quote(no_pad) + " want " + strconv.quote(expected_raw))
        }
        if enc[p] != default_padding {
            println("FAIL default padding #" + strconv.itoa(p) + " got " + strconv.quote(default_padding) + " want " + strconv.quote(enc[p]))
        }
        p = p + 1
    }
    println("ok padding forms " + strconv.itoa(enc.length()) + " pairs")
}

// ---- TestDecodeWithPadding / TestDecodeWithWrongPadding -----------------

function test_decode_with_padding() {
    // 0 = StdEncoding, 1 = WithPadding('-'), 2 = NoPadding
    let kind = 0
    while kind < 3 {
        let e = base32.StdEncoding
        if kind == 1 {
            e = base32.StdEncoding.with_padding(45)
        } else if kind == 2 {
            e = base32.StdEncoding.with_padding(base32.PadNone)
        }
        let p = 0
        while p < enc.length() {
            let encoded = e.encode_to_string(dec[p])
            let ds = e.decode_string(encoded)
            if ds.err != null {
                println("FAIL DecodeString kind " + strconv.itoa(kind) + " #" + strconv.itoa(p) + ": " + b32_err_text(ds.err))
            } else if !b32_same(ds.value, dec[p]) {
                println("FAIL round trip kind " + strconv.itoa(kind) + " #" + strconv.itoa(p) + " = " + b32_list(ds.value))
            }
            p = p + 1
        }
        kind = kind + 1
    }
    println("ok decode with padding")

    // Wrong padding must fail: '-' padding fed to a '=' decoder, and padded
    // input to an unpadded decoder (Go's TestDecodeWithWrongPadding).
    let encoded = base32.StdEncoding.encode_to_string(b32_bytes_of("foobar"))
    let d1 = base32.StdEncoding.with_padding(45).decode_string(encoded)
    println("wrong-pad-dash err=" + b32_flag(d1.err != null) + " off=" + strconv.itoa(d1.offset))
    let d2 = base32.StdEncoding.with_padding(base32.PadNone).decode_string(encoded)
    println("wrong-pad-none err=" + b32_flag(d2.err != null) + " off=" + strconv.itoa(d2.offset))
}

// ---- TestNewLineCharacters ----------------------------------------------

function test_newlines() {
    // Each of these should decode to "sure", without errors.
    let sure: [string] = [
        "ON2XEZI=",
        "ON2XEZI=\r",
        "ON2XEZI=\n",
        "ON2XEZI=\r\n",
        "ON2XEZ\r\nI=",
        "ON2X\rEZ\nI=",
        "ON2X\nEZ\rI=",
        "ON2XEZ\nI=",
        "ON2XEZI\n="
    ]
    let i = 0
    while i < sure.length() {
        let ds = base32.StdEncoding.decode_string(sure[i])
        if ds.err != null || b32_text(ds.value, 0, ds.value.length()) != "sure" {
            println("FAIL newline sure " + strconv.quote(sure[i]) + ": " + b32_err_text(ds.err))
        }
        i = i + 1
    }

    let foobar: [string] = ["MZXW6YTBOI======", "MZXW6YTBOI=\r\n====="]
    i = 0
    while i < foobar.length() {
        let ds = base32.StdEncoding.decode_string(foobar[i])
        if ds.err != null || b32_text(ds.value, 0, ds.value.length()) != "foobar" {
            println("FAIL newline foobar " + strconv.quote(foobar[i]) + ": " + b32_err_text(ds.err))
        }
        i = i + 1
    }

    // A newline at any position of a longer input should be ignored.
    let at = 0
    while at <= string_length(big_encoded) {
        let pre = big_encoded.substring(0, at)
        let post = big_encoded.substring(at, string_length(big_encoded))
        let kinds: [string] = ["\r", "\n", "\r\n"]
        let k = 0
        while k < kinds.length() {
            let ds = base32.StdEncoding.decode_string(pre + kinds[k] + post)
            if ds.err != null || b32_text(ds.value, 0, ds.value.length()) != big_decoded {
                println("FAIL newline at " + strconv.itoa(at) + " kind " + strconv.itoa(k) + ": " + b32_err_text(ds.err))
            }
            k = k + 1
        }
        at = at + 1
    }
    println("ok newline examples")
}

// ---- TestWithPadding (HexEncoding) / TestBig ---------------------------

function test_hex_and_big() {
    // HexEncoding is the RFC 4648 extended-hex alphabet.
    let hex_pairs_dec: [[integer]] = [
        [102, 111, 111],
        [102, 111, 111, 98, 97, 114]
    ]
    let hex_pairs_enc: [string] = ["CPNMU===", "CPNMUOJ1E8======"]
    let i = 0
    while i < hex_pairs_enc.length() {
        let got = base32.HexEncoding.encode_to_string(hex_pairs_dec[i])
        if got != hex_pairs_enc[i] {
            println("FAIL HexEncoding #" + strconv.itoa(i) + " = " + strconv.quote(got) + ", want " + strconv.quote(hex_pairs_enc[i]))
        }
        i = i + 1
    }
    let hd = base32.HexEncoding.decode_string("CPNMUOJ1E8======")
    if hd.err != null || !b32_same(hd.value, hex_pairs_dec[1]) {
        println("FAIL HexEncoding decode")
    }

    // TestBig: 3001 bytes round-trip through the direct API.
    let alpha = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
    let n = 3001
    let raw: [integer] = []
    i = 0
    while i < n {
        raw.push((alpha[i % string_length(alpha)] as integer) & 0xFF)
        i = i + 1
    }
    let text = base32.StdEncoding.encode_to_string(raw)
    if string_length(text) != base32.StdEncoding.encoded_len(n) {
        println("FAIL big encoded length " + strconv.itoa(string_length(text)))
    }
    let back = base32.StdEncoding.decode_string(text)
    if back.err != null || !b32_same(back.value, raw) {
        println("FAIL big round trip")
    }

    // The reference pairs' encoded forms agree with EncodeToString.
    println("ok hex and big")
}

function main() -> integer {
    test_encode()
    test_decode()
    test_corrupt()
    test_corrupt_offset()
    test_encoded_len()
    test_decoded_len()
    test_padding_forms()
    test_decode_with_padding()
    test_newlines()
    test_hex_and_big()
    0
}
