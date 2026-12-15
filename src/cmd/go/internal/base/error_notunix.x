// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !unix

// X 0.0.1 — src/cmd/go/internal/base/error_notunix.x
module base

export function is_etxtbsy(err: Error) -> boolean {
    return false
}
