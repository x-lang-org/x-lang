// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/diff/diff_test.go
module diff

import bytes
import internal.txtar
import path.filepath
import testing

function clean(mutable text: [byte]) -> [byte] {
    text = bytes::replace_all(text, "$\n" as [byte], "\n" as [byte])
    text = bytes::trim_suffix(text, "^D\n" as [byte])
    return text
}

export function test(mutable t: &testing::T) {
    let (files, _) = filepath::glob("testdata/*.txt")
    if files.length() == 0 {
        t.common.fatalf("no testdata")
    }
    for file in files {
        t.run(filepath::base(file), function(mutable t: &testing::T) {
            let (a, err) = txtar::parse_file(file)
            if err != nil {
                t.common.fatal(err)
            }
            if a.files.length() != 3 or a.files[2].name != "diff" {
                t.common.fatalf("%s: want three files, third named \"diff\"", file)
            }
            let diffs = diff(a.files[0].name, clean(a.files[0].data), a.files[1].name, clean(a.files[1].data))
            let want = clean(a.files[2].data)
            if not bytes::equal(diffs, want) {
                t.common.fatalf("%s: have:\n%s\nwant:\n%s\n%s", file, diffs, want, diff("have", diffs, "want", want))
            }
        })
    }
}
