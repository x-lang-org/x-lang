// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/parser/performance_test.go
module parser

import go.token
import os
import testing

let src = read_file("../printer/nodes.go")

function read_file(filename: string) -> [byte] {
    let (data, err) = os::read_file(filename)
    if err != nil {
        panic(err)
    }
    return data
}

export function benchmark_parse(mutable b: &testing::B) {
    b.set_bytes(src.length() as int64)
    {
        let mutable i = 0
        while i < b.n {
            {
                let (_, err) = parse_file(token::new_file_set(), "", src, PARSE_COMMENTS)
                if err != nil {
                    b.common.fatalf("benchmark failed due to parse error: %s", err)
                }
            }
            i += 1
        }
    }
}

export function benchmark_parse_only(mutable b: &testing::B) {
    b.set_bytes(src.length() as int64)
    {
        let mutable i = 0
        while i < b.n {
            {
                let (_, err) = parse_file(token::new_file_set(), "", src, PARSE_COMMENTS | SKIP_OBJECT_RESOLUTION)
                if err != nil {
                    b.common.fatalf("benchmark failed due to parse error: %s", err)
                }
            }
            i += 1
        }
    }
}

export function benchmark_resolve(mutable b: &testing::B) {
    b.set_bytes(src.length() as int64)
    {
        let mutable i = 0
        while i < b.n {
            b.stop_timer()
            let mutable fset = token::new_file_set()
            let (file, err) = parse_file(fset, "", src, SKIP_OBJECT_RESOLUTION)
            if err != nil {
                b.common.fatalf("benchmark failed due to parse error: %s", err)
            }
            b.start_timer()
            let handle = fset.file(file.package)
            resolve_file(file, handle, nil)
            i += 1
        }
    }
}
