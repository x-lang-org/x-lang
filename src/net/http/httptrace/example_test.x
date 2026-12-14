// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/httptrace/example_test.go
module httptrace_test

import fmt
import log
import net.http
import net.http.httptrace

export function example() {
    let (mutable req, _) = http::new_request("GET", "http://example.com", nil)
    let trace = &httptrace::ClientTrace { got_conn: function(conn_info: httptrace::GotConnInfo) {
        fmt::printf("Got Conn: %+v\n", conn_info)
    }, dns_done: function(dns_info: httptrace::DNSDoneInfo) {
        fmt::printf("DNS Info: %+v\n", dns_info)
    } }
    req = req.with_context(httptrace::with_client_trace(req.context(), trace))
    let (_, err) = http::default_transport.round_trip(req)
    if err != nil {
        log::fatal(err)
    }
}
