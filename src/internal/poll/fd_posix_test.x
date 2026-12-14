// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || windows

// X 0.0.1 — src/internal/poll/fd_posix_test.x
module poll_test

import internal.poll as .
import io
import testing
import unsafe as _

//x:linkname eof_error_tests internal/poll.eofErrorTests
let eof_error_tests: [struct { n: integer, err: Error, fd: &FD, expected: Error }] = [struct { n: integer, err: Error, fd: &poll::FD, expected: Error } {
    n: 100,
    err: nil,
    fd: &FD { zero_read_is_eof: true },
    expected: nil,
}, struct { n: integer, err: Error, fd: &poll::FD, expected: Error } {
    n: 100,
    err: io::eof,
    fd: &FD { zero_read_is_eof: true },
    expected: io::eof,
}, struct { n: integer, err: Error, fd: &poll::FD, expected: Error } {
    n: 100,
    err: err_net_closing,
    fd: &FD { zero_read_is_eof: true },
    expected: err_net_closing,
}, struct { n: integer, err: Error, fd: &poll::FD, expected: Error } {
    n: 0,
    err: nil,
    fd: &FD { zero_read_is_eof: true },
    expected: io::eof,
}, struct { n: integer, err: Error, fd: &poll::FD, expected: Error } {
    n: 0,
    err: io::eof,
    fd: &FD { zero_read_is_eof: true },
    expected: io::eof,
}, struct { n: integer, err: Error, fd: &poll::FD, expected: Error } {
    n: 0,
    err: err_net_closing,
    fd: &FD { zero_read_is_eof: true },
    expected: err_net_closing,
}, struct { n: integer, err: Error, fd: &poll::FD, expected: Error } {
    n: 100,
    err: nil,
    fd: &FD { zero_read_is_eof: false },
    expected: nil,
}, struct { n: integer, err: Error, fd: &poll::FD, expected: Error } {
    n: 100,
    err: io::eof,
    fd: &FD { zero_read_is_eof: false },
    expected: io::eof,
}, struct { n: integer, err: Error, fd: &poll::FD, expected: Error } {
    n: 100,
    err: err_net_closing,
    fd: &FD { zero_read_is_eof: false },
    expected: err_net_closing,
}, struct { n: integer, err: Error, fd: &poll::FD, expected: Error } {
    n: 0,
    err: nil,
    fd: &FD { zero_read_is_eof: false },
    expected: nil,
}, struct { n: integer, err: Error, fd: &poll::FD, expected: Error } {
    n: 0,
    err: io::eof,
    fd: &FD { zero_read_is_eof: false },
    expected: io::eof,
}, struct { n: integer, err: Error, fd: &poll::FD, expected: Error } {
    n: 0,
    err: err_net_closing,
    fd: &FD { zero_read_is_eof: false },
    expected: err_net_closing,
}]

//x:linkname test_eof_error internal/poll.TestEOFError
export function test_eof_error(mutable t: &testing::T) {
    for tt in eof_error_tests {
        let actual = tt.fd.eof_error(tt.n, tt.err)
        if actual != tt.expected {
            t.errorf("eofError(%v, %v, %v): expected %v, actual %v", tt.n, tt.err, tt.fd.zero_read_is_eof, tt.expected, actual)
        }
    }
}
