// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/quic.go
module http3

import crypto.tls
import "golang.org/x/net/quic"

function init_config(mutable config: &quic::Config) -> &quic::Config {
    if config == nil {
        config = &quic::Config {}
    }
    let mutable need_clone_tls_config = true
    let maybe_clone_tls_config = function() -> &tls::Config {
        if need_clone_tls_config {
            config.tls_config = config.tls_config.clone()
            need_clone_tls_config = false
        }
        return config.tls_config
    }
    if config.tls_config == nil {
        config.tls_config = &tls::Config {}
        need_clone_tls_config = false
    }
    if config.tls_config.min_version == 0 {
        maybe_clone_tls_config().min_version = tls::VERSION_TLS13
    }
    if config.tls_config.next_protos == nil {
        maybe_clone_tls_config().next_protos = ["h3"]
    }
    return config
}
