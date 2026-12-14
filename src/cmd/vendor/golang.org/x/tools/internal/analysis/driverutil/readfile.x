// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/analysis/driverutil/readfile.go
module driverutil

import fmt
import slices
import "golang.org/x/tools/go/analysis"

// A ReadFileFunc is a function that returns the
// contents of a file, such as `os::read_file`.
export alias ReadFileFunc = (string) -> ([byte], Error)

// checked_read_file returns a wrapper around a Pass.ReadFile
// function that performs the appropriate checks.
export function checked_read_file(pass: &analysis::Pass, read_file: ReadFileFunc) -> ReadFileFunc {
    return function(filename: string) -> ([byte], Error) {
        {
            let err = check_readable(pass, filename)
            if err != nil {
                return (nil, err)
            }
        }
        return read_file(filename)
    }
}

// check_readable enforces the access policy defined by the ReadFile field of `analysis::Pass`.
export function check_readable(mutable pass: &analysis::Pass, filename: string) -> Error {
    if slices::contains(pass.other_files, filename) or slices::contains(pass.ignored_files, filename) {
        return nil
    }
    for f in pass.files {
        if pass.fset.file(f.file_start).name() == filename {
            return nil
        }
    }
    return fmt::errorf("Pass.ReadFile: %s is not among OtherFiles, IgnoredFiles, or names of Files", filename)
}
