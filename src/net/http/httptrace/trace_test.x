// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/httptrace/trace_test.go
module httptrace

import context
import strings
import testing

export function test_with_client_trace(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    let connect_start = function(b: byte) -> (string, string) -> unit {
        return function(network: string, addr: string) {
            buf.write_byte(b)
        }
    }
    let mutable ctx = context::background()
    let oldtrace = &ClientTrace { connect_start: connect_start('O') }
    ctx = with_client_trace(ctx, oldtrace)
    let newtrace = &ClientTrace { connect_start: connect_start('N') }
    ctx = with_client_trace(ctx, newtrace)
    let trace = context_client_trace(ctx)
    buf.reset()
    trace.connect_start("net", "addr")
    {
        let got = buf.string()
        let want = "NO"
        if got != want {
            t.common.errorf("got %q; want %q", got, want)
        }
    }
}

export function test_compose(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    let mutable test_num: integer = 0
    let connect_start = function(b: byte) -> (string, string) -> unit {
        return function(network: string, addr: string) {
            if addr != "addr" {
                t.common.errorf("%d. args for %q case = %q, %q; want addr of \"addr\"", test_num, b, network, addr)
            }
            buf.write_byte(b)
        }
    }
    let tests: [struct { trace: &ClientTrace, old: &ClientTrace, want: string }; 3] = [struct { trace: &ClientTrace, old: &ClientTrace, want: string } { want: "T", trace: &ClientTrace { connect_start: connect_start('T') } }, struct { trace: &ClientTrace, old: &ClientTrace, want: string } { want: "TO", trace: &ClientTrace { connect_start: connect_start('T') }, old: &ClientTrace { connect_start: connect_start('O') } }, struct { trace: &ClientTrace, old: &ClientTrace, want: string } { want: "O", trace: &ClientTrace {}, old: &ClientTrace { connect_start: connect_start('O') } }]
    for (i, tt) in tests {
        test_num = i
        buf.reset()
        let mutable tr = *tt.trace
        tr.compose(tt.old)
        if tr.connect_start != nil {
            tr.connect_start("net", "addr")
        }
        {
            let got = buf.string()
            if got != tt.want {
                t.common.errorf("%d. got = %q; want %q", i, got, tt.want)
            }
        }
    }
}
