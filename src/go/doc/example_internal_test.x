// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/doc/example_internal_test.go
module doc

import go.parser
import go.token
import reflect
import strconv
import strings
import testing

export function test_import_group_starts(mutable t: &testing::T) {
    for test in [
        struct { name: string, in: string, want: [string] } { name: "one group", in: "package p\nimport (\n\t\"a\"\n\t\"b\"\n\t\"c\"\n\t\"d\"\n)\n", want: ["a"] },
        struct { name: string, in: string, want: [string] } { name: "several groups", in: "package p\nimport (\n\t\"a\"\n\n\t\"b\"\n\t\"c\"\n\n\t\"d\"\n)\n", want: ["a", "b", "d"] },
        struct { name: string, in: string, want: [string] } { name: "extra space", in: "package p\nimport (\n\t\"a\"\n\n\n\t\"b\"\n\t\"c\"\n\n\n\t\"d\"\n)\n", want: ["a", "b", "d"] },
        struct { name: string, in: string, want: [string] } { name: "line comment", in: "package p\nimport (\n\t\"a\" // comment\n\t\"b\" // comment\n\n\t\"c\"\n)", want: ["a", "c"] },
        struct { name: string, in: string, want: [string] } { name: "named import", in: "package p\nimport (\n\t\"a\"\n\tn \"b\"\n\n\tm \"c\"\n\t\"d\"\n)", want: ["a", "c"] },
        struct { name: string, in: string, want: [string] } { name: "blank import", in: "package p\nimport (\n\t\"a\"\n\n\t_ \"b\"\n\n\t_ \"c\"\n\t\"d\"\n)", want: ["a", "b", "c"] }
    ] {
        t.run(test.name, function(mutable t: &testing::T) {
            let fset = token::new_file_set()
            let (file, mutable err) = parser::parse_file(fset, "test.go", strings::new_reader(test.in), parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
            if err != nil {
                t.common.fatal(err)
            }
            let imps = find_import_group_starts1(file.imports)
            let mutable got = ([string])::with_length(imps.length())
            for (i, imp) in imps {
                (got[i], err) = strconv::unquote(imp.path.value)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            if not reflect::deep_equal(got, test.want) {
                t.common.errorf("got %v, want %v", got, test.want)
            }
        })
    }
}
