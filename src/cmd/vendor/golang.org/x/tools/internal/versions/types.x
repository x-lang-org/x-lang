// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/versions/types.go
module versions

import go.ast
import go.types

// file_version returns a file's Go version.
// The reported version is an unknown Future version if a
// version cannot be determined.
export function file_version(info: &types::Info, file: &ast::File) -> string {
    {
        let v = info.file_versions[file]
        if is_valid(v) {
            return v
        }
    }
    return FUTURE
}
