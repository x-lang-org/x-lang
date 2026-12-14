// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/smtp/auth.go
module smtp

import crypto.hmac
import crypto.md5
import errors
import fmt

// Auth is implemented by an SMTP authentication mechanism.
export interface Auth {
    function start(server: &ServerInfo) -> (string, [byte], Error)
    function next(from_server: [byte], more: boolean) -> ([byte], Error)
}

// ServerInfo records information about an SMTP server.
export struct ServerInfo {
    export name: string,
    export tls: boolean,
    export auth: [string],
}

struct PlainAuth {
    identity: string,
    username: string,
    password: string,
    host: string,
}

// plain_auth returns an `Auth` that implements the PLAIN authentication
// mechanism as defined in RFC 4616. The returned Auth uses the given
// username and password to authenticate to host and act as identity.
// Usually identity should be the empty string, to act as username.
// PlainAuth will only send the credentials if the connection is using TLS
// or is connected to localhost. Otherwise authentication will fail with an
// error, without sending the credentials.
export function plain_auth(identity: string, username: string, password: string, host: string) -> Auth {
    return &PlainAuth { identity: identity, username: username, password: password, host: host }
}

function is_localhost(name: string) -> boolean {
    return name == "localhost" or name == "127.0.0.1" or name == "::1"
}

export function (a: &PlainAuth).start(server: &ServerInfo) -> (string, [byte], Error) {
    if not server.tls and not is_localhost(server.name) {
        return ("", nil, errors::new("unencrypted connection"))
    }
    if server.name != a.host {
        return ("", nil, errors::new("wrong host name"))
    }
    let resp = (a.identity + "\x00" + a.username + "\x00" + a.password) as [byte]
    return ("PLAIN", resp, nil)
}

export function (a: &PlainAuth).next(from_server: [byte], more: boolean) -> ([byte], Error) {
    if more {
        return (nil, errors::new("unexpected server challenge"))
    }
    return (nil, nil)
}

struct CramMD5Auth {
    username: string,
    secret: string,
}

// crammd5_auth returns an `Auth` that implements the CRAM-MD5 authentication
// mechanism as defined in RFC 2195.
// The returned Auth uses the given username and secret to authenticate
// to the server using the challenge-response mechanism.
export function crammd5_auth(username: string, secret: string) -> Auth {
    return &CramMD5Auth { username: username, secret: secret }
}

export function (a: &CramMD5Auth).start(server: &ServerInfo) -> (string, [byte], Error) {
    return ("CRAM-MD5", nil, nil)
}

export function (a: &CramMD5Auth).next(from_server: [byte], more: boolean) -> ([byte], Error) {
    if more {
        let d = hmac::new(md5::new, a.secret as [byte])
        d.write(from_server)
        let s = ([byte])::with_capacity(d.size())
        return (fmt::appendf(nil, "%s %x", a.username, d.sum(s)), nil)
    }
    return (nil, nil)
}
