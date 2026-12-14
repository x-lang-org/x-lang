// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/error_test.go
module poll_test

import fmt
import io.fs
import net
import os
import testing
import time
import unsafe as _

//go:linkname test_read_error internal/poll.TestReadError
export function test_read_error(mutable t: &testing::T) {
    t.run("ErrNotPollable", function(mutable t: &testing::T) {
        let (mutable f, mutable err) = bad_state_file()
        if err != nil {
            t.skip(err)
        }
        defer f.close()
        time::sleep(100 * time::MILLISECOND)
        let b: [byte; 1] = ([byte; 1])::zero()
        (_, err) = f.read(b[..])
        {
            let perr = parse_read_error(err, is_bad_state_file_error)
            if perr != nil {
                t.fatal(perr)
            }
        }
    })
}

//go:linkname parse_read_error internal/poll.parseReadError
function parse_read_error(nested_err: Error, verify: (Error) -> (string, boolean)) -> Error {
    let mutable err = nested_err
    {
        let (nerr, ok) = try_as<&net::OpError>(err)
        if ok {
            err = nerr.err
        }
    }
    {
        let (nerr, ok) = try_as<&fs::PathError>(err)
        if ok {
            err = nerr.err
        }
    }
    {
        let (nerr, ok) = try_as<&os::SyscallError>(err)
        if ok {
            err = nerr.err
        }
    }
    {
        let (s, ok) = verify(err)
        if not ok {
            return fmt::errorf("got %v; want %s", nested_err, s)
        }
    }
    return nil
}
