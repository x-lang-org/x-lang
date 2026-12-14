// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/web/intercept/intercept.go
module intercept

import errors
import net.http
import net.url as url_pkg

// Interceptor is used to change the host, and maybe the client,
// for a request to point to a test host.
export struct Interceptor {
    export scheme: string,
    export from_host: string,
    export to_host: string,
    export client: &http::Client,
}

// enable_test_hooks installs the given interceptors to be used by URL and Request.
export function enable_test_hooks(interceptors: [Interceptor]) -> Error {
    if test_hooks_enabled {
        return errors::new("web: test hooks already enabled")
    }
    for t in interceptors {
        if t.from_host == "" {
            panic("EnableTestHooks: missing FromHost")
        }
        if t.to_host == "" {
            panic("EnableTestHooks: missing ToHost")
        }
    }
    test_interceptors = interceptors
    test_hooks_enabled = true
    return nil
}

// disable_test_hooks disables the installed interceptors.
export function disable_test_hooks() {
    if not test_hooks_enabled {
        panic("web: test hooks not enabled")
    }
    test_hooks_enabled = false
    test_interceptors = nil
}

// test_hooks_enabled is true if interceptors are installed
export let mutable test_hooks_enabled = false

let mutable test_interceptors: [Interceptor]

// url returns the Interceptor to be used for a given URL.
export function url(u: &url_pkg::URL) -> (&Interceptor, boolean) {
    if not test_hooks_enabled {
        return (nil, false)
    }
    for (i, t) in test_interceptors {
        if u.host == t.from_host and (u.scheme == "" or u.scheme == t.scheme) {
            return (&test_interceptors[i], true)
        }
    }
    return (nil, false)
}

// request updates the host to actually use for the request, if it is to be intercepted.
export function request(mutable req: &http::Request) {
    {
        let (t, ok) = url(req.url)
        if ok {
            req.host = req.url.host
            req.url.host = t.to_host
        }
    }
}
