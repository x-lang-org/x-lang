// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/quic_test.go
module tls

import bytes
import context
import errors
import fmt
import net
import reflect
import strings
import sync
import testing

struct TestQUICConn {
    t: &testing::T,
    conn: &QUICConn,
    read_secret: {QUICEncryptionLevel: SuiteSecret},
    write_secret: {QUICEncryptionLevel: SuiteSecret},
    ticket_opts: QUICSessionTicketOptions,
    on_resume_session: (&SessionState) -> unit,
    got_params: [byte],
    got_error: Error,
    early_data_rejected: boolean,
    complete: boolean,
}

function new_test_quic_client(mutable t: &testing::T, config: &QUICConfig) -> &TestQUICConn {
    let mutable q = &TestQUICConn { t: t, conn: quic_client(config) }
    t.common.cleanup(function() {
        q.conn.close()
    })
    return q
}

function new_test_quic_server(mutable t: &testing::T, config: &QUICConfig) -> &TestQUICConn {
    let mutable q = &TestQUICConn { t: t, conn: quic_server(config) }
    t.common.cleanup(function() {
        q.conn.close()
    })
    return q
}

struct SuiteSecret {
    suite: uint16,
    secret: [byte],
}

function (mutable q: &TestQUICConn).set_read_secret(level: QUICEncryptionLevel, suite: uint16, secret: [byte]) {
    {
        let (_, ok) = q.write_secret[level]
        if not ok and level != QUIC_ENCRYPTION_LEVEL_EARLY {
            q.t.common.errorf("SetReadSecret for level %v called before SetWriteSecret", level)
        }
    }
    if level == QUIC_ENCRYPTION_LEVEL_APPLICATION and not q.complete {
        q.t.common.errorf("SetReadSecret for level %v called before HandshakeComplete", level)
    }
    {
        let (_, ok) = q.read_secret[level]
        if ok {
            q.t.common.errorf("SetReadSecret for level %v called twice", level)
        }
    }
    if q.read_secret == nil {
        q.read_secret = ({QUICEncryptionLevel: SuiteSecret})::new()
    }
    when level is {
        QUIC_ENCRYPTION_LEVEL_HANDSHAKE | QUIC_ENCRYPTION_LEVEL_EARLY | QUIC_ENCRYPTION_LEVEL_APPLICATION => {
            q.read_secret[level] = SuiteSecret { suite: suite, secret: secret }
        }
        _ => {
            q.t.common.errorf("SetReadSecret for unexpected level %v", level)
        }
    }
}

function (mutable q: &TestQUICConn).set_write_secret(level: QUICEncryptionLevel, suite: uint16, secret: [byte]) {
    {
        let (_, ok) = q.write_secret[level]
        if ok {
            q.t.common.errorf("SetWriteSecret for level %v called twice", level)
        }
    }
    if q.write_secret == nil {
        q.write_secret = ({QUICEncryptionLevel: SuiteSecret})::new()
    }
    when level is {
        QUIC_ENCRYPTION_LEVEL_HANDSHAKE | QUIC_ENCRYPTION_LEVEL_EARLY | QUIC_ENCRYPTION_LEVEL_APPLICATION => {
            q.write_secret[level] = SuiteSecret { suite: suite, secret: secret }
        }
        _ => {
            q.t.common.errorf("SetWriteSecret for unexpected level %v", level)
        }
    }
}

let err_transport_parameters_required = errors::new("transport parameters required")

function run_test_quic_connection(ctx: context::Context, cli: &TestQUICConn, mutable srv: &TestQUICConn, on_event: (QUICEvent, &TestQUICConn, &TestQUICConn) -> boolean) -> Error {
    let mutable a = cli
    let mutable b = srv
    for c in [a, b] {
        if not c.conn.conn.quic.started {
            {
                let err = c.conn.start(ctx)
                if err != nil {
                    return err
                }
            }
        }
    }
    let mutable idle_count = 0
    loop {
        let e = a.conn.next_event()
        if on_event != nil and on_event(e, a, b) {
            continue
        }
        if a.got_error != nil and e.kind != QUIC_NO_EVENT {
            return fmt::errorf("unexpected event %v after QUICErrorEvent", e.kind)
        }
        when e.kind is {
            QUIC_NO_EVENT => {
                idle_count += 1
                if idle_count == 2 {
                    if not a.complete or not b.complete {
                        return errors::new("handshake incomplete")
                    }
                    return nil
                }
                (a, b) = (b, a)
            }
            QUIC_SET_READ_SECRET => {
                a.set_read_secret(e.level, e.suite, e.data)
            }
            QUIC_SET_WRITE_SECRET => {
                a.set_write_secret(e.level, e.suite, e.data)
            }
            QUIC_WRITE_DATA => {
                {
                    let err = b.conn.handle_data(e.level, e.data)
                    if err != nil {
                        return err
                    }
                }
            }
            QUIC_TRANSPORT_PARAMETERS => {
                a.got_params = e.data
                if a.got_params == nil {
                    a.got_params = []
                }
            }
            QUIC_TRANSPORT_PARAMETERS_REQUIRED => {
                return err_transport_parameters_required
            }
            QUIC_HANDSHAKE_DONE => {
                a.complete = true
                if a == srv {
                    {
                        let err = srv.conn.send_session_ticket(srv.ticket_opts)
                        if err != nil {
                            return err
                        }
                    }
                }
            }
            QUIC_STORE_SESSION => {
                if a != cli {
                    return errors::new("unexpected QUICStoreSession event received by server")
                }
                a.conn.store_session(e.session_state)
            }
            QUIC_RESUME_SESSION => {
                if a.on_resume_session != nil {
                    a.on_resume_session(e.session_state)
                }
            }
            QUIC_REJECTED_EARLY_DATA => {
                a.early_data_rejected = true
            }
            QUIC_ERROR_EVENT => {
                if e.err == nil {
                    return errors::new("unexpected QUICErrorEvent with no Err")
                }
                a.got_error = e.err
            }
        }
        if e.kind != QUIC_NO_EVENT {
            idle_count = 0
        }
    }
}

export function test_quic_connection(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != nil {
            t.common.fatalf("error during connection handshake: %v", err)
        }
    }
    {
        let (_, ok) = cli.read_secret[QUIC_ENCRYPTION_LEVEL_HANDSHAKE]
        if not ok {
            t.common.errorf("client has no Handshake secret")
        }
    }
    {
        let (_, ok) = cli.read_secret[QUIC_ENCRYPTION_LEVEL_APPLICATION]
        if not ok {
            t.common.errorf("client has no Application secret")
        }
    }
    {
        let (_, ok) = srv.read_secret[QUIC_ENCRYPTION_LEVEL_HANDSHAKE]
        if not ok {
            t.common.errorf("server has no Handshake secret")
        }
    }
    {
        let (_, ok) = srv.read_secret[QUIC_ENCRYPTION_LEVEL_APPLICATION]
        if not ok {
            t.common.errorf("server has no Application secret")
        }
    }
    for level in [QUIC_ENCRYPTION_LEVEL_HANDSHAKE, QUIC_ENCRYPTION_LEVEL_APPLICATION] {
        {
            let (_, ok) = cli.read_secret[level]
            if not ok {
                t.common.errorf("client has no %v read secret", level)
            }
        }
        {
            let (_, ok) = srv.read_secret[level]
            if not ok {
                t.common.errorf("server has no %v read secret", level)
            }
        }
        if not reflect::deep_equal(cli.read_secret[level], srv.write_secret[level]) {
            t.common.errorf("client read secret does not match server write secret for level %v", level)
        }
        if not reflect::deep_equal(cli.write_secret[level], srv.read_secret[level]) {
            t.common.errorf("client write secret does not match server read secret for level %v", level)
        }
    }
}

export function test_quic_versions(mutable t: &testing::T) {
    for tc in [
        struct { name: string, client_min: uint16, client_max: uint16, server_min: uint16, server_max: uint16, want_err: boolean } { name: "defaults" },
        struct { name: string, client_min: uint16, client_max: uint16, server_min: uint16, server_max: uint16, want_err: boolean } { name: "MinVersion TLS 1.2", client_min: VERSION_TLS12, server_min: VERSION_TLS12 },
        struct { name: string, client_min: uint16, client_max: uint16, server_min: uint16, server_max: uint16, want_err: boolean } { name: "MinVersion TLS 1.3", client_min: VERSION_TLS13, server_min: VERSION_TLS13 },
        struct { name: string, client_min: uint16, client_max: uint16, server_min: uint16, server_max: uint16, want_err: boolean } { name: "client MaxVersion TLS 1.2", client_max: VERSION_TLS12, want_err: true },
        struct { name: string, client_min: uint16, client_max: uint16, server_min: uint16, server_max: uint16, want_err: boolean } { name: "server MaxVersion TLS 1.2", server_max: VERSION_TLS12, want_err: true }
    ] {
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable client = test_config_client.clone()
            client.min_version = tc.client_min
            client.max_version = tc.client_max
            let mutable server = test_config_server.clone()
            server.min_version = tc.server_min
            server.max_version = tc.server_max
            let mutable cli = new_test_quic_client(t, &QUICConfig { tls_config: client })
            cli.conn.set_transport_parameters(nil)
            let mutable srv = new_test_quic_server(t, &QUICConfig { tls_config: server })
            srv.conn.set_transport_parameters(nil)
            let err = run_test_quic_connection(context::background(), cli, srv, nil)
            if tc.want_err == (err == nil) {
                t.common.errorf("got err=%v, wantErr=%v", err, tc.want_err)
            }
        })
    }
}

export function test_quic_session_resumption(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    client_config.tls_config.client_session_cache = new_lru_client_session_cache(1)
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != nil {
            t.common.fatalf("error during first connection handshake: %v", err)
        }
    }
    if cli.conn.connection_state().did_resume {
        t.common.errorf("first connection unexpectedly used session resumption")
    }
    let mutable cli2 = new_test_quic_client(t, client_config)
    cli2.conn.set_transport_parameters(nil)
    let mutable srv2 = new_test_quic_server(t, server_config)
    srv2.conn.set_transport_parameters(nil)
    {
        let err = run_test_quic_connection(context::background(), cli2, srv2, nil)
        if err != nil {
            t.common.fatalf("error during second connection handshake: %v", err)
        }
    }
    if not cli2.conn.connection_state().did_resume {
        t.common.errorf("second connection did not use session resumption")
    }
    client_config.tls_config.session_tickets_disabled = true
    let mutable cli3 = new_test_quic_client(t, client_config)
    cli3.conn.set_transport_parameters(nil)
    let mutable srv3 = new_test_quic_server(t, server_config)
    srv3.conn.set_transport_parameters(nil)
    {
        let err = run_test_quic_connection(context::background(), cli3, srv3, nil)
        if err != nil {
            t.common.fatalf("error during third connection handshake: %v", err)
        }
    }
    if cli3.conn.connection_state().did_resume {
        t.common.errorf("third connection unexpectedly used session resumption")
    }
}

export function test_quic_fragmentary_data(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    client_config.tls_config.client_session_cache = new_lru_client_session_cache(1)
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    let on_event = function(e: QUICEvent, src: &TestQUICConn, mutable dst: &TestQUICConn) -> boolean {
        if e.kind == QUIC_WRITE_DATA {
            for i in 0..<e.data.length() {
                {
                    let err = dst.conn.handle_data(e.level, e.data[i..<i + 1])
                    if err != nil {
                        t.common.errorf("HandleData: %v", err)
                        break
                    }
                }
            }
            return true
        }
        return false
    }
    {
        let err = run_test_quic_connection(context::background(), cli, srv, on_event)
        if err != nil {
            t.common.fatalf("error during first connection handshake: %v", err)
        }
    }
}

export function test_quic_post_handshake_client_authentication(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != nil {
            t.common.fatalf("error during connection handshake: %v", err)
        }
    }
    let mutable cert_req = &CertificateRequestMsgTLS13 {}
    cert_req.ocsp_stapling = true
    cert_req.scts = true
    cert_req.supported_signature_algorithms = supported_signature_algorithms(VERSION_TLS13, VERSION_TLS13)
    let (cert_req_bytes, err) = cert_req.marshal()
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = cli.conn.handle_data(QUIC_ENCRYPTION_LEVEL_APPLICATION, [TYPE_CERTIFICATE_REQUEST as byte, 0 as byte, 0 as byte, cert_req_bytes.length() as byte].extend(cert_req_bytes))
        if err == nil {
            t.common.fatalf("post-handshake authentication request: got no error, want one")
        }
    }
}

export function test_quic_post_handshake_key_update(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != nil {
            t.common.fatalf("error during connection handshake: %v", err)
        }
    }
    let mutable key_update = &KeyUpdateMsg {}
    let (key_update_bytes, mutable err) = key_update.marshal()
    if err != nil {
        t.common.fatal(err)
    }
    let expected_err = "unexpected key update message"
    {
        err = cli.conn.handle_data(QUIC_ENCRYPTION_LEVEL_APPLICATION, key_update_bytes)
        if err == nil {
            t.common.fatalf("key update request: expected error from post-handshake key update, got nil")
        } else if not strings::contains(err.error(), expected_err) {
            t.common.fatalf("key update request: got error %v, expected substring %q", err, expected_err)
        }
    }
}

export function test_quic_post_handshake_message_too_large(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != nil {
            t.common.fatalf("error during connection handshake: %v", err)
        }
    }
    let size = MAX_HANDSHAKE + 1
    {
        let err = cli.conn.handle_data(QUIC_ENCRYPTION_LEVEL_APPLICATION, [TYPE_NEW_SESSION_TICKET as byte, (size >> 16) as byte, (size >> 8) as byte, size as byte])
        if err == nil {
            t.common.fatalf("%v-byte post-handshake message: got no error, want one", size)
        }
    }
}

export function test_quic_handshake_error(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    client_config.tls_config.insecure_skip_verify = false
    client_config.tls_config.server_name = "name"
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    let err = run_test_quic_connection(context::background(), cli, srv, nil)
    if not errors::is(err, ALERT_BAD_CERTIFICATE as AlertError) {
        t.common.errorf("connection handshake terminated with error %q, want alertBadCertificate", err)
    }
    {
        let (_, ok) = errors::as_type<&CertificateVerificationError>(err)
        if not ok {
            t.common.errorf("connection handshake terminated with error %q, want CertificateVerificationError", err)
        }
    }
    let ev = cli.conn.next_event()
    if ev.kind != QUIC_ERROR_EVENT {
        t.common.errorf("client.NextEvent: no QUICErrorEvent, want one")
    }
    if ev.err != err {
        t.common.errorf("client.NextEvent: want same error returned by Start, got %v", ev.err)
    }
}

// Test that we can report an error produced by the GetEncryptedClientHelloKeys function.
export function test_quicech_key_error(mutable t: &testing::T) {
    let get_ech_keys_error = errors::new("error returned by GetEncryptedClientHelloKeys")
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    client_config.tls_config.next_protos = ["h3"]
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    server_config.tls_config.next_protos = ["h3"]
    server_config.tls_config.get_encrypted_client_hello_keys = function(_: &ClientHelloInfo) -> ([EncryptedClientHelloKey], Error) {
        return (nil, get_ech_keys_error)
    }
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != err_transport_parameters_required {
            t.common.fatalf("handshake with no client parameters: %v; want errTransportParametersRequired", err)
        }
    }
    srv.conn.set_transport_parameters(nil)
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err == nil {
            t.common.fatalf("handshake with GetEncryptedClientHelloKeys errors: nil, want error")
        }
    }
    if srv.got_error == nil {
        t.common.fatalf("after GetEncryptedClientHelloKeys error, server did not see QUICErrorEvent")
    }
    {
        let (_, ok) = errors::as_type<AlertError>(srv.got_error)
        if not ok {
            t.common.errorf("connection handshake terminated with error %T, want AlertError", srv.got_error)
        }
    }
    if not errors::is(srv.got_error, get_ech_keys_error) {
        t.common.errorf("connection handshake terminated with error %v, want error returned by GetEncryptedClientHelloKeys", srv.got_error)
    }
}

// Test that QUICConn.ConnectionState can be used during the handshake,
// and that it reports the application protocol as soon as it has been
// negotiated.
export function test_quic_connection_state(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    client_config.tls_config.next_protos = ["h3"]
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    server_config.tls_config.next_protos = ["h3"]
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    let on_event = function(e: QUICEvent, src: &TestQUICConn, dst: &TestQUICConn) -> boolean {
        let cli_cs = cli.conn.connection_state()
        {
            let (_, ok) = cli.read_secret[QUIC_ENCRYPTION_LEVEL_APPLICATION]
            if ok {
                {
                    let want = cli_cs.negotiated_protocol
                    let got = "h3"
                    if want != got {
                        t.common.errorf("cli.ConnectionState().NegotiatedProtocol = %q, want %q", want, got)
                    }
                }
            }
        }
        let srv_cs = srv.conn.connection_state()
        {
            let (_, ok) = srv.read_secret[QUIC_ENCRYPTION_LEVEL_HANDSHAKE]
            if ok {
                {
                    let want = srv_cs.negotiated_protocol
                    let got = "h3"
                    if want != got {
                        t.common.errorf("srv.ConnectionState().NegotiatedProtocol = %q, want %q", want, got)
                    }
                }
            }
        }
        return false
    }
    {
        let err = run_test_quic_connection(context::background(), cli, srv, on_event)
        if err != nil {
            t.common.fatalf("error during connection handshake: %v", err)
        }
    }
}

export function test_quic_start_context_propagation(mutable t: &testing::T) {
    const KEY = "key"
    const VALUE = "value"
    let ctx = context::with_value(context::background(), KEY, VALUE)
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    let mutable calls = 0
    server_config.tls_config.get_config_for_client = function(mutable info: &ClientHelloInfo) -> (&Config, Error) {
        calls += 1
        let (got, _) = try_as<string>(info.context().value(KEY))
        if got != VALUE {
            t.common.errorf("GetConfigForClient context key %q has value %q, want %q", KEY, got, VALUE)
        }
        return (nil, nil)
    }
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    {
        let err = run_test_quic_connection(ctx, cli, srv, nil)
        if err != nil {
            t.common.fatalf("error during connection handshake: %v", err)
        }
    }
    if calls != 1 {
        t.common.errorf("GetConfigForClient called %v times, want 1", calls)
    }
}

export function test_quic_client_hello_info_conn(mutable t: &testing::T) {
    let (client_hello_info_conn, peer_conn) = net::pipe()
    t.common.cleanup(function() {
        client_hello_info_conn.close()
        peer_conn.close()
    })
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone(), client_hello_info_conn: client_hello_info_conn }
    server_config.tls_config.min_version = VERSION_TLS13
    let mutable called: boolean = false
    server_config.tls_config.get_config_for_client = function(info: &ClientHelloInfo) -> (&Config, Error) {
        called = true
        if info.conn != client_hello_info_conn {
            t.common.errorf("ClientHelloInfo.Conn = %v, want %v", info.conn, client_hello_info_conn)
        }
        return (nil, nil)
    }
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != nil {
            t.common.fatalf("error during connection handshake: %v", err)
        }
    }
    if not called {
        t.common.fatal("GetConfigForClient was not called")
    }
}

export function test_quic_context_cancelation(t: &testing::T) {
    let (ctx, cancel) = context::with_cancel(context::background())
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    let mutable wg = sync::WaitGroup {}
    wg.go(function() {
        _ = run_test_quic_connection(ctx, cli, srv, nil)
    })
    wg.go(cancel)
    wg.wait()
}

export function test_quic_delayed_transport_parameters(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    client_config.tls_config.client_session_cache = new_lru_client_session_cache(1)
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    let cli_params = "client params"
    let srv_params = "server params"
    let mutable cli = new_test_quic_client(t, client_config)
    let mutable srv = new_test_quic_server(t, server_config)
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != err_transport_parameters_required {
            t.common.fatalf("handshake with no client parameters: %v; want errTransportParametersRequired", err)
        }
    }
    cli.conn.set_transport_parameters(cli_params as [byte])
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != err_transport_parameters_required {
            t.common.fatalf("handshake with no server parameters: %v; want errTransportParametersRequired", err)
        }
    }
    srv.conn.set_transport_parameters(srv_params as [byte])
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != nil {
            t.common.fatalf("error during connection handshake: %v", err)
        }
    }
    {
        let got = cli.got_params as string
        let want = srv_params
        if got != want {
            t.common.errorf("client got transport params: %q, want %q", got, want)
        }
    }
    {
        let got = srv.got_params as string
        let want = cli_params
        if got != want {
            t.common.errorf("server got transport params: %q, want %q", got, want)
        }
    }
}

export function test_quic_empty_transport_parameters(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != nil {
            t.common.fatalf("error during connection handshake: %v", err)
        }
    }
    if cli.got_params == nil {
        t.common.errorf("client did not get transport params")
    }
    if srv.got_params == nil {
        t.common.errorf("server did not get transport params")
    }
    if cli.got_params.length() != 0 {
        t.common.errorf("client got transport params: %v, want empty", cli.got_params)
    }
    if srv.got_params.length() != 0 {
        t.common.errorf("server got transport params: %v, want empty", srv.got_params)
    }
}

export function test_quic_canceled_waiting_for_data(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    cli.conn.start(context::background())
    while cli.conn.next_event().kind != QUIC_NO_EVENT {
    }
    let err = cli.conn.close()
    if not errors::is(err, ALERT_CLOSE_NOTIFY) {
        t.common.errorf("conn.Close() = %v, want alertCloseNotify", err)
    }
}

export function test_quic_canceled_waiting_for_transport_params(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.start(context::background())
    while cli.conn.next_event().kind != QUIC_TRANSPORT_PARAMETERS_REQUIRED {
    }
    let err = cli.conn.close()
    if not errors::is(err, ALERT_CLOSE_NOTIFY) {
        t.common.errorf("conn.Close() = %v, want alertCloseNotify", err)
    }
}

export function test_quic_early_data(mutable t: &testing::T) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.tls_config.min_version = VERSION_TLS13
    client_config.tls_config.client_session_cache = new_lru_client_session_cache(1)
    client_config.tls_config.next_protos = ["h3"]
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.tls_config.min_version = VERSION_TLS13
    server_config.tls_config.next_protos = ["h3"]
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    srv.ticket_opts.early_data = true
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != nil {
            t.common.fatalf("error during first connection handshake: %v", err)
        }
    }
    if cli.conn.connection_state().did_resume {
        t.common.errorf("first connection unexpectedly used session resumption")
    }
    let mutable cli2 = new_test_quic_client(t, client_config)
    cli2.conn.set_transport_parameters(nil)
    let mutable srv2 = new_test_quic_server(t, server_config)
    srv2.conn.set_transport_parameters(nil)
    let on_event = function(e: QUICEvent, src: &TestQUICConn, dst: &TestQUICConn) -> boolean {
        when e.kind is {
            QUIC_STORE_SESSION | QUIC_RESUME_SESSION => {
                t.common.errorf("with EnableSessionEvents=false, got unexpected event %v", e.kind)
            }
        }
        return false
    }
    {
        let err = run_test_quic_connection(context::background(), cli2, srv2, on_event)
        if err != nil {
            t.common.fatalf("error during second connection handshake: %v", err)
        }
    }
    if not cli2.conn.connection_state().did_resume {
        t.common.errorf("second connection did not use session resumption")
    }
    let cli_secret = cli2.write_secret[QUIC_ENCRYPTION_LEVEL_EARLY]
    if cli_secret.secret == nil {
        t.common.errorf("client did not receive early data write secret")
    }
    let srv_secret = srv2.read_secret[QUIC_ENCRYPTION_LEVEL_EARLY]
    if srv_secret.secret == nil {
        t.common.errorf("server did not receive early data read secret")
    }
    if cli_secret.suite != srv_secret.suite or not bytes::equal(cli_secret.secret, srv_secret.secret) {
        t.common.errorf("client early data secret does not match server")
    }
}

export function test_quic_early_data_declined(mutable t: &testing::T) {
    t.run("server", function(t: &testing::T) {
        test_quic_early_data_declined_inner(t, true)
    })
    t.run("client", function(t: &testing::T) {
        test_quic_early_data_declined_inner(t, false)
    })
}

function test_quic_early_data_declined_inner(mutable t: &testing::T, server: boolean) {
    let mutable client_config = &QUICConfig { tls_config: test_config_client.clone() }
    client_config.enable_session_events = true
    client_config.tls_config.min_version = VERSION_TLS13
    client_config.tls_config.client_session_cache = new_lru_client_session_cache(1)
    client_config.tls_config.next_protos = ["h3"]
    let mutable server_config = &QUICConfig { tls_config: test_config_server.clone() }
    server_config.enable_session_events = true
    server_config.tls_config.min_version = VERSION_TLS13
    server_config.tls_config.next_protos = ["h3"]
    let mutable cli = new_test_quic_client(t, client_config)
    cli.conn.set_transport_parameters(nil)
    let mutable srv = new_test_quic_server(t, server_config)
    srv.conn.set_transport_parameters(nil)
    srv.ticket_opts.early_data = true
    {
        let err = run_test_quic_connection(context::background(), cli, srv, nil)
        if err != nil {
            t.common.fatalf("error during first connection handshake: %v", err)
        }
    }
    if cli.conn.connection_state().did_resume {
        t.common.errorf("first connection unexpectedly used session resumption")
    }
    let mutable cli2 = new_test_quic_client(t, client_config)
    cli2.conn.set_transport_parameters(nil)
    let mutable srv2 = new_test_quic_server(t, server_config)
    srv2.conn.set_transport_parameters(nil)
    let decline_early_data = function(mutable state: &SessionState) {
        state.early_data = false
    }
    if server {
        srv2.on_resume_session = decline_early_data
    } else {
        cli2.on_resume_session = decline_early_data
    }
    {
        let err = run_test_quic_connection(context::background(), cli2, srv2, nil)
        if err != nil {
            t.common.fatalf("error during second connection handshake: %v", err)
        }
    }
    if not cli2.conn.connection_state().did_resume {
        t.common.errorf("second connection did not use session resumption")
    }
    let (_, cli_early_data) = cli2.write_secret[QUIC_ENCRYPTION_LEVEL_EARLY]
    if server {
        if not cli_early_data {
            t.common.errorf("client did not receive early data write secret")
        }
        if not cli2.early_data_rejected {
            t.common.errorf("client did not receive QUICEarlyDataRejected")
        }
    }
    {
        let (_, srv_early_data) = srv2.read_secret[QUIC_ENCRYPTION_LEVEL_EARLY]
        if srv_early_data {
            t.common.errorf("server received early data read secret")
        }
    }
}
