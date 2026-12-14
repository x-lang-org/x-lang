// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/export.go
module noder

import bytes
import fmt
import io
import cmd.compile.internal.base
import cmd.internal.bio

export function write_exports(mutable out: &bio::Writer) {
    let mutable data = bytes::Buffer {}
    data.write_byte('u')
    write_unified_export(&data)
    out.writer.write_string("\n$$B\n")
    io::copy(out, &data)
    out.writer.write_string("\n$$\n")
    if base::debug.export != 0 {
        fmt::printf("BenchmarkExportSize:%s 1 %d bytes\n", base::ctxt.pkgpath, data.len())
    }
}
