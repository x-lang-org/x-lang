// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/_mkmalloc/mkmalloc_test.go
module main

import bytes
import os
import testing
import unsafe as _

//go:linkname test_no_change runtime/_mkmalloc.TestNoChange
export function test_no_change(mutable t: &testing::T) {
    let classes = make_classes()
    let size_to_size_class = make_size_to_size_class(classes)
    let outfile = "../malloc_generated.go"
    let (want, mutable err) = os::read_file(outfile)
    if err != nil {
        t.fatal(err)
    }
    let got = must_format(inline(specialized_malloc_config(classes, size_to_size_class)))
    if not bytes::equal(want, got) {
        t.fatalf("want:\n%s\ngot:\n%s\n", with_line_numbers(want), with_line_numbers(got))
    }
    let tablefile = "../malloc_tables_generated.go"
    let mutable wanttable: [byte] = nil
    (wanttable, err) = os::read_file(tablefile)
    if err != nil {
        t.fatal(err)
    }
    let got_table = must_format(generate_table(size_to_size_class))
    if not bytes::equal(wanttable, got_table) {
        t.fatalf("want:\n%s\ngot:\n%s\n", with_line_numbers(wanttable), with_line_numbers(got_table))
    }
}
