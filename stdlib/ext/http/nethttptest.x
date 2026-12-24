// X standard library: Go net/http/httptest server support (module nethttptest)
//
// Extends httptest.x with Server/NewServer/NewUnstartedServer/NewTLSServer/
// NewTLSServer/NewTestServer and NewRequestWithContext.  A Server owns a real
// loopback TCP listener and serves requests using the nethttp server over a
// background accept loop (listener timeouts keep the X runtime cooperative).

module nethttptest

import bytes
import context
import errors
import nethttp
import neturl
import network
import strings
import threadx
import time
import tls
import x509

constant NETHTTPTEST_CERT_PEM = "-----BEGIN CERTIFICATE-----\nMIIBfzCCASagAwIBAgIBBzAKBggqhkjOPQQDAjApMRIwEAYDVQQDDAlsb2NhbGhv\nc3QxEzARBgNVBAoMClggVExTIFRlc3QwHhcNMjYwMTAxMDAwMDAwWhcNMzUxMjMw\nMDAwMDAwWjApMRIwEAYDVQQDDAlsb2NhbGhvc3QxEzARBgNVBAoMClggVExTIFRl\nc3QwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAAQ9nvT+7D7zCrjYg2rrzL50h+2l\nYsDI3NKyHb0A+iA1zb48CFJq4C0awGUmF7YBVF+2iD0a8OpHabXxNfjcc7yDoz8w\nPTAaBgNVHREEEzARgglsb2NhbGhvc3SHBH8AAAEwDwYDVR0TAQH/BAUwAwEB/zAO\nBgNVHQ8BAf8EBAMCAoQwCgYIKoZIzj0EAwIDRwAwRAIgRa6nDHk2I40KQ0VTWA0A\nWkwaM6AYkUuKGqU5weuJxTECIFW5XEBIJeAp22qXI4pEBL2br5Z0udJa75gXXmYM\nDzJS\n-----END CERTIFICATE-----\n"
constant NETHTTPTEST_KEY_PEM = "-----BEGIN PRIVATE KEY-----\nMIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgoOgZZmCGc/XfU+ji\nvrr+99zPamhJFK9belfbcustteehRANCAAQ9nvT+7D7zCrjYg2rrzL50h+2lYsDI\n3NKyHb0A+iA1zb48CFJq4C0awGUmF7YBVF+2iD0a8OpHabXxNfjcc7yD\n-----END PRIVATE KEY-----\n"

record NethttptestServer {
    url: string,
    config: NethttpServer,
    listener: Option<TcpListener>,
    tls: Option<TlsConfig>,
    certificate: Option<TlsCertificate>,
    client: NethttpClient,
    enable_http2: boolean,
    started: boolean,
    closed: boolean,
    handler: NethttpHandler,
    connections: integer,
    connection_handles: [integer],
    concurrent: boolean,
}

function nethttptest_empty_client() -> NethttpClient {
    return NethttpClient(
        transport: Option.none,
        check_redirect: Option.none,
        jar: Option.none,
        timeout: Duration(nanoseconds: 0))
}

function nethttptest_new_local_listener() -> Result<TcpListener, Error> {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    let address = SocketAddress(ip: ip, port: 0)
    return network.tcp_listen(address, 128)
}

function nethttptest_socket_text(address: SocketAddress) -> string {
    let mutable host = address.ip.text
    if address.ip.family == IpFamily.ipv6 then {
        host = "[" + host + "]"
    }
    return host + ":" + string(address.port)
}

function nethttptest_server_handle_stream(mutable server: NethttptestServer, stream: TcpStream, peer_text: string, use_tls: boolean) {
    if use_tls then {
        let mutable config = tls.default_config("")
        when server.tls is {
            Option.some(value: cfg) => { config = cfg }
            Option.none => { }
        }
        let tls_result = tls.server(stream, config)
        when tls_result is {
            Result.ok(value: tls_conn) => {
                nethttp.server_handle_connection(server.config, tls_conn.stream, Option.some(value: tls_conn), peer_text)
            }
            Result.error(problem: e) => { }
        }
    } else {
        nethttp.server_handle_connection(server.config, stream, Option.none, peer_text)
    }
}

function nethttptest_server_accept_loop(mutable server: NethttptestServer) {
    let mutable use_tls = false
    when server.tls is {
        Option.some(value: cfg) => { use_tls = true }
        Option.none => { }
    }
    let mutable listener_opt = server.listener
    let mutable active_listener: Option<TcpListener> = Option.none
    while not server.closed {
        when listener_opt is {
            Option.some(value: listener) => {
                active_listener = Option.some(value: listener)
            }
            Option.none => {
                listener_opt = server.listener
                let mutable still_none = true
                when listener_opt is {
                    Option.some(value: _) => { still_none = false }
                    Option.none => { }
                }
                if still_none then { break }
            }
        }
        when active_listener is {
            Option.some(value: listener) => {
                let accepted = network.tcp_accept(listener)
                when accepted is {
                    Result.ok(value: conn) => {
                        let peer_text = nethttptest_socket_text(conn.peer)
                        server.connections = server.connections + 1
                        server.connection_handles.push(conn.stream.handle)
                        if server.concurrent then {
                            let mutable server_shared = server
                            let shared_stream = conn.stream
                            let worker = function () -> integer {
                                nethttptest_server_handle_stream(server_shared, shared_stream, peer_text, use_tls)
                                let _ = network.stream_close(shared_stream)
                                return 0
                            }
                            when threadx.spawn(worker) is {
                                Result.ok(value: handle) => {
                                    let _ = threadx.detach(handle)
                                }
                                Result.error(problem: _) => {
                                    nethttptest_server_handle_stream(server, conn.stream, peer_text, use_tls)
                                    let _ = network.stream_close(conn.stream)
                                }
                            }
                        } else {
                            nethttptest_server_handle_stream(server, conn.stream, peer_text, use_tls)
                            let _ = network.stream_close(conn.stream)
                        }
                        if not server.concurrent then {
                            let mutable kept: [integer] = []
                            let mutable hi = 0
                            while hi < server.connection_handles.length() {
                                if server.connection_handles[hi] != conn.stream.handle then {
                                    kept.push(server.connection_handles[hi])
                                }
                                hi += 1
                            }
                            server.connection_handles = kept
                        }
                    }
                    Result.error(problem: e) => {
                        threadx.yield()
                    }
                }
            }
            Option.none => { break }
        }
    }
}

function nethttptest_server_start_common(mutable server: NethttptestServer, use_tls: boolean) {
    if server.started or server.closed then { return }
    server.started = true
    let mutable listener: Option<TcpListener> = server.listener
    when listener is {
        Option.none => {
            let created = nethttptest_new_local_listener()
            when created is {
                Result.ok(value: l) => { listener = Option.some(value: l) }
                Result.error(problem: e) => { }
            }
        }
        Option.some(value: _) => { }
    }
    server.listener = listener
    let mutable url_text = ""
    let mutable port = 0
    when listener is {
        Option.some(value: l) => {
            let addr = network.listener_address(l)
            port = addr.port
            let host_port = nethttptest_socket_text(addr)
            let _ = network.listener_set_timeout(l, 5)
            if use_tls then {
                url_text = "https://" + host_port
            } else {
                url_text = "http://" + host_port
            }
            server.config.addr = host_port
            server.config.listener_handle = l.handle
        }
        Option.none => { }
    }
    server.url = url_text
    let rt = NethttpRoundTripper(round_trip: function (req: NethttpRequest) -> Result<NethttpResponse, Error> {
        return nethttptest_round_trip_server(server, req)
    })
    let mutable real_transport = nethttp.new_transport()
    if use_tls then {
        let mutable tls_config = tls.default_config("localhost")
        when server.certificate is {
            Option.some(value: cert) => {
                let mutable pool = x509.new_cert_pool()
                x509.cert_pool_add_cert(pool, cert.leaf)
                tls_config.ca_certs = pool
            }
            Option.none => {}
        }
        real_transport.tls_client_config = Option.some(value: tls_config)
    }
    if server.enable_http2 then {
        if use_tls then {
            real_transport.force_attempt_http2 = true
            when server.tls is {
                Option.some(value: cfg) => {
                    let mutable mutable_cfg = cfg
                    let mutable protos: [string] = []
                    protos.push("h2")
                    protos.push("http/1.1")
                    tls.config_set_next_protos(mutable_cfg, protos)
                }
                Option.none => { }
            }
        } else {
            real_transport.protocols = Option.some(value: NethttpProtocols(http1: true, http2: true, unencrypted_http2: true))
            server.config.protocols = Option.some(value: NethttpProtocols(http1: true, http2: true, unencrypted_http2: true))
        }
    }
    server.client = NethttpClient(
        transport: Option.some(value: nethttp.transport_round_tripper(real_transport)),
        check_redirect: Option.none,
        jar: Option.none,
        timeout: Duration(nanoseconds: 0))
    if not server.concurrent then {
        server.concurrent = true
        let mutable server_shared = server
        let loop_fn = function () -> integer {
            nethttptest_server_accept_loop(server_shared)
            return 0
        }
        when threadx.spawn(loop_fn) is {
            Result.ok(value: handle) => {
                let _ = threadx.detach(handle)
            }
            Result.error(problem: _) => {
                server.concurrent = false
            }
        }
    }
}

function nethttptest_round_trip_server(server: NethttptestServer, req: NethttpRequest) -> Result<NethttpResponse, Error> {
    let mutable req_copy = nethttp.request_copy(req)
    if req_copy.remote_addr.length() == 0 then { req_copy.remote_addr = "127.0.0.1:1234" }
    let mutable writer = nethttp.new_response_writer()
    let callback = server.handler.serve
    callback(writer, req_copy)
    let mutable resp = nethttp.response_writer_result(writer)
    resp.request = Option.some(value: req_copy)
    return Result.ok(value: resp)
}

function nethttptest_new_unstarted_server(handler: NethttpHandler) -> NethttptestServer {
    let mutable listener_opt: Option<TcpListener> = Option.none
    let created = nethttptest_new_local_listener()
    when created is {
        Result.ok(value: l) => { listener_opt = Option.some(value: l) }
        Result.error(problem: e) => { }
    }
    let mutable config = nethttp.new_server()
    config.handler = Option.some(value: handler)
    return NethttptestServer(
        url: "",
        config: config,
        listener: listener_opt,
        tls: Option.none,
        certificate: Option.none,
        client: nethttptest_empty_client(),
        enable_http2: false,
        started: false,
        closed: false,
        handler: handler,
        connections: 0,
        connection_handles: [],
        concurrent: false)
}

function nethttptest_server_start(mutable server: NethttptestServer) {
    nethttptest_server_start_common(server, false)
}

function nethttptest_server_start_tls(mutable server: NethttptestServer) {
    if server.started or server.closed then { return }
    let loaded = tls.load_x509_key_pair(NETHTTPTEST_CERT_PEM, NETHTTPTEST_KEY_PEM)
    let mutable certificate_opt: Option<TlsCertificate> = Option.none
    let mutable server_config = tls.default_config("")
    when loaded is {
        Result.ok(value: cert) => {
            certificate_opt = Option.some(value: cert)
            server.tls = Option.some(value: tls.server_config([cert]))
        }
        Result.error(problem: e) => { }
    }
    server.certificate = certificate_opt
    nethttptest_server_start_common(server, true)
}

function nethttptest_new_server(handler: NethttpHandler) -> NethttptestServer {
    let mutable server = nethttptest_new_unstarted_server(handler)
    nethttptest_server_start(server)
    return server
}

function nethttptest_new_tls_server(handler: NethttpHandler) -> NethttptestServer {
    let mutable server = nethttptest_new_unstarted_server(handler)
    nethttptest_server_start_tls(server)
    return server
}

function nethttptest_new_test_server(handler: NethttpHandler) -> NethttptestServer {
    return nethttptest_new_tls_server(handler)
}

function nethttptest_server_close(mutable server: NethttptestServer) {
    if server.closed then { return }
    server.closed = true
    let _ = nethttp.server_close(server.config)
    when server.listener is {
        Option.some(value: listener) => {
            let _ = network.listener_close(listener)
        }
        Option.none => { }
    }
    let _ = nethttp.client_close_idle_connections(server.client)
}

function nethttptest_server_close_client_connections(mutable server: NethttptestServer) {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    let addr = SocketAddress(ip: ip, port: 0)
    let mutable i = 0
    while i < server.connection_handles.length() {
        let stream = TcpStream(handle: server.connection_handles[i])
        let _ = network.stream_close(stream)
        i += 1
    }
    server.connection_handles = []
}

function nethttptest_server_client(server: NethttptestServer) -> NethttpClient {
    return server.client
}

function nethttptest_server_certificate(server: NethttptestServer) -> Option<X509Certificate> {
    when server.certificate is {
        Option.some(value: cert) => { return Option.some(value: cert.leaf) }
        Option.none => { return Option.none }
    }
    return Option.none
}

function nethttptest_new_request_with_context(ctx: Context, method: string, target: string, body: Bytes) -> Result<NethttpRequest, Error> {
    return nethttp.new_request_with_context(ctx, method, target, body)
}
