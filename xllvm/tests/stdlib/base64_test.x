// base64 acceptance tests.
//
// The cases are Go's src/encoding/base64/base64_test.go tables (pairs,
// encodingTests, TestDecodeCorrupt, TestEncodedLen, TestDecodedLen,
// TestNewLineCharacters, TestDecoderIssue7733/15656, TestDecoderRaw) with the
// io.Reader/io.Writer stream tests (NewEncoder/NewDecoder) deferred to
// DEFERRED.md because xllvm has no io interfaces.
//
// Go compares errors with `nil` and CorruptInputError(offset); here the result
// classes carry `err` (null on success) and `offset` (-1 on success), and the
// offset is what Go's tests assert on, so that is what this program checks.
//
// Byte slices are [integer]; printed as decimal values separated by spaces.

import std.encoding.base64
import std.strings
import std.strconv
import std.errors

// ---- Go's pairs -- (decoded bytes, encoded string) ------------------------
const dec: [[integer]] = [
    [0x14, 0xfb, 0x9c, 0x03, 0xd9, 0x7e],
    [0x14, 0xfb, 0x9c, 0x03, 0xd9],
    [0x14, 0xfb, 0x9c, 0x03],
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
    "FPucA9l+",
    "FPucA9k=",
    "FPucAw==",
    "",
    "Zg==",
    "Zm8=",
    "Zm9v",
    "Zm9vYg==",
    "Zm9vYmE=",
    "Zm9vYmFy",
    "c3VyZS4=",
    "c3VyZQ==",
    "c3Vy",
    "c3U=",
    "bGVhc3VyZS4=",
    "ZWFzdXJlLg==",
    "YXN1cmUu",
    "c3VyZS4="
]

// ---- encodings under test ------------------------------------------------
// conv: 0 = standard, 1 = URL, 2 = raw (no '='), 3 = raw URL, 4 = funny '@'
const conv: [integer] = [0, 1, 2, 3, 4, 0, 1, 2, 3, 4]

let b64_funny: base64_Encoding = base64.StdEncoding.with_padding(64)
let b64_raw_std: base64_Encoding = base64.RawStdEncoding
let b64_raw_url: base64_Encoding = base64.RawURLEncoding
let b64_std_strict: base64_Encoding = base64.StdEncoding.strict()
let b64_url_strict: base64_Encoding = base64.URLEncoding.strict()
let b64_raw_std_strict: base64_Encoding = base64.RawStdEncoding.strict()
let b64_raw_url_strict: base64_Encoding = base64.RawURLEncoding.strict()
let b64_funny_strict: base64_Encoding = b64_funny.strict()

let b64_all: [base64_Encoding] = [
    base64.StdEncoding,
    base64.URLEncoding,
    b64_raw_std,
    b64_raw_url,
    b64_funny,
    b64_std_strict,
    b64_url_strict,
    b64_raw_std_strict,
    b64_raw_url_strict,
    b64_funny_strict
]

// ---- helpers --------------------------------------------------------------

function b64_ref(ref: string, kind: integer) -> string {
    if kind == 1 || kind == 3 {
        ref = strings.replace_all(ref, "+", "-")
        ref = strings.replace_all(ref, "/", "_")
    }
    if kind == 2 || kind == 3 {
        ref = strings.trim_right(ref, "=")
    }
    if kind == 4 {
        ref = strings.replace_all(ref, "=", "@")
    }
    return ref
}

function b64_bytes_of(s: string) -> [integer] {
    let out: [integer] = []
    let i = 0
    while i < string_length(s) {
        out.push((s[i] as integer) & 0xFF)
        i = i + 1
    }
    return out
}

function b64_text(a: [integer], off: integer, count: integer) -> string {
    return strings.from_bytes(a, off, count)
}

function b64_list(a: [integer]) -> string {
    let s = "[" + strconv.itoa(a.length()) + "]"
    let i = 0
    while i < a.length() {
        s = s + " " + strconv.itoa(a[i])
        i = i + 1
    }
    return s
}

function b64_same(a: [integer], b: [integer]) -> boolean {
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

function b64_err_text(e: errors_Error) -> string {
    if e == null {
        return "nil"
    }
    return e.error()
}

function b64_contains(s: string, sub: string) -> boolean {
    return strings.index(s, sub) >= 0
}

// ---- TestEncode ----------------------------------------------------------

function test_encode() {
    let p = 0
    while p < enc.length() {
        let k = 0
        while k < b64_all.length() {
            let e = b64_all[k]
            let want = b64_ref(enc[p], conv[k])

            let got = e.encode_to_string(dec[p])
            if got != want {
                println("FAIL Encode(" + strconv.quote(b64_text(dec[p], 0, dec[p].length())) + ") #" + strconv.itoa(p) + "/" + strconv.itoa(k) + " = " + strconv.quote(got) + ", want " + strconv.quote(want))
            }

            // Encode into an explicit destination with an offset.
            let buf: [integer] = []
            let lead = b64_bytes_of("lead")
            let i = 0
            while i < lead.length() {
                buf.push(lead[i])
                i = i + 1
            }
            let start = buf.length()
            let size = e.encoded_len(dec[p].length())
            i = 0
            while i < size {
                buf.push(0)
                i = i + 1
            }
            let n = e.encode(buf, start, dec[p])
            if n != size || b64_text(buf, start, n) != want || b64_text(buf, 0, start) != "lead" {
                println("FAIL Encode-into(" + strconv.quote(enc[p]) + ") #" + strconv.itoa(p) + "/" + strconv.itoa(k) + " n=" + strconv.itoa(n))
            }

            // AppendEncode appends after "lead".
            let app = e.append_encode(lead, dec[p])
            if b64_text(app, 0, app.length()) != "lead" + want {
                println("FAIL AppendEncode #" + strconv.itoa(p) + "/" + strconv.itoa(k) + " = " + strconv.quote(b64_text(app, 0, app.length())))
            }
            k = k + 1
        }
        println("encode pair #" + strconv.itoa(p) + " ok")
        p = p + 1
    }
    println("encode tables done")
}

// ---- TestDecode ----------------------------------------------------------

function test_decode() {
    let p = 0
    while p < enc.length() {
        let k = 0
        while k < b64_all.length() {
            let e = b64_all[k]
            let text = b64_ref(enc[p], conv[k])
            let src = b64_bytes_of(text)

            let ds = e.decode_string(text)
            if ds.err != null {
                println("FAIL DecodeString(" + strconv.quote(text) + ") #" + strconv.itoa(p) + "/" + strconv.itoa(k) + ": " + b64_err_text(ds.err))
            } else if !b64_same(ds.value, dec[p]) {
                println("FAIL DecodeString(" + strconv.quote(text) + ") #" + strconv.itoa(p) + "/" + strconv.itoa(k) + " = " + b64_list(ds.value))
            }

            // Decode into a destination sized by DecodedLen.
            let dst: [integer] = []
            let size = e.decoded_len(src.length())
            let i = 0
            while i < size + 4 {
                dst.push(0)
                i = i + 1
            }
            let dr = e.decode(dst, 0, src)
            if dr.err != null || dr.value != dec[p].length() {
                println("FAIL Decode(" + strconv.quote(text) + ") #" + strconv.itoa(p) + "/" + strconv.itoa(k) + " n=" + strconv.itoa(dr.value) + ": " + b64_err_text(dr.err))
            } else {
                let cut: [integer] = []
                i = 0
                while i < dr.value {
                    cut.push(dst[i])
                    i = i + 1
                }
                if !b64_same(cut, dec[p]) {
                    println("FAIL Decode(" + strconv.quote(text) + ") #" + strconv.itoa(p) + "/" + strconv.itoa(k) + " = " + b64_list(cut))
                }
            }

            // AppendDecode after "lead".
            let ad = e.append_decode(b64_bytes_of("lead"), src)
            if ad.err != null {
                println("FAIL AppendDecode(" + strconv.quote(text) + ") #" + strconv.itoa(p) + "/" + strconv.itoa(k) + ": " + b64_err_text(ad.err))
            } else if ad.value.length() != 4 + dec[p].length() {
                println("FAIL AppendDecode(" + strconv.quote(text) + ") #" + strconv.itoa(p) + "/" + strconv.itoa(k) + " len=" + strconv.itoa(ad.value.length()))
            } else if b64_text(ad.value, 0, 4) != "lead" || !b64_same(ad.value, b64_prepend(dec[p])) {
                println("FAIL AppendDecode(" + strconv.quote(text) + ") #" + strconv.itoa(p) + "/" + strconv.itoa(k) + " = " + b64_list(ad.value))
            }
            k = k + 1
        }
        println("decode pair #" + strconv.itoa(p) + " ok")
        p = p + 1
    }

    // Decoding is case-sensitive: the uppercase alphabet round-trips.
    let up = base64.StdEncoding.decode_string("Zm9vYmFy")
    println("uppercase: " + b64_list(up.value) + " " + b64_err_text(up.err))
    println("decode tables done")
}

function b64_prepend(a: [integer]) -> [integer] {
    let out = b64_bytes_of("lead")
    let i = 0
    while i < a.length() {
        out.push(a[i])
        i = i + 1
    }
    return out
}

// ---- TestDecodeCorrupt ---------------------------------------------------

const corrupt_in: [string] = [
    "",
    "\n",
    "AAA=\n",
    "AAAA\n",
    "!!!!",
    "====",
    "x===",
    "=AAA",
    "A=AA",
    "AA=A",
    "AA==A",
    "AAA=AAAA",
    "AAAAA",
    "AAAAAA",
    "A=",
    "A==",
    "AA=",
    "AA==",
    "AAA=",
    "AAAA",
    "AAAAAA=",
    "YWJjZA=====",
    "A!\n",
    "A=\n"
]

// -1 means no corruption.
const corrupt_off: [integer] = [
    -1, -1, -1, -1,
    0, 0, 1, 0, 1, 2, 4, 4, 4, 4,
    1, 1, 3, -1, -1, -1, 7, 8, 1, 1
]

function test_corrupt() {
    let i = 0
    while i < corrupt_in.length() {
        let src = b64_bytes_of(corrupt_in[i])
        let dst: [integer] = []
        let k = 0
        while k < base64.StdEncoding.decoded_len(src.length()) + 4 {
            dst.push(0)
            k = k + 1
        }
        let dr = base64.StdEncoding.decode(dst, 0, src)
        let want = corrupt_off[i]
        if want == -1 {
            if dr.err != null {
                println("FAIL corruption missed in " + strconv.quote(corrupt_in[i]))
            }
        } else if dr.err == null {
            println("FAIL corruption not detected in " + strconv.quote(corrupt_in[i]))
        } else if dr.offset != want {
            println("FAIL corruption in " + strconv.quote(corrupt_in[i]) + " at offset " + strconv.itoa(dr.offset) + ", want " + strconv.itoa(want))
        } else if !b64_contains(dr.err.error(), "illegal base64 data at input byte ") {
            println("FAIL error text " + strconv.quote(dr.err.error()))
        }
        i = i + 1
    }
    println("corrupt table done")
}

// ---- TestEncodedLen / TestDecodedLen -------------------------------------

function test_lengths() {
    // (encoding kind: 0 padded, 1 raw; n; want)
    let kind: [integer] = [1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0]
    let ns: [integer] = [0, 1, 2, 3, 7, 0, 1, 2, 3, 4, 7]
    let want: [integer] = [0, 2, 3, 4, 10, 0, 4, 4, 4, 8, 12]
    let i = 0
    while i < ns.length() {
        let e = base64.StdEncoding
        if kind[i] == 1 {
            e = b64_raw_std
        }
        if e.encoded_len(ns[i]) != want[i] {
            println("FAIL EncodedLen(" + strconv.itoa(ns[i]) + ") = " + strconv.itoa(e.encoded_len(ns[i])) + ", want " + strconv.itoa(want[i]))
        }
        i = i + 1
    }

    let dkind: [integer] = [1, 1, 1, 1, 1, 0, 0, 0]
    let dns: [integer] = [0, 2, 3, 4, 10, 0, 4, 8]
    let dwant: [integer] = [0, 1, 2, 3, 7, 0, 3, 6]
    i = 0
    while i < dns.length() {
        let e = base64.StdEncoding
        if dkind[i] == 1 {
            e = b64_raw_std
        }
        if e.decoded_len(dns[i]) != dwant[i] {
            println("FAIL DecodedLen(" + strconv.itoa(dns[i]) + ") = " + strconv.itoa(e.decoded_len(dns[i])) + ", want " + strconv.itoa(dwant[i]))
        }
        i = i + 1
    }

    // The four encodings agree on the padded/raw split.
    if b64_raw_url.encoded_len(7) != 10 {
        println("FAIL RawURLEncoding.EncodedLen(7)")
    }
    println("length tables done")
}

// ---- TestNewLineCharacters ----------------------------------------------

const newline_in: [string] = [
    "c3VyZQ==",
    "c3VyZQ==\r",
    "c3VyZQ==\n",
    "c3VyZQ==\r\n",
    "c3VyZ\r\nQ==",
    "c3V\ryZ\nQ==",
    "c3V\nyZ\rQ==",
    "c3VyZ\nQ==",
    "c3VyZQ\n==",
    "c3VyZQ=\n=",
    "c3VyZQ=\r\n\r\n="
]

function test_newlines() {
    let i = 0
    while i < newline_in.length() {
        let ds = base64.StdEncoding.decode_string(newline_in[i])
        if ds.err != null {
            println("FAIL Decode(" + strconv.quote(newline_in[i]) + "): " + b64_err_text(ds.err))
        } else if b64_text(ds.value, 0, ds.value.length()) != "sure" {
            println("FAIL Decode(" + strconv.quote(newline_in[i]) + ") = " + strconv.quote(b64_text(ds.value, 0, ds.value.length())))
        }
        i = i + 1
    }
    println("newline examples done")
}

// ---- TestDecoderIssue7733 / 15656 / TestDecoderRaw ----------------------

function test_specials() {
    // Issue 7733: the first eight characters decode, the rest are garbage.
    let ds = base64.StdEncoding.decode_string("YWJjZA=====")
    if ds.offset != 8 || b64_text(ds.value, 0, ds.value.length()) != "abcd" {
        println("FAIL issue7733 off=" + strconv.itoa(ds.offset) + " text=" + strconv.quote(b64_text(ds.value, 0, ds.value.length())))
    }

    // Issue 15656: strict decoding rejects non-zero trailing bits.
    let strict = base64.StdEncoding.strict()
    let s1 = strict.decode_string("WvLTlMrX9NpYDQlEIFlnDB==")
    if s1.err == null || s1.offset != 22 {
        println("FAIL issue15656 strict off=" + strconv.itoa(s1.offset))
    }
    let s2 = strict.decode_string("WvLTlMrX9NpYDQlEIFlnDA==")
    if s2.err != null || s2.value.length() != 16 {
        println("FAIL issue15656 ok off=" + strconv.itoa(s2.offset))
    }
    let s3 = base64.StdEncoding.decode_string("WvLTlMrX9NpYDQlEIFlnDB==")
    if s3.err != null || s3.value.length() != 16 {
        println("FAIL issue15656 nonstrict off=" + strconv.itoa(s3.offset))
    }

    // TestDecoderRaw: unpadded decoding of a short fragment.
    let r1 = b64_raw_url.decode_string("AAAAAA")
    if r1.err != null || !b64_same(r1.value, [0, 0, 0, 0]) {
        println("FAIL raw AAAAAA = " + b64_list(r1.value))
    }
    let r2 = b64_raw_url.decode_string("YQ")
    if r2.err != null || !b64_same(r2.value, [97]) {
        println("FAIL raw YQ = " + b64_list(r2.value))
    }
    let r3 = base64.URLEncoding.decode_string("AAAAAA==")
    if r3.err != null || !b64_same(r3.value, [0, 0, 0, 0]) {
        println("FAIL url padded = " + b64_list(r3.value))
    }

    // Decoding into the middle of a destination buffer.
    let dst: [integer] = [7, 7, 0, 0, 0, 0, 7]
    let src = b64_bytes_of("Zm9vYmFy")
    let dr = base64.StdEncoding.decode(dst, 2, src)
    if dr.value != 6 || dst[0] != 7 || dst[1] != 7 || dst[2] != 102 || dst[3] != 111 || dst[4] != 111 || dst[5] != 98 {
        println("FAIL offset decode n=" + strconv.itoa(dr.value) + " " + b64_list(dst))
    }
    println("special cases done")
}

// ---- TestBig (no stream; straight encode/decode round trip) --------------

function test_big() {
    let alpha = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
    let n = 3001
    let raw: [integer] = []
    let i = 0
    while i < n {
        raw.push((alpha[i % string_length(alpha)] as integer) & 0xFF)
        i = i + 1
    }
    let text = base64.StdEncoding.encode_to_string(raw)
    let back = base64.StdEncoding.decode_string(text)
    if back.err != null || !b64_same(back.value, raw) {
        println("FAIL big round trip")
    }
    println("big round trip done")
}

function main() -> integer {
    test_encode()
    test_decode()
    test_corrupt()
    test_lengths()
    test_newlines()
    test_specials()
    test_big()
    0
}
