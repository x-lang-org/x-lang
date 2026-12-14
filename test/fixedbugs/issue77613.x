// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue77613.x
module main

import strings

function main() {
    let str1 = "你好世界"
    if not strings::has_suffix(str1, "世界") {
        panic(1)
    }
    let str2 = "こんにちは"
    if not strings::has_suffix(str2, "ちは") {
        panic(2)
    }
    let str3 = "спасибо"
    if not strings::has_suffix(str3, "ибо") {
        panic(3)
    }
}
