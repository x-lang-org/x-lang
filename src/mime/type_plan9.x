// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/type_plan9.go
module mime

import bufio
import os
import strings

function init() {
    os_init_mime = init_mime_plan9
}

function init_mime_plan9() {
    for filename in type_files {
        load_mime_file(filename)
    }
}

let mutable type_files = ["/sys/lib/mimetype"]

function init_mime_for_tests() -> {string: string} {
    type_files = ["testdata/test.types.plan9"]
    return { ".t1": "application/test", ".t2": "text/test; charset=utf-8", ".pNg": "image/png" }
}

function load_mime_file(filename: string) {
    let (mutable f, err) = os::open(filename)
    if err != nil {
        return
    }
    defer f.close()
    let mutable scanner = bufio::new_scanner(f)
    while scanner.scan() {
        let fields = strings::fields(scanner.text())
        if fields.length() <= 2 or fields[0][0] != '.' {
            continue
        }
        if fields[1] == "-" or fields[2] == "-" {
            continue
        }
        set_extension_type(fields[0], fields[1] + "/" + fields[2])
    }
    {
        let err = scanner.err()
        if err != nil {
            panic(err)
        }
    }
}
