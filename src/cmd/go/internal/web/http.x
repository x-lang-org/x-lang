// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !cmd_go_bootstrap
// This code is compiled into the real 'go' binary, but it is not
// compiled into the binary that is built during all.bash, so as
// to avoid needing to build net (and thus use cgo) during the
// bootstrap process.

// Translated from go1.27.5 src/cmd/go/internal/web/http.go
module web

import crypto.tls
import errors
import fmt
import io
import mime
import net
import net.http
import net.url as urlpkg
import os
import strings
import time
import cmd.go.internal.auth
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.web.intercept
import cmd.internal.browser

const USER_AGENT = "GoCommand/1 (+https://go.dev/cmd/go)"

// impatient_insecure_http_client is used with GOINSECURE,
// when we're connecting to https servers that might not be there
// or might be using self-signed certificates.
let impatient_insecure_http_client = &http::Client { check_redirect: check_redirect, timeout: 5 * time::SECOND, transport: &http::Transport { proxy: http::proxy_from_environment, tls_client_config: &tls::Config { insecure_skip_verify: true } } }

let security_preserving_default_client = security_preserving_http_client(http::default_client)

// security_preserving_http_client returns a client that is like the original
// but rejects redirects to plain-HTTP URLs if the original URL was secure.
function security_preserving_http_client(original: &http::Client) -> &http::Client {
    let mutable c = &http::Client {}
    *c = *original
    c.check_redirect = function(req: &http::Request, via: [&http::Request]) -> Error {
        if via.length() > 0 and via[0].url.scheme == "https" and req.url.scheme != "https" {
            let last_hop = via[via.length() - 1].url
            return fmt::errorf("redirected from secure URL %s to insecure URL %s", last_hop, req.url)
        }
        return check_redirect(req, via)
    }
    return c
}

function check_redirect(req: &http::Request, via: [&http::Request]) -> Error {
    if via.length() >= 10 {
        return errors::new("stopped after 10 redirects")
    }
    intercept::request(req)
    return nil
}

function get_inner(security: SecurityMode, mutable url: &urlpkg::URL) -> (&Response, Error) {
    let start = time::now()
    if url.scheme == "file" {
        return get_file(url)
    }
    if intercept::test_hooks_enabled {
        when url.host is {
            "localhost.localdev" => {
                return (nil, fmt::errorf("no such host localhost.localdev"))
            }
            _ => {
                if os::getenv("TESTGONETWORK") == "panic" {
                    {
                        let (_, ok) = intercept::url(url)
                        if not ok {
                            let mutable host = url.host
                            {
                                let (h, _, err) = net::split_host_port(url.host)
                                if err == nil and h != "" {
                                    host = h
                                }
                            }
                            let addr = net::parse_ip(host)
                            if addr == nil or (not addr.is_loopback() and not addr.is_unspecified()) {
                                panic("use of network: " + url.string())
                            }
                        }
                    }
                }
            }
        }
    }
    let fetch = function(mutable url: &urlpkg::URL) -> (&http::Response, Error) {
        if cfg::build_x {
            fmt::fprintf(os::stderr, "# get %s\n", url.redacted())
        }
        let (mutable req, mutable err) = http::new_request("GET", url.string(), nil)
        if err != nil {
            return (nil, err)
        }
        let (t, intercepted) = intercept::url(req.url)
        let mutable client: &http::Client = nil
        if security == INSECURE and url.scheme == "https" {
            client = impatient_insecure_http_client
        } else if intercepted and t.client != nil {
            client = security_preserving_http_client(t.client)
        } else {
            client = security_preserving_default_client
        }
        if url.scheme == "https" {
            auth::add_credentials(client, req, nil, "")
        }
        if intercepted {
            req.host = req.url.host
            req.url.host = t.to_host
        }
        req.header.set("User-Agent", USER_AGENT)
        let mutable release: () -> unit = nil
        (release, err) = base::acquire_net()
        if err != nil {
            return (nil, err)
        }
        defer function() {
            if err != nil and release != nil {
                release()
            }
        }()
        let mutable res: &http::Response = nil
        (res, err) = client.do(req)
        if url.scheme == "https" and err == nil and res.status_code >= 400 and res.status_code < 500 {
            res.body.close()
            (req, err) = http::new_request("GET", url.string(), nil)
            if err != nil {
                return (nil, err)
            }
            auth::add_credentials(client, req, res, url.string())
            intercept::request(req)
            (res, err) = client.do(req)
        }
        if err != nil {
            return (nil, err)
        }
        let body = res.body
        res.body = HookCloser { read_closer: body, after_close: release }
        return (res, nil)
    }
    let mutable fetched: &urlpkg::URL = nil
    let mutable res: &http::Response = nil
    let mutable err: Error = nil
    if url.scheme == "" or url.scheme == "https" {
        let mutable secure = &urlpkg::URL {}
        *secure = *url
        secure.scheme = "https"
        (res, err) = fetch(secure)
        if err == nil {
            fetched = secure
        } else {
            if cfg::build_x {
                fmt::fprintf(os::stderr, "# get %s: %v\n", secure.redacted(), err)
            }
            if security != INSECURE or url.scheme == "https" {
                return (nil, err)
            }
        }
    }
    if res == nil {
        when url.scheme is {
            "http" => {
                if security == SECURE_ONLY {
                    if cfg::build_x {
                        fmt::fprintf(os::stderr, "# get %s: insecure\n", url.redacted())
                    }
                    return (nil, fmt::errorf("insecure URL: %s", url.redacted()))
                }
            }
            "" => {
                if security != INSECURE {
                    panic("should have returned after HTTPS failure")
                }
            }
            _ => {
                if cfg::build_x {
                    fmt::fprintf(os::stderr, "# get %s: unsupported\n", url.redacted())
                }
                return (nil, fmt::errorf("unsupported scheme: %s", url.redacted()))
            }
        }
        let mutable insecure = &urlpkg::URL {}
        *insecure = *url
        insecure.scheme = "http"
        if insecure.user != nil and security != INSECURE {
            if cfg::build_x {
                fmt::fprintf(os::stderr, "# get %s: insecure credentials\n", insecure.redacted())
            }
            return (nil, fmt::errorf("refusing to pass credentials to insecure URL: %s", insecure.redacted()))
        }
        (res, err) = fetch(insecure)
        if err == nil {
            fetched = insecure
        } else {
            if cfg::build_x {
                fmt::fprintf(os::stderr, "# get %s: %v\n", insecure.redacted(), err)
            }
            return (nil, err)
        }
    }
    if cfg::build_x {
        fmt::fprintf(os::stderr, "# get %s: %v (%.3fs)\n", fetched.redacted(), res.status, time::since(start).seconds())
    }
    let mutable r = &Response {
        url: fetched.redacted(),
        status: res.status,
        status_code: res.status_code,
        header: res.header as {string: [string]},
        body: res.body,
    }
    if res.status_code != http::STATUS_OK {
        let content_type = res.header.get("Content-Type")
        {
            let (media_type, params, _) = mime::parse_media_type(content_type)
            if media_type == "text/plain" {
                {
                    let charset = strings::to_lower(params["charset"])
                    when charset is {
                        "us-ascii" | "utf-8" | "" => {
                            r.error_detail.r = res.body
                            r.body = &r.error_detail
                        }
                    }
                }
            }
        }
    }
    return (r, nil)
}

function get_file(mutable u: &urlpkg::URL) -> (&Response, Error) {
    let (path, mutable err) = url_to_file_path(u)
    if err != nil {
        return (nil, err)
    }
    let mutable f: &os::File = nil
    (f, err) = os::open(path)
    if os::is_not_exist(err) {
        return (&Response {
            url: u.redacted(),
            status: http::status_text(http::STATUS_NOT_FOUND),
            status_code: http::STATUS_NOT_FOUND,
            body: http::no_body,
            file_err: err,
        }, nil)
    }
    if os::is_permission(err) {
        return (&Response {
            url: u.redacted(),
            status: http::status_text(http::STATUS_FORBIDDEN),
            status_code: http::STATUS_FORBIDDEN,
            body: http::no_body,
            file_err: err,
        }, nil)
    }
    if err != nil {
        return (nil, err)
    }
    return (&Response { url: u.redacted(), status: http::status_text(http::STATUS_OK), status_code: http::STATUS_OK, body: f }, nil)
}

function open_browser_inner(url: string) -> boolean {
    return browser::open(url)
}

function is_local_host_inner(u: &urlpkg::URL) -> boolean {
    let (mutable host, _, err) = net::split_host_port(u.host)
    if err != nil {
        host = u.host
    }
    if host == "localhost" {
        return true
    }
    {
        let ip = net::parse_ip(host)
        if ip != nil and ip.is_loopback() {
            return true
        }
    }
    return false
}

struct HookCloser {
    export read_closer: io::ReadCloser,
    after_close: () -> unit,
}

export function (self_recv: HookCloser).read(p: [byte]) -> (integer, Error) {
    return self_recv.read_closer.read(p)
}

export function (c: HookCloser).close() -> Error {
    let err = c.read_closer.close()
    c.after_close()
    return err
}
