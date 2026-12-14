// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/analysis/analyzerutil/readfile.go
module analyzerutil

import go.token
import os
import "golang.org/x/tools/go/analysis"

// read_file reads a file and adds it to the FileSet in pass
// so that we can report errors against it using lineStart.
export function read_file(mutable pass: &analysis::Pass, filename: string) -> ([byte], &token::File, Error) {
    let mutable read_file = pass.read_file
    if read_file == nil {
        read_file = os::read_file
    }
    let (content, err) = read_file(filename)
    if err != nil {
        return (nil, nil, err)
    }
    let mutable tf = pass.fset.add_file(filename, -1, content.length())
    tf.set_lines_for_content(content)
    return (content, tf, nil)
}
