// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/term/term_plan9.go
module term

import fmt
import runtime
import "golang.org/x/sys/plan9"

struct State_inner {}

function is_terminal_inner(fd: integer) -> boolean {
    let (path, err) = plan9::fd2path(fd)
    if err != nil {
        return false
    }
    return path == "/dev/cons" or path == "/mnt/term/dev/cons"
}

function make_raw_inner(fd: integer) -> (&State, Error) {
    return (nil, fmt::errorf("terminal: MakeRaw not implemented on %s/%s", runtime::GOOS, runtime::GOARCH))
}

function get_state_inner(fd: integer) -> (&State, Error) {
    return (nil, fmt::errorf("terminal: GetState not implemented on %s/%s", runtime::GOOS, runtime::GOARCH))
}

function restore_inner(fd: integer, state: &State) -> Error {
    return fmt::errorf("terminal: Restore not implemented on %s/%s", runtime::GOOS, runtime::GOARCH)
}

function get_size_inner(fd: integer) -> (integer, integer, Error) {
    return (0, 0, fmt::errorf("terminal: GetSize not implemented on %s/%s", runtime::GOOS, runtime::GOARCH))
}

function read_password_inner(fd: integer) -> ([byte], Error) {
    return (nil, fmt::errorf("terminal: ReadPassword not implemented on %s/%s", runtime::GOOS, runtime::GOARCH))
}
