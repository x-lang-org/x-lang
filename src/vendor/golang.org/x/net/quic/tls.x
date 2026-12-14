// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/tls.go
module quic

import context
import crypto.tls
import errors
import fmt
import net
import time

// Conn.start_tls starts the TLS handshake.
function (mutable c: &Conn).start_tls(now: time::Time, initial_conn_id: [byte], mutable peer_hostname: string, params: TransportParameters) -> Error {
    let mutable tls_config = c.config.tls_config
    {
        let (a, _, err) = net::split_host_port(peer_hostname)
        if err == nil {
            peer_hostname = a
        }
    }
    if tls_config.server_name == "" and peer_hostname != "" {
        tls_config = tls_config.clone()
        tls_config.server_name = peer_hostname
    }
    c.keys_initial = initial_keys(initial_conn_id, c.side)
    let qconfig = &tls::QUICConfig { tls_config: tls_config }
    if c.side == CLIENT_SIDE {
        c.tls = tls::quic_client(qconfig)
    } else {
        c.tls = tls::quic_server(qconfig)
    }
    c.tls.set_transport_parameters(marshal_transport_parameters(params))
    {
        let err = c.tls.start(context::todo())
        if err != nil {
            return err
        }
    }
    return c.handle_tls_events(now)
}

function (mutable c: &Conn).handle_tls_events(now: time::Time) -> Error {
    loop {
        let e = c.tls.next_event()
        if c.test_hooks != nil {
            c.test_hooks.handle_tls_event(e)
        }
        when e.kind is {
            tls::QUIC_NO_EVENT => {
                return nil
            }
            tls::QUIC_SET_READ_SECRET => {
                {
                    let err = check_cipher_suite(e.suite)
                    if err != nil {
                        return err
                    }
                }
                when e.level is {
                    tls::QUIC_ENCRYPTION_LEVEL_HANDSHAKE => {
                        c.keys_handshake.r.init(e.suite, e.data)
                    }
                    tls::QUIC_ENCRYPTION_LEVEL_APPLICATION => {
                        c.keys_app_data.r.init(e.suite, e.data)
                    }
                }
            }
            tls::QUIC_SET_WRITE_SECRET => {
                {
                    let err = check_cipher_suite(e.suite)
                    if err != nil {
                        return err
                    }
                }
                when e.level is {
                    tls::QUIC_ENCRYPTION_LEVEL_HANDSHAKE => {
                        c.keys_handshake.w.init(e.suite, e.data)
                    }
                    tls::QUIC_ENCRYPTION_LEVEL_APPLICATION => {
                        c.keys_app_data.w.init(e.suite, e.data)
                    }
                }
            }
            tls::QUIC_WRITE_DATA => {
                let mutable space: NumberSpace = 0
                when e.level is {
                    tls::QUIC_ENCRYPTION_LEVEL_INITIAL => {
                        space = INITIAL_SPACE
                    }
                    tls::QUIC_ENCRYPTION_LEVEL_HANDSHAKE => {
                        space = HANDSHAKE_SPACE
                    }
                    tls::QUIC_ENCRYPTION_LEVEL_APPLICATION => {
                        space = APP_DATA_SPACE
                    }
                    _ => {
                        return fmt::errorf("quic: internal error: write handshake data at level %v", e.level)
                    }
                }
                c.crypto[space].write(e.data)
            }
            tls::QUIC_HANDSHAKE_DONE => {
                if c.side == SERVER_SIDE {
                    c.confirm_handshake(now)
                }
                c.handshake_done()
            }
            tls::QUIC_TRANSPORT_PARAMETERS => {
                let (params, err) = unmarshal_transport_params(e.data)
                if err != nil {
                    return err
                }
                {
                    let err = c.receive_transport_parameters(params)
                    if err != nil {
                        return err
                    }
                }
            }
        }
    }
}

// Conn.handle_crypto processes data received in a CRYPTO frame.
function (mutable c: &Conn).handle_crypto(now: time::Time, space: NumberSpace, off: int64, data: [byte]) -> Error {
    let mutable level: tls::QUICEncryptionLevel = 0
    when space is {
        INITIAL_SPACE => {
            level = tls::QUIC_ENCRYPTION_LEVEL_INITIAL
        }
        HANDSHAKE_SPACE => {
            level = tls::QUIC_ENCRYPTION_LEVEL_HANDSHAKE
        }
        APP_DATA_SPACE => {
            level = tls::QUIC_ENCRYPTION_LEVEL_APPLICATION
        }
        _ => {
            return errors::new("quic: internal error: received CRYPTO frame in unexpected number space")
        }
    }
    return c.crypto[space].handle_crypto(off, data, function(b: [byte]) -> Error {
        return c.tls.handle_data(level, b)
    })
}
