// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/csrf.go
module http

import errors
import fmt
import net.url
import sync
import sync.atomic

// CrossOriginProtection implements protections against [Cross-Site Request
// Forgery (CSRF)] by rejecting non-safe cross-origin browser requests.
// Cross-origin requests are currently detected with the [Sec-Fetch-Site]
// header, available in all browsers since 2023, or by comparing the hostname of
// the [Origin] header with the Host header.
// The GET, HEAD, and OPTIONS methods are [safe methods] and are always allowed.
// It's important that applications do not perform any state changing actions
// due to requests with safe methods.
// Requests without Sec-Fetch-Site or Origin headers are currently assumed to be
// either same-origin or non-browser requests, and are allowed.
// The zero value of CrossOriginProtection is valid and has no trusted origins
// or bypass patterns.
// [Sec-Fetch-Site]: https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Sec-Fetch-Site
// [Origin]: https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Origin
// [Cross-Site Request Forgery (CSRF)]: https://developer.mozilla.org/en-US/docs/Web/Security/Attacks/CSRF
// [safe methods]: https://developer.mozilla.org/en-US/docs/Glossary/Safe/HTTP
export struct CrossOriginProtection {
    bypass: atomic::Pointer<ServeMux>,
    trusted_mu: sync::RWMutex,
    trusted: {string: boolean},
    deny: atomic::Pointer<Handler>,
}

// new_cross_origin_protection returns a new `CrossOriginProtection` value.
export function new_cross_origin_protection() -> &CrossOriginProtection {
    return &CrossOriginProtection {}
}

// CrossOriginProtection.add_trusted_origin allows all requests with an [Origin] header
// which exactly matches the given value.
// Origin header values are of the form "scheme://host[:port]".
// AddTrustedOrigin can be called concurrently with other methods
// or request handling, and applies to future requests.
// [Origin]: https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Origin
export function (mutable c: &CrossOriginProtection).add_trusted_origin(origin: string) -> Error {
    let (u, err) = url::parse(origin)
    if err != nil {
        return fmt::errorf("invalid origin %q: %w", origin, err)
    }
    if u.scheme == "" {
        return fmt::errorf("invalid origin %q: scheme is required", origin)
    }
    if u.host == "" {
        return fmt::errorf("invalid origin %q: host is required", origin)
    }
    if u.path != "" or u.raw_query != "" or u.fragment != "" {
        return fmt::errorf("invalid origin %q: path, query, and fragment are not allowed", origin)
    }
    c.trusted_mu.lock()
    defer c.trusted_mu.unlock()
    if c.trusted == nil {
        c.trusted = ({string: boolean})::new()
    }
    c.trusted[origin] = true
    return nil
}

struct NoopHandler {}

export function (NoopHandler).serve_http(_: ResponseWriter, _: &Request) {
}

let sentinel_handler: Handler = &NoopHandler {}

// CrossOriginProtection.add_insecure_bypass_pattern permits all requests that match the given pattern.
// The pattern syntax and precedence rules are the same as `ServeMux`. Only
// requests that match the pattern directly are permitted. Those that ServeMux
// would redirect to a pattern (e.g. after cleaning the path or adding a
// trailing slash) are not.
// AddInsecureBypassPattern panics if the pattern conflicts with one already
// registered, or if the pattern is syntactically invalid (for example, an
// improperly formed wildcard).
// AddInsecureBypassPattern can be called concurrently with other methods or
// request handling, and applies to future requests.
export function (mutable c: &CrossOriginProtection).add_insecure_bypass_pattern(pattern: string) {
    let mutable bypass: &ServeMux = nil
    loop {
        bypass = c.bypass.load()
        if bypass != nil {
            break
        }
        bypass = new_serve_mux()
        if c.bypass.compare_and_swap(nil, bypass) {
            break
        }
    }
    bypass.handle(pattern, sentinel_handler)
}

// CrossOriginProtection.set_deny_handler sets a handler to invoke when a request is rejected.
// The default error handler responds with a 403 Forbidden status.
// SetDenyHandler can be called concurrently with other methods
// or request handling, and applies to future requests.
// Check does not call the error handler.
export function (mutable c: &CrossOriginProtection).set_deny_handler(mutable h: Handler) {
    if h == nil {
        c.deny.store(nil)
        return
    }
    c.deny.store(&h)
}

// CrossOriginProtection.check applies cross-origin checks to a request.
// It returns an error if the request should be rejected.
export function (mutable c: &CrossOriginProtection).check(req: &Request) -> Error {
    when req.method is {
        "GET" | "HEAD" | "OPTIONS" => {
            return nil
        }
    }
    when req.header.get("Sec-Fetch-Site") is {
        "" => {
        }
        "same-origin" | "none" => {
            return nil
        }
        _ => {
            if c.is_request_exempt(req) {
                return nil
            }
            return err_cross_origin_request
        }
    }
    let origin = req.header.get("Origin")
    if origin == "" {
        return nil
    }
    {
        let (o, err) = url::parse(origin)
        if err == nil and o.host == req.host {
            return nil
        }
    }
    if c.is_request_exempt(req) {
        return nil
    }
    return err_cross_origin_request_from_old_browser
}

let err_cross_origin_request = errors::new("cross-origin request detected from Sec-Fetch-Site header")

let err_cross_origin_request_from_old_browser = errors::new("cross-origin request detected, and/or browser is out of date: " + "Sec-Fetch-Site is missing, and Origin does not match Host")

// CrossOriginProtection.is_request_exempt checks the bypasses which require taking a lock, and should
// be deferred until the last moment.
function (mutable c: &CrossOriginProtection).is_request_exempt(req: &Request) -> boolean {
    {
        let mutable bypass = c.bypass.load()
        if bypass != nil {
            {
                let (h, _) = bypass.handler(req)
                if h == sentinel_handler {
                    return true
                }
            }
        }
    }
    c.trusted_mu.r_lock()
    defer c.trusted_mu.r_unlock()
    let origin = req.header.get("Origin")
    return origin != "" and c.trusted[origin]
}

// CrossOriginProtection.handler returns a handler that applies cross-origin checks
// before invoking the handler h.
// If a request fails cross-origin checks, the request is rejected
// with a 403 Forbidden status or handled with the handler passed
// to `CrossOriginProtection.set_deny_handler`.
export function (mutable c: &CrossOriginProtection).handler(h: Handler) -> Handler {
    return function(w: ResponseWriter, r: &Request) {
        {
            let err = c.check(r)
            if err != nil {
                {
                    let deny = c.deny.load()
                    if deny != nil {
                        (*deny).serve_http(w, r)
                        return
                    }
                }
                error_val(w, err.error(), STATUS_FORBIDDEN)
                return
            }
        }
        h.serve_http(w, r)
    } as HandlerFunc
}
