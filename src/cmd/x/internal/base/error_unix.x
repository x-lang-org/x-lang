// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/cmd/go/internal/base/error_unix.x
module base

import errors
import syscall

export function is_etxtbsy(err: Error) -> boolean {
    return errors::is(err, syscall::ETXTBSY)
}
