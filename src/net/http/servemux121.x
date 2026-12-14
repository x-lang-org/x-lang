// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/servemux121.go
module http

import internal.godebug
import net.url
import sort
import strings
import sync

let mutable httpmuxgo121 = godebug::new("httpmuxgo121")

let mutable use121: boolean = false

// Read httpmuxgo121 once at startup, since dealing with changes to it during
// program execution is too complex and error-prone.
function init() {
    if httpmuxgo121.value() == "1" {
        use121 = true
        httpmuxgo121.inc_non_default()
    }
}

// ServeMux121 holds the state of a ServeMux needed for Go 1.21 behavior.
struct ServeMux121 {
    mu: sync::RWMutex,
    m: {string: MuxEntry},
    es: [MuxEntry],
    hosts: boolean,
}

struct MuxEntry {
    h: Handler,
    pattern: string,
}

// Formerly ServeMux.Handle.
function (mutable mux: &ServeMux121).handle(pattern: string, handler: Handler) {
    mux.mu.lock()
    defer mux.mu.unlock()
    if pattern == "" {
        panic("http: invalid pattern")
    }
    if handler == nil {
        panic("http: nil handler")
    }
    {
        let (_, exist) = mux.m[pattern]
        if exist {
            panic("http: multiple registrations for " + pattern)
        }
    }
    if mux.m == nil {
        mux.m = ({string: MuxEntry})::new()
    }
    let e = MuxEntry { h: handler, pattern: pattern }
    mux.m[pattern] = e
    if pattern[pattern.length() - 1] == '/' {
        mux.es = append_sorted(mux.es, e)
    }
    if pattern[0] != '/' {
        mux.hosts = true
    }
}

function append_sorted(mutable es: [MuxEntry], e: MuxEntry) -> [MuxEntry] {
    let n = es.length()
    let i = sort::search(n, function(i: integer) -> boolean {
        return es[i].pattern.length() < e.pattern.length()
    })
    if i == n {
        return es.appending(e)
    }
    es = es.appending(MuxEntry {})
    es[i + 1..].copy_from(es[i..])
    es[i] = e
    return es
}

// Formerly ServeMux.HandleFunc.
function (mutable mux: &ServeMux121).handle_func(pattern: string, handler: (ResponseWriter, &Request) -> unit) {
    if handler == nil {
        panic("http: nil handler")
    }
    mux.handle(pattern, handler as HandlerFunc)
}

// Formerly ServeMux.Handler.
function (mutable mux: &ServeMux121).find_handler(r: &Request) -> (Handler, string) {
    let mutable pattern: string = ""
    if r.method == "CONNECT" {
        {
            let (mutable u, ok) = mux.redirect_to_path_slash(r.url.host, r.url.path, r.url)
            if ok {
                return (redirect_handler(u.string(), STATUS_MOVED_PERMANENTLY), u.path)
            }
        }
        return mux.handler(r.host, r.url.path)
    }
    let host = strip_host_port(r.host)
    let path = clean_path(r.url.path)
    {
        let (mutable u, ok) = mux.redirect_to_path_slash(host, path, r.url)
        if ok {
            return (redirect_handler(u.string(), STATUS_MOVED_PERMANENTLY), u.path)
        }
    }
    if path != r.url.path {
        (_, pattern) = mux.handler(host, path)
        let mutable u = &url::URL { path: path, raw_query: r.url.raw_query }
        return (redirect_handler(u.string(), STATUS_MOVED_PERMANENTLY), pattern)
    }
    return mux.handler(host, r.url.path)
}

// ServeMux121.handler is the main implementation of findHandler.
// The path is known to be in canonical form, except for CONNECT methods.
function (mutable mux: &ServeMux121).handler(host: string, path: string) -> (Handler, string) {
    let mutable h: Handler = nil
    let mutable pattern: string = ""
    mux.mu.r_lock()
    defer mux.mu.r_unlock()
    if mux.hosts {
        (h, pattern) = mux.match(host + path)
    }
    if h == nil {
        (h, pattern) = mux.match(path)
    }
    if h == nil {
        (h, pattern) = (not_found_handler(), "")
    }
    return (h, pattern)
}

// Find a handler on a handler map given a path string.
// Most-specific (longest) pattern wins.
function (mux: &ServeMux121).match(path: string) -> (Handler, string) {
    let (v, ok) = mux.m[path]
    if ok {
        return (v.h, v.pattern)
    }
    for e in mux.es {
        if strings::has_prefix(path, e.pattern) {
            return (e.h, e.pattern)
        }
    }
    return (nil, "")
}

// ServeMux121.redirect_to_path_slash determines if the given path needs appending "/" to it.
// This occurs when a handler for path + "/" was already registered, but
// not for path itself. If the path needs appending to, it creates a new
// URL, setting the path to u.Path + "/" and returning true to indicate so.
function (mutable mux: &ServeMux121).redirect_to_path_slash(host: string, mutable path: string, mutable u: &url::URL) -> (&url::URL, boolean) {
    mux.mu.r_lock()
    let should_redirect = mux.should_redirect_r_locked(host, path)
    mux.mu.r_unlock()
    if not should_redirect {
        return (u, false)
    }
    path = path + "/"
    u = &url::URL { path: path, raw_query: u.raw_query }
    return (u, true)
}

// ServeMux121.should_redirect_r_locked reports whether the given path and host should be redirected to
// path+"/". This should happen if a handler is registered for path+"/" but
// not path -- see comments at ServeMux.
function (mux: &ServeMux121).should_redirect_r_locked(host: string, path: string) -> boolean {
    let p = [path, host + path]
    for c in p {
        {
            let (_, exist) = mux.m[c]
            if exist {
                return false
            }
        }
    }
    let n = path.length()
    if n == 0 {
        return false
    }
    for c in p {
        {
            let (_, exist) = mux.m[c + "/"]
            if exist {
                return path[n - 1] != '/'
            }
        }
    }
    return false
}
