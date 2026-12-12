// unicode/utf16 acceptance tests.
//
// Every row is transcribed from Go's unicode/utf16/utf16_test.go
// (RuneLen, encodeTests, decodeTests, decodeRuneTests, surrogateTests).
// Go's test-only aliases (Surr1, Surr3, SurrSelf, MaxRune, ReplacementChar)
// are spelled as numbers here because they are not part of the package API.
//
// Results are printed in decimal, space-separated, so the .expected file is a
// direct transcription of the Go tables.

import std.unicode.utf16
import std.strconv

function nums(a: [integer]) -> string {
    let s = ""
    let i = 0
    while i < a.length() {
        if i > 0 {
            s = s + " "
        }
        s = s + strconv.itoa(a[i])
        i = i + 1
    }
    return s
}

function pair_text(p: utf16_PairResult) -> string {
    return strconv.itoa(p.r1) + " " + strconv.itoa(p.r2)
}

function rune_len_row(r: integer) -> string {
    return "RuneLen " + strconv.itoa(r) + " = " + strconv.itoa(utf16.rune_len(r))
}

function surrogate_row(r: integer) -> string {
    return "IsSurrogate " + strconv.itoa(r) + " = " + strconv.format_bool(utf16.is_surrogate(r))
}

function main() -> integer {
    // ---- RuneLen (utf16_test.go TestRuneLen) ------------------------------
    println(rune_len_row(0))
    println(rune_len_row(0xD7FF))
    println(rune_len_row(0xE000))
    println(rune_len_row(0xFFFF))
    println(rune_len_row(0x10000))
    println(rune_len_row(0x10FFFF))
    println(rune_len_row(0x110000))
    println(rune_len_row(-1))

    // ---- Encode / AppendRune (encodeTests) --------------------------------
    let e1: [integer] = [1, 2, 3, 4]
    println("Encode " + nums(utf16.encode(e1)))

    let e2: [integer] = [0xFFFF, 0x10000, 0x10001, 0x12345, 0x10FFFF]
    println("Encode " + nums(utf16.encode(e2)))

    // 'a', 'b', D7FF, D800, DFFF, E000, 110000, -1
    let e3: [integer] = [97, 98, 0xD7FF, 0xD800, 0xDFFF, 0xE000, 0x110000, -1]
    println("Encode " + nums(utf16.encode(e3)))

    let ap: [integer] = []
    let j = 0
    while j < e2.length() {
        ap = utf16.append_rune(ap, e2[j])
        j = j + 1
    }
    println("AppendRune " + nums(ap))

    // ---- EncodeRune / DecodeRune round trips ------------------------------
    let g = 0
    while g < e2.length() {
        let r = e2[g]
        println("EncodeRune " + strconv.itoa(r) + " = " + pair_text(utf16.encode_rune(r)))
        g = g + 1
    }
    // Out-of-range and below-BMP values encode U+FFFD twice.
    println("EncodeRune 0 = " + pair_text(utf16.encode_rune(0)))
    println("EncodeRune 55295 = " + pair_text(utf16.encode_rune(0xD7FF)))
    println("EncodeRune 55296 = " + pair_text(utf16.encode_rune(0xD800)))
    println("EncodeRune 1114112 = " + pair_text(utf16.encode_rune(0x110000)))
    println("EncodeRune -1 = " + pair_text(utf16.encode_rune(-1)))

    // ---- DecodeRune (decodeRuneTests) -------------------------------------
    println("DecodeRune " + strconv.itoa(utf16.decode_rune(0xD800, 0xDC00)))
    println("DecodeRune " + strconv.itoa(utf16.decode_rune(0xD800, 0xDC01)))
    println("DecodeRune " + strconv.itoa(utf16.decode_rune(0xD808, 0xDF45)))
    println("DecodeRune " + strconv.itoa(utf16.decode_rune(0xDBFF, 0xDFFF)))
    println("DecodeRune " + strconv.itoa(utf16.decode_rune(0xD800, 97)))

    // ---- Decode (decodeTests) ---------------------------------------------
    let d1: [integer] = [1, 2, 3, 4]
    println("Decode " + nums(utf16.decode(d1)))

    let d2: [integer] = [0xFFFF, 0xD800, 0xDC00, 0xD800, 0xDC01, 0xD808, 0xDF45, 0xDBFF, 0xDFFF]
    println("Decode " + nums(utf16.decode(d2)))

    let d3: [integer] = [0xD800, 97]
    println("Decode " + nums(utf16.decode(d3)))

    let d4: [integer] = [0xDFFF]
    println("Decode " + nums(utf16.decode(d4)))

    // ---- IsSurrogate (surrogateTests) -------------------------------------
    println(surrogate_row(0x007A))
    println(surrogate_row(0x6C34))
    println(surrogate_row(0xFEFF))
    println(surrogate_row(0x10000))
    println(surrogate_row(0x1D11E))
    println(surrogate_row(0x10FFFD))
    println(surrogate_row(0xD7FF))
    println(surrogate_row(0xD800))
    println(surrogate_row(0xDC00))
    println(surrogate_row(0xE000))
    println(surrogate_row(0xDFFF))

    0
}
