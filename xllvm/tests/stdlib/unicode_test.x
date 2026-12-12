// unicode acceptance tests.
//
// Expected lines are Go's unicode package output (unicode_test.go tables):
//   unicode.IsSpace('\t') -> true, unicode.ToUpper('a') -> 'A' (65)
//   unicode.MaxRune -> 1114111
//
// The first block covers ASCII, Latin-1, Greek and Cyrillic directly.  The
// appended block is driven by the tables in Go's unicode/letter_test.go,
// digit_test.go, graphic_test.go and script_test.go plus Go's Scripts data:
// caseTest (TestTo/TestToUpper/TestToLower/TestToTitle), the IsLetter/IsUpper/
// IsSpace/IsDigit tables, Lower/Title samples, all 256 Latin-1 code points
// through the thirteen predicates, a category matrix, the ten script
// predicates, TestSimpleFold's orbit list and TestNegativeRune.  The last line
// is "summary <checks> <failures>", so a non-zero second field is a failure.

import std.unicode
import std.strconv

const t_case_rows: [integer] = [
    0, -1, -1, 0, 1073741824, 1073741824, 0, 92, 92, 0, 97, 65, 0, 65, 65, 0, 55, 55, 1, 92,
    92, 1, 97, 97, 1, 65, 97, 1, 55, 55, 2, 92, 92, 2, 97, 65, 2, 65, 65, 2, 55, 55, 0, 128,
    128, 0, 197, 197, 0, 229, 197, 1, 128, 128, 1, 197, 229, 1, 229, 229, 2, 128, 128, 2, 197,
    197, 2, 229, 197, 0, 305, 73, 1, 305, 305, 2, 305, 73, 0, 307, 306, 1, 307, 307, 2, 307,
    306, 0, 8490, 8490, 1, 8490, 107, 2, 8490, 8490, 0, 42560, 42560, 1, 42560, 42561, 2,
    42560, 42560, 0, 42561, 42560, 1, 42561, 42561, 2, 42561, 42560, 0, 42574, 42574, 1, 42574,
    42575, 2, 42574, 42574, 0, 42591, 42590, 1, 42591, 42591, 2, 42591, 42590, 0, 313, 313, 1,
    313, 314, 2, 313, 313, 0, 319, 319, 1, 319, 320, 2, 319, 319, 0, 328, 327, 1, 328, 328, 2,
    328, 327, 0, 43896, 5032, 1, 43896, 43896, 2, 43896, 5032, 0, 5032, 5032, 1, 5032, 43896,
    2, 5032, 5032, 0, 66560, 66560, 1, 66560, 66600, 2, 66560, 66560, 0, 66599, 66599, 1,
    66599, 66639, 2, 66599, 66599, 0, 66600, 66560, 1, 66600, 66600, 2, 66600, 66560, 0, 66639,
    66599, 1, 66639, 66639, 2, 66639, 66599, 0, 66640, 66640, 1, 66640, 66640, 2, 66640, 66640,
    1, 8545, 8561, 0, 837, 921
]

const t_upper: [integer] = [
    0x41, 0xC0, 0xD8, 0x100, 0x139, 0x14A, 0x178, 0x181, 0x376, 0x3CF, 0x13BD, 0x1F2A, 0x2102,
    0x2C00, 0x2C10, 0x2C20, 0xA650, 0xA722, 0xFF3A, 0x10400, 0x1D400, 0x1D7CA
]

const t_notupper: [integer] = [
    0x40, 0x5B, 0x61, 0x185, 0x1B0, 0x377, 0x387, 0x2150, 0xAB7D, 0xFFFF, 0x10000
]

const t_letter: [integer] = [
    0x41, 0x61, 0xAA, 0xBA, 0xC8, 0xDB, 0xF9, 0x2EC, 0x535, 0x620, 0x6E6, 0x93D, 0xA15, 0xB99,
    0xDC0, 0xEDD, 0x1000, 0x1200, 0x1312, 0x1401, 0x2C00, 0xA800, 0xF900, 0xFA30, 0xFFDA,
    0xFFDC, 0x10000, 0x10300, 0x10400, 0x20000, 0x2F800, 0x2FA1D
]

const t_notletter: [integer] = [
    0x20, 0x35, 0x375, 0x619, 0x700, 0x1885, 0xFFFE, 0x1FFFF, 0x10FFFF
]

const t_space: [integer] = [
    0x9, 0xA, 0xB, 0xC, 0xD, 0x20, 0x85, 0xA0, 0x2000, 0x3000
]

const t_digit: [integer] = [
    0x30, 0x39, 0x661, 0x6F1, 0x7C9, 0x966, 0x9EF, 0xA66, 0xAEF, 0xB66, 0xB6F, 0xBE6, 0xBEF,
    0xC66, 0xCEF, 0xD66, 0xD6F, 0xE50, 0xE59, 0xED0, 0xED9, 0xF20, 0xF29, 0x1040, 0x1049,
    0x1090, 0x1091, 0x1099, 0x17E0, 0x17E9, 0x1810, 0x1819, 0x1946, 0x194F, 0x19D0, 0x19D9,
    0x1B50, 0x1B59, 0x1BB0, 0x1BB9, 0x1C40, 0x1C49, 0x1C50, 0x1C59, 0xA620, 0xA629, 0xA8D0,
    0xA8D9, 0xA900, 0xA909, 0xAA50, 0xAA59, 0xFF10, 0xFF19, 0x104A1, 0x1D7CE
]

const t_digit_letter: [integer] = [
    0x41, 0x61, 0xAA, 0xBA, 0xC8, 0xDB, 0xF9, 0x2EC, 0x535, 0x6E6, 0x93D, 0xA15, 0xB99, 0xDC0,
    0xEDD, 0x1000, 0x1200, 0x1312, 0x1401, 0x1885, 0x2C00, 0xA800, 0xF900, 0xFA30, 0xFFDA,
    0xFFDC, 0x10000, 0x10300, 0x10400, 0x20000, 0x2F800, 0x2FA1D
]

const t_lower_rows: [integer] = [
    0x61, 0x1, 0x62, 0x1, 0x7A, 0x1, 0x60, 0x0, 0x7B, 0x0, 0x1CE, 0x1, 0x1D0, 0x1, 0x1DC, 0x1,
    0x1CD, 0x0, 0x1CF, 0x0, 0x48B, 0x1, 0x48D, 0x1, 0x4BF, 0x1, 0x48A, 0x0, 0x48C, 0x0, 0x4C0,
    0x0, 0x1F80, 0x1, 0x1F81, 0x1, 0x1F87, 0x1, 0x1F7F, 0x0, 0x1F88, 0x0, 0x2C77, 0x1, 0x2C78,
    0x1, 0x2C7B, 0x1, 0x2C7C, 0x0, 0xAB30, 0x1, 0xAB31, 0x1, 0xAB5A, 0x1, 0xAB2F, 0x0, 0xAB5B,
    0x0, 0x1D4C5, 0x1, 0x1D4C6, 0x1, 0x1D4CF, 0x1, 0x1D4C4, 0x0, 0x1D4D0, 0x0, 0x1E922, 0x1,
    0x1E923, 0x1, 0x1E943, 0x1, 0x1E921, 0x0, 0x1E944, 0x0, 0x41, 0x0, 0x5A, 0x0, 0x4C1, 0x0,
    0x4CD, 0x0, 0xA790, 0x0, 0xA792, 0x0, 0x1E901, 0x0, 0x20, 0x0, 0x35, 0x0, 0x375, 0x0,
    0x619, 0x0, 0x700, 0x0, 0x1885, 0x0, 0xFFFE, 0x0, 0x1FFFF, 0x0, 0x10FFFF, 0x0
]

const t_title_rows: [integer] = [
    0x1C5, 0x1, 0x1CB, 0x1, 0x1C4, 0x0, 0x1CC, 0x0, 0x1F2, 0x1, 0x1F88, 0x1, 0x1F1, 0x0,
    0x1F89, 0x1, 0x1F8F, 0x1, 0x1F90, 0x0, 0x1F98, 0x1, 0x1F9F, 0x1, 0x1F97, 0x0, 0x1FA0, 0x0,
    0x1FA8, 0x1, 0x1FAF, 0x1, 0x1FA7, 0x0, 0x1FB0, 0x0, 0x1FBC, 0x1, 0x1FCC, 0x1, 0x1FBB, 0x0,
    0x1FCD, 0x0, 0x1FFC, 0x1, 0x1FFB, 0x0, 0x1FFD, 0x0
]

const t_l1_want: [integer] = [
    0x00000000, 0x00000000, 0x07FFFFFE, 0x07FFFFFE, 0x00000000, 0x04200400, 0xFF7FFFFF,
    0xFF7FFFFF, 0x00000000, 0x03FF0000, 0x00000000, 0x00000000, 0x00000000, 0x00000000,
    0x00000000, 0x00000000, 0x00003E00, 0x00000001, 0x00000000, 0x00000000, 0x00000020,
    0x00000001, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x07FFFFFE, 0x00000000,
    0x00000000, 0x00000000, 0x7F7FFFFF, 0x00000000, 0x00000000, 0x00000000, 0x00000000,
    0x07FFFFFE, 0x00000000, 0x00200000, 0x80000000, 0xFF7FFFFF, 0x00000000, 0x00000000,
    0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000,
    0xFFFFFFFF, 0xFFFFFFFF, 0x7FFFFFFF, 0x00000000, 0xFFFFDFFE, 0xFFFFFFFF, 0xFFFFFFFF,
    0x00000000, 0xFFFFFFFF, 0xFFFFFFFF, 0x7FFFFFFF, 0x00000000, 0xFFFFDFFF, 0xFFFFFFFF,
    0xFFFFFFFF, 0x00000000, 0x8C00F7EE, 0xB8000001, 0x28000000, 0x00000000, 0x88C00882,
    0x00000000, 0x00000000, 0x00000000, 0x70000810, 0x40000000, 0x50000001, 0x00000000,
    0x0113D37C, 0x00800000, 0x00800000, 0xFFFFFFFF, 0x00000000, 0x00000000, 0x80000000,
    0xFFFFFFFF, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x03FF0000, 0x00000000,
    0x00000000, 0x00000000, 0x720C0000, 0x00000000, 0x00000000, 0x00000000, 0x00000000,
    0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000
]

const t_prop_cps: [integer] = [
    0x0, 0x9, 0x20, 0x21, 0x24, 0x30, 0x41, 0x61, 0x7F, 0x85, 0xA0, 0xA1, 0xAA, 0xAD, 0xB2,
    0xB5, 0xBC, 0xD7, 0xE9, 0xFF, 0x100, 0x1C5, 0x300, 0x375, 0x378, 0x386, 0x3B1, 0x430,
    0x660, 0x966, 0x1680, 0x200B, 0x2028, 0x202F, 0x3000, 0x3042, 0x4E00, 0xE0001, 0x1F600,
    0x10FFFF
]

const t_prop_want: [integer] = [
    4, 1028, 1120, 112, 104, 2146, 4704, 4448, 4, 1028, 1056, 112, 4192, 0, 98, 4448, 98, 104,
    4448, 4448, 4704, 4320, 97, 104, 0, 4704, 4448, 4448, 2146, 2146, 1056, 0, 1024, 1056,
    1056, 4192, 4192, 0, 104, 0
]

const t_script_cps: [integer] = [
    0x41, 0x61, 0xC0, 0xE9, 0x100, 0x24F, 0x250, 0x2B0, 0x370, 0x374, 0x384, 0x391, 0x3A9,
    0x3B1, 0x3C9, 0x3E1, 0x400, 0x410, 0x430, 0x44F, 0x450, 0x483, 0x52F, 0x531, 0x590, 0x5D0,
    0x5EA, 0x5EF, 0x600, 0x627, 0x640, 0x660, 0x6FF, 0x700, 0xE01, 0xE3F, 0xE40, 0xE50, 0x10A0,
    0x1C90, 0x1F00, 0x2C00, 0x3040, 0x3041, 0x3042, 0x3096, 0x3099, 0x30A0, 0x30A1, 0x30A2,
    0x30FF, 0x3100, 0x3130, 0x3131, 0x318E, 0x31F0, 0x3400, 0x4DBF, 0x4E00, 0x9FFF, 0xAC00,
    0xD7A3, 0xD7B0, 0xF900, 0xFAD9, 0xFB00, 0xFB1D, 0xFF21, 0xFF41, 0xFF66, 0x10400, 0x1100,
    0x11FF, 0x20000, 0x2A6DF, 0x2E80, 0x3005, 0x30FC, 0x1B000, 0x1B120, 0x1F600, 0x10FFFF
]

const t_script_want: [integer] = [
    8, 8, 8, 8, 8, 8, 8, 8, 16, 0, 16, 16, 16, 16, 16, 16, 32, 32, 32, 32, 32, 32, 32, 0, 0, 2,
    2, 2, 4, 4, 0, 4, 4, 0, 1, 0, 1, 1, 0, 0, 16, 0, 0, 256, 256, 256, 0, 0, 128, 128, 128, 0,
    0, 64, 64, 128, 512, 512, 512, 512, 64, 64, 64, 512, 512, 8, 2, 8, 8, 128, 0, 64, 64, 512,
    512, 512, 512, 0, 128, 128, 0, 0
]

const t_fold_cycles: [integer] = [
    2, 65, 97, 2, 948, 916, 3, 75, 107, 8490, 3, 83, 115, 383, 3, 961, 1009, 929, 4, 837, 921,
    953, 8126, 1, 304, 1, 305, 2, 5040, 43904
]

const t_neg_bases: [integer] = [
    0x100, 0x101, 0x1C5, 0x300, 0x660, 0x37E, 0x2C2, 0x1680
]



// ---- helpers for the appended sections ------------------------------------
let mut t_checks: integer = 0
let mut t_bad: integer = 0

function t_dec(v: integer) -> string {
    return strconv.itoa(v)
}

function t_digit_char(d: integer) -> string {
    let digits = "0123456789ABCDEF"
    return digits.substring(d, d + 1)
}

function t_hex(v: integer) -> string {
    if v < 0 {
        return "-" + t_hex(-v)
    }
    if v == 0 {
        return "0"
    }
    let mut s = ""
    let mut x = v
    while x > 0 {
        let d = x % 16
        s = t_digit_char(d) + s
        x = x / 16
    }
    return s
}

function t_hex8(v: integer) -> string {
    let mut s = ""
    let mut i = 7
    while i >= 0 {
        let d = (v >> (i * 4)) & 15
        s = s + t_digit_char(d)
        i = i - 1
    }
    return s
}

function t_bits(v: integer, n: integer) -> string {
    let mut s = ""
    let mut i = n - 1
    while i >= 0 {
        let bit = (v >> i) & 1
        if bit == 1 {
            s = s + "1"
        } else {
            s = s + "0"
        }
        i = i - 1
    }
    return s
}

function t_casename(kind: integer) -> string {
    if kind == 0 {
        return "Upper"
    }
    if kind == 1 {
        return "Lower"
    }
    return "Title"
}

function t_name(kind: integer) -> string {
    if kind == 0 {
        return "letter"
    }
    if kind == 1 {
        return "digit"
    }
    if kind == 2 {
        return "space"
    }
    if kind == 3 {
        return "upper"
    }
    if kind == 4 {
        return "lower"
    }
    if kind == 5 {
        return "title"
    }
    if kind == 6 {
        return "print"
    }
    if kind == 7 {
        return "graphic"
    }
    if kind == 8 {
        return "punct"
    }
    if kind == 9 {
        return "symbol"
    }
    if kind == 10 {
        return "control"
    }
    if kind == 11 {
        return "number"
    }
    return "mark"
}

function t_pred(kind: integer, r: integer) -> boolean {
    if kind == 0 {
        return unicode.is_letter(r)
    }
    if kind == 1 {
        return unicode.is_digit(r)
    }
    if kind == 2 {
        return unicode.is_space(r)
    }
    if kind == 3 {
        return unicode.is_upper(r)
    }
    if kind == 4 {
        return unicode.is_lower(r)
    }
    if kind == 5 {
        return unicode.is_title(r)
    }
    if kind == 6 {
        return unicode.is_print(r)
    }
    if kind == 7 {
        return unicode.is_graphic(r)
    }
    if kind == 8 {
        return unicode.is_punct(r)
    }
    if kind == 9 {
        return unicode.is_symbol(r)
    }
    if kind == 10 {
        return unicode.is_control(r)
    }
    if kind == 11 {
        return unicode.is_number(r)
    }
    return unicode.is_mark(r)
}

function t_script_pred(kind: integer, r: integer) -> boolean {
    if kind == 0 {
        return unicode.is_han(r)
    }
    if kind == 1 {
        return unicode.is_hiragana(r)
    }
    if kind == 2 {
        return unicode.is_katakana(r)
    }
    if kind == 3 {
        return unicode.is_hangul(r)
    }
    if kind == 4 {
        return unicode.is_cyrillic(r)
    }
    if kind == 5 {
        return unicode.is_greek(r)
    }
    if kind == 6 {
        return unicode.is_latin(r)
    }
    if kind == 7 {
        return unicode.is_arabic(r)
    }
    if kind == 8 {
        return unicode.is_hebrew(r)
    }
    return unicode.is_thai(r)
}

function t_rows(tab: [integer], kind: integer, want: integer) {
    let mut i = 0
    while i < tab.length() {
        let got = t_pred(kind, tab[i])
        t_checks = t_checks + 1
        if want == 1 {
            if !got {
                t_bad = t_bad + 1
            }
        } else {
            if got {
                t_bad = t_bad + 1
            }
        }
        let mut bit = 0
        if got {
            bit = 1
        }
        println(t_name(kind) + " " + t_hex(tab[i]) + " " + t_dec(bit))
        i = i + 1
    }
}

function t_pairs(tab: [integer], kind: integer) {
    let mut i = 0
    while i < tab.length() {
        let r = tab[i]
        let want = tab[i + 1]
        let got = t_pred(kind, r)
        t_checks = t_checks + 1
        if want == 1 {
            if !got {
                t_bad = t_bad + 1
            }
        } else {
            if got {
                t_bad = t_bad + 1
            }
        }
        let mut bit = 0
        if got {
            bit = 1
        }
        println(t_name(kind) + " " + t_hex(r) + " " + t_dec(bit))
        i = i + 2
    }
}

function main() -> integer {
    println(unicode.MaxRune)
    println(unicode.MaxASCII)
    println(unicode.MaxLatin1)
    println(unicode.ReplacementChar)

    // ---- classification ----------------------------------------------------
    println(unicode.is_control(0x00))
    println(unicode.is_control(0x7F))
    println(unicode.is_control(65))
    println(unicode.is_digit(48))
    println(unicode.is_digit(65))
    println(unicode.is_letter(65))
    println(unicode.is_letter(0x3B1))
    println(unicode.is_letter(0x430))
    println(unicode.is_letter(48))
    println(unicode.is_lower(97))
    println(unicode.is_lower(65))
    println(unicode.is_upper(65))
    println(unicode.is_upper(97))
    println(unicode.is_title(65))
    println(unicode.is_title(0x1F2))
    println(unicode.is_number(0xB2))
    println(unicode.is_number(65))
    println(unicode.is_space(9))
    println(unicode.is_space(0x20))
    println(unicode.is_space(0xA0))
    println(unicode.is_space(0x3000))
    println(unicode.is_space(65))
    println(unicode.is_punct(33))
    println(unicode.is_punct(65))
    println(unicode.is_symbol(36))
    println(unicode.is_symbol(65))
    println(unicode.is_mark(0x300))
    println(unicode.is_mark(65))

    // ---- IsPrint / IsGraphic ----------------------------------------------
    println(unicode.is_print(0x20))
    println(unicode.is_print(0xA0))
    println(unicode.is_print(0xAD))
    println(unicode.is_print(233))
    println(unicode.is_graphic(0xA0))
    println(unicode.is_graphic(0x3000))
    println(unicode.is_graphic(0x20))
    println(unicode.is_graphic(0xAD))

    // ---- case mapping ------------------------------------------------------
    println(unicode.to_upper(97))
    println(unicode.to_upper(0xE9))
    println(unicode.to_upper(0x3B1))
    println(unicode.to_upper(0x430))
    println(unicode.to_lower(65))
    println(unicode.to_lower(0xC9))
    println(unicode.to_lower(0x391))
    println(unicode.to_lower(0x410))
    println(unicode.to_title(97))
    println(unicode.simple_fold(65))
    println(unicode.simple_fold(97))
    println(unicode.simple_fold(48))

    // ================= full Unicode tables =================================
    // Appended sections: caseTest (TestTo/TestToUpper/TestToLower/
    // TestToTitle), letter_test.go/rune tables (TestIsLetter, TestIsUpper,
    // TestIsSpace, TestIsDigit), Lower/Title table samples, graphic_test.go's
    // exhaustive Latin-1 loops, a 40-code-point category matrix, Go's Scripts
    // tables, TestSimpleFold's orbit list and TestNegativeRune.
    let mut ci = 0
    while ci < t_case_rows.length() {
        let kd = t_case_rows[ci]
        let cin = t_case_rows[ci + 1]
        let want = t_case_rows[ci + 2]
        let mut got = 0
        if kd == 0 {
            got = unicode.to_upper(cin)
        } else if kd == 1 {
            got = unicode.to_lower(cin)
        } else {
            got = unicode.to_title(cin)
        }
        t_checks = t_checks + 1
        if got != want {
            t_bad = t_bad + 1
        }
        println("case " + t_casename(kd) + " " + t_hex(cin) + " " + t_hex(got) + " " + t_hex(want))
        ci = ci + 3
    }

    // TestIsLetter: upperTest and letterTest are letters, notletterTest is not.
    t_rows(t_upper, 0, 1)
    t_rows(t_letter, 0, 1)
    t_rows(t_notletter, 0, 0)

    // TestIsUpper: upperTest are upper; notupperTest and notletterTest are not.
    t_rows(t_upper, 3, 1)
    t_rows(t_notupper, 3, 0)
    t_rows(t_notletter, 3, 0)

    // TestIsSpace: spaceTest are spaces; letterTest are not.
    t_rows(t_space, 2, 1)
    t_rows(t_letter, 2, 0)

    // TestIsDigit: testDigit are digits; testLetter are not.
    t_rows(t_digit, 1, 1)
    t_rows(t_digit_letter, 1, 0)

    // IsLower / IsTitle: sampled from the Lower and Title range tables,
    // including the rune just outside each Title range.
    t_pairs(t_lower_rows, 4)
    t_pairs(t_title_rows, 5)

    // graphic_test.go: every Latin-1 rune through each predicate.
    let mut q = 0
    while q < 13 {
        let mut words: [integer] = [0, 0, 0, 0, 0, 0, 0, 0]
        let mut lr = 0
        while lr < 256 {
            if t_pred(q, lr) {
                let w = lr / 32
                words[w] = words[w] | (1 << (lr % 32))
            }
            t_checks = t_checks + 1
            lr = lr + 1
        }
        let mut z = 0
        while z < 8 {
            if words[z] != t_l1_want[q * 8 + z] {
                t_bad = t_bad + 1
            }
            z = z + 1
        }
        println("l1 " + t_name(q) + " " + t_hex8(words[0]) + " " + t_hex8(words[1]) +
            " " + t_hex8(words[2]) + " " + t_hex8(words[3]) + " " + t_hex8(words[4]) +
            " " + t_hex8(words[5]) + " " + t_hex8(words[6]) + " " + t_hex8(words[7]))
        q = q + 1
    }

    // Category matrix: 13 predicates over representative code points.
    let mut pi = 0
    while pi < t_prop_cps.length() {
        let rp = t_prop_cps[pi]
        let mut bits = 0
        let mut b = 0
        while b < 13 {
            if t_pred(b, rp) {
                bits = bits + (1 << (12 - b))
            }
            t_checks = t_checks + 1
            b = b + 1
        }
        if bits != t_prop_want[pi] {
            t_bad = t_bad + 1
        }
        println("prop " + t_hex(rp) + " " + t_bits(bits, 13))
        pi = pi + 1
    }

    // Scripts matrix: 10 script predicates from Go's Scripts tables.
    let mut si = 0
    while si < t_script_cps.length() {
        let rs = t_script_cps[si]
        let mut sbits = 0
        let mut sb = 0
        while sb < 10 {
            if t_script_pred(sb, rs) {
                sbits = sbits + (1 << (9 - sb))
            }
            t_checks = t_checks + 1
            sb = sb + 1
        }
        if sbits != t_script_want[si] {
            t_bad = t_bad + 1
        }
        println("script " + t_hex(rs) + " " + t_bits(sbits, 10))
        si = si + 1
    }

    // TestSimpleFold: the explicit orbit list, each orbit cycled exactly.
    let mut fi = 0
    while fi < t_fold_cycles.length() {
        let fn = t_fold_cycles[fi]
        let start = fi + 1
        let mut fr = t_fold_cycles[start + fn - 1]
        let mut x = 0
        while x < fn {
            let want = t_fold_cycles[start + x]
            let got = unicode.simple_fold(fr)
            t_checks = t_checks + 1
            if got != want {
                t_bad = t_bad + 1
            }
            println("fold " + t_hex(fr) + " " + t_hex(got) + " " + t_hex(want))
            fr = want
            x = x + 1
        }
        fi = start + fn
    }
    let foldneg = unicode.simple_fold(-42)
    t_checks = t_checks + 1
    if foldneg != -42 {
        t_bad = t_bad + 1
    }
    println("fold-neg -42 " + t_dec(foldneg))

    // TestNegativeRune: every predicate must reject base-1<<31.
    let mut nchecks = 0
    let mut nbad = 0
    let mut bi = 0
    while bi < 263 {
        let mut base = bi
        if bi >= 255 {
            base = t_neg_bases[bi - 255]
        }
        let nr = base - 2147483648
        let mut nk = 0
        while nk < 13 {
            if t_pred(nk, nr) {
                nbad = nbad + 1
            }
            nchecks = nchecks + 1
            nk = nk + 1
        }
        bi = bi + 1
    }
    t_checks = t_checks + nchecks
    t_bad = t_bad + nbad
    println("neg " + t_dec(nchecks) + " " + t_dec(nbad))

    println("summary " + t_dec(t_checks) + " " + t_dec(t_bad))

    0
}
