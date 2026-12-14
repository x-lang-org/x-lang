// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that illegal conversions involving strings are detected.
// Does not compile.

// X 0.0.1 — test/convert1.x
module main

export type Tbyte = [byte]

export type Trune = [character]

export type Tint64 = [int64]

export type Tstring = string

function main() {
    let s = "hello"
    let sb = "hello" as [byte]
    let sr = "hello" as [character]
    let si: [int64] = ['h', 'e', 'l', 'l', 'o']
    let ts = s as Tstring
    let tsb = sb as Tbyte
    let tsr = sr as Trune
    let tsi = si as Tint64
    _ = s as string
    _ = s as [byte]
    _ = s as [character]
    _ = s as [int64]
    _ = s as Tstring
    _ = s as Tbyte
    _ = s as Trune
    _ = s as Tint64
    _ = sb as string
    _ = sb as [byte]
    _ = sb as [character]
    _ = sb as [int64]
    _ = sb as Tstring
    _ = sb as Tbyte
    _ = sb as Trune
    _ = sb as Tint64
    _ = sr as string
    _ = sr as [byte]
    _ = sr as [character]
    _ = sr as [int64]
    _ = sr as Tstring
    _ = sr as Tbyte
    _ = sr as Trune
    _ = sr as Tint64
    _ = si as string
    _ = si as [byte]
    _ = si as [character]
    _ = si as [int64]
    _ = si as Tstring
    _ = si as Tbyte
    _ = si as Trune
    _ = si as Tint64
    _ = ts as string
    _ = ts as [byte]
    _ = ts as [character]
    _ = ts as [int64]
    _ = ts as Tstring
    _ = ts as Tbyte
    _ = ts as Trune
    _ = ts as Tint64
    _ = tsb as string
    _ = tsb as [byte]
    _ = tsb as [character]
    _ = tsb as [int64]
    _ = tsb as Tstring
    _ = tsb as Tbyte
    _ = tsb as Trune
    _ = tsb as Tint64
    _ = tsr as string
    _ = tsr as [byte]
    _ = tsr as [character]
    _ = tsr as [int64]
    _ = tsr as Tstring
    _ = tsr as Tbyte
    _ = tsr as Trune
    _ = tsr as Tint64
    _ = tsi as string
    _ = tsi as [byte]
    _ = tsi as [character]
    _ = tsi as [int64]
    _ = tsi as Tstring
    _ = tsi as Tbyte
    _ = tsi as Trune
    _ = tsi as Tint64
}
