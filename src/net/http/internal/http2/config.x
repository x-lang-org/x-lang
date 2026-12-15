// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/net/http/internal/http2/config.x
module http2

import math
import time

// Config must be kept in sync with net/http.HTTP2Config.
export struct Config {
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

function config_from_server(h1: ServerConfig) -> Config {
    let mutable conf = Config {}
    fill_net_http_config(&conf, h1.http2_config())
    set_config_defaults(&conf, true)
    return conf
}

function config_from_transport(h2: &Transport) -> Config {
    let mutable conf = Config {}
    if h2.t1 != nil {
        fill_net_http_config(&conf, h2.t1.http2_config())
    }
    set_config_defaults(&conf, false)
    return conf
}

function set_default<T: integer | int32 | uint32 | int64>(mutable v: &T, minval: T, maxval: T, defval: T) {
    if *v < minval or *v > maxval {
        *v = defval
    }
}

function set_config_defaults(mutable conf: &Config, server: boolean) {
    set_default(&conf.max_concurrent_streams, 1, math::MAX_INT32, DEFAULT_MAX_STREAMS_inner)
    set_default(&conf.max_encoder_header_table_size, 1, math::MAX_INT32, INITIAL_HEADER_TABLE_SIZE_inner)
    set_default(&conf.max_decoder_header_table_size, 1, math::MAX_INT32, INITIAL_HEADER_TABLE_SIZE_inner)
    if server {
        set_default(&conf.max_receive_buffer_per_connection, INITIAL_WINDOW_SIZE_inner, math::MAX_INT32, 1 << 20)
    } else {
        set_default(&conf.max_receive_buffer_per_connection, INITIAL_WINDOW_SIZE_inner, math::MAX_INT32, TRANSPORT_DEFAULT_CONN_FLOW)
    }
    if server {
        set_default(&conf.max_receive_buffer_per_stream, 1, math::MAX_INT32, 1 << 20)
    } else {
        set_default(&conf.max_receive_buffer_per_stream, 1, math::MAX_INT32, TRANSPORT_DEFAULT_STREAM_FLOW)
    }
    set_default(&conf.max_read_frame_size, MIN_MAX_FRAME_SIZE_inner, MAX_FRAME_SIZE_inner, DEFAULT_MAX_READ_FRAME_SIZE_inner)
    set_default(&conf.ping_timeout, 1, math::MAX_INT64, 15 * time::SECOND)
}

// adjust_http1_max_header_size converts a limit in bytes on the size of an HTTP/1 header
// to an HTTP/2 MAX_HEADER_LIST_SIZE value.
function adjust_http1_max_header_size(n: int64) -> int64 {
    // http2's count is in a slightly different unit and includes 32 bytes per pair.
    // So, take the net/http.Server value and pad it up a bit, assuming 10 headers.
    const PER_FIELD_OVERHEAD = 32
    const TYPICAL_HEADERS = 10
    return n + TYPICAL_HEADERS * PER_FIELD_OVERHEAD
}

function fill_net_http_config(mutable conf: &Config, h2: Config) {
    if h2.max_concurrent_streams != 0 {
        conf.max_concurrent_streams = h2.max_concurrent_streams
    }
    if h2.strict_max_concurrent_requests {
        conf.strict_max_concurrent_requests = true
    }
    if h2.max_encoder_header_table_size != 0 {
        conf.max_encoder_header_table_size = h2.max_encoder_header_table_size
    }
    if h2.max_decoder_header_table_size != 0 {
        conf.max_decoder_header_table_size = h2.max_decoder_header_table_size
    }
    if h2.max_concurrent_streams != 0 {
        conf.max_concurrent_streams = h2.max_concurrent_streams
    }
    if h2.max_read_frame_size != 0 {
        conf.max_read_frame_size = h2.max_read_frame_size
    }
    if h2.max_receive_buffer_per_connection != 0 {
        conf.max_receive_buffer_per_connection = h2.max_receive_buffer_per_connection
    }
    if h2.max_receive_buffer_per_stream != 0 {
        conf.max_receive_buffer_per_stream = h2.max_receive_buffer_per_stream
    }
    if h2.send_ping_timeout != 0 {
        conf.send_ping_timeout = h2.send_ping_timeout
    }
    if h2.ping_timeout != 0 {
        conf.ping_timeout = h2.ping_timeout
    }
    if h2.write_byte_timeout != 0 {
        conf.write_byte_timeout = h2.write_byte_timeout
    }
    if h2.permit_prohibited_cipher_suites {
        conf.permit_prohibited_cipher_suites = true
    }
    if h2.count_error != nil {
        conf.count_error = h2.count_error
    }
}
