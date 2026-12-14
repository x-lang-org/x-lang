// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/net/http/roundtrip_js.go
module http

import errors
import fmt
import io
import net.http.internal.ascii
import net.url
import strconv
import strings
import syscall.js

let uint8_array = js::global().get("Uint8Array")

// JS_FETCH_MODE is a Request.Header map key that, if present,
// signals that the map entry is actually an option to the Fetch API mode setting.
// Valid values are: "cors", "no-cors", "same-origin", "navigate"
// The default is "same-origin".
// Reference: https://developer.mozilla.org/en-US/docs/Web/API/WindowOrWorkerGlobalScope/fetch#Parameters
const JS_FETCH_MODE = "js.fetch:mode"

// JS_FETCH_CREDS is a Request.Header map key that, if present,
// signals that the map entry is actually an option to the Fetch API credentials setting.
// Valid values are: "omit", "same-origin", "include"
// The default is "same-origin".
// Reference: https://developer.mozilla.org/en-US/docs/Web/API/WindowOrWorkerGlobalScope/fetch#Parameters
const JS_FETCH_CREDS = "js.fetch:credentials"

// JS_FETCH_REDIRECT is a Request.Header map key that, if present,
// signals that the map entry is actually an option to the Fetch API redirect setting.
// Valid values are: "follow", "error", "manual"
// The default is "follow".
// Reference: https://developer.mozilla.org/en-US/docs/Web/API/WindowOrWorkerGlobalScope/fetch#Parameters
const JS_FETCH_REDIRECT = "js.fetch:redirect"

// js_fetch_missing will be true if the Fetch API is not present in
// the browser globals.
let js_fetch_missing = js::global().get("fetch").is_undefined()

// js_fetch_disabled controls whether the use of Fetch API is disabled.
// It's set to true when we detect we're running in Node.js, so that
// RoundTrip ends up talking over the same fake network the HTTP servers
// currently use in various tests and examples. See go.dev/issue/57613.
// TODO(go.dev/issue/60810): See if it's viable to test the Fetch API
// code path.
let js_fetch_disabled = js::global().get("process").type() == js::TYPE_OBJECT and strings::has_prefix(js::global().get("process").get("argv0").string(), "node")

// Transport.round_trip implements the `RoundTripper` interface using the WHATWG Fetch API.
export function (mutable t: &Transport).round_trip(mutable req: &Request) -> (&Response, Error) {
    if t.dial != nil or t.dial_context != nil or t.dial_tls != nil or t.dial_tls_context != nil or js_fetch_missing or js_fetch_disabled {
        return t.round_trip_inner(req)
    }
    let mutable ac = js::global().get("AbortController")
    if not ac.is_undefined() {
        ac = ac.new()
    }
    let opt = js::global().get("Object").new()
    opt.set("method", req.method)
    opt.set("credentials", "same-origin")
    {
        let h = req.header.get(JS_FETCH_CREDS)
        if h != "" {
            opt.set("credentials", h)
            req.header.del(JS_FETCH_CREDS)
        }
    }
    {
        let h = req.header.get(JS_FETCH_MODE)
        if h != "" {
            opt.set("mode", h)
            req.header.del(JS_FETCH_MODE)
        }
    }
    {
        let h = req.header.get(JS_FETCH_REDIRECT)
        if h != "" {
            opt.set("redirect", h)
            req.header.del(JS_FETCH_REDIRECT)
        }
    }
    if not ac.is_undefined() {
        opt.set("signal", ac.get("signal"))
    }
    let headers = js::global().get("Headers").new()
    for (key, values) in req.header {
        for value in values {
            headers.call("append", key, value)
        }
    }
    opt.set("headers", headers)
    if req.body != nil {
        let (body, err) = io::read_all(req.body)
        if err != nil {
            req.body.close()
            return (nil, err)
        }
        req.body.close()
        if body.length() != 0 {
            let buf = uint8_array.new(body.length())
            js::copy_bytes_to_js(buf, body)
            opt.set("body", buf)
        }
    }
    let fetch_promise = js::global().call("fetch", req.url.string(), opt)
    let resp_ch = Channel<&Response>::new(1)
    let err_ch = Channel<Error>::new(1)
    let mutable success = js::Func {}
    let mutable failure = js::Func {}
    success = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
        success.release()
        failure.release()
        let result = args[0]
        let mutable header = Header::new()
        let headers_it = result.get("headers").call("entries")
        loop {
            let n = headers_it.call("next")
            if n.get("done").bool() {
                break
            }
            let pair = n.get("value")
            let key = pair.index(0).string()
            let value = pair.index(1).string()
            let ck = canonical_header_key(key)
            header[ck] = header[ck].appending(value)
        }
        let mutable content_length = 0 as int64
        let cl_header = header.get("Content-Length")
        when {
            cl_header != "" => {
                let (cl, err) = strconv::parse_int(cl_header, 10, 64)
                if err != nil {
                    err_ch.send(fmt::errorf("net/http: ill-formed Content-Length header: %v", err))
                    return nil
                }
                if cl < 0 {
                    err_ch.send(fmt::errorf("net/http: invalid Content-Length header: %q", cl_header))
                    return nil
                }
                content_length = cl
            }
            _ => {
                content_length = -1
            }
        }
        let b = result.get("body")
        let mutable body: io::ReadCloser = nil
        if not b.is_undefined() and not b.is_null() {
            body = &StreamReader { stream: b.call("getReader") }
        } else {
            body = &ArrayReader { array_promise: result.call("arrayBuffer") }
        }
        let code = result.get("status").int()
        let mutable uncompressed = false
        if ascii::equal_fold(header.get("Content-Encoding"), "gzip") {
            header.del("Content-Encoding")
            header.del("Content-Length")
            content_length = -1
            uncompressed = true
        }
        if result.get("redirected").bool() {
            let (u, err) = url::parse(result.get("url").string())
            if err == nil {
                req = req.clone(req.ctx)
                req.url = u
            }
        }
        resp_ch.send(&Response {
            status: fmt::sprintf("%d %s", code, status_text(code)),
            status_code: code,
            header: header,
            content_length: content_length,
            uncompressed: uncompressed,
            body: body,
            request: req,
        })
        return nil
    })
    failure = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
        success.release()
        failure.release()
        let err = args[0]
        let mutable err_msg = err.call("toString").string()
        {
            let cause = err.get("cause")
            if not cause.is_undefined() {
                if not cause.get("toString").is_undefined() {
                    err_msg += ": " + cause.call("toString").string()
                } else if cause.type() == js::TYPE_STRING {
                    err_msg += ": " + cause.string()
                }
            }
        }
        err_ch.send(fmt::errorf("net/http: fetch() failed: %s", err_msg))
        return nil
    })
    fetch_promise.call("then", success, failure)
    wait race {
        req.context().done().receive() => {
            if not ac.is_undefined() {
                ac.call("abort")
                wait race {
                    let resp = resp_ch.receive() => {
                        resp.body.close()
                    }
                    err_ch.receive() => {
                    }
                }
            }
            return (nil, req.context().err())
        }
        let resp = resp_ch.receive() => {
            return (resp, nil)
        }
        let err = err_ch.receive() => {
            return (nil, err)
        }
    }
}

let err_closed = errors::new("net/http: reader is closed")

// StreamReader implements an io.ReadCloser wrapper for ReadableStream.
// See https://fetch.spec.whatwg.org/#readablestream for more information.
struct StreamReader {
    pending: [byte],
    stream: js::Value,
    err: Error,
}

export function (mutable r: &StreamReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if r.err != nil {
        return (0, r.err)
    }
    if r.pending.length() == 0 {
        let b_ch = Channel<[byte]>::new(1)
        let err_ch = Channel<Error>::new(1)
        let success = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
            let result = args[0]
            if result.get("done").bool() {
                err_ch.send(io::eof)
                return nil
            }
            let value = ([byte])::with_length(result.get("value").get("byteLength").int())
            js::copy_bytes_to_go(value, result.get("value"))
            b_ch.send(value)
            return nil
        })
        defer success.release()
        let failure = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
            err_ch.send(errors::new(args[0].get("message").string()))
            return nil
        })
        defer failure.release()
        r.stream.call("read").call("then", success, failure)
        wait race {
            let b = b_ch.receive() => {
                r.pending = b
            }
            let err = err_ch.receive() => {
                r.err = err
                return (0, err)
            }
        }
    }
    n = p.copy_from(r.pending)
    r.pending = r.pending[n..]
    return (n, nil)
}

export function (mutable r: &StreamReader).close() -> Error {
    r.stream.call("cancel")
    if r.err == nil {
        r.err = err_closed
    }
    return nil
}

// ArrayReader implements an io.ReadCloser wrapper for ArrayBuffer.
// https://developer.mozilla.org/en-US/docs/Web/API/Body/arrayBuffer.
struct ArrayReader {
    array_promise: js::Value,
    pending: [byte],
    read_field: boolean,
    err: Error,
}

export function (mutable r: &ArrayReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if r.err != nil {
        return (0, r.err)
    }
    if not r.read_field {
        r.read_field = true
        let b_ch = Channel<[byte]>::new(1)
        let err_ch = Channel<Error>::new(1)
        let success = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
            let uint8array_wrapper = uint8_array.new(args[0])
            let value = ([byte])::with_length(uint8array_wrapper.get("byteLength").int())
            js::copy_bytes_to_go(value, uint8array_wrapper)
            b_ch.send(value)
            return nil
        })
        defer success.release()
        let failure = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
            err_ch.send(errors::new(args[0].get("message").string()))
            return nil
        })
        defer failure.release()
        r.array_promise.call("then", success, failure)
        wait race {
            let b = b_ch.receive() => {
                r.pending = b
            }
            let err = err_ch.receive() => {
                return (0, err)
            }
        }
    }
    if r.pending.length() == 0 {
        return (0, io::eof)
    }
    n = p.copy_from(r.pending)
    r.pending = r.pending[n..]
    return (n, nil)
}

export function (mutable r: &ArrayReader).close() -> Error {
    if r.err == nil {
        r.err = err_closed
    }
    return nil
}
