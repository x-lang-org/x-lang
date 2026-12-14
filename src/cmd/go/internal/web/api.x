// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package web defines minimal helper routines for accessing HTTP/HTTPS
// resources without requiring external dependencies on the net package.
//
// If the cmd_go_bootstrap build tag is present, web avoids the use of the net
// package and returns errors for all network operations.

// Translated from go1.27.5 src/cmd/go/internal/web/api.go
module web

import bytes
import fmt
import io
import io.fs
import net.url
import strings
import unicode
import unicode.utf8

// SecurityMode specifies whether a function should make network
// calls using insecure transports (eg, plain text HTTP).
// The zero value is "secure".
export type SecurityMode = integer

export const SECURE_ONLY: SecurityMode = 0

export const DEFAULT_SECURITY: SecurityMode = 1

export const INSECURE: SecurityMode = 2

// An HTTPError describes an HTTP error response (non-200 result).
export struct HTTPError {
    export url: string,
    export status: string,
    export status_code: integer,
    export err: Error,
    export detail: string,
}

const MAX_ERROR_DETAIL_LINES = 8

const MAX_ERROR_DETAIL_BYTES = MAX_ERROR_DETAIL_LINES * 81

export function (e: &HTTPError).error() -> string {
    if e.detail != "" {
        let mutable detail_sep = " "
        if strings::contains_rune(e.detail, '\n') {
            detail_sep = "\n\t"
        }
        return fmt::sprintf("reading %s: %v\n\tserver response:%s%s", e.url, e.status, detail_sep, e.detail)
    }
    {
        let mutable e_err = e.err
        if e_err != nil {
            {
                let (p_err, ok) = try_as<&fs::PathError>(e.err)
                if ok {
                    {
                        let (u, err) = url::parse(e.url)
                        if err == nil {
                            {
                                let (fp, err) = url_to_file_path(u)
                                if err == nil and p_err.path == fp {
                                    e_err = p_err.err
                                }
                            }
                        }
                    }
                }
            }
            return fmt::sprintf("reading %s: %v", e.url, e_err)
        }
    }
    return fmt::sprintf("reading %s: %v", e.url, e.status)
}

export function (e: &HTTPError).is(target: Error) -> boolean {
    return target == fs::err_not_exist and (e.status_code == 404 or e.status_code == 410)
}

export function (e: &HTTPError).unwrap() -> Error {
    return e.err
}

// get_bytes returns the body of the requested resource, or an error if the
// response status was not http.StatusOK.
// GetBytes is a convenience wrapper around Get and Response.Err.
export function get_bytes(mutable u: &url::URL) -> ([byte], Error) {
    let (mutable resp, mutable err) = get(DEFAULT_SECURITY, u)
    if err != nil {
        return (nil, err)
    }
    defer resp.body.close()
    {
        let err = resp.err()
        if err != nil {
            return (nil, err)
        }
    }
    let mutable b: [byte] = nil
    (b, err) = io::read_all(resp.body)
    if err != nil {
        return (nil, fmt::errorf("reading %s: %v", u.redacted(), err))
    }
    return (b, nil)
}

export struct Response {
    export url: string,
    export status: string,
    export status_code: integer,
    export header: {string: [string]},
    export body: io::ReadCloser,
    file_err: Error,
    error_detail: ErrorDetailBuffer,
}

// Response.err returns an *HTTPError corresponding to the response r.
// If the response r has StatusCode 200 or 0 (unset), Err returns nil.
// Otherwise, Err may read from r.Body in order to extract relevant error detail.
export function (mutable r: &Response).err() -> Error {
    if r.status_code == 200 or r.status_code == 0 {
        return nil
    }
    return &HTTPError { url: r.url, status: r.status, status_code: r.status_code, err: r.file_err, detail: r.format_error_detail() }
}

// Response.format_error_detail converts r.errorDetail (a prefix of the output of r.Body)
// into a short, tab-indented summary.
function (mutable r: &Response).format_error_detail() -> string {
    if r.body != &r.error_detail {
        return ""
    }
    (_, _) = io::copy(io::discard, r.body)
    let s = r.error_detail.buf.string()
    if not utf8::valid_string(s) {
        return ""
    }
    for r in s {
        if not unicode::is_graphic(r) and not unicode::is_space(r) {
            return ""
        }
    }
    let mutable detail = strings::Builder {}
    for (i, line) in strings::split(s, "\n") {
        if strings::trim_space(line) == "" {
            break
        }
        if i > 0 {
            detail.write_string("\n\t")
        }
        if i >= MAX_ERROR_DETAIL_LINES {
            detail.write_string("[Truncated: too many lines.]")
            break
        }
        if detail.len() + line.length() > MAX_ERROR_DETAIL_BYTES {
            detail.write_string("[Truncated: too long.]")
            break
        }
        detail.write_string(line)
    }
    return detail.string()
}

// get returns the body of the HTTP or HTTPS resource specified at the given URL.
// If the URL does not include an explicit scheme, Get first tries "https".
// If the server does not respond under that scheme and the security mode is
// Insecure, Get then tries "http".
// The URL included in the response indicates which scheme was actually used,
// and it is a redacted URL suitable for use in error messages.
// For the "https" scheme only, credentials are attached using the
// cmd/go/internal/auth package. If the URL itself includes a username and
// password, it will not be attempted under the "http" scheme unless the
// security mode is Insecure.
// Get returns a non-nil error only if the request did not receive a response
// under any applicable scheme. (A non-2xx response does not cause an error.)
export function get(security: SecurityMode, u: &url::URL) -> (&Response, Error) {
    return get_inner(security, u)
}

// open_browser attempts to open the requested URL in a web browser.
export function open_browser(url: string) -> boolean {
    return open_browser_inner(url)
}

// join returns the result of adding the slash-separated
// path elements to the end of u's path.
export function join(u: &url::URL, path: string) -> &url::URL {
    let mutable j = *u
    if path == "" {
        return &j
    }
    j.path = strings::trim_suffix(u.path, "/") + "/" + strings::trim_prefix(path, "/")
    j.raw_path = strings::trim_suffix(u.raw_path, "/") + "/" + strings::trim_prefix(path, "/")
    return &j
}

// An errorDetailBuffer is an io.ReadCloser that copies up to
// maxErrorDetailLines into a buffer for later inspection.
struct ErrorDetailBuffer {
    r: io::ReadCloser,
    buf: strings::Builder,
    buf_lines: integer,
}

export function (b: &ErrorDetailBuffer).close() -> Error {
    return b.r.close()
}

export function (mutable b: &ErrorDetailBuffer).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = b.r.read(p)
    if b.buf_lines <= MAX_ERROR_DETAIL_LINES {
        for line in bytes::split_after_n(p[..<n], "\n" as [byte], MAX_ERROR_DETAIL_LINES - b.buf_lines) {
            b.buf.write(line)
            if line.length() > 0 and line[line.length() - 1] == '\n' {
                b.buf_lines += 1
                if b.buf_lines > MAX_ERROR_DETAIL_LINES {
                    break
                }
            }
        }
    }
    return (n, err)
}

// is_local_host reports whether the given URL refers to a local
// (loopback) host, such as "localhost" or "127.0.0.1:8080".
export function is_local_host(u: &url::URL) -> boolean {
    return is_local_host_inner(u)
}
