// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Examples from the language spec section on string conversions.

// X 0.0.1 — test/fixedbugs/issue23814.x
module main

function main() {
    _ = 'a' as string
    _ = (-1) as string
    _ = 0xf8 as string
    type MyString = string
    _ = 0x65e5 as MyString
    _ = ['h', 'e', 'l', 'l', '\xc3', '\xb8'] as string
    _ = nil as [byte] as string
    _ = nil as [byte] as string
    type Bytes = [byte]
    _ = Bytes { 'h', 'e', 'l', 'l', '\xc3', '\xb8' } as string
    type MyByte = byte
    _ = ['w', 'o', 'r', 'l', 'd', '!'] as string
    _ = ['\xf0', '\x9f', '\x8c', '\x8d'] as MyString
    _ = [0x767d, 0x9d6c, 0x7fd4] as string
    _ = nil as [character] as string
    _ = nil as [character] as string
    type Runes = [character]
    _ = Runes { 0x767d, 0x9d6c, 0x7fd4 } as string
    type MyRune = character
    _ = [0x266b, 0x266c] as string
    _ = [0x1f30e] as MyString
    _ = "hellø" as [byte]
    _ = "" as [byte]
    _ = "hellø" as Bytes
    _ = "world!" as [MyByte]
    _ = "🌏" as MyString as [MyByte]
    _ = "白鵬翔" as MyString as [character]
    _ = "" as [character]
    _ = "白鵬翔" as Runes
    _ = "♫♬" as [MyRune]
    _ = "🌐" as MyString as [MyRune]
}
