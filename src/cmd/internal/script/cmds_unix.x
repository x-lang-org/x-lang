// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/cmd/internal/script/cmds_unix.go
module script

import errors
import syscall

function is_etxtbsy(err: Error) -> boolean {
    return errors::is(err, syscall::ETXTBSY)
}
