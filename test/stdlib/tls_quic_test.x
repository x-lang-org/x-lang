import bytes
import tls
import tls_quic
import tls_session
import testing
import x509

record QuicCapture {
    required_count: integer,
    write_initial: Bytes,
    write_handshake: Bytes,
    write_application: Bytes,
    set_read_hs_secret: Bytes,
    set_write_hs_secret: Bytes,
    set_read_app_secret: Bytes,
    set_write_app_secret: Bytes,
    suite: integer,
    peer_params: Bytes,
    handshake_done: integer,
    store_session: Option<TlsSessionState>,
    error_count: integer,
    error_message: string,
    total: integer,
}

function quic_capture_new() -> QuicCapture {
    return QuicCapture(
        required_count: 0,
        write_initial: bytes.new(),
        write_handshake: bytes.new(),
        write_application: bytes.new(),
        set_read_hs_secret: bytes.new(),
        set_write_hs_secret: bytes.new(),
        set_read_app_secret: bytes.new(),
        set_write_app_secret: bytes.new(),
        suite: 0,
        peer_params: bytes.new(),
        handshake_done: 0,
        store_session: Option.none,
        error_count: 0,
        error_message: "",
        total: 0)
}

function quic_capture_absorb(mutable cap: QuicCapture, event: TlsQUICEvent) {
    cap.total += 1
    if event.kind == tls.QUIC_TRANSPORT_PARAMETERS_REQUIRED then {
        cap.required_count += 1
    } else if event.kind == tls.QUIC_WRITE_DATA then {
        if event.level == tls.QUIC_ENCRYPTION_LEVEL_INITIAL then {
            bytes.append_bytes(cap.write_initial, event.data)
        } else if event.level == tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE then {
            bytes.append_bytes(cap.write_handshake, event.data)
        } else if event.level == tls.QUIC_ENCRYPTION_LEVEL_APPLICATION then {
            bytes.append_bytes(cap.write_application, event.data)
        }
    } else if event.kind == tls.QUIC_SET_READ_SECRET then {
        cap.suite = event.suite
        if event.level == tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE then {
            cap.set_read_hs_secret = event.data
        } else if event.level == tls.QUIC_ENCRYPTION_LEVEL_APPLICATION then {
            cap.set_read_app_secret = event.data
        }
    } else if event.kind == tls.QUIC_SET_WRITE_SECRET then {
        cap.suite = event.suite
        if event.level == tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE then {
            cap.set_write_hs_secret = event.data
        } else if event.level == tls.QUIC_ENCRYPTION_LEVEL_APPLICATION then {
            cap.set_write_app_secret = event.data
        }
    } else if event.kind == tls.QUIC_TRANSPORT_PARAMETERS then {
        cap.peer_params = event.data
    } else if event.kind == tls.QUIC_HANDSHAKE_DONE then {
        cap.handshake_done += 1
    } else if event.kind == tls.QUIC_STORE_SESSION then {
        when event.session_state is {
            Option.some(value: s) => { cap.store_session = Option.some(value: s) }
            Option.none => { }
        }
    } else if event.kind == tls.QUIC_ERROR_EVENT then {
        cap.error_count += 1
        when event.err is {
            Option.some(value: e) => { cap.error_message = e.message }
            Option.none => { }
        }
    }
}

function quic_capture_drain(mutable q: TlsQUICConn, mutable cap: QuicCapture) {
    let mutable keep = true
    let mutable guard = 0
    while keep and guard < 128 {
        let event = tls_quic.quic_conn_next_event(q)
        if event.kind == tls.QUIC_NO_EVENT then {
            keep = false
        } else {
            quic_capture_absorb(cap, event)
        }
        guard += 1
    }
    testing.is_true(guard < 128, "event drain terminated")
}

function quic_wrap_callback(cs: TlsConnectionState, ss: TlsSessionState) -> Result<Bytes, Error> {
    return Result.ok(value: bytes.from_string("custom-wrapped-ticket"))
}

function quic_wrap_fail(cs: TlsConnectionState, ss: TlsSessionState) -> Result<Bytes, Error> {
    return Result.error(problem: tls.error("wrap failed"))
}

function option_has_value<T>(value: Option<T>) -> boolean {
    when value is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
    return false
}

function main() {
    let cert_pem = "-----BEGIN CERTIFICATE-----\nMIIBfzCCASagAwIBAgIBBzAKBggqhkjOPQQDAjApMRIwEAYDVQQDDAlsb2NhbGhv\nc3QxEzARBgNVBAoMClggVExTIFRlc3QwHhcNMjYwMTAxMDAwMDAwWhcNMzUxMjMw\nMDAwMDAwWjApMRIwEAYDVQQDDAlsb2NhbGhvc3QxEzARBgNVBAoMClggVExTIFRl\nc3QwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAAQ9nvT+7D7zCrjYg2rrzL50h+2l\nYsDI3NKyHb0A+iA1zb48CFJq4C0awGUmF7YBVF+2iD0a8OpHabXxNfjcc7yDoz8w\nPTAaBgNVHREEEzARgglsb2NhbGhvc3SHBH8AAAEwDwYDVR0TAQH/BAUwAwEB/zAO\nBgNVHQ8BAf8EBAMCAoQwCgYIKoZIzj0EAwIDRwAwRAIgRa6nDHk2I40KQ0VTWA0A\nWkwaM6AYkUuKGqU5weuJxTECIFW5XEBIJeAp22qXI4pEBL2br5Z0udJa75gXXmYM\nDzJS\n-----END CERTIFICATE-----\n"
    let key_pem = "-----BEGIN PRIVATE KEY-----\nMIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgoOgZZmCGc/XfU+ji\nvrr+99zPamhJFK9belfbcustteehRANCAAQ9nvT+7D7zCrjYg2rrzL50h+2lYsDI\n3NKyHb0A+iA1zb48CFJq4C0awGUmF7YBVF+2iD0a8OpHabXxNfjcc7yD\n-----END PRIVATE KEY-----\n"
    let mutable certs: [TlsCertificate] = []
    when tls.load_x509_key_pair(cert_pem, key_pem) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: cert) => { certs.push(cert) }
    }
    let mutable protos: [string] = []
    protos.push("h3")
    let mutable server_cfg = tls.server_config(certs)
    tls.config_set_next_protos(server_cfg, protos)
    let mutable ticket_keys: [Bytes] = []
    ticket_keys.push(bytes.from_string("0123456789abcdef0123456789abcdef"))
    when tls.config_set_session_ticket_keys(server_cfg, ticket_keys) is {
        Result.error(problem: e) => { testing.fail("set ticket keys failed: " + e.message) }
        Result.ok(value: _) => { }
    }
    let mutable client_cfg = tls.insecure_config("localhost")
    tls.config_set_next_protos(client_cfg, protos)
    let cache = tls_session.new_lru_client_session_cache(4)
    client_cfg.client_session_cache = Option.some(value: cache)

    let server_qc = TlsQUICConfig(tls_config: server_cfg, enable_session_events: false, client_hello_info_conn: Option.none)
    let client_qc = TlsQUICConfig(tls_config: client_cfg, enable_session_events: true, client_hello_info_conn: Option.none)
    let mutable client = tls_quic.quic_client(client_qc)
    let mutable server = tls_quic.quic_server(server_qc)

    // Client Start waits for transport parameters.
    when tls_quic.quic_conn_start(client) is {
        Result.error(problem: e) => { testing.fail("client start failed: " + e.message) }
        Result.ok(value: _) => { }
    }
    let mutable cap = quic_capture_new()
    quic_capture_drain(client, cap)
    testing.equal(cap.required_count, 1, "client transport parameters required once")
    testing.equal(bytes.length(cap.write_initial), 0, "client waits for transport parameters")

    tls_quic.quic_conn_set_transport_parameters(client, bytes.from_string("client-quic-params"))
    cap = quic_capture_new()
    quic_capture_drain(client, cap)
    let client_hello_bytes = bytes.copy(cap.write_initial)
    testing.is_true(bytes.length(client_hello_bytes) > 0, "client emits ClientHello")
    testing.equal(cap.required_count, 0, "no required event after setting params")

    // Server Start accepts ClientHello and needs transport parameters before EE.
    when tls_quic.quic_conn_start(server) is {
        Result.error(problem: e) => { testing.fail("server start failed: " + e.message) }
        Result.ok(value: _) => { }
    }
    cap = quic_capture_new()
    quic_capture_drain(server, cap)
    testing.equal(cap.total, 0, "server start has no events")

    when tls_quic.quic_conn_handle_data(server, tls.QUIC_ENCRYPTION_LEVEL_INITIAL, client_hello_bytes) is {
        Result.error(problem: e) => { testing.fail("server handle client hello failed: " + e.message) }
        Result.ok(value: _) => { }
    }
    let mutable cap_s1 = quic_capture_new()
    quic_capture_drain(server, cap_s1)
    let server_hello_bytes = bytes.copy(cap_s1.write_initial)
    testing.is_true(bytes.length(server_hello_bytes) > 0, "server emits ServerHello")
    testing.is_true(bytes.equal(cap_s1.peer_params, bytes.from_string("client-quic-params")), "server receives client transport params")
    testing.equal(cap_s1.required_count, 1, "server requests transport parameters")
    testing.is_true(bytes.length(cap_s1.set_write_hs_secret) > 0, "server handshake write secret")
    testing.is_true(bytes.length(cap_s1.set_read_hs_secret) > 0, "server handshake read secret")
    testing.equal(bytes.length(cap_s1.write_handshake), 0, "server flight waits for transport parameters")

    tls_quic.quic_conn_set_transport_parameters(server, bytes.from_string("server-quic-params"))
    let mutable cap_s2 = quic_capture_new()
    quic_capture_drain(server, cap_s2)
    testing.is_true(bytes.length(cap_s2.write_handshake) > 0, "server sends encrypted flight")
    testing.is_true(bytes.length(cap_s2.set_write_app_secret) > 0, "server application write secret")
    testing.equal(bytes.length(cap_s2.set_read_app_secret), 0, "server app read secret waits for client Finished")

    // Client processes ServerHello.
    when tls_quic.quic_conn_handle_data(client, tls.QUIC_ENCRYPTION_LEVEL_INITIAL, server_hello_bytes) is {
        Result.error(problem: e) => { testing.fail("client handle server hello failed: " + e.message) }
        Result.ok(value: _) => { }
    }
    let mutable cap_c2 = quic_capture_new()
    quic_capture_drain(client, cap_c2)
    testing.is_true(bytes.length(cap_c2.set_write_hs_secret) > 0, "client handshake write secret")
    testing.is_true(bytes.length(cap_c2.set_read_hs_secret) > 0, "client handshake read secret")
    testing.is_true(bytes.equal(cap_c2.set_write_hs_secret, cap_s1.set_read_hs_secret), "client handshake write matches server read")
    testing.is_true(bytes.equal(cap_c2.set_read_hs_secret, cap_s1.set_write_hs_secret), "client handshake read matches server write")
    testing.equal(cap_c2.suite, cap_s1.suite, "handshake suite matches")

    // Client processes server encrypted flight.
    when tls_quic.quic_conn_handle_data(client, tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE, cap_s2.write_handshake) is {
        Result.error(problem: e) => { testing.fail("client handle server flight failed: " + e.message) }
        Result.ok(value: _) => { }
    }
    let mutable cap_c3 = quic_capture_new()
    quic_capture_drain(client, cap_c3)
    testing.is_true(bytes.equal(cap_c3.peer_params, bytes.from_string("server-quic-params")), "client receives server transport params")
    testing.is_true(bytes.length(cap_c3.write_handshake) > 0, "client emits Finished")
    testing.is_true(bytes.length(cap_c3.set_write_app_secret) > 0, "client application write secret")
    testing.is_true(bytes.length(cap_c3.set_read_app_secret) > 0, "client application read secret")
    testing.equal(cap_c3.handshake_done, 1, "client handshake done event")
    testing.is_true(bytes.equal(cap_s2.set_write_app_secret, cap_c3.set_read_app_secret), "server app write secret matches client app read secret")
    testing.is_false(bytes.equal(cap_s2.set_write_app_secret, cap_c3.set_write_app_secret), "client and server app write secrets differ")

    // Server processes client Finished.
    when tls_quic.quic_conn_handle_data(server, tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE, cap_c3.write_handshake) is {
        Result.error(problem: e) => { testing.fail("server handle client finished failed: " + e.message) }
        Result.ok(value: _) => { }
    }
    let mutable cap_s3 = quic_capture_new()
    quic_capture_drain(server, cap_s3)
    testing.equal(cap_s3.handshake_done, 1, "server handshake done event")
    testing.is_true(bytes.length(cap_s3.set_read_app_secret) > 0, "server reads application secret")
    testing.is_true(bytes.equal(cap_s3.set_read_app_secret, cap_c3.set_write_app_secret), "server read secret matches client write secret")
    testing.is_true(bytes.equal(cap_s2.set_write_app_secret, cap_c3.set_read_app_secret), "server write secret matches client read secret")

    let cstate = tls_quic.quic_conn_connection_state(client)
    let sstate = tls_quic.quic_conn_connection_state(server)
    testing.is_true(cstate.handshake_complete, "client state complete")
    testing.is_true(sstate.handshake_complete, "server state complete")
    testing.equal(cstate.version, tls.VERSION_TLS13, "client tls 1.3")
    testing.equal(sstate.version, tls.VERSION_TLS13, "server tls 1.3")
    testing.equal(cstate.cipher_suite, sstate.cipher_suite, "states same suite")
    testing.equal(cstate.negotiated_protocol, "h3", "client alpn h3")
    testing.equal(sstate.negotiated_protocol, "h3", "server alpn h3")
    testing.equal(cstate.peer_certificates.length(), 1, "client peer certificate")
    testing.equal(sstate.peer_certificates.length(), 0, "server no client certificate")
    testing.is_false(cstate.verified_chains, "insecure client did not verify chain")
    testing.is_true(option_has_value(sstate.local_certificate), "server local certificate present")
    testing.is_false(option_has_value(cstate.local_certificate), "client local certificate absent")
    testing.is_false(cstate.ech_accepted, "client ECH not accepted")
    testing.is_false(cstate.hello_retry_request, "client no HRR")
    testing.equal(bytes.length(cstate.ocsp_response), 0, "client empty OCSP")
    testing.equal(cstate.signed_certificate_timestamps.length(), 0, "client no SCTs")

    let export_client = tls.connection_state_export_keying_material(cstate, "EXPORTER-test", bytes.from_string("ctx"), 32)
    let export_server = tls.connection_state_export_keying_material(sstate, "EXPORTER-test", bytes.from_string("ctx"), 32)
    let mutable client_export = bytes.new()
    let mutable server_export = bytes.new()
    when export_client is {
        Result.error(problem: e) => { testing.fail("client export failed: " + e.message) }
        Result.ok(value: data) => { client_export = data }
    }
    when export_server is {
        Result.error(problem: e) => { testing.fail("server export failed: " + e.message) }
        Result.ok(value: data) => { server_export = data }
    }
    testing.equal(bytes.length(client_export), 32, "export length")
    testing.is_true(bytes.equal(client_export, server_export), "client and server exporter match")
    let export_other = tls.connection_state_export_keying_material(cstate, "OTHER-label", bytes.from_string("ctx"), 32)
    when export_other is {
        Result.ok(value: other) => {
            testing.is_false(bytes.equal(other, client_export), "different exporter label differs")
        }
        Result.error(problem: e) => { testing.fail("other export failed: " + e.message) }
    }

    // Session ticket emitted by server and delivered to client.
    let mutable extra: [[Bytes]] = []
    extra.push(bytes.from_string("extra-ticket-data"))
    let opts = TlsQUICSessionTicketOptions(early_data: true, extra: extra)
    when tls_quic.quic_conn_send_session_ticket(server, opts) is {
        Result.error(problem: e) => { testing.fail("send session ticket failed: " + e.message) }
        Result.ok(value: _) => { }
    }
    let mutable cap_s4 = quic_capture_new()
    quic_capture_drain(server, cap_s4)
    testing.is_true(bytes.length(cap_s4.write_application) > 0, "server sends NewSessionTicket")
    when tls_quic.quic_conn_handle_data(client, tls.QUIC_ENCRYPTION_LEVEL_APPLICATION, cap_s4.write_application) is {
        Result.error(problem: e) => { testing.fail("client handle ticket failed: " + e.message) }
        Result.ok(value: _) => { }
    }
    let mutable cap_c4 = quic_capture_new()
    quic_capture_drain(client, cap_c4)
    let mutable stored: Option<TlsSessionState> = Option.none
    let mutable session_state = TlsSessionState(version: 0, is_client: false, cipher_suite: 0, created_at: 0, secret: bytes.new(), extra: [], ext_master_secret: false, early_data: false, peer_certificates_der: [], ocsp_response: bytes.new(), signed_certificate_timestamps: [], verified_chains_der: [], alpn_protocol: "", use_by: 0, age_add: 0, ticket: bytes.new(), curve_id: 0)
    when cap_c4.store_session is {
        Option.some(value: s) => {
            stored = Option.some(value: s)
            session_state = s
        }
        Option.none => { testing.fail("client did not emit store session event") }
    }
    testing.is_true(option_has_value(stored), "store session event present")
    testing.is_true(session_state.is_client, "client session state")
    testing.is_true(session_state.early_data, "session early data")
    testing.equal(session_state.version, tls.VERSION_TLS13, "session version")
    testing.equal(session_state.cipher_suite, cstate.cipher_suite, "session cipher suite")
    testing.equal(bytes.length(session_state.secret), 32, "session secret length")
    testing.equal(session_state.peer_certificates_der.length(), 1, "session peer certificate")
    testing.equal(session_state.alpn_protocol, "h3", "session alpn")
    testing.is_true(bytes.length(session_state.ticket) > 0, "session ticket label")

    when tls_quic.quic_conn_store_session(client, session_state) is {
        Result.error(problem: e) => { testing.fail("store session failed: " + e.message) }
        Result.ok(value: _) => { }
    }
    when client.config.client_session_cache is {
        Option.some(value: c) => {
            let mutable cache2 = c
            when tls_session.client_session_cache_get(cache2, "localhost") is {
                Option.some(value: cs) => {
                    testing.equal(cs.state.cipher_suite, cstate.cipher_suite, "cached session suite")
                    testing.is_true(bytes.equal(cs.state.ticket, session_state.ticket), "cached session ticket")
                }
                Option.none => { testing.fail("session not found in cache") }
            }
        }
        Option.none => { testing.fail("client session cache missing") }
    }

    // Second ticket attempt on same server connection is rejected.
    when tls_quic.quic_conn_send_session_ticket(server, opts) is {
        Result.ok(value: _) => { testing.fail("second SendSessionTicket accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "second ticket error") }
    }
    // Client cannot send tickets.
    when tls_quic.quic_conn_send_session_ticket(client, opts) is {
        Result.ok(value: _) => { testing.fail("client SendSessionTicket accepted") }
        Result.error(problem: e) => { }
    }

    // Wrong-level data produces a fatal error event.
    let error_client_cfg = tls.insecure_config("localhost")
    let error_qc = TlsQUICConfig(tls_config: error_client_cfg, enable_session_events: false, client_hello_info_conn: Option.none)
    let mutable error_client = tls_quic.quic_client(error_qc)
    when tls_quic.quic_conn_start(error_client) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("error client start failed") }
    }
    tls_quic.quic_conn_set_transport_parameters(error_client, bytes.from_string("p"))
    when tls_quic.quic_conn_handle_data(error_client, tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE, bytes.from_string("bad")) is {
        Result.ok(value: _) => { testing.fail("wrong level data accepted") }
        Result.error(problem: e) => { }
    }
    let error_event = tls_quic.quic_conn_next_event(error_client)
    testing.equal(error_event.kind, tls.QUIC_ERROR_EVENT, "wrong level yields error event")
    testing.is_true(option_has_value(error_event.err), "error event has error")
    let no_event = tls_quic.quic_conn_next_event(error_client)
    testing.equal(no_event.kind, tls.QUIC_NO_EVENT, "error event returned once")
    when tls_quic.quic_conn_close(error_client) is {
        Result.error(problem: _) => { }
        Result.ok(value: _) => { testing.fail("close after error should return error") }
    }

    when tls_quic.quic_conn_close(client) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("client close failed: " + e.message) }
    }

    // WrapSession callback and client auto-storage into the LRU cache.
    let mutable wrap_cfg = tls.server_config(certs)
    wrap_cfg.wrap_session = Option.some(value: quic_wrap_callback)
    let wrap_qc = TlsQUICConfig(tls_config: wrap_cfg, enable_session_events: false, client_hello_info_conn: Option.none)
    let mutable wrap_server = tls_quic.quic_server(wrap_qc)
    wrap_server.started = true
    wrap_server.handshake_complete = true
    wrap_server.cipher_suite = 4865
    wrap_server.negotiated_protocol = "h3"
    wrap_server.resumption_master_secret = bytes.from_string("0123456789abcdef0123456789abcdef")
    wrap_server.state = tls_quic.quic_conn_connection_state(server)
    let mutable empty_extra: [[Bytes]] = []
    let no_early_opts = TlsQUICSessionTicketOptions(early_data: false, extra: empty_extra)
    when tls_quic.quic_conn_send_session_ticket(wrap_server, no_early_opts) is {
        Result.error(problem: e) => { testing.fail("wrap SendSessionTicket failed: " + e.message) }
        Result.ok(value: _) => { }
    }
    let mutable cap_w = quic_capture_new()
    quic_capture_drain(wrap_server, cap_w)
    testing.is_true(bytes.length(cap_w.write_application) > 0, "wrapped ticket emitted")
    let mutable auto_client_cfg = tls.insecure_config("localhost")
    let auto_cache = tls_session.new_lru_client_session_cache(2)
    auto_client_cfg.client_session_cache = Option.some(value: auto_cache)
    let auto_qc = TlsQUICConfig(tls_config: auto_client_cfg, enable_session_events: false, client_hello_info_conn: Option.none)
    let mutable auto_client = tls_quic.quic_client(auto_qc)
    auto_client.started = true
    auto_client.handshake_complete = true
    auto_client.read_level = tls.QUIC_ENCRYPTION_LEVEL_APPLICATION
    auto_client.cipher_suite = 4865
    auto_client.negotiated_protocol = "h3"
    auto_client.resumption_master_secret = bytes.from_string("0123456789abcdef0123456789abcdef")
    when tls_quic.quic_conn_handle_data(auto_client, tls.QUIC_ENCRYPTION_LEVEL_APPLICATION, cap_w.write_application) is {
        Result.error(problem: e) => { testing.fail("auto client handle ticket failed: " + e.message) }
        Result.ok(value: _) => { }
    }
    when auto_client.config.client_session_cache is {
        Option.some(value: c) => {
            let mutable cache3 = c
            when tls_session.client_session_cache_get(cache3, "localhost") is {
                Option.some(value: cs) => {
                    testing.equal(bytes.equal(cs.state.ticket, bytes.from_string("custom-wrapped-ticket")), true, "wrapped ticket label cached")
                    testing.is_false(cs.state.early_data, "non-early ticket early data false")
                }
                Option.none => { testing.fail("auto stored session missing") }
            }
        }
        Option.none => { testing.fail("auto client cache missing") }
    }
    wrap_server.server_ticket_sent = false
    wrap_server.config.wrap_session = Option.some(value: quic_wrap_fail)
    when tls_quic.quic_conn_send_session_ticket(wrap_server, no_early_opts) is {
        Result.ok(value: _) => { testing.fail("failing WrapSession accepted") }
        Result.error(problem: e) => { testing.equal(e.message, "wrap failed", "WrapSession error propagated") }
    }
    print("tls quic ok")
}
