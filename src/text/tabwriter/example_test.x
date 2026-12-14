// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/text/tabwriter/example_test.go
module tabwriter_test

import fmt
import os
import text.tabwriter

export function example_writer_init() {
    let mutable w = &tabwriter::Writer {}
    w.init(os::stdout, 0, 8, 0, '\t', 0)
    fmt::fprintln(w, "a\tb\tc\td\t.")
    fmt::fprintln(w, "123\t12345\t1234567\t123456789\t.")
    fmt::fprintln(w)
    w.flush()
    w.init(os::stdout, 5, 0, 1, ' ', tabwriter::ALIGN_RIGHT)
    fmt::fprintln(w, "a\tb\tc\td\t.")
    fmt::fprintln(w, "123\t12345\t1234567\t123456789\t.")
    fmt::fprintln(w)
    w.flush()
}

export function example_elastic() {
    let mutable w = tabwriter::new_writer(os::stdout, 0, 0, 1, '.', tabwriter::ALIGN_RIGHT | tabwriter::DEBUG)
    fmt::fprintln(w, "a\tb\tc")
    fmt::fprintln(w, "aa\tbb\tcc")
    fmt::fprintln(w, "aaa\t")
    fmt::fprintln(w, "aaaa\tdddd\teeee")
    w.flush()
}

export function example_trailing_tab() {
    // Observe that the third line has no trailing tab,
    // so its final cell is not part of an aligned column.
    const PADDING = 3
    let mutable w = tabwriter::new_writer(os::stdout, 0, 0, PADDING, '-', tabwriter::ALIGN_RIGHT | tabwriter::DEBUG)
    fmt::fprintln(w, "a\tb\taligned\t")
    fmt::fprintln(w, "aa\tbb\taligned\t")
    fmt::fprintln(w, "aaa\tbbb\tunaligned")
    fmt::fprintln(w, "aaaa\tbbbb\taligned\t")
    w.flush()
}
