// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/config_test.go
module http2_test

import net.http
import testing
import testing.synctest
import time
import net.http.internal.http2 as .

export function test_config_server_settings(t: &testing::T) {
    synctest::test(t, test_config_server_settings_inner)
}

function test_config_server_settings_inner(t: &testing::T) {
    let config = &http::HTTP2Config {
        max_concurrent_streams: 1,
        max_decoder_header_table_size: (1 << 20) + 2,
        max_encoder_header_table_size: (1 << 20) + 3,
        max_read_frame_size: (1 << 20) + 4,
        max_receive_buffer_per_connection: (64 << 10) + 5,
        max_receive_buffer_per_stream: (64 << 10) + 6,
    }
    const MAX_HEADER_BYTES = 4096 + 7
    let mutable st = new_server_tester(t, nil, function(mutable s: &http::Server) {
        s.max_header_bytes = MAX_HEADER_BYTES
        s.http2 = config
    })
    st.write_preface()
    st.test_conn_framer.write_settings()
    st.test_conn_framer.want_settings({
        SETTING_MAX_CONCURRENT_STREAMS: config.max_concurrent_streams as uint32,
        SETTING_HEADER_TABLE_SIZE: config.max_decoder_header_table_size as uint32,
        SETTING_INITIAL_WINDOW_SIZE: config.max_receive_buffer_per_stream as uint32,
        SETTING_MAX_FRAME_SIZE: config.max_read_frame_size as uint32,
        SETTING_MAX_HEADER_LIST_SIZE: MAX_HEADER_BYTES + 32 * 10,
    })
}

export function test_config_transport_settings(t: &testing::T) {
    synctest::test(t, test_config_transport_settings_inner)
}

function test_config_transport_settings_inner(t: &testing::T) {
    let config = &http::HTTP2Config {
        max_concurrent_streams: 1,
        max_decoder_header_table_size: (1 << 20) + 2,
        max_encoder_header_table_size: (1 << 20) + 3,
        max_read_frame_size: (1 << 20) + 4,
        max_receive_buffer_per_connection: (64 << 10) + 5,
        max_receive_buffer_per_stream: (64 << 10) + 6,
    }
    const MAX_HEADER_BYTES = 4096 + 7
    let mutable tc = new_test_client_conn(t, function(mutable tr: &http::Transport) {
        tr.http2 = config
        tr.max_response_header_bytes = MAX_HEADER_BYTES
    })
    tc.test_conn_framer.want_settings({
        SETTING_HEADER_TABLE_SIZE: config.max_decoder_header_table_size as uint32,
        SETTING_INITIAL_WINDOW_SIZE: config.max_receive_buffer_per_stream as uint32,
        SETTING_MAX_FRAME_SIZE: config.max_read_frame_size as uint32,
        SETTING_MAX_HEADER_LIST_SIZE: MAX_HEADER_BYTES + 32 * 10,
    })
    tc.test_conn_framer.want_window_update(0, config.max_receive_buffer_per_connection as uint32)
}

export function test_config_ping_timeout_server(t: &testing::T) {
    synctest::test(t, test_config_ping_timeout_server_inner)
}

function test_config_ping_timeout_server_inner(t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, function(mutable h2: &http::HTTP2Config) {
        h2.send_ping_timeout = 2 * time::SECOND
        h2.ping_timeout = 3 * time::SECOND
    })
    st.greet()
    time::sleep(2 * time::SECOND)
    _ = read_frame<&PingFrame>(t, st)
    time::sleep(3 * time::SECOND)
    st.test_conn_framer.want_closed()
}

export function test_config_ping_timeout_transport(t: &testing::T) {
    synctest::test(t, test_config_ping_timeout_transport_inner)
}

function test_config_ping_timeout_transport_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t, function(mutable h2: &http::HTTP2Config) {
        h2.send_ping_timeout = 2 * time::SECOND
        h2.ping_timeout = 3 * time::SECOND
    })
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    time::sleep(2 * time::SECOND)
    tc.test_conn_framer.want_frame_type(FRAME_PING)
    time::sleep(3 * time::SECOND)
    let err = rt.err()
    if err == nil {
        t.common.fatalf("expected connection to close")
    }
}
