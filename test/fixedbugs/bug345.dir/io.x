// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug345.dir/io.x
module io

export interface Writer {
    function wrong_write()
}

export struct SectionReader {
    export x: integer,
}

export function sr(_: &SectionReader) {
}
