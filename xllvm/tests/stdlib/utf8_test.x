// unicode/utf8 acceptance tests.
//
// Expected lines are Go's unicode/utf8 output.  Decoders return the code point
// and write the consumed width into out[0] (X has no tuples):
//   utf8.RuneLen('世') -> 3, utf8.RuneCountInString("Hello, 世界") -> 9
//   RuneError -> 65533, RuneSelf -> 128, MaxRune -> 1114111, UTFMax -> 4

import std.unicode.utf8
import std.strconv

// decode prints "<rune> <width>".
function decode(s: string) -> string {
    let width: [integer] = []
    width.push(0)
    let r = utf8.decode_rune_in_string(s, width)
    return strconv.itoa(r) + " " + strconv.itoa(width[0])
}

function main() -> integer {
    println(utf8.RuneError)
    println(utf8.RuneSelf)
    println(utf8.MaxRune)
    println(utf8.UTFMax)

    // ---- RuneLen / ValidRune / RuneStart -----------------------------------
    println(utf8.rune_len(0x41))
    println(utf8.rune_len(0xE9))
    println(utf8.rune_len(0x4E16))
    println(utf8.rune_len(0x1F600))
    println(utf8.rune_len(-1))
    println(utf8.rune_len(0x110000))
    println(utf8.rune_len(0xD800))
    println(utf8.valid_rune(0x41))
    println(utf8.valid_rune(0xD800))
    println(utf8.valid_rune(0x10FFFF))
    println(utf8.valid_rune(0x110000))
    println(utf8.rune_start(0x41))
    println(utf8.rune_start(0x80))

    println(utf8.full_rune_in_string("a"))
    println(utf8.full_rune_in_string(""))

    // ---- DecodeRuneInString ------------------------------------------------
    println(decode("A"))
    println(decode("é"))
    println(decode("世"))
    println(decode("😀"))
    println(decode(""))

    // ---- DecodeLastRuneInString --------------------------------------------
    let w: [integer] = []
    w.push(0)
    println(utf8.decode_last_rune_in_string("Hello, 世界", w))
    println(w[0])
    println(utf8.decode_last_rune_in_string("A", w))
    println(w[0])

    // ---- RuneCountInString / ValidString -----------------------------------
    println(utf8.rune_count_in_string("Hello, 世界"))
    println(utf8.rune_count_in_string(""))
    println(utf8.rune_count_in_string("é"))
    println(utf8.valid_string("Hello, 世界"))
    println(utf8.valid_string("abc"))
    println(utf8.valid_string(""))

    // ---- EncodeRune --------------------------------------------------------
    let buf: [integer] = []
    let k = 0
    while k < 8 {
        buf.push(0)
        k = k + 1
    }
    println(utf8.encode_rune(buf, 0, 0x41))
    println(buf[0])
    println(utf8.encode_rune(buf, 0, 0xE9))
    println(buf[0])
    println(buf[1])
    println(utf8.encode_rune(buf, 0, 0x4E16))
    println(buf[0])
    println(buf[1])
    println(buf[2])
    // Out-of-range encodes RuneError (EF BF BD).
    println(utf8.encode_rune(buf, 0, 0x110000))
    println(buf[0])
    println(buf[1])
    println(buf[2])

    0
}
