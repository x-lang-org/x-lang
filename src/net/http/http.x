// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/http.go
module http

import io
import strconv
import strings
import time
import unicode.utf8
import unsafe as _
import "golang.org/x/net/http/httpguts"

// Protocols is a set of HTTP protocols.
// The zero value is an empty set of protocols.
// The supported protocols are:
// - HTTP1 is the HTTP/1.0 and HTTP/1.1 protocols.
// HTTP1 is supported on both unsecured TCP and secured TLS connections.
// - HTTP2 is the HTTP/2 protocol over a TLS connection.
// - UnencryptedHTTP2 is the HTTP/2 protocol over an unsecured TCP connection.
export struct Protocols {
    bits: uint8,
}

const PROTO_HTTP1 = 1

const PROTO_HTTP2 = 2

const PROTO_UNENCRYPTED_HTTP2 = 4

const PROTO_HTTP3 = 8

// Protocols.http1 reports whether p includes HTTP/1.
export function (p: Protocols).http1() -> boolean {
    return p.bits & PROTO_HTTP1 != 0
}

// Protocols.set_http1 adds or removes HTTP/1 from p.
export function (mutable p: &Protocols).set_http1(ok: boolean) {
    p.set_bit(PROTO_HTTP1, ok)
}

// Protocols.http2 reports whether p includes HTTP/2.
export function (p: Protocols).http2() -> boolean {
    return p.bits & PROTO_HTTP2 != 0
}

// Protocols.set_http2 adds or removes HTTP/2 from p.
export function (mutable p: &Protocols).set_http2(ok: boolean) {
    p.set_bit(PROTO_HTTP2, ok)
}

// Protocols.unencrypted_http2 reports whether p includes unencrypted HTTP/2.
export function (p: Protocols).unencrypted_http2() -> boolean {
    return p.bits & PROTO_UNENCRYPTED_HTTP2 != 0
}

// Protocols.set_unencrypted_http2 adds or removes unencrypted HTTP/2 from p.
export function (mutable p: &Protocols).set_unencrypted_http2(ok: boolean) {
    p.set_bit(PROTO_UNENCRYPTED_HTTP2, ok)
}

// Protocols.http3 reports whether p includes HTTP/3.
function (p: Protocols).http3() -> boolean {
    return p.bits & PROTO_HTTP3 != 0
}

// Protocols.set_http3 adds or removes HTTP/3 from p.
function (mutable p: &Protocols).set_http3(ok: boolean) {
    p.set_bit(PROTO_HTTP3, ok)
}

//go:linkname protocol_set_http3 golang.org/x/net/internal/http3_test.protocolSetHTTP3
function protocol_set_http3(mutable p: &Protocols) {
    p.set_http3(true)
}

function (mutable p: &Protocols).set_bit(bit: uint8, ok: boolean) {
    if ok {
        p.bits |= bit
    } else {
        p.bits &= ~bit
    }
}

// Protocols.empty returns true if p has no protocol set at all.
function (p: Protocols).empty() -> boolean {
    return p.bits == 0
}

export function (p: Protocols).string() -> string {
    let mutable s: [string] = nil
    if p.http1() {
        s = s.appending("HTTP1")
    }
    if p.http2() {
        s = s.appending("HTTP2")
    }
    if p.unencrypted_http2() {
        s = s.appending("UnencryptedHTTP2")
    }
    if p.http3() {
        s = s.appending("HTTP3")
    }
    return "{" + strings::join(s, ",") + "}"
}

// Incomparable is a zero-width, non-comparable type. Adding it to a struct
// makes that struct also non-comparable, and generally doesn't add
// any size (as long as it's first).
type Incomparable = [() -> unit; 0]

// MAX_INT64 is the effective "infinite" value for the Server and
// Transport's byte-limiting readers.
const MAX_INT64 = (1 << 63) - 1

//go:linkname a_long_time_ago net/http.aLongTimeAgo
// a_long_time_ago is a non-zero time, far in the past, used for
// immediate cancellation of network operations.
let a_long_time_ago = time::unix(1, 0)

//go:linkname omit_bundled_http2 net/http.omitBundledHTTP2
// omit_bundled_http2 is set by omithttp2.go when the nethttpomithttp2
// build tag is set. That means h2_bundle.go isn't compiled in and we
// shouldn't try to use it.
let mutable omit_bundled_http2: boolean

// ContextKey is a value for use with context.WithValue. It's used as
// a pointer so it fits in an interface{} without allocation.
struct ContextKey {
    name: string,
}

export function (k: &ContextKey).string() -> string {
    return "net/http context value " + k.name
}

//go:linkname remove_port net/http.removePort
// remove_port strips the port while correctly handling IPv6.
function remove_port(host: string) -> string {
    {
        let mutable i = host.length() - 1
        while i >= 0 {
            when host[i] is {
                ':' => {
                    return host[..<i]
                }
                ']' => {
                    return host
                }
            }
            i -= 1
        }
    }
    return host
}

//go:linkname is_token net/http.isToken
// is_token reports whether v is a valid token (https://www.rfc-editor.org/rfc/rfc2616#section-2.2).
function is_token(v: string) -> boolean {
    return httpguts::valid_header_field_name(v)
}

//go:linkname string_contains_ctl_byte net/http.stringContainsCTLByte
// string_contains_ctl_byte reports whether s contains any ASCII control character.
function string_contains_ctl_byte(s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            let b = s[i]
            if b < ' ' or b == 0x7f {
                return true
            }
            i += 1
        }
    }
    return false
}

//go:linkname hex_escape_non_ascii net/http.hexEscapeNonASCII
function hex_escape_non_ascii(s: string) -> string {
    let mutable new_len = 0
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] >= utf8::RUNE_SELF {
                new_len += 3
            } else {
                new_len += 1
            }
            i += 1
        }
    }
    if new_len == s.length() {
        return s
    }
    let mutable b = ([byte])::with_capacity(new_len)
    let mutable pos: integer = 0
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] >= utf8::RUNE_SELF {
                if pos < i {
                    b = b.extend(s[pos..<i])
                }
                b = b.appending('%')
                b = strconv::append_int(b, s[i] as int64, 16)
                pos = i + 1
            }
            i += 1
        }
    }
    if pos < s.length() {
        b = b.extend(s[pos..])
    }
    return b as string
}

//go:linkname no_body net/http.NoBody
// no_body is an `io::ReadCloser` with no bytes. Read always returns EOF
// and Close always returns nil. It can be used in an outgoing client
// request to explicitly signal that a request has zero bytes.
// An alternative, however, is to simply set `Request.body` to nil.
export let no_body = NoBody {}

struct NoBody {}

export function (NoBody).read(_: [byte]) -> (integer, Error) {
    return (0, io::eof)
}

export function (NoBody).close() -> Error {
    return nil
}

export function (NoBody).write_to(_: io::Writer) -> (int64, Error) {
    return (0, nil)
}

// PushOptions describes options for `Pusher.push`.
export struct PushOptions {
    export method: string,
    export header: Header,
}

// Pusher is the interface implemented by ResponseWriters that support
// HTTP/2 server push. For more background, see
// https://tools.ietf.org/html/rfc7540#section-8.2.
export interface Pusher {
    function push(target: string, opts: &PushOptions) -> Error
}

// HTTP2Config defines HTTP/2 configuration parameters common to
// both `Transport` and `Server`.
export struct HTTP2Config {
    export max_concurrent_streams: integer,
    export strict_max_concurrent_requests: boolean,
    export max_decoder_header_table_size: integer,
    export max_encoder_header_table_size: integer,
    export max_read_frame_size: integer,
    export max_receive_buffer_per_connection: integer,
    export max_receive_buffer_per_stream: integer,
    export send_ping_timeout: time::Duration,
    export ping_timeout: time::Duration,
    export write_byte_timeout: time::Duration,
    export permit_prohibited_cipher_suites: boolean,
    export count_error: (string) -> unit,
}
