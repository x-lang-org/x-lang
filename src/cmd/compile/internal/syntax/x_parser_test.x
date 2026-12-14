// Copyright 2026 The X Language Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/x_parser_test.go
module syntax

import io.fs
import path.filepath
import strings
import testing

export function test_parse_all_x_stdlib_files(mutable t: &testing::T) {
    let lib_dir = filepath::clean(filepath::join("..", "..", "..", "..", "..", "..", "library"))
    let mutable files: [string] = nil
    let err = filepath::walk_dir(lib_dir, function(path: string, d: fs::DirEntry, err: Error) -> Error {
        if err != nil {
            return err
        }
        if not d.is_dir() and strings::has_suffix(d.name(), ".x") {
            files = files.appending(path)
        }
        return nil
    })
    if err != nil {
        t.common.fatalf("failed to walk library dir %s: %v", lib_dir, err)
    }
    if files.length() < 400 {
        t.common.fatalf("expected >=400 .x files in %s, found %d", lib_dir, files.length())
    }
    let mutable fail_count = 0
    for fn in files {
        let mutable file_errs: [string] = nil
        let (f, err) = parse_file(fn, function(e: Error) {
            file_errs = file_errs.appending(e.error())
        }, nil, 0)
        if err != nil or file_errs.length() > 0 or f == nil or not f.is_x_file {
            fail_count += 1
            if fail_count <= 25 {
                t.common.errorf("parse failed for %s: err=%v first=%v errs=%v", fn, err, err, file_errs[..<min(file_errs.length(), 3)])
            }
        }
    }
    t.common.logf("Parsed %d .x files (%d failed)", files.length(), fail_count)
}
