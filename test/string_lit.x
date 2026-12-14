// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test string literal syntax.

// X 0.0.1 — test/string_lit.x
module main

import os

let mutable ecode: integer

function assert(a: string, b: string, c: string) {
    if a != b {
        ecode = 1
        print("FAIL: ", c, ": ", a, "!=", b, "\n")
        let mutable max: integer = a.length()
        if b.length() > max {
            max = b.length()
        }
        {
            let mutable i = 0
            while i < max {
                let mutable ac = 0
                let mutable bc = 0
                if i < a.length() {
                    ac = a[i] as integer
                }
                if i < b.length() {
                    bc = b[i] as integer
                }
                if ac != bc {
                    print("\ta[", i, "] = ", ac, "; b[", i, "] =", bc, "\n")
                }
                i += 1
            }
        }
        panic("string_lit")
    }
}

const GX1 = "aä本☺"

const GX2 = "aä\xFF\xFF本☺"

const GX2FIX = "aä\uFFFD\uFFFD本☺"

let gr1 = GX1 as [character]

let gr2 = GX2 as [character]

let gb1 = GX1 as [byte]

let gb2 = GX2 as [byte]

function main() {
    ecode = 0
    let mutable s = "" + " " + "'`" + "a" + "ä" + "本" + "\a\b\f\n\r\t\v\\\"" + "\000\123\x00\xca\xFE\u0123\ubabe\U0000babe" + "" + " " + "'\"" + "a" + "ä" + "本" + "\\a\\b\\f\\n\\r\\t\\v\\\\\\'" + "\\000\\123\\x00\\xca\\xFE\\u0123\\ubabe\\U0000babe" + "\\x\\u\\U\\"
    assert("", "", "empty")
    assert(" ", " ", "blank")
    assert("\x61", "a", "lowercase a")
    assert("\x61", "a", "lowercase a (backquote)")
    assert("\u00e4", "ä", "a umlaut")
    assert("\u00e4", "ä", "a umlaut (backquote)")
    assert("\u672c", "本", "nihon")
    assert("\u672c", "本", "nihon (backquote)")
    assert("\x07\x08\x0c\x0a\x0d\x09\x0b\x5c\x22", "\a\b\f\n\r\t\v\\\"", "backslashes")
    assert("\\a\\b\\f\\n\\r\\t\\v\\\\\\\"", "\\a\\b\\f\\n\\r\\t\\v\\\\\\\"", "backslashes (backquote)")
    assert("\x00\x53\000\xca\376S몾몾", "\000\123\x00\312\xFE\u0053\ubabe\U0000babe", "backslashes 2")
    assert("\\000\\123\\x00\\312\\xFE\\u0123\\ubabe\\U0000babe", "\\000\\123\\x00\\312\\xFE\\u0123\\ubabe\\U0000babe", "backslashes 2 (backquote)")
    assert("\\x\\u\\U\\", "\\x\\u\\U\\", "backslash 3 (backquote)")
    let mutable r: int32 = 0
    r = 0x10ffff
    s = r as string
    assert(s, "\xf4\x8f\xbf\xbf", "largest rune")
    r = 0x10ffff + 1
    s = r as string
    assert(s, "\xef\xbf\xbd", "too-large rune")
    r = 0xD800
    s = r as string
    assert(s, "\xef\xbf\xbd", "surrogate rune min")
    r = 0xDFFF
    s = r as string
    assert(s, "\xef\xbf\xbd", "surrogate rune max")
    r = -1
    s = r as string
    assert(s, "\xef\xbf\xbd", "negative rune")
    s = 0x10ffff as string
    assert(s, "\xf4\x8f\xbf\xbf", "largest rune constant")
    s = (0x10ffff + 1) as string
    assert(s, "\xef\xbf\xbd", "too-large rune constant")
    s = 0xD800 as string
    assert(s, "\xef\xbf\xbd", "surrogate rune min constant")
    s = 0xDFFF as string
    assert(s, "\xef\xbf\xbd", "surrogate rune max constant")
    s = (-1) as string
    assert(s, "\xef\xbf\xbd", "negative rune")
    let rs: [character] = [0x10ffff, 0x10ffff + 1, 0xD800, 0xDFFF, -1]
    s = rs as string
    assert(s, "\xf4\x8f\xbf\xbf\xef\xbf\xbd\xef\xbf\xbd\xef\xbf\xbd\xef\xbf\xbd", "large rune slice")
    assert(gr1 as string, GX1, "global ->[]rune")
    assert(gr2 as string, GX2FIX, "global invalid ->[]rune")
    assert(gb1 as string, GX1, "->[]byte")
    assert(gb2 as string, GX2, "global invalid ->[]byte")
    let r1 = GX1 as [character]
    let r2 = GX2 as [character]
    let b1 = GX1 as [byte]
    let b2 = GX2 as [byte]
    assert(r1 as string, GX1, "->[]rune")
    assert(r2 as string, GX2FIX, "invalid ->[]rune")
    assert(b1 as string, GX1, "->[]byte")
    assert(b2 as string, GX2, "invalid ->[]byte")
    os::exit(ecode)
}
