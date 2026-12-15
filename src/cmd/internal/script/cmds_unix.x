// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.3 — src/cmd/internal/script/cmds_unix.x
module script

import errors
import syscall

function is_etxtbsy(err: Error) -> boolean {
    return errors::is(err, syscall::ETXTBSY)
}
