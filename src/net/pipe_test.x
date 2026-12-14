// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/pipe_test.go
module net_test

import io
import net
import testing
import time
import "golang.org/x/net/nettest"

export function test_pipe(t: &testing::T) {
    nettest::test_conn(t, function() -> (net::Conn, net::Conn, () -> unit, Error) {
        let mutable c1: net::Conn = nil
        let mutable c2: net::Conn = nil
        let mutable stop: () -> unit = nil
        let err: Error = nil
        (c1, c2) = net::pipe()
        stop = function() {
            c1.close()
            c2.close()
        }
        return (c1, c2, stop, err)
    })
}

export function test_pipe_close_error(mutable t: &testing::T) {
    let (c1, c2) = net::pipe()
    c1.close()
    {
        let (_, err) = c1.read(nil)
        if err != io::err_closed_pipe {
            t.common.errorf("c1.Read() = %v, want io.ErrClosedPipe", err)
        }
    }
    {
        let (_, err) = c1.write(nil)
        if err != io::err_closed_pipe {
            t.common.errorf("c1.Write() = %v, want io.ErrClosedPipe", err)
        }
    }
    {
        let err = c1.set_deadline(time::Time {})
        if err != io::err_closed_pipe {
            t.common.errorf("c1.SetDeadline() = %v, want io.ErrClosedPipe", err)
        }
    }
    {
        let (_, err) = c2.read(nil)
        if err != io::eof {
            t.common.errorf("c2.Read() = %v, want io.EOF", err)
        }
    }
    {
        let (_, err) = c2.write(nil)
        if err != io::err_closed_pipe {
            t.common.errorf("c2.Write() = %v, want io.ErrClosedPipe", err)
        }
    }
    {
        let err = c2.set_deadline(time::Time {})
        if err != io::err_closed_pipe {
            t.common.errorf("c2.SetDeadline() = %v, want io.ErrClosedPipe", err)
        }
    }
}
