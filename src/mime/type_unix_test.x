// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm)

// Translated from go1.27.5 src/mime/type_unix_test.go
module mime

import testing

function init_mime_unix_test(mutable t: &testing::T) {
    once.do(init_mime)
    let err = load_mime_globs_file("testdata/test.types.globs2")
    if err != nil {
        t.common.fatal(err)
    }
    load_mime_file("testdata/test.types")
}

export function test_type_by_extension_unix(mutable t: &testing::T) {
    init_mime_unix_test(t)
    let type_tests = {
        ".T1": "application/test",
        ".t2": "text/test; charset=utf-8",
        ".t3": "document/test",
        ".t4": "example/test",
        ".png": "image/png",
        ",v": "",
        "~": "",
        ".foo?ar": "",
        ".foo*r": "",
        ".foo[1-3]": "",
    }
    for (ext, want) in type_tests {
        let val = type_by_extension(ext)
        if val != want {
            t.common.errorf("TypeByExtension(%q) = %q, want %q", ext, val, want)
        }
    }
}
