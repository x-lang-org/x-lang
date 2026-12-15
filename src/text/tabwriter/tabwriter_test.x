// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/text/tabwriter/tabwriter_test.x
module tabwriter_test

import bytes
import fmt
import io
import testing
import text.tabwriter as .
import text.tabwriter as tabwriter_pkg

struct Buffer {
    a: [byte],
}

function (mutable b: &Buffer).init(n: integer) {
    b.a = ([byte])::with_capacity(n)
}

function (mutable b: &Buffer).clear() {
    b.a = b.a[0..<0]
}

export function (mutable b: &Buffer).write(buf: [byte]) -> (integer, Error) {
    let n = b.a.length()
    let m = buf.length()
    if n + m <= b.a.capacity() {
        b.a = b.a[0..<n + m]
        {
            let mutable i = 0
            while i < m {
                b.a[n + i] = buf[i]
                i += 1
            }
        }
    } else {
        panic("buffer.Write: buffer too small")
    }
    return (buf.length(), nil)
}

export function (b: &Buffer).string() -> string {
    return b.a as string
}

function write(mutable t: &testing::T, testname: string, w: &Writer, src: string) {
    let (written, err) = io::write_string(w, src)
    if err != nil {
        t.errorf("--- test: %s\n--- src:\n%q\n--- write error: %v\n", testname, src, err)
    }
    if written != src.length() {
        t.errorf("--- test: %s\n--- src:\n%q\n--- written = %d, len(src) = %d\n", testname, src, written, src.length())
    }
}

function verify(mutable t: &testing::T, testname: string, mutable w: &Writer, mutable b: &Buffer, src: string, expected: string) {
    let err = w.flush()
    if err != nil {
        t.errorf("--- test: %s\n--- src:\n%q\n--- flush error: %v\n", testname, src, err)
    }
    let res = b.string()
    if res != expected {
        t.errorf("--- test: %s\n--- src:\n%q\n--- found:\n%q\n--- expected:\n%q\n", testname, src, res, expected)
    }
}

function check(t: &testing::T, testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string) {
    let mutable b = Buffer {}
    b.init(1000)
    let mutable w: Writer = tabwriter_pkg::Writer {}
    w.init(&b, minwidth, tabwidth, padding, padchar, flags)
    let mutable title = testname + " (written all at once)"
    b.clear()
    write(t, title, &w, src)
    verify(t, title, &w, &b, src, expected)
    title = testname + " (written byte-by-byte)"
    b.clear()
    {
        let mutable i = 0
        while i < src.length() {
            write(t, title, &w, src[i..<i + 1])
            i += 1
        }
    }
    verify(t, title, &w, &b, src, expected)
    title = testname + " (written in fibonacci slices)"
    b.clear()
    {
        let mutable i = 0
        let mutable d = 0
        while i < src.length() {
            write(t, title, &w, src[i..<i + d])
            (i, d) = (i + d, d + 1)
            if i + d > src.length() {
                d = src.length() - i
            }
        }
    }
    verify(t, title, &w, &b, src, expected)
}

let tests: [struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string }] = [struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "1a",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "",
    expected: "",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "1a debug",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: DEBUG,
    src: "",
    expected: "",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "1b esc stripped",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: STRIP_ESCAPE,
    src: "\xff\xff",
    expected: "",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "1b esc",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "\xff\xff",
    expected: "\xff\xff",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "1c esc stripped",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: STRIP_ESCAPE,
    src: "\xff\t\xff",
    expected: "\t",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "1c esc",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "\xff\t\xff",
    expected: "\xff\t\xff",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "1d esc stripped",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: STRIP_ESCAPE,
    src: "\xff\"foo\t\n\tbar\"\xff",
    expected: "\"foo\t\n\tbar\"",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "1d esc",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "\xff\"foo\t\n\tbar\"\xff",
    expected: "\xff\"foo\t\n\tbar\"\xff",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "1e esc stripped",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: STRIP_ESCAPE,
    src: "abc\xff\tdef",
    expected: "abc\tdef",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "1e esc",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "abc\xff\tdef",
    expected: "abc\xff\tdef",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "2",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "\n\n\n",
    expected: "\n\n\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "3",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "a\nb\nc",
    expected: "a\nb\nc",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "4a",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "\t",
    expected: "",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "4b",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: ALIGN_RIGHT,
    src: "\t",
    expected: "",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "5",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "*\t*",
    expected: "*.......*",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "5b",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "*\t*\n",
    expected: "*.......*\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "5c",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "*\t*\t",
    expected: "*.......*",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "5c debug",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: DEBUG,
    src: "*\t*\t",
    expected: "*.......|*",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "5d",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: ALIGN_RIGHT,
    src: "*\t*\t",
    expected: ".......**",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "6",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "\t\n",
    expected: "........\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "7a",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "a) foo",
    expected: "a) foo",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "7b",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: ' ',
    flags: 0,
    src: "b) foo\tbar",
    expected: "b) foo  bar",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "7c",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "c) foo\tbar\t",
    expected: "c) foo..bar",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "7d",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "d) foo\tbar\n",
    expected: "d) foo..bar\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "7e",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "e) foo\tbar\t\n",
    expected: "e) foo..bar.....\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "7f",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: FILTER_HTML,
    src: "f) f&lt;o\t<b>bar</b>\t\n",
    expected: "f) f&lt;o..<b>bar</b>.....\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "7g",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: FILTER_HTML,
    src: "g) f&lt;o\t<b>bar</b>\t non-terminated entity &amp",
    expected: "g) f&lt;o..<b>bar</b>..... non-terminated entity &amp",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "7g debug",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: FILTER_HTML | DEBUG,
    src: "g) f&lt;o\t<b>bar</b>\t non-terminated entity &amp",
    expected: "g) f&lt;o..|<b>bar</b>.....| non-terminated entity &amp",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "8",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '*',
    flags: 0,
    src: "Hello, world!\n",
    expected: "Hello, world!\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "9a",
    minwidth: 1,
    tabwidth: 0,
    padding: 0,
    padchar: '.',
    flags: 0,
    src: "1\t2\t3\t4\n" + "11\t222\t3333\t44444\n",
    expected: "1.2..3...4\n" + "11222333344444\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "9b",
    minwidth: 1,
    tabwidth: 0,
    padding: 0,
    padchar: '.',
    flags: FILTER_HTML,
    src: "1\t2<!---\f--->\t3\t4\n" + "11\t222\t3333\t44444\n",
    expected: "1.2<!---\f--->..3...4\n" + "11222333344444\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "9c",
    minwidth: 1,
    tabwidth: 0,
    padding: 0,
    padchar: '.',
    flags: 0,
    src: "1\t2\t3\t4\f" + "11\t222\t3333\t44444\n",
    expected: "1234\n" + "11222333344444\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "9c debug",
    minwidth: 1,
    tabwidth: 0,
    padding: 0,
    padchar: '.',
    flags: DEBUG,
    src: "1\t2\t3\t4\f" + "11\t222\t3333\t44444\n",
    expected: "1|2|3|4\n" + "---\n" + "11|222|3333|44444\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "10a",
    minwidth: 5,
    tabwidth: 0,
    padding: 0,
    padchar: '.',
    flags: 0,
    src: "1\t2\t3\t4\n",
    expected: "1....2....3....4\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "10b",
    minwidth: 5,
    tabwidth: 0,
    padding: 0,
    padchar: '.',
    flags: 0,
    src: "1\t2\t3\t4\t\n",
    expected: "1....2....3....4....\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "11",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '.',
    flags: 0,
    src: "本\tb\tc\n" + "aa\t\u672c\u672c\u672c\tcccc\tddddd\n" + "aaa\tbbbb\n",
    expected: "本.......b.......c\n" + "aa......本本本.....cccc....ddddd\n" + "aaa.....bbbb\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "12a",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: ' ',
    flags: ALIGN_RIGHT,
    src: "a\tè\tc\t\n" + "aa\tèèè\tcccc\tddddd\t\n" + "aaa\tèèèè\t\n",
    expected: "       a       è       c\n" + "      aa     èèè    cccc   ddddd\n" + "     aaa    èèèè\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "12b",
    minwidth: 2,
    tabwidth: 0,
    padding: 0,
    padchar: ' ',
    flags: 0,
    src: "a\tb\tc\n" + "aa\tbbb\tcccc\n" + "aaa\tbbbb\n",
    expected: "a  b  c\n" + "aa bbbcccc\n" + "aaabbbb\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "12c",
    minwidth: 8,
    tabwidth: 0,
    padding: 1,
    padchar: '_',
    flags: 0,
    src: "a\tb\tc\n" + "aa\tbbb\tcccc\n" + "aaa\tbbbb\n",
    expected: "a_______b_______c\n" + "aa______bbb_____cccc\n" + "aaa_____bbbb\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "13a",
    minwidth: 4,
    tabwidth: 0,
    padding: 1,
    padchar: '-',
    flags: 0,
    src: "4444\t日本語\t22\t1\t333\n" + "999999999\t22\n" + "7\t22\n" + "\t\t\t88888888\n" + "\n" + "666666\t666666\t666666\t4444\n" + "1\t1\t999999999\t0000000000\n",
    expected: "4444------日本語-22--1---333\n" + "999999999-22\n" + "7---------22\n" + "------------------88888888\n" + "\n" + "666666-666666-666666----4444\n" + "1------1------999999999-0000000000\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "13b",
    minwidth: 4,
    tabwidth: 0,
    padding: 3,
    padchar: '.',
    flags: 0,
    src: "4444\t333\t22\t1\t333\n" + "999999999\t22\n" + "7\t22\n" + "\t\t\t88888888\n" + "\n" + "666666\t666666\t666666\t4444\n" + "1\t1\t999999999\t0000000000\n",
    expected: "4444........333...22...1...333\n" + "999999999...22\n" + "7...........22\n" + "....................88888888\n" + "\n" + "666666...666666...666666......4444\n" + "1........1........999999999...0000000000\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "13c",
    minwidth: 8,
    tabwidth: 8,
    padding: 1,
    padchar: '\t',
    flags: FILTER_HTML,
    src: "4444\t333\t22\t1\t333\n" + "999999999\t22\n" + "7\t22\n" + "\t\t\t88888888\n" + "\n" + "666666\t666666\t666666\t4444\n" + "1\t1\t<font color=red attr=日本語>999999999</font>\t0000000000\n",
    expected: "4444\t\t333\t22\t1\t333\n" + "999999999\t22\n" + "7\t\t22\n" + "\t\t\t\t88888888\n" + "\n" + "666666\t666666\t666666\t\t4444\n" + "1\t1\t<font color=red attr=日本語>999999999</font>\t0000000000\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "14",
    minwidth: 1,
    tabwidth: 0,
    padding: 2,
    padchar: ' ',
    flags: ALIGN_RIGHT,
    src: ".0\t.3\t2.4\t-5.1\t\n" + "23.0\t12345678.9\t2.4\t-989.4\t\n" + "5.1\t12.0\t2.4\t-7.0\t\n" + ".0\t0.0\t332.0\t8908.0\t\n" + ".0\t-.3\t456.4\t22.1\t\n" + ".0\t1.2\t44.4\t-13.3\t\t",
    expected: "    .0          .3    2.4    -5.1\n" + "  23.0  12345678.9    2.4  -989.4\n" + "   5.1        12.0    2.4    -7.0\n" + "    .0         0.0  332.0  8908.0\n" + "    .0         -.3  456.4    22.1\n" + "    .0         1.2   44.4   -13.3",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "14 debug",
    minwidth: 1,
    tabwidth: 0,
    padding: 2,
    padchar: ' ',
    flags: ALIGN_RIGHT | DEBUG,
    src: ".0\t.3\t2.4\t-5.1\t\n" + "23.0\t12345678.9\t2.4\t-989.4\t\n" + "5.1\t12.0\t2.4\t-7.0\t\n" + ".0\t0.0\t332.0\t8908.0\t\n" + ".0\t-.3\t456.4\t22.1\t\n" + ".0\t1.2\t44.4\t-13.3\t\t",
    expected: "    .0|          .3|    2.4|    -5.1|\n" + "  23.0|  12345678.9|    2.4|  -989.4|\n" + "   5.1|        12.0|    2.4|    -7.0|\n" + "    .0|         0.0|  332.0|  8908.0|\n" + "    .0|         -.3|  456.4|    22.1|\n" + "    .0|         1.2|   44.4|   -13.3|",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "15a",
    minwidth: 4,
    tabwidth: 0,
    padding: 0,
    padchar: '.',
    flags: 0,
    src: "a\t\tb",
    expected: "a.......b",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "15b",
    minwidth: 4,
    tabwidth: 0,
    padding: 0,
    padchar: '.',
    flags: DISCARD_EMPTY_COLUMNS,
    src: "a\t\tb",
    expected: "a.......b",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "15c",
    minwidth: 4,
    tabwidth: 0,
    padding: 0,
    padchar: '.',
    flags: DISCARD_EMPTY_COLUMNS,
    src: "a\v\vb",
    expected: "a...b",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "15d",
    minwidth: 4,
    tabwidth: 0,
    padding: 0,
    padchar: '.',
    flags: ALIGN_RIGHT | DISCARD_EMPTY_COLUMNS,
    src: "a\v\vb",
    expected: "...ab",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "16a",
    minwidth: 100,
    tabwidth: 100,
    padding: 0,
    padchar: '\t',
    flags: 0,
    src: "a\tb\t\td\n" + "a\tb\t\td\te\n" + "a\n" + "a\tb\tc\td\n" + "a\tb\tc\td\te\n",
    expected: "a\tb\t\td\n" + "a\tb\t\td\te\n" + "a\n" + "a\tb\tc\td\n" + "a\tb\tc\td\te\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "16b",
    minwidth: 100,
    tabwidth: 100,
    padding: 0,
    padchar: '\t',
    flags: DISCARD_EMPTY_COLUMNS,
    src: "a\vb\v\vd\n" + "a\vb\v\vd\ve\n" + "a\n" + "a\vb\vc\vd\n" + "a\vb\vc\vd\ve\n",
    expected: "a\tb\td\n" + "a\tb\td\te\n" + "a\n" + "a\tb\tc\td\n" + "a\tb\tc\td\te\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "16b debug",
    minwidth: 100,
    tabwidth: 100,
    padding: 0,
    padchar: '\t',
    flags: DISCARD_EMPTY_COLUMNS | DEBUG,
    src: "a\vb\v\vd\n" + "a\vb\v\vd\ve\n" + "a\n" + "a\vb\vc\vd\n" + "a\vb\vc\vd\ve\n",
    expected: "a\t|b\t||d\n" + "a\t|b\t||d\t|e\n" + "a\n" + "a\t|b\t|c\t|d\n" + "a\t|b\t|c\t|d\t|e\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "16c",
    minwidth: 100,
    tabwidth: 100,
    padding: 0,
    padchar: '\t',
    flags: DISCARD_EMPTY_COLUMNS,
    src: "a\tb\t\td\n" + "a\tb\t\td\te\n" + "a\n" + "a\tb\tc\td\n" + "a\tb\tc\td\te\n",
    expected: "a\tb\t\td\n" + "a\tb\t\td\te\n" + "a\n" + "a\tb\tc\td\n" + "a\tb\tc\td\te\n",
}, struct { testname: string, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint, src: string, expected: string } {
    testname: "16c debug",
    minwidth: 100,
    tabwidth: 100,
    padding: 0,
    padchar: '\t',
    flags: DISCARD_EMPTY_COLUMNS | DEBUG,
    src: "a\tb\t\td\n" + "a\tb\t\td\te\n" + "a\n" + "a\tb\tc\td\n" + "a\tb\tc\td\te\n",
    expected: "a\t|b\t|\t|d\n" + "a\t|b\t|\t|d\t|e\n" + "a\n" + "a\t|b\t|c\t|d\n" + "a\t|b\t|c\t|d\t|e\n",
}]

export function test(t: &testing::T) {
    for e in tests {
        check(t, e.testname, e.minwidth, e.tabwidth, e.padding, e.padchar, e.flags, e.src, e.expected)
    }
}

struct PanicWriter {}

export function (PanicWriter).write(_: [byte]) -> (integer, Error) {
    panic("cannot write")
}

function want_panic_string(mutable t: &testing::T, want: string) {
    {
        let e = recover()
        if e != nil {
            let (got, ok) = try_as<string>(e)
            when {
                not ok => {
                    t.errorf("got %v (%T), want panic string", e, e)
                }
                got != want => {
                    t.errorf("wrong panic message: got %q, want %q", got, want)
                }
            }
        }
    }
}

export function test_panic_during_flush(mutable t: &testing::T) {
    defer want_panic_string(t, "tabwriter: panic during Flush (cannot write)")
    let p = PanicWriter {}
    let mutable w = &Writer {}
    w.init(p, 0, 0, 5, ' ', 0)
    io::write_string(w, "a")
    w.flush()
    t.errorf("failed to panic during Flush")
}

export function test_panic_during_write(mutable t: &testing::T) {
    defer want_panic_string(t, "tabwriter: panic during Write (cannot write)")
    let p = PanicWriter {}
    let mutable w = &Writer {}
    w.init(p, 0, 0, 5, ' ', 0)
    io::write_string(w, "a\n\n")
    t.errorf("failed to panic during Write")
}

export function benchmark_table(mutable b: &testing::B) {
    for w in (([integer; 3]) { 1, 10, 100 }) {
        let mutable line = bytes::repeat("a\t" as [byte], w)
        line = line.appending('\n')
        for h in (([integer; 3]) { 10, 1000, 100000 }) {
            b.run(fmt::sprintf("%dx%d", w, h), function(mutable b: &testing::B) {
                b.run("new", function(mutable b: &testing::B) {
                    b.report_allocs()
                    {
                        let mutable i = 0
                        while i < b.n {
                            let mutable w = new_writer(io::discard, 4, 4, 1, ' ', 0)
                            {
                                let mutable j = 0
                                while j < h {
                                    w.write(line)
                                    j += 1
                                }
                            }
                            w.flush()
                            i += 1
                        }
                    }
                })
                b.run("reuse", function(mutable b: &testing::B) {
                    b.report_allocs()
                    let mutable w = new_writer(io::discard, 4, 4, 1, ' ', 0)
                    {
                        let mutable i = 0
                        while i < b.n {
                            {
                                let mutable j = 0
                                while j < h {
                                    w.write(line)
                                    j += 1
                                }
                            }
                            w.flush()
                            i += 1
                        }
                    }
                })
            })
        }
    }
}

export function benchmark_pyramid(mutable b: &testing::B) {
    for x in (([integer; 3]) { 10, 100, 1000 }) {
        let line = bytes::repeat("a\t" as [byte], x)
        b.run(fmt::sprintf("%d", x), function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    let mutable w = new_writer(io::discard, 4, 4, 1, ' ', 0)
                    {
                        let mutable j = 0
                        while j < x {
                            w.write(line[..<j * 2])
                            w.write(['\n'])
                            j += 1
                        }
                    }
                    w.flush()
                    i += 1
                }
            }
        })
    }
}

export function benchmark_ragged(mutable b: &testing::B) {
    let mutable lines: [[byte]; 8] = ([[byte]; 8])::zero()
    for (i, w) in (([integer; 8]) { 6, 2, 9, 5, 5, 7, 3, 8 }) {
        lines[i] = bytes::repeat("a\t" as [byte], w)
    }
    for h in (([integer; 3]) { 10, 100, 1000 }) {
        b.run(fmt::sprintf("%d", h), function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    let mutable w = new_writer(io::discard, 4, 4, 1, ' ', 0)
                    {
                        let mutable j = 0
                        while j < h {
                            w.write(lines[j % lines.length()])
                            w.write(['\n'])
                            j += 1
                        }
                    }
                    w.flush()
                    i += 1
                }
            }
        })
    }
}

const CODE_SNIPPET = "\nsome command\n\nfoo\t# aligned\nbarbaz\t# comments\n\nbut\nmostly\nsingle\ncell\nlines\n"

export function benchmark_code(mutable b: &testing::B) {
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            let mutable w = new_writer(io::discard, 4, 4, 1, ' ', 0)
            w.write(CODE_SNIPPET as [byte])
            w.flush()
            i += 1
        }
    }
}
