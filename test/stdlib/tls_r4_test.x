import bytes
import os
import parse
import testing
import tls
import x509

function verify_peer_ok(raw_certs: [Bytes], chains: [[X509Certificate]]) -> Result<unit, Error> {
    if raw_certs.length() == 0 then {
        return Result.error(problem: tls.error("expected peer certificate"))
    }
    return Result.ok(value: ())
}

function verify_conn_ok(state: TlsConnectionState) -> Result<unit, Error> {
    if not state.handshake_complete then {
        return Result.error(problem: tls.error("handshake not complete"))
    }
    return Result.ok(value: ())
}

function main() {
    let mutable config = tls.insecure_config("localhost")
    let mutable protos: [string] = []
    protos.push("h2")
    protos.push("http/1.1")
    tls.config_set_next_protos(config, protos)
    tls.config_set_verify_peer_certificate(config, verify_peer_ok)
    tls.config_set_verify_connection(config, verify_conn_ok)
    testing.equal(config.next_protos.length(), 2, "next protos set")
    let cloned = tls.config_clone(config)
    testing.equal(cloned.next_protos.length(), 2, "clone next protos")
    when cloned.verify_connection is {
        Option.some(value: cb) => { testing.is_true(true, "clone callback preserved") }
        Option.none => { testing.fail("clone lost verify callback") }
    }
    let mutable dialer = tls.dialer_new(config)
    testing.equal(dialer.config.next_protos.length(), 2, "dialer config")
    dialer.net_dialer.timeout_ms = 0
    let verify_err = TlsCertificateVerificationError(err: "x509: bad cert", unverified_certificates: [])
    testing.equal(tls.certificate_verification_error_error(verify_err), "tls: failed to verify certificate: x509: bad cert", "verification error text")
    when tls.certificate_verification_error_unwrap(verify_err) is {
        Option.some(value: e) => { testing.equal(e.message, "x509: bad cert", "verification unwrap") }
        Option.none => { testing.fail("missing unwrap error") }
    }

    if os.environment_present("X_TLS_R4_PORT") then {
        let mutable port_text = os.environment_or("X_TLS_R4_PORT", "")
        let mutable port = 0
        when parse.integer(port_text) is {
            Result.ok(value: p) => { port = p }
            Result.error(problem: e) => { testing.fail("port parse: " + e.message) }
        }
        when tls.dial("127.0.0.1", port, config) is {
            Result.error(problem: e) => { testing.fail("tls dial: " + e.message) }
            Result.ok(value: conn_value) => {
                let mutable conn = conn_value
                let state = tls.conn_connection_state(conn)
                testing.equal(state.negotiated_protocol, "http/1.1", "alpn negotiated")
                testing.is_true(state.negotiated_protocol_is_mutual, "alpn mutual flag")
                let sent = tls.conn_write(conn, bytes.from_string("ping"))
                when sent is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { testing.fail("tls write: " + e.message) }
                }
                when tls.conn_read(conn, 4) is {
                    Result.ok(value: reply) => {
                        when bytes.to_string(reply) is {
                            Result.ok(value: text) => { testing.equal(text, "ping", "tls echo reply") }
                            Result.error(problem: e) => { testing.fail(e.message) }
                        }
                    }
                    Result.error(problem: e) => { testing.fail("tls read: " + e.message) }
                }
                tls.conn_close(conn)
            }
        }
        // Dialer path with address-derived ServerName (insecure config).
        let mutable dialer_config = tls.insecure_config("")
        tls.config_set_next_protos(dialer_config, protos)
        let d2 = tls.dialer_new(dialer_config)
        let endpoint = "127.0.0.1:" + port_text
        when tls.dialer_dial(d2, "tcp4", endpoint) is {
            Result.ok(value: conn2_value) => {
                let mutable conn2 = conn2_value
                testing.equal(tls.conn_server_name(conn2), "127.0.0.1", "dialer derived server name")
                testing.equal(tls.conn_connection_state(conn2).negotiated_protocol, "http/1.1", "dialer alpn")
                tls.conn_close(conn2)
            }
            Result.error(problem: e) => { testing.fail("dialer dial: " + e.message) }
        }
    } else {
        print("tls r4 live checks skipped (set X_TLS_R4_PORT)")
    }
    print("tls r4 ok")
}
