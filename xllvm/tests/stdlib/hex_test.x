// hex acceptance tests.
//
// The cases are Go's src/encoding/hex/hex_test.go tables (encDecTests,
// errTests, expectedHexDump) plus the hex_test.go examples.  Go compares
// against `nil`, ErrLength and InvalidByteError('x'); here the result classes
// carry `err` (null on success) and `bad` (the offending byte, -1 for
// ErrLength), and `err == hex.ErrLength` is an identity check on the
// sentinel, as in Go.
//
// Byte slices are [integer]; printed as decimal values separated by spaces.

import std.encoding.hex
import std.strings
import std.strconv

// ---- Go's encDecTests -- (hex string, bytes) ------------------------------
const enc: [string] = [
    "",
    "0001020304050607",
    "08090a0b0c0d0e0f",
    "f0f1f2f3f4f5f6f7",
    "f8f9fafbfcfdfeff",
    "67",
    "e3a1"
]

const dec: [[integer]] = [
    [],
    [0, 1, 2, 3, 4, 5, 6, 7],
    [8, 9, 10, 11, 12, 13, 14, 15],
    [0xf0, 0xf1, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7],
    [0xf8, 0xf9, 0xfa, 0xfb, 0xfc, 0xfd, 0xfe, 0xff],
    [103],
    [0xe3, 0xa1]
]

// ---- Go's errTests -- (input, decoded prefix, error class) ----------------
// Error class: 0 = nil, 1 = ErrLength, 2 = InvalidByteError
const err_in: [string] = [
    "",
    "0",
    "zd4aa",
    "d4aaz",
    "30313",
    "0g",
    "00gg",
    "0\u{1}",
    "ffeed",
    "00g1020304",
    "00010g0304",
    "000102g3",
    "00010203040506g7"
]

// Expected decoded prefixes as raw bytes (Go's "\xd4\xaa" style literals).
const err_want: [[integer]] = [
    [],
    [],
    [],
    [0xd4, 0xaa],
    [0x30, 0x31],
    [],
    [0x00],
    [],
    [0xff, 0xee],
    [0x00],
    [0x00, 0x01],
    [0x00, 0x01, 0x02],
    [0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06]
]

const err_class: [integer] = [0, 1, 2, 2, 1, 2, 2, 2, 1, 2, 2, 2, 2]

const dump_in: [integer] = [
    30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47,
    48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65,
    66, 67, 68, 69
]

// ---- helpers --------------------------------------------------------------

function list(a: [integer]) -> string {
    let s = "[" + strconv.itoa(a.length()) + "]"
    let i = 0
    while i < a.length() {
        s = s + " " + strconv.itoa(a[i])
        i = i + 1
    }
    return s
}

// bytes_of turns the string Go uses for byte data into a [integer] slice.
function bytes_of(s: string) -> [integer] {
    let out: [integer] = []
    let i = 0
    while i < string_length(s) {
        out.push((s[i] as integer) & 0xFF)
        i = i + 1
    }
    return out
}

function same_bytes(a: [integer], b: [integer]) -> boolean {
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

function err_class_of(e: errors_Error) -> integer {
    if e == null {
        return 0
    }
    if e == hex.ErrLength {
        return 1
    }
    return 2
}

function error_text(e: errors_Error) -> string {
    if e == null {
        return "nil"
    }
    return e.message
}

// ---- Encode / EncodeToString ---------------------------------------------

function test_encode() {
    let i = 0
    while i < enc.length() {
        let want = enc[i]
        let src = dec[i]
        let got = hex.encode_to_string(src)
        if got != want {
            println("FAIL EncodeToString #" + strconv.itoa(i) + ": " + got + " want " + want)
        } else {
            println("encode_to_string #" + strconv.itoa(i) + " ok")
        }
        // Encode writes EncodedLen bytes from dst[0] and reports that count.
        let dst: [integer] = []
        let k = 0
        while k < hex.encoded_len(src.length()) {
            dst.push(0)
            k = k + 1
        }
        let n = hex.encode(dst, 0, src)
        let as_string = strings.from_bytes(dst, 0, n)
        if n != src.length() * 2 {
            println("FAIL Encode #" + strconv.itoa(i) + " bad count")
        }
        if as_string != want {
            println("FAIL Encode #" + strconv.itoa(i) + ": " + as_string)
        }
        // AppendEncode keeps the prefix.
        let lead: [integer] = [108, 101, 97, 100]
        let appended = hex.append_encode(lead, src)
        let appended_text = strings.from_bytes(appended, 0, appended.length())
        if appended_text != "lead" + want {
            println("FAIL AppendEncode #" + strconv.itoa(i) + ": " + appended_text)
        }
        i = i + 1
    }
    println("encode tables done")
}

// ---- Decode / DecodeString ------------------------------------------------

function test_decode() {
    let i = 0
    while i < enc.length() {
        let want = dec[i]
        let src = enc[i]
        // DecodeString
        let ds = hex.decode_string(src)
        if ds.value.length() != want.length() {
            println("FAIL DecodeString #" + strconv.itoa(i) + " len: " + list(ds.value))
        }
        let j = 0
        let same = true
        while j < want.length() {
            if ds.value[j] != want[j] {
                same = false
            }
            j = j + 1
        }
        if !same || ds.err != null {
            println("FAIL DecodeString #" + strconv.itoa(i) + ": " + list(ds.value))
        } else {
            println("decode_string #" + strconv.itoa(i) + " ok")
        }
        // Decode into a destination
        let dst: [integer] = []
        let k = 0
        while k < hex.decoded_len(string_length(src)) {
            dst.push(0)
            k = k + 1
        }
        let dr = hex.decode(dst, 0, bytes_of(src))
        if dr.value != want.length() || dr.err != null {
            println("FAIL Decode #" + strconv.itoa(i) + " n=" + strconv.itoa(dr.value))
        }
        // AppendDecode keeps the prefix
        let lead: [integer] = [108, 101, 97, 100]
        let ad = hex.append_decode(lead, bytes_of(src))
        if ad.value.length() != 4 + want.length() {
            println("FAIL AppendDecode #" + strconv.itoa(i) + ": " + list(ad.value))
        } else if ad.err != null {
            println("FAIL AppendDecode #" + strconv.itoa(i) + " err")
        }
        i = i + 1
    }
    // Uppercase input decodes like lowercase (TestDecode's extra case).
    let up = hex.decode_string("F8F9FAFBFCFDFEFF")
    println("uppercase: " + list(up.value) + " " + error_text(up.err))
    println("decode tables done")
}

// ---- error tables (TestDecodeErr / TestDecodeStringErr) -------------------

function test_errors() {
    let i = 0
    while i < err_in.length() {
        let src = err_in[i]
        let ds = hex.decode_string(src)
        let got_bytes = ds.value
        let got_class = err_class_of(ds.err)
        if !same_bytes(got_bytes, err_want[i]) {
            println("FAIL DecodeString(" + strconv.quote(src) + ") out " + list(got_bytes))
        } else if got_class != err_class[i] {
            println("FAIL DecodeString(" + strconv.quote(src) + ") err " + error_text(ds.err))
        } else {
            println("decode_string_err #" + strconv.itoa(i) + " ok")
        }
        // Decode with an oversized destination, as Go does.
        let dst: [integer] = []
        let k = 0
        while k < string_length(src) + 10 {
            dst.push(0)
            k = k + 1
        }
        let dr = hex.decode(dst, 0, bytes_of(src))
        let out: [integer] = []
        let q = 0
        while q < dr.value {
            out.push(dst[q])
            q = q + 1
        }
        if !same_bytes(out, err_want[i]) || err_class_of(dr.err) != err_class[i] {
            println("FAIL Decode(" + strconv.quote(src) + ") out " + list(out))
        }
        // The offending byte is reported for InvalidByteError only.
        if err_class[i] == 2 {
            if dr.bad < 0 {
                println("FAIL Decode(" + strconv.quote(src) + ") bad byte")
            }
        } else if dr.bad != -1 {
            println("FAIL Decode(" + strconv.quote(src) + ") bad=" + strconv.itoa(dr.bad))
        }
        i = i + 1
    }
    // The error text Go formats with %#U.
    println(hex.invalid_byte_message(103))
    println(hex.invalid_byte_message(122))
    println(hex.invalid_byte_message(1))
    println(hex.invalid_byte_message(255))
    println(hex.invalid_byte_message(0xAD))
    println(hex.ErrLength.message)
    println("error tables done")
}

// ---- Dump (TestDump) ------------------------------------------------------

function test_dump() {
    print(hex.dump(dump_in))
    print(hex.dump([103, 111, 112, 104, 101, 114]))
    println(hex.dump([]) == "")
    print(hex.dump([0, 31, 32, 126, 127, 128, 255]))
    println("dump done")
}

function main() -> integer {
    test_encode()
    test_decode()
    test_errors()
    test_dump()
    return 0
}
