// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/internal/robustio/robustio_darwin.x
module robustio

import errors
import syscall

const ERR_FILE_NOT_FOUND = syscall::ENOENT

// is_ephemeral_error returns true if err may be resolved by waiting.
function is_ephemeral_error(err: Error) -> boolean {
    let (errno, ok) = errors::as_type<syscall::Errno>(err)
    return ok and errno == ERR_FILE_NOT_FOUND
}
