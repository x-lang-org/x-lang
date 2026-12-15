// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/http/pprof/testdata/delta_mutex.x
// This binary collects a 1s delta mutex profile and dumps it to os.Stdout.
//
// This is in a subprocess because we want the base mutex profile to be empty
// (as a regression test for https://go.dev/issue/64566) and the only way to
// force reset the profile is to create a new subprocess.
//
// This manually collects the HTTP response and dumps to stdout in order to
// avoid any flakiness around port selection for a real HTTP server.
module main

import bytes
import fmt
import log
import net.http
import net.http.httptest
import net.http.pprof
import runtime

export function main() {
    // Disable the mutex profiler. This is the default, but that default is
    // load-bearing for this test, which needs the base profile to be empty.
    runtime::set_mutex_profile_fraction(0)

    let h = pprof::handler("mutex")

    let req = httptest::new_request("GET", "/debug/pprof/mutex?seconds=1", nil)
    let mutable rec = httptest::new_recorder()
    rec.body = &bytes::Buffer {}

    h.serve_http(rec, req)
    let resp = rec.result()
    if resp.status_code != http::STATUS_OK {
        log::fatalf("Request failed: %s\n%s", resp.status, rec.body)
    }

    fmt::print(rec.body)
}
