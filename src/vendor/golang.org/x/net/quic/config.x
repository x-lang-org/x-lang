// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/config.go
module quic

import crypto.tls
import log.slog
import math
import time
import "golang.org/x/net/internal/quic/quicwire"

// A Config structure configures a QUIC endpoint.
// A Config must not be modified after it has been passed to a QUIC function.
// A Config may be reused; the quic package will also not modify it.
export struct Config {
    export tls_config: &tls::Config,
    export max_bidi_remote_streams: int64,
    export max_uni_remote_streams: int64,
    export max_stream_read_buffer_size: int64,
    export max_stream_write_buffer_size: int64,
    export max_conn_read_buffer_size: int64,
    export require_address_validation: boolean,
    export stateless_reset_key: [byte; 32],
    export handshake_timeout: time::Duration,
    export max_idle_timeout: time::Duration,
    export keep_alive_period: time::Duration,
    export q_log_logger: &slog::Logger,
}

// Config.clone returns a shallow clone of c, or nil if c is nil.
// It is safe to clone a `Config` that is being used concurrently by a QUIC endpoint.
export function (c: &Config).clone() -> &Config {
    let mutable n = *c
    return &n
}

function config_default<T: int64>(v: T, def: T, limit: T) -> T {
    when {
        v == 0 => {
            return def
        }
        v < 0 => {
            return 0
        }
        _ => {
            return min(v, limit)
        }
    }
}

function (c: &Config).max_bidi_remote_streams_inner() -> int64 {
    return config_default(c.max_bidi_remote_streams, 100, MAX_STREAMS_LIMIT)
}

function (c: &Config).max_uni_remote_streams_inner() -> int64 {
    return config_default(c.max_uni_remote_streams, 100, MAX_STREAMS_LIMIT)
}

function (c: &Config).max_stream_read_buffer_size_inner() -> int64 {
    return config_default(c.max_stream_read_buffer_size, 1 << 20, quicwire::MAX_VARINT)
}

function (c: &Config).max_stream_write_buffer_size_inner() -> int64 {
    return config_default(c.max_stream_write_buffer_size, 1 << 20, quicwire::MAX_VARINT)
}

function (c: &Config).max_conn_read_buffer_size_inner() -> int64 {
    return config_default(c.max_conn_read_buffer_size, 1 << 20, quicwire::MAX_VARINT)
}

function (c: &Config).handshake_timeout_inner() -> time::Duration {
    return config_default(c.handshake_timeout, DEFAULT_HANDSHAKE_TIMEOUT, math::MAX_INT64)
}

function (c: &Config).max_idle_timeout_inner() -> time::Duration {
    return config_default(c.max_idle_timeout, DEFAULT_MAX_IDLE_TIMEOUT, math::MAX_INT64)
}

function (c: &Config).keep_alive_period_inner() -> time::Duration {
    return config_default(c.keep_alive_period, DEFAULT_KEEP_ALIVE_PERIOD, math::MAX_INT64)
}
