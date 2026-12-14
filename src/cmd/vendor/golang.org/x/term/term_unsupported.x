// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !aix && !darwin && !dragonfly && !freebsd && !linux && !netbsd && !openbsd && !zos && !windows && !solaris && !plan9

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/term/term_unsupported.go
module term

import fmt
import runtime

struct State {}

function is_terminal(fd: integer) -> boolean {
    return false
}

function make_raw(fd: integer) -> (&State, Error) {
    return (nil, fmt::errorf("terminal: MakeRaw not implemented on %s/%s", runtime::GOOS, runtime::GOARCH))
}

function get_state(fd: integer) -> (&State, Error) {
    return (nil, fmt::errorf("terminal: GetState not implemented on %s/%s", runtime::GOOS, runtime::GOARCH))
}

function restore(fd: integer, state: &State) -> Error {
    return fmt::errorf("terminal: Restore not implemented on %s/%s", runtime::GOOS, runtime::GOARCH)
}

function get_size(fd: integer) -> (integer, integer, Error) {
    return (0, 0, fmt::errorf("terminal: GetSize not implemented on %s/%s", runtime::GOOS, runtime::GOARCH))
}

function read_password(fd: integer) -> ([byte], Error) {
    return (nil, fmt::errorf("terminal: ReadPassword not implemented on %s/%s", runtime::GOOS, runtime::GOARCH))
}
