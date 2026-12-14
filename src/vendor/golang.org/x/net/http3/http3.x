// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/http3/http3.go
module http3

import net.http
import time
import unsafe as _
import "golang.org/x/net/internal/http3" as .
import "golang.org/x/net/quic"

// Be extra generous with the handshake timeout. On some builders, the default
// handshake timeout seems to be insufficient, causing rare test flakes.
const HANDSHAKE_TIMEOUT = 1 * time::MINUTE

//go:linkname register_http3_server net/http_test.registerHTTP3Server
function register_http3_server(s: &http::Server) -> Channel<&quic::Endpoint> {
    let endpoint_ch = Channel<&quic::Endpoint>::new()
    register_server(s, ServerOpts { listen_quic: function(addr: string, config: &quic::Config) -> (&quic::Endpoint, Error) {
        let (e, err) = quic::listen("udp", addr, config)
        endpoint_ch.send(e)
        return (e, err)
    }, quic_config: &quic::Config { handshake_timeout: HANDSHAKE_TIMEOUT } })
    return endpoint_ch
}

//go:linkname register_http3_transport net/http_test.registerHTTP3Transport
function register_http3_transport(tr: &http::Transport) -> Channel<&quic::Endpoint> {
    let endpoint_ch = Channel<&quic::Endpoint>::new()
    register_transport(tr, TransportOpts { listen_quic: function(addr: string, config: &quic::Config) -> (&quic::Endpoint, Error) {
        let (e, err) = quic::listen("udp", addr, config)
        endpoint_ch.send(e)
        return (e, err)
    }, quic_config: &quic::Config { handshake_timeout: HANDSHAKE_TIMEOUT } })
    return endpoint_ch
}
