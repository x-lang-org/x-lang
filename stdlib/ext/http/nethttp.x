// X standard library: Go net/http compatible HTTP/1.1 stack (module nethttp)
//
// Provides the Request/Response model, cookies, ResponseWriter, Handler and
// ServeMux routing, static FileServer, Client/Transport with real TCP and TLS
// round trips, redirects, cookie-jar integration, middleware (StripPrefix,
// TimeoutHandler, MaxBytesHandler, AllowQuerySemicolons, CrossOriginProtection)
// and Server (Serve/ListenAndServe/ServeTLS/Shutdown).  Built on http,
// network, tls, neturl, neturl/gurlx cookies, multipart, compression and
// httptrace.

module nethttp

import base64
import bytes
import compression
import context
import cookiejar
import errors
import filesystem
import gurlx
import http
import httptrace
import io
import iofs
import lists
import maps
import multipart
import neturl
import network
import os
import parse
import path
import sort
import strings
import sync
import threadx
import time
import tls

constant NETHTTP_DEFAULT_MAX_HEADER_BYTES = 1048576
constant NETHTTP_DEFAULT_MAX_HEADER_VALUE_COUNT = 500
constant NETHTTP_DEFAULT_MAX_IDLE_CONNS_PER_HOST = 2
constant NETHTTP_TIME_FORMAT = "Mon, 02 Jan 2006 15:04:05 GMT"
constant NETHTTP_TRAILER_PREFIX = "Trailer:"
constant NETHTTP_STATE_NEW = 0
constant NETHTTP_STATE_ACTIVE = 1
constant NETHTTP_STATE_IDLE = 2
constant NETHTTP_STATE_HIJACKED = 3
constant NETHTTP_STATE_CLOSED = 4
constant NETHTTP_SERVER_CONTEXT_KEY = "http.ServerContext"
constant NETHTTP_LOCAL_ADDR_CONTEXT_KEY = "http.LocalAddrContext"
constant NETHTTP_H2_PREFACE = "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n"
constant NETHTTP_H2_FRAME_DATA = 0
constant NETHTTP_H2_FRAME_HEADERS = 1
constant NETHTTP_H2_FRAME_PRIORITY = 2
constant NETHTTP_H2_FRAME_RST_STREAM = 3
constant NETHTTP_H2_FRAME_SETTINGS = 4
constant NETHTTP_H2_FRAME_PUSH_PROMISE = 5
constant NETHTTP_H2_FRAME_PING = 6
constant NETHTTP_H2_FRAME_GOAWAY = 7
constant NETHTTP_H2_FRAME_WINDOW_UPDATE = 8
constant NETHTTP_H2_FRAME_CONTINUATION = 9
constant NETHTTP_H2_FLAG_END_STREAM = 1
constant NETHTTP_H2_FLAG_ACK = 1
constant NETHTTP_H2_FLAG_END_HEADERS = 4
constant NETHTTP_H2_FLAG_PADDED = 8
constant NETHTTP_H2_FLAG_PRIORITY = 32
constant NETHTTP_H2_SETTINGS_HEADER_TABLE_SIZE = 1
constant NETHTTP_H2_SETTINGS_ENABLE_PUSH = 2
constant NETHTTP_H2_SETTINGS_MAX_CONCURRENT_STREAMS = 3
constant NETHTTP_H2_SETTINGS_INITIAL_WINDOW_SIZE = 4
constant NETHTTP_H2_SETTINGS_MAX_FRAME_SIZE = 5
constant NETHTTP_H2_SETTINGS_MAX_HEADER_LIST_SIZE = 6
constant NETHTTP_H2_DEFAULT_WINDOW = 65535
constant NETHTTP_H2_DEFAULT_MAX_FRAME = 16384
constant NETHTTP_H2_LARGE_WINDOW = 16777216
constant NETHTTP_H2_DEFAULT_MAX_CONCURRENT_STREAMS = 100

constant NETHTTP_H2_STATIC_NAMES: [string] = [":authority", ":method", ":method", ":path", ":path", ":scheme", ":scheme", ":status", ":status", ":status", ":status", ":status", ":status", ":status", "accept-charset", "accept-encoding", "accept-language", "accept-ranges", "accept", "access-control-allow-origin", "age", "allow", "authorization", "cache-control", "content-disposition", "content-encoding", "content-language", "content-length", "content-location", "content-range", "content-type", "cookie", "date", "etag", "expect", "expires", "from", "host", "if-match", "if-modified-since", "if-none-match", "if-range", "if-unmodified-since", "last-modified", "link", "location", "max-forwards", "proxy-authenticate", "proxy-authorization", "range", "referer", "refresh", "retry-after", "server", "set-cookie", "strict-transport-security", "transfer-encoding", "user-agent", "vary", "via", "www-authenticate"]
constant NETHTTP_H2_STATIC_VALUES: [string] = ["", "GET", "POST", "/", "/index.html", "http", "https", "200", "204", "206", "304", "400", "404", "500", "", "gzip, deflate", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", ""]
constant NETHTTP_H2_HUFF_CODES: [integer] = [8184, 8388568, 268435426, 268435427, 268435428, 268435429, 268435430, 268435431, 268435432, 16777194, 1073741820, 268435433, 268435434, 1073741821, 268435435, 268435436, 268435437, 268435438, 268435439, 268435440, 268435441, 268435442, 1073741822, 268435443, 268435444, 268435445, 268435446, 268435447, 268435448, 268435449, 268435450, 268435451, 20, 1016, 1017, 4090, 8185, 21, 248, 2042, 1018, 1019, 249, 2043, 250, 22, 23, 24, 0, 1, 2, 25, 26, 27, 28, 29, 30, 31, 92, 251, 32764, 32, 4091, 1020, 8186, 33, 93, 94, 95, 96, 97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 252, 115, 253, 8187, 524272, 8188, 16380, 34, 32765, 3, 35, 4, 36, 5, 37, 38, 39, 6, 116, 117, 40, 41, 42, 7, 43, 118, 44, 8, 9, 45, 119, 120, 121, 122, 123, 32766, 2044, 16381, 8189, 268435452, 1048550, 4194258, 1048551, 1048552, 4194259, 4194260, 4194261, 8388569, 4194262, 8388570, 8388571, 8388572, 8388573, 8388574, 16777195, 8388575, 16777196, 16777197, 4194263, 8388576, 16777198, 8388577, 8388578, 8388579, 8388580, 2097116, 4194264, 8388581, 4194265, 8388582, 8388583, 16777199, 4194266, 2097117, 1048553, 4194267, 4194268, 8388584, 8388585, 2097118, 8388586, 4194269, 4194270, 16777200, 2097119, 4194271, 8388587, 8388588, 2097120, 2097121, 4194272, 2097122, 8388589, 4194273, 8388590, 8388591, 1048554, 4194274, 4194275, 4194276, 8388592, 4194277, 4194278, 8388593, 67108832, 67108833, 1048555, 524273, 4194279, 8388594, 4194280, 33554412, 67108834, 67108835, 67108836, 134217694, 134217695, 67108837, 16777201, 33554413, 524274, 2097123, 67108838, 134217696, 134217697, 67108839, 134217698, 16777202, 2097124, 2097125, 67108840, 67108841, 268435453, 134217699, 134217700, 134217701, 1048556, 16777203, 1048557, 2097126, 4194281, 2097127, 2097128, 8388595, 4194282, 4194283, 33554414, 33554415, 16777204, 16777205, 67108842, 8388596, 67108843, 134217702, 67108844, 67108845, 134217703, 134217704, 134217705, 134217706, 134217707, 268435454, 134217708, 134217709, 134217710, 134217711, 134217712, 67108846]
constant NETHTTP_H2_HUFF_LENS: [integer] = [13, 23, 28, 28, 28, 28, 28, 28, 28, 24, 30, 28, 28, 30, 28, 28, 28, 28, 28, 28, 28, 28, 30, 28, 28, 28, 28, 28, 28, 28, 28, 28, 6, 10, 10, 12, 13, 6, 8, 11, 10, 10, 8, 11, 8, 6, 6, 6, 5, 5, 5, 6, 6, 6, 6, 6, 6, 6, 7, 8, 15, 6, 12, 10, 13, 6, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 8, 7, 8, 13, 19, 13, 14, 6, 15, 5, 6, 5, 6, 5, 6, 6, 6, 5, 7, 7, 6, 6, 6, 5, 6, 7, 6, 5, 5, 6, 7, 7, 7, 7, 7, 15, 11, 14, 13, 28, 20, 22, 20, 20, 22, 22, 22, 23, 22, 23, 23, 23, 23, 23, 24, 23, 24, 24, 22, 23, 24, 23, 23, 23, 23, 21, 22, 23, 22, 23, 23, 24, 22, 21, 20, 22, 22, 23, 23, 21, 23, 22, 22, 24, 21, 22, 23, 23, 21, 21, 22, 21, 23, 22, 23, 23, 20, 22, 22, 22, 23, 22, 22, 23, 26, 26, 20, 19, 22, 23, 22, 25, 26, 26, 26, 27, 27, 26, 24, 25, 19, 21, 26, 27, 27, 26, 27, 24, 21, 21, 26, 26, 28, 27, 27, 27, 20, 24, 20, 21, 22, 21, 21, 23, 22, 22, 25, 25, 24, 24, 26, 23, 26, 27, 26, 26, 27, 27, 27, 27, 27, 28, 27, 27, 27, 27, 27, 26]

choice NethttpSameSite {
    same_site_default,
    same_site_lax,
    same_site_strict,
    same_site_none,
}

alias NethttpConnState = integer
alias NethttpDir = string

record NethttpCookie {
    name: string,
    value: string,
    quoted: boolean,
    path: string,
    domain: string,
    expires: string,
    raw_expires: string,
    max_age: integer,
    secure: boolean,
    http_only: boolean,
    same_site: NethttpSameSite,
    partitioned: boolean,
    raw: string,
    unparsed: [string],
}

record NethttpCookieJar {
    jar: Cookiejar,
}

record NethttpHttp2Config {
    max_concurrent_streams: integer,
    strict_max_concurrent_requests: boolean,
    max_decoder_header_table_size: integer,
    max_encoder_header_table_size: integer,
    max_read_frame_size: integer,
    max_receive_buffer_per_connection: integer,
    max_receive_buffer_per_stream: integer,
    send_ping_timeout: Duration,
    ping_timeout: Duration,
    write_byte_timeout: Duration,
    permit_prohibited_cipher_suites: boolean,
    count_error: Option<function(string) -> unit>,
}

record NethttpProtocols {
    http1: boolean,
    http2: boolean,
    unencrypted_http2: boolean,
}

record NethttpProtocolError {
    err_string: string,
    err_message: string,
    is_timeout: boolean,
}

record NethttpMaxBytesError {
    limit: integer,
}

record NethttpPushOptions {
    method: string,
    header: HttpHeaders,
}

record NethttpPusher {
    writer: NethttpResponseWriter,
}

record NethttpCloseNotifier {
    writer: NethttpResponseWriter,
    closed: boolean,
}

record NethttpHijacker {
    writer: NethttpResponseWriter,
}

record NethttpHijacked {
    stream: TcpStream,
    buffered: Bytes,
}

record NethttpResponseWriter {
    header: HttpHeaders,
    status_code: integer,
    wrote_header: boolean,
    body: Bytes,
    flushed: boolean,
    hijacked: boolean,
    full_duplex: boolean,
    stream_handle: integer,
    tls_conn: Option<TlsConn>,
    sent_header: boolean,
    close_after: boolean,
    read_deadline_ms: integer,
    write_deadline_ms: integer,
    headers_sent_chunked: boolean,
    head_only: boolean,
    http10: boolean,
    buffered: Bytes,
}

record NethttpRequest {
    method: string,
    url: NeturlUrl,
    proto: string,
    proto_major: integer,
    proto_minor: integer,
    header: HttpHeaders,
    body: Bytes,
    get_body: Option<function() -> Result<Bytes, Error>>,
    content_length: integer,
    transfer_encoding: [string],
    close: boolean,
    host: string,
    form: QueryValues,
    post_form: QueryValues,
    multipart_form: Option<MultipartForm>,
    trailer: HttpHeaders,
    remote_addr: string,
    request_uri: string,
    tls: Option<TlsConnectionState>,
    cancel: boolean,
    response: Option<NethttpResponse>,
    pattern: string,
    path_values: [(string, string)],
    context: Context,
    body_closed: boolean,
    form_parsed: boolean,
    post_form_parsed: boolean,
}

record NethttpResponse {
    status: string,
    status_code: integer,
    proto: string,
    proto_major: integer,
    proto_minor: integer,
    header: HttpHeaders,
    body: Bytes,
    content_length: integer,
    transfer_encoding: [string],
    close: boolean,
    uncompressed: boolean,
    trailer: HttpHeaders,
    request: Option<NethttpRequest>,
    tls: Option<TlsConnectionState>,
}

record NethttpRoundTripper {
    round_trip: function(NethttpRequest) -> Result<NethttpResponse, Error>,
}

record NethttpTransport {
    proxy: Option<function(NethttpRequest) -> Result<Option<NeturlUrl>, Error>>,
    on_proxy_connect_response: Option<function(Context, NeturlUrl, NethttpRequest, NethttpResponse) -> Result<unit, Error>>,
    dial_context: Option<function(Context, string, string) -> Result<TcpStream, Error>>,
    dial: Option<function(string, string) -> Result<TcpStream, Error>>,
    dial_tls_context: Option<function(Context, string, string) -> Result<TlsConn, Error>>,
    dial_tls: Option<function(string, string) -> Result<TlsConn, Error>>,
    tls_client_config: Option<TlsConfig>,
    tls_handshake_timeout: Duration,
    disable_keep_alives: boolean,
    disable_compression: boolean,
    max_idle_conns: integer,
    max_idle_conns_per_host: integer,
    max_conns_per_host: integer,
    idle_conn_timeout: Duration,
    response_header_timeout: Duration,
    expect_continue_timeout: Duration,
    tls_next_proto: [(string, function(string, TlsConn) -> NethttpRoundTripper)],
    proxy_connect_header: HttpHeaders,
    get_proxy_connect_header: Option<function(Context, NeturlUrl, string) -> Result<HttpHeaders, Error>>,
    max_response_header_bytes: integer,
    write_buffer_size: integer,
    read_buffer_size: integer,
    force_attempt_http2: boolean,
    http2: Option<NethttpHttp2Config>,
    protocols: Option<NethttpProtocols>,
    registered_protocols: [(string, NethttpRoundTripper)],
}

record NethttpClient {
    transport: Option<NethttpRoundTripper>,
    check_redirect: Option<function(NethttpRequest, [NethttpRequest]) -> Result<unit, Error>>,
    jar: Option<NethttpCookieJar>,
    timeout: Duration,
}

record NethttpClientConn {
    transport: NethttpTransport,
    scheme: string,
    address: string,
    available: boolean,
    closed: boolean,
    closed_error: string,
    in_flight: integer,
    reserved: boolean,
    state_hook: Option<function(NethttpConnState) -> unit>,
    conn_handle: integer,
}

record NethttpHandler {
    serve: NethttpHandlerFunc,
}

alias NethttpHandlerFunc = function(NethttpResponseWriter, NethttpRequest) -> unit

record NethttpRoute {
    pattern: string,
    method: string,
    host: string,
    path: string,
    handler: NethttpHandler,
}

record NethttpServeMux {
    routes: [NethttpRoute],
}

record NethttpResponseController {
    writer: NethttpResponseWriter,
    read_deadline_ms: integer,
    write_deadline_ms: integer,
}

record NethttpCrossOriginProtection {
    trusted_origins: [string],
    bypass_patterns: [string],
    deny_handler: Option<NethttpHandler>,
}

record NethttpFile {
    name: string,
    path: string,
    data: Bytes,
    offset: integer,
    is_dir: boolean,
    entries: [DirEntry],
    closed: boolean,
    info: FileInfo,
}

record NethttpFileSystem {
    root: string,
    custom_open: Option<function(string) -> Result<NethttpFile, Error>>,
}

record NethttpMaxBytesReader {
    body: Bytes,
    limit: integer,
    offset: integer,
    exceeded: boolean,
    closed: boolean,
}

alias NethttpTlsNextProtoFn = function(NethttpServer, TlsConn, NethttpHandler) -> unit

record NethttpServer {
    addr: string,
    handler: Option<NethttpHandler>,
    disable_general_options_handler: boolean,
    tls_config: Option<TlsConfig>,
    read_timeout: Duration,
    read_header_timeout: Duration,
    write_timeout: Duration,
    idle_timeout: Duration,
    max_header_bytes: integer,
    max_header_value_count: integer,
    tls_next_proto: [(string, NethttpTlsNextProtoFn)],
    conn_state: Option<function(integer, NethttpConnState) -> unit>,
    error_log: integer,
    base_context: Option<function(TcpListener) -> Context>,
    conn_context: Option<function(Context, integer) -> Context>,
    http2: Option<NethttpHttp2Config>,
    protocols: Option<NethttpProtocols>,
    disable_client_priority: boolean,
    closed: boolean,
    shutdown: boolean,
    running: boolean,
    keep_alives: boolean,
    listener_handle: integer,
    shutdown_callbacks: [function() -> unit],
    shutdown_done: boolean,
}

record NethttpStatusLine {
    version: string,
    code: integer,
    reason: string,
}

record NethttpResponseReader {
    stream: TcpStream,
    tls_conn: Option<TlsConn>,
    buffer: Bytes,
    header_read: boolean,
    head_only: boolean,
    status: string,
    status_code: integer,
    header: HttpHeaders,
    chunked: boolean,
    content_length: integer,
    body_consumed: integer,
    done: boolean,
    chunk_state: integer,
    chunk_remaining: integer,
    max_header_bytes: integer,
    close_on_close: boolean,
}

record NethttpSseEvent {
    event_type: string,
    data: string,
    id: string,
    retry: integer,
    has_retry: boolean,
}

record NethttpSseReader {
    reader: NethttpResponseReader,
    pending: Bytes,
    closed: boolean,
    last_id: string,
    retry_ms: integer,
}

record NethttpIdleConn {
    key: string,
    scheme: string,
    host: string,
    port: integer,
    is_tls: boolean,
    protocol: string,
    stream_handle: integer,
    tls_conn: Option<TlsConn>,
    leftover: Bytes,
    idle_since_ns: integer,
}

record NethttpIdlePool {
    handles: [integer],
    entries: [NethttpIdleConn],
    lock_handle: integer,
    lock_ready: boolean,
}

record NethttpOpenedConn {
    stream: TcpStream,
    tls_conn: Option<TlsConn>,
    tls_state: Option<TlsConnectionState>,
    reused: boolean,
    was_idle: boolean,
    idle_time_ms: integer,
    leftover: Bytes,
}

record NethttpGlobalState {
    initialized: boolean,
    mux: NethttpServeMux,
    client: NethttpClient,
    transport: NethttpTransport,
}

constant NETHTTP_GLOBAL = NethttpGlobalState(
    initialized: false,
    mux: NethttpServeMux(routes: []),
    client: NethttpClient(
        transport: Option.none,
        check_redirect: Option.none,
        jar: Option.none,
        timeout: Duration(nanoseconds: 0)),
    transport: NethttpTransport(
        proxy: Option.none,
        on_proxy_connect_response: Option.none,
        dial_context: Option.none,
        dial: Option.none,
        dial_tls_context: Option.none,
        dial_tls: Option.none,
        tls_client_config: Option.none,
        tls_handshake_timeout: Duration(nanoseconds: 0),
        disable_keep_alives: false,
        disable_compression: false,
        max_idle_conns: 0,
        max_idle_conns_per_host: 0,
        max_conns_per_host: 0,
        idle_conn_timeout: Duration(nanoseconds: 0),
        response_header_timeout: Duration(nanoseconds: 0),
        expect_continue_timeout: Duration(nanoseconds: 0),
        tls_next_proto: [],
        proxy_connect_header: HttpHeaders(items: []),
        get_proxy_connect_header: Option.none,
        max_response_header_bytes: 0,
        write_buffer_size: 4096,
        read_buffer_size: 4096,
        force_attempt_http2: false,
        http2: Option.none,
        protocols: Option.none,
        registered_protocols: []))

constant NETHTTP_IDLE_POOL = NethttpIdlePool(handles: [], entries: [], lock_handle: 0, lock_ready: false)

// ------------------------------------------------------------- basic helpers

function nethttp_kind_error(kind: ErrorKind, message: string) -> Error {
    return errors.new(kind: kind, message: message)
}

function nethttp_invalid(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function nethttp_io_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.io_failure, message: message)
}

function nethttp_verify_sentinel(message: string) -> Error {
    return errors.new(kind: ErrorKind.other, message: message)
}

function nethttp_valid_method(method: string) -> boolean {
    if method.length() == 0 then { return false }
    let mutable i = 0
    while i < method.length() {
        let code = method[i] as integer
        let ok = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
        if not ok then {
            if code == 33 or code == 35 or code == 36 or code == 37 or code == 38 or code == 39 or code == 42 or code == 43 or code == 45 or code == 46 or code == 94 or code == 95 or code == 96 or code == 124 or code == 126 then {
                i += 1
                continue
            }
            return false
        }
        i += 1
    }
    return true
}

function nethttp_header_get(headers: HttpHeaders, name: string) -> string {
    when http.headers_get(headers, name) is {
        Option.some(value: text) => { return text }
        Option.none => { return "" }
    }
    return ""
}

function nethttp_header_set(mutable headers: HttpHeaders, name: string, value: string) -> Result<unit, Error> {
    when http.headers_set(headers, name, value) is {
        Result.ok(value: updated) => {
            headers.items = updated.items
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_headers_add(headers: HttpHeaders, name: string, value: string) -> Result<HttpHeaders, Error> {
    return http.headers_add(headers, name, value)
}

function nethttp_header_map_copy(headers: HttpHeaders) -> HttpHeaders {
    return http.headers_clone(headers)
}

function nethttp_default_headers() -> HttpHeaders {
    return http.headers()
}

function nethttp_status_text(code: integer) -> string {
    if code == 100 then { return "Continue" }
    if code == 101 then { return "Switching Protocols" }
    if code == 102 then { return "Processing" }
    if code == 103 then { return "Early Hints" }
    if code == 200 then { return "OK" }
    if code == 201 then { return "Created" }
    if code == 202 then { return "Accepted" }
    if code == 203 then { return "Non-Authoritative Information" }
    if code == 204 then { return "No Content" }
    if code == 205 then { return "Reset Content" }
    if code == 206 then { return "Partial Content" }
    if code == 207 then { return "Multi-Status" }
    if code == 208 then { return "Already Reported" }
    if code == 226 then { return "IM Used" }
    if code == 300 then { return "Multiple Choices" }
    if code == 301 then { return "Moved Permanently" }
    if code == 302 then { return "Found" }
    if code == 303 then { return "See Other" }
    if code == 304 then { return "Not Modified" }
    if code == 305 then { return "Use Proxy" }
    if code == 307 then { return "Temporary Redirect" }
    if code == 308 then { return "Permanent Redirect" }
    if code == 400 then { return "Bad Request" }
    if code == 401 then { return "Unauthorized" }
    if code == 402 then { return "Payment Required" }
    if code == 403 then { return "Forbidden" }
    if code == 404 then { return "Not Found" }
    if code == 405 then { return "Method Not Allowed" }
    if code == 406 then { return "Not Acceptable" }
    if code == 407 then { return "Proxy Authentication Required" }
    if code == 408 then { return "Request Timeout" }
    if code == 409 then { return "Conflict" }
    if code == 410 then { return "Gone" }
    if code == 411 then { return "Length Required" }
    if code == 412 then { return "Precondition Failed" }
    if code == 413 then { return "Request Entity Too Large" }
    if code == 414 then { return "Request URI Too Long" }
    if code == 415 then { return "Unsupported Media Type" }
    if code == 416 then { return "Requested Range Not Satisfiable" }
    if code == 417 then { return "Expectation Failed" }
    if code == 418 then { return "I'm a teapot" }
    if code == 421 then { return "Misdirected Request" }
    if code == 422 then { return "Unprocessable Entity" }
    if code == 423 then { return "Locked" }
    if code == 424 then { return "Failed Dependency" }
    if code == 425 then { return "Too Early" }
    if code == 426 then { return "Upgrade Required" }
    if code == 428 then { return "Precondition Required" }
    if code == 429 then { return "Too Many Requests" }
    if code == 431 then { return "Request Header Fields Too Large" }
    if code == 451 then { return "Unavailable For Legal Reasons" }
    if code == 500 then { return "Internal Server Error" }
    if code == 501 then { return "Not Implemented" }
    if code == 502 then { return "Bad Gateway" }
    if code == 503 then { return "Service Unavailable" }
    if code == 504 then { return "Gateway Timeout" }
    if code == 505 then { return "HTTP Version Not Supported" }
    if code == 506 then { return "Variant Also Negotiates" }
    if code == 507 then { return "Insufficient Storage" }
    if code == 508 then { return "Loop Detected" }
    if code == 510 then { return "Not Extended" }
    if code == 511 then { return "Network Authentication Required" }
    return ""
}

function nethttp_parse_http_version(vers: string) -> (integer, integer, boolean) {
    if vers == "HTTP/1.1" then { return (1, 1, true) }
    if vers == "HTTP/1.0" then { return (1, 0, true) }
    if not strings.starts_with(vers, "HTTP/") then { return (0, 0, false) }
    if vers.length() != 8 then { return (0, 0, false) }
    if vers[6] != '.' then { return (0, 0, false) }
    let major_code = vers[5] as integer
    let minor_code = vers[7] as integer
    if major_code < 48 or major_code > 57 then { return (0, 0, false) }
    if minor_code < 48 or minor_code > 57 then { return (0, 0, false) }
    return (major_code - 48, minor_code - 48, true)
}

// ------------------------------------------------------------- cookies

function nethttp_same_site_text(site: NethttpSameSite) -> string {
    when site is {
        NethttpSameSite.same_site_default => { return "" }
        NethttpSameSite.same_site_lax => { return "Lax" }
        NethttpSameSite.same_site_strict => { return "Strict" }
        NethttpSameSite.same_site_none => { return "None" }
    }
    return ""
}

function nethttp_cookie_new(name: string, value: string) -> NethttpCookie {
    return NethttpCookie(
        name: name,
        value: value,
        quoted: false,
        path: "",
        domain: "",
        expires: "",
        raw_expires: "",
        max_age: 0,
        secure: false,
        http_only: false,
        same_site: NethttpSameSite.same_site_default,
        partitioned: false,
        raw: "",
        unparsed: [])
}

function nethttp_cookie_valid(cookie: NethttpCookie) -> Result<unit, Error> {
    if cookie.name.length() == 0 then {
        return Result.error(problem: nethttp_invalid("http: invalid Cookie.Name"))
    }
    if not http.valid_token(cookie.name) then {
        return Result.error(problem: nethttp_invalid("http: invalid Cookie.Name"))
    }
    let mutable i = 0
    while i < cookie.value.length() {
        let code = cookie.value[i] as integer
        if code < 32 or code == 127 then {
            return Result.error(problem: nethttp_invalid("http: invalid Cookie.Value"))
        }
        i += 1
    }
    let valid = http.valid_header_value(cookie.path)
    if not valid then {
        return Result.error(problem: nethttp_invalid("http: invalid Cookie.Path"))
    }
    if not http.valid_header_value(cookie.domain) then {
        return Result.error(problem: nethttp_invalid("http: invalid Cookie.Domain"))
    }
    if cookie.max_age < 0 and cookie.max_age != -1 then {
        return Result.error(problem: nethttp_invalid("http: invalid Cookie.MaxAge"))
    }
    return Result.ok(value: ())
}

function nethttp_cookie_quote_value(value: string) -> string {
    let mutable needs_quote = false
    let mutable i = 0
    while i < value.length() {
        let code = value[i] as integer
        if code == 32 or code == 34 or code == 44 or code == 59 or code == 92 or code < 33 or code == 127 then {
            needs_quote = true
            break
        }
        i += 1
    }
    if not needs_quote then { return value }
    let mutable out = new_string_builder()
    out.append_char('"')
    i = 0
    while i < value.length() {
        let ch = value[i]
        if ch == '"' or ch == '\\' then {
            out.append_char('\\')
            out.append_char(ch)
        } else if (ch as integer) >= 32 and (ch as integer) < 127 then {
            out.append_char(ch)
        }
        i += 1
    }
    out.append_char('"')
    return out.to_string()
}

function nethttp_cookie_string(cookie: NethttpCookie) -> string {
    let mutable out = new_string_builder()
    if cookie.name.length() == 0 then { return "" }
    out.append(cookie.name)
    out.append("=")
    out.append(nethttp_cookie_quote_value(cookie.value))
    if cookie.path.length() > 0 then {
        out.append("; Path=")
        out.append(cookie.path)
    }
    if cookie.domain.length() > 0 then {
        out.append("; Domain=")
        out.append(cookie.domain)
    }
    let mutable expires = cookie.expires
    if expires.length() == 0 and cookie.raw_expires.length() > 0 then {
        expires = cookie.raw_expires
    }
    if expires.length() > 0 then {
        out.append("; Expires=")
        out.append(expires)
    }
    if cookie.max_age > 0 then {
        out.append("; Max-Age=")
        out.append(string(cookie.max_age))
    } else if cookie.max_age < 0 then {
        out.append("; Max-Age=0")
    }
    if cookie.http_only then { out.append("; HttpOnly") }
    if cookie.secure then { out.append("; Secure") }
    if cookie.partitioned then { out.append("; Partitioned") }
    let site = nethttp_same_site_text(cookie.same_site)
    if site.length() > 0 then {
        out.append("; SameSite=")
        out.append(site)
    }
    return out.to_string()
}

function nethttp_unquote_cookie_value(text: string) -> (string, boolean) {
    if text.length() >= 2 and text[0] == '"' and text[text.length() - 1] == '"' then {
        let mutable out = new_string_builder()
        let mutable i = 1
        while i < text.length() - 1 {
            let ch = text[i]
            if ch == '\\' and i + 1 < text.length() - 1 then {
                i += 1
                out.append_char(text[i])
            } else {
                out.append_char(ch)
            }
            i += 1
        }
        return (out.to_string(), true)
    }
    return (text, false)
}

function nethttp_parse_cookie(line: string) -> Result<[NethttpCookie], Error> {
    let mutable out: [NethttpCookie] = []
    if strings.trim(line).length() == 0 then {
        return Result.error(problem: nethttp_invalid("http: invalid Cookie header"))
    }
    let parts = strings.split(line, ";")
    let mutable i = 0
    while i < parts.length() {
        let part = strings.trim(parts[i])
        if part.length() > 0 then {
            let eq = strings.find(part, "=")
            when eq is {
                Option.some(value: pos) => {
                    let name = strings.trim(part[from 0 until pos])
                    let raw_value = strings.trim(part[from pos + 1 until part.length()])
                    if name.length() == 0 or not http.valid_token(name) then {
                        return Result.error(problem: nethttp_invalid("http: invalid Cookie.Name"))
                    }
                    let (value, quoted) = nethttp_unquote_cookie_value(raw_value)
                    let mutable cookie = nethttp_cookie_new(name, value)
                    cookie.quoted = quoted
                    cookie.raw = part
                    out.push(cookie)
                }
                Option.none => {
                    return Result.error(problem: nethttp_invalid("http: invalid cookie"))
                }
            }
        }
        i += 1
    }
    return Result.ok(value: out)
}

function nethttp_parse_same_site(text: string) -> NethttpSameSite {
    let lower = strings.to_ascii_lower(text)
    if lower == "lax" then { return NethttpSameSite.same_site_lax }
    if lower == "strict" then { return NethttpSameSite.same_site_strict }
    if lower == "none" then { return NethttpSameSite.same_site_none }
    return NethttpSameSite.same_site_default
}

function nethttp_parse_set_cookie(line: string) -> Result<NethttpCookie, Error> {
    let parts = strings.split(line, ";")
    if parts.length() == 0 then {
        return Result.error(problem: nethttp_invalid("http: invalid Set-Cookie header"))
    }
    let first = strings.trim(parts[0])
    let eq = strings.find(first, "=")
    when eq is {
        Option.some(value: pos) => {
            let name = strings.trim(first[from 0 until pos])
            let raw_value = strings.trim(first[from pos + 1 until first.length()])
            if name.length() == 0 or not http.valid_token(name) then {
                return Result.error(problem: nethttp_invalid("http: invalid Cookie.Name"))
            }
            let (value, quoted) = nethttp_unquote_cookie_value(raw_value)
            let mutable cookie = nethttp_cookie_new(name, value)
            cookie.quoted = quoted
            cookie.raw = line
            let mutable i = 1
            while i < parts.length() {
                let part = strings.trim(parts[i])
                if part.length() > 0 then {
                    let aeq = strings.find(part, "=")
                    when aeq is {
                        Option.some(value: apos) => {
                            let attr = strings.to_ascii_lower(strings.trim(part[from 0 until apos]))
                            let attr_value = strings.trim(part[from apos + 1 until part.length()])
                            if attr == "path" then {
                                cookie.path = attr_value
                            } else if attr == "domain" then {
                                cookie.domain = attr_value
                            } else if attr == "expires" then {
                                cookie.expires = attr_value
                                cookie.raw_expires = attr_value
                            } else if attr == "max-age" then {
                                let parsed = parse.integer(attr_value)
                                when parsed is {
                                    Result.ok(value: seconds) => { cookie.max_age = seconds }
                                    Result.error(problem: e) => { cookie.unparsed.push(part) }
                                }
                            } else if attr == "samesite" then {
                                cookie.same_site = nethttp_parse_same_site(attr_value)
                            } else {
                                cookie.unparsed.push(part)
                            }
                        }
                        Option.none => {
                            let attr = strings.to_ascii_lower(part)
                            if attr == "secure" then {
                                cookie.secure = true
                            } else if attr == "httponly" then {
                                cookie.http_only = true
                            } else if attr == "partitioned" then {
                                cookie.partitioned = true
                            } else {
                                cookie.unparsed.push(part)
                            }
                        }
                    }
                }
                i += 1
            }
            return Result.ok(value: cookie)
        }
        Option.none => {
            return Result.error(problem: nethttp_invalid("http: invalid Set-Cookie header"))
        }
    }
    return Result.error(problem: nethttp_invalid("http: invalid Set-Cookie header"))
}

function nethttp_cookie_to_jar_cookie(cookie: NethttpCookie) -> CookieJarCookie {
    let mutable expires = cookie.expires
    if expires.length() == 0 then { expires = cookie.raw_expires }
    let host_only = cookie.domain.length() == 0
    return CookieJarCookie(
        name: cookie.name,
        value: cookie.value,
        domain: cookie.domain,
        path: cookie.path,
        secure: cookie.secure,
        http_only: cookie.http_only,
        expires: expires,
        max_age: cookie.max_age,
        host_only: host_only)
}

function nethttp_cookie_from_jar_cookie(cookie: CookieJarCookie) -> NethttpCookie {
    let mutable result = nethttp_cookie_new(cookie.name, cookie.value)
    result.path = cookie.path
    result.domain = cookie.domain
    result.secure = cookie.secure
    result.http_only = cookie.http_only
    result.expires = cookie.expires
    result.raw_expires = cookie.expires
    result.max_age = cookie.max_age
    return result
}

function nethttp_new_cookie_jar() -> NethttpCookieJar {
    return NethttpCookieJar(jar: cookiejar.new_jar())
}

function nethttp_cookie_jar_cookies(jar: NethttpCookieJar, url: NeturlUrl) -> [NethttpCookie] {
    let base = neturl.to_url(url)
    let raw = cookiejar.jar_cookies(jar.jar, base)
    let mutable out: [NethttpCookie] = []
    let mutable i = 0
    while i < raw.length() {
        out.push(nethttp_cookie_from_jar_cookie(raw[i]))
        i += 1
    }
    return out
}

function nethttp_cookie_jar_set_cookies(mutable jar: NethttpCookieJar, url: NeturlUrl, cookies: [NethttpCookie]) {
    let base = neturl.to_url(url)
    let mutable converted: [CookieJarCookie] = []
    let mutable i = 0
    while i < cookies.length() {
        converted.push(nethttp_cookie_to_jar_cookie(cookies[i]))
        i += 1
    }
    cookiejar.jar_set_cookies(jar.jar, base, converted)
}

// ------------------------------------------------------------- response writer

function nethttp_new_response_writer() -> NethttpResponseWriter {
    return NethttpResponseWriter(
        header: http.headers(),
        status_code: 200,
        wrote_header: false,
        body: bytes.new(),
        flushed: false,
        hijacked: false,
        full_duplex: false,
        stream_handle: 0,
        tls_conn: Option.none,
        sent_header: false,
        close_after: true,
        read_deadline_ms: 0,
        write_deadline_ms: 0,
        headers_sent_chunked: false,
        head_only: false,
        http10: false,
        buffered: bytes.new())
}

function nethttp_new_stream_writer(stream: TcpStream, head_only: boolean) -> NethttpResponseWriter {
    let mutable writer = nethttp_new_response_writer()
    writer.stream_handle = stream.handle
    writer.head_only = head_only
    writer.close_after = true
    return writer
}

function nethttp_new_tls_stream_writer(conn: TlsConn, head_only: boolean) -> NethttpResponseWriter {
    let mutable writer = nethttp_new_response_writer()
    writer.stream_handle = conn.stream.handle
    writer.tls_conn = Option.some(value: conn)
    writer.head_only = head_only
    writer.close_after = true
    return writer
}

function nethttp_response_writer_header(writer: NethttpResponseWriter) -> HttpHeaders {
    return writer.header
}

function nethttp_response_writer_set_header(mutable writer: NethttpResponseWriter, name: string, value: string) -> Result<unit, Error> {
    when http.headers_set(writer.header, name, value) is {
        Result.ok(value: updated) => {
            writer.header = updated
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_response_writer_add_header(mutable writer: NethttpResponseWriter, name: string, value: string) -> Result<unit, Error> {
    when http.headers_add(writer.header, name, value) is {
        Result.ok(value: updated) => {
            writer.header = updated
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_response_writer_write_header(mutable writer: NethttpResponseWriter, code: integer) {
    if writer.wrote_header then { return }
    let mutable status = code
    if status < 100 or status > 999 then { status = 200 }
    writer.status_code = status
    writer.wrote_header = true
}

function nethttp_response_writer_write(mutable writer: NethttpResponseWriter, data: Bytes) -> Result<integer, Error> {
    if writer.hijacked then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, "http: response writer hijacked"))
    }
    if not writer.wrote_header then {
        nethttp_response_writer_write_header(writer, 200)
    }
    bytes.append_bytes(writer.body, data)
    return Result.ok(value: bytes.length(data))
}

function nethttp_response_writer_write_string(mutable writer: NethttpResponseWriter, text: string) -> Result<integer, Error> {
    return nethttp_response_writer_write(writer, bytes.from_string(text))
}

function nethttp_send_stream_bytes(stream_handle: integer, data: Bytes) -> Result<unit, Error> {
    let stream = TcpStream(handle: stream_handle)
    when network.stream_write_all(stream, data) is {
        Result.ok(value: count) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_send_writer_bytes(writer: NethttpResponseWriter, data: Bytes) -> Result<unit, Error> {
    when writer.tls_conn is {
        Option.some(value: conn) => {
            let mutable tls_conn = conn
            when tls.conn_write(tls_conn, data) is {
                Result.ok(value: count) => { return Result.ok(value: ()) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Option.none => {
            return nethttp_send_stream_bytes(writer.stream_handle, data)
        }
    }
}

function nethttp_chunk_header(length: integer) -> Bytes {
    let hex = nethttp_hex_lower(length)
    return bytes.from_string(hex + "\r\n")
}

function nethttp_hex_lower(value: integer) -> string {
    if value == 0 then { return "0" }
    let digits = "0123456789abcdef"
    let mutable out = new_string_builder()
    let mutable n = value
    let mutable buf: [character] = []
    while n > 0 {
        let d = n % 16
        buf.push(digits[d])
        n = n / 16
    }
    let mutable i = buf.length() - 1
    while i >= 0 {
        out.append_char(buf[i])
        i -= 1
    }
    return out.to_string()
}

function nethttp_writer_status_line(writer: NethttpResponseWriter) -> string {
    let mutable reason = nethttp_status_text(writer.status_code)
    if reason.length() == 0 then { reason = "status code " + string(writer.status_code) }
    return "HTTP/1.1 " + string(writer.status_code) + " " + reason + "\r\n"
}

function nethttp_status_allows_body(code: integer) -> boolean {
    if code >= 100 and code < 200 then { return false }
    if code == 204 or code == 304 then { return false }
    return true
}

function nethttp_writer_header_bytes(writer: NethttpResponseWriter, chunked: boolean) -> Result<Bytes, Error> {
    let mutable headers = http.headers_clone(writer.header)
    if not http.headers_has(headers, "Date") then {
        when http.headers_add(headers, "Date", nethttp_format_time(time.now_utc())) is {
            Result.ok(value: h) => { headers = h }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let body_allowed = nethttp_status_allows_body(writer.status_code)
    let send_chunked = chunked and body_allowed and not writer.head_only
    if not body_allowed then {
        headers = http.headers_remove(headers, "Transfer-Encoding")
        headers = http.headers_remove(headers, "Content-Length")
    } else if send_chunked then {
        when http.headers_set(headers, "Transfer-Encoding", "chunked") is {
            Result.ok(value: h) => { headers = h }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        headers = http.headers_remove(headers, "Content-Length")
    } else if writer.http10 and writer.flushed then {
        // An HTTP/1.0 flush is close-delimited: the final body length is not
        // known yet, so do not advertise a premature Content-Length.
        headers = http.headers_remove(headers, "Content-Length")
    } else {
        if not http.headers_has(headers, "Content-Length") then {
            let length = bytes.length(writer.body)
            when http.headers_add(headers, "Content-Length", string(length)) is {
                Result.ok(value: h) => { headers = h }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
    if writer.close_after then {
        if not nethttp_header_token_present(headers, "Connection", "close") then {
            when http.headers_set(headers, "Connection", "close") is {
                Result.ok(value: h) => { headers = h }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    } else if writer.http10 then {
        if not nethttp_header_token_present(headers, "Connection", "keep-alive") then {
            when http.headers_set(headers, "Connection", "keep-alive") is {
                Result.ok(value: h) => { headers = h }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
    let mutable out = new_string_builder()
    out.append(nethttp_writer_status_line(writer))
    let mutable i = 0
    while i < headers.items.length() {
        let item = headers.items[i]
        out.append(item.name)
        out.append(": ")
        out.append(item.value)
        out.append("\r\n")
        i += 1
    }
    out.append("\r\n")
    return Result.ok(value: bytes.from_string(out.to_string()))
}

function nethttp_flush(mutable writer: NethttpResponseWriter) -> Result<unit, Error> {
    if writer.hijacked then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, "http: response writer hijacked"))
    }
    if not writer.wrote_header then {
        nethttp_response_writer_write_header(writer, 200)
    }
    writer.flushed = true
    if writer.stream_handle == 0 then {
        return Result.ok(value: ())
    }
    let body_allowed = nethttp_status_allows_body(writer.status_code)
    let mutable use_chunked = body_allowed and not writer.head_only
    if writer.http10 then {
        // HTTP/1.0 has no chunked transfer coding; use a close-delimited
        // response instead of emitting HTTP/1.1 chunk framing.
        use_chunked = false
        writer.close_after = true
    }
    if not writer.sent_header then {
        let header_bytes = nethttp_writer_header_bytes(writer, use_chunked)
        when header_bytes is {
            Result.ok(value: data) => {
                when nethttp_send_writer_bytes(writer, data) is {
                    Result.ok(value: _) => {
                        writer.sent_header = true
                        writer.headers_sent_chunked = use_chunked
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if bytes.length(writer.body) > 0 and body_allowed and not writer.head_only then {
        if use_chunked then {
            let chunk = bytes.new()
            bytes.append_bytes(chunk, nethttp_chunk_header(bytes.length(writer.body)))
            bytes.append_bytes(chunk, writer.body)
            bytes.append_string(chunk, "\r\n")
            bytes.clear(writer.body)
            when nethttp_send_writer_bytes(writer, chunk) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else {
            let raw_body = bytes.copy(writer.body)
            bytes.clear(writer.body)
            when nethttp_send_writer_bytes(writer, raw_body) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    } else {
        bytes.clear(writer.body)
    }
    return Result.ok(value: ())
}

function nethttp_response_writer_result(writer: NethttpResponseWriter) -> NethttpResponse {
    let mutable headers = http.headers_clone(writer.header)
    if not http.headers_has(headers, "Content-Length") then {
        when http.headers_add(headers, "Content-Length", string(bytes.length(writer.body))) is {
            Result.ok(value: h) => { headers = h }
            Result.error(problem: e) => { }
        }
    }
    let mutable reason = nethttp_status_text(writer.status_code)
    if reason.length() == 0 then { reason = "status code " + string(writer.status_code) }
    return NethttpResponse(
        status: string(writer.status_code) + " " + reason,
        status_code: writer.status_code,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: headers,
        body: bytes.copy(writer.body),
        content_length: bytes.length(writer.body),
        transfer_encoding: [],
        close: true,
        uncompressed: false,
        trailer: http.headers(),
        request: Option.none,
        tls: Option.none)
}

function nethttp_response_writer_finish(mutable writer: NethttpResponseWriter) -> Result<unit, Error> {
    if writer.stream_handle == 0 or writer.hijacked then {
        return Result.ok(value: ())
    }
    if writer.sent_header and writer.headers_sent_chunked then {
        return nethttp_send_writer_bytes(writer, bytes.from_string("0\r\n\r\n"))
    }
    if writer.sent_header then {
        return Result.ok(value: ())
    }
    let header_result = nethttp_writer_header_bytes(writer, false)
    let mutable payload = bytes.new()
    when header_result is {
        Result.ok(value: data) => { bytes.append_bytes(payload, data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not writer.head_only and nethttp_status_allows_body(writer.status_code) then {
        bytes.append_bytes(payload, writer.body)
    }
    return nethttp_send_writer_bytes(writer, payload)
}

function nethttp_hijack(writer: NethttpResponseWriter) -> Result<NethttpHijacked, Error> {
    if writer.hijacked or writer.stream_handle == 0 then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, "http: hijack not supported"))
    }
    let mutable active_writer = writer
    active_writer.hijacked = true
    return Result.ok(value: NethttpHijacked(stream: TcpStream(handle: active_writer.stream_handle), buffered: bytes.copy(active_writer.buffered)))
}

function nethttp_hijacker(writer: NethttpResponseWriter) -> NethttpHijacker {
    return NethttpHijacker(writer: writer)
}

function nethttp_hijacker_hijack(hijacker: NethttpHijacker) -> Result<NethttpHijacked, Error> {
    return nethttp_hijack(hijacker.writer)
}

function nethttp_close_notifier(writer: NethttpResponseWriter) -> NethttpCloseNotifier {
    return NethttpCloseNotifier(writer: writer, closed: false)
}

function nethttp_close_notify(notifier: NethttpCloseNotifier) -> Channel<boolean> {
    let channel_value = Channel<boolean>()
    if notifier.closed then {
        channel_value.send(true)
    }
    return channel_value
}

// ------------------------------------------------------------- time formatting

function nethttp_format_time(dt: DateTime) -> string {
    let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    let weekday = time.weekday(dt)
    let mutable out = new_string_builder()
    out.append(weekdays[weekday])
    out.append(", ")
    out.append(strings.pad_left(string(dt.day), 2, "0"))
    out.append(" ")
    out.append(months[dt.month - 1])
    out.append(" ")
    out.append(string(dt.year))
    out.append(" ")
    out.append(strings.pad_left(string(dt.hour), 2, "0"))
    out.append(":")
    out.append(strings.pad_left(string(dt.minute), 2, "0"))
    out.append(":")
    out.append(strings.pad_left(string(dt.second), 2, "0"))
    out.append(" GMT")
    return out.to_string()
}

function nethttp_month_number(text: string) -> integer {
    let lower = strings.to_ascii_lower(text)
    if lower == "jan" then { return 1 }
    if lower == "feb" then { return 2 }
    if lower == "mar" then { return 3 }
    if lower == "apr" then { return 4 }
    if lower == "may" then { return 5 }
    if lower == "jun" then { return 6 }
    if lower == "jul" then { return 7 }
    if lower == "aug" then { return 8 }
    if lower == "sep" then { return 9 }
    if lower == "oct" then { return 10 }
    if lower == "nov" then { return 11 }
    if lower == "dec" then { return 12 }
    return 0
}

function nethttp_parse_clock_token(text: string) -> Option<(integer, integer, integer)> {
    let parts = strings.split(text, ":")
    if parts.length() != 3 then { return Option.none }
    let h = parse.integer(parts[0])
    let m = parse.integer(parts[1])
    let s = parse.integer(parts[2])
    when h is {
        Result.ok(value: hv) => {
            when m is {
                Result.ok(value: mv) => {
                    when s is {
                        Result.ok(value: sv) => { return Option.some(value: (hv, mv, sv)) }
                        Result.error(problem: e) => { return Option.none }
                    }
                    return Option.none
                }
                Result.error(problem: e) => { return Option.none }
            }
        }
        Result.error(problem: e) => { return Option.none }
    }
    return Option.none
}

function nethttp_parse_time(text: string) -> Result<DateTime, Error> {
    let trimmed = strings.trim(text)
    // RFC 1123 / TimeFormat: "Mon, 02 Jan 2006 15:04:05 GMT"
    let mutable work = trimmed
    let comma = strings.find(work, ",")
    when comma is {
        Option.some(value: cpos) => {
            let day_part = strings.trim(work[from cpos + 1 until work.length()])
            let tokens = strings.fields(day_part)
            if tokens.length() >= 4 then {
                let day_r = parse.integer(tokens[0])
                let month = nethttp_month_number(tokens[1])
                let year_r = parse.integer(tokens[2])
                let clock = nethttp_parse_clock_token(tokens[3])
                when day_r is {
                    Result.ok(value: day) => {
                        when year_r is {
                            Result.ok(value: year_value) => {
                                when clock is {
                                    Option.some(value: hms) => {
                                        let (hour, minute, second) = hms
                                        if month > 0 then {
                                            let date_r = time.date(year_value, month, day, hour, minute, second, 0, 0)
                                            when date_r is {
                                                Result.ok(value: dt) => { return Result.ok(value: dt) }
                                                Result.error(problem: e) => { return Result.error(problem: e) }
                                            }
                                        }
                                    }
                                    Option.none => { }
                                }
                            }
                            Result.error(problem: e) => { }
                        }
                    }
                    Result.error(problem: e) => { }
                }
            }
        }
        Option.none => { }
    }
    // RFC 850: "Monday, 02-Jan-06 15:04:05 MST" handled above fails because day token has dashes; try pattern.
    let tokens = strings.fields(trimmed)
    if tokens.length() >= 3 then {
        let date_parts = strings.split(tokens[1], "-")
        if date_parts.length() == 3 then {
            let day_r = parse.integer(date_parts[0])
            let month = nethttp_month_number(date_parts[1])
            let year_r = parse.integer(date_parts[2])
            let clock = nethttp_parse_clock_token(tokens[2])
            when day_r is {
                Result.ok(value: day) => {
                    when year_r is {
                        Result.ok(value: short_year) => {
                            let mutable year_value = short_year
                            if year_value < 100 then {
                                if year_value >= 69 then { year_value += 1900 } else { year_value += 2000 }
                            }
                            when clock is {
                                Option.some(value: hms) => {
                                    let (hour, minute, second) = hms
                                    if month > 0 then {
                                        let date_r = time.date(year_value, month, day, hour, minute, second, 0, 0)
                                        when date_r is {
                                            Result.ok(value: dt) => { return Result.ok(value: dt) }
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                        }
                                    }
                                }
                                Option.none => { }
                            }
                        }
                        Result.error(problem: e) => { }
                    }
                }
                Result.error(problem: e) => { }
            }
        }
    }
    // ANSIC: "Mon Jan _2 15:04:05 2006"
    if tokens.length() >= 5 then {
        let month = nethttp_month_number(tokens[1])
        let day_r = parse.integer(tokens[2])
        let clock = nethttp_parse_clock_token(tokens[3])
        let year_r = parse.integer(tokens[4])
        when day_r is {
            Result.ok(value: day) => {
                when year_r is {
                    Result.ok(value: year_value) => {
                        when clock is {
                            Option.some(value: hms) => {
                                let (hour, minute, second) = hms
                                if month > 0 then {
                                    let date_r = time.date(year_value, month, day, hour, minute, second, 0, 0)
                                    when date_r is {
                                        Result.ok(value: dt) => { return Result.ok(value: dt) }
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                    }
                                }
                            }
                            Option.none => { }
                        }
                    }
                    Result.error(problem: e) => { }
                }
            }
            Result.error(problem: e) => { }
        }
    }
    return Result.error(problem: nethttp_invalid("http: invalid Time header"))
}


// ------------------------------------------------------------- requests

function nethttp_blank_request() -> NethttpRequest {
    return NethttpRequest(
        method: "GET",
        url: neturl.zero(),
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: http.headers(),
        body: bytes.new(),
        get_body: Option.none,
        content_length: 0,
        transfer_encoding: [],
        close: false,
        host: "",
        form: QueryValues(pairs: []),
        post_form: QueryValues(pairs: []),
        multipart_form: Option.none,
        trailer: http.headers(),
        remote_addr: "",
        request_uri: "",
        tls: Option.none,
        cancel: false,
        response: Option.none,
        pattern: "",
        path_values: [],
        context: context.background(),
        body_closed: false,
        form_parsed: false,
        post_form_parsed: false)
}

function nethttp_request_copy(req: NethttpRequest) -> NethttpRequest {
    let mutable values: [(string, string)] = []
    let mutable i = 0
    while i < req.path_values.length() {
        let (k, v) = req.path_values[i]
        values.push((k, v))
        i += 1
    }
    let mutable get_body_copy: Option<function() -> Result<Bytes, Error>> = Option.none
    when req.get_body is {
        Option.some(value: getter) => { get_body_copy = Option.some(value: getter) }
        Option.none => { }
    }
    return NethttpRequest(
        method: req.method,
        url: neturl.url_clone(req.url),
        proto: req.proto,
        proto_major: req.proto_major,
        proto_minor: req.proto_minor,
        header: http.headers_clone(req.header),
        body: bytes.copy(req.body),
        get_body: get_body_copy,
        content_length: req.content_length,
        transfer_encoding: req.transfer_encoding,
        close: req.close,
        host: req.host,
        form: http.query_clone(req.form),
        post_form: http.query_clone(req.post_form),
        multipart_form: req.multipart_form,
        trailer: http.headers_clone(req.trailer),
        remote_addr: req.remote_addr,
        request_uri: req.request_uri,
        tls: req.tls,
        cancel: req.cancel,
        response: req.response,
        pattern: req.pattern,
        path_values: values,
        context: req.context,
        body_closed: req.body_closed,
        form_parsed: req.form_parsed,
        post_form_parsed: req.post_form_parsed)
}

function nethttp_request_from_http(raw: HttpRequest) -> NethttpRequest {
    let mutable req = nethttp_blank_request()
    req.method = raw.method
    req.url = neturl.from_url(raw.url)
    req.header = http.headers_clone(raw.headers)
    req.body = bytes.copy(raw.body)
    req.content_length = bytes.length(raw.body)
    let host_header = nethttp_header_get(raw.headers, "Host")
    if host_header.length() > 0 then {
        req.host = host_header
    } else {
        req.host = raw.url.host
        if raw.url.port > 0 then {
            req.host = req.host + ":" + string(raw.url.port)
        }
    }
    req.request_uri = neturl.request_uri(req.url)
    return req
}

function nethttp_request_to_http(req: NethttpRequest) -> HttpRequest {
    return HttpRequest(
        method: req.method,
        url: neturl.to_url(req.url),
        headers: http.headers_clone(req.header),
        body: bytes.copy(req.body))
}

function nethttp_new_request(method: string, url_text: string, body: Bytes) -> Result<NethttpRequest, Error> {
    return nethttp_new_request_with_context(context.background(), method, url_text, body)
}

function nethttp_new_request_with_context(ctx: Context, method: string, url_text: string, body: Bytes) -> Result<NethttpRequest, Error> {
    let mutable verb = method
    if verb.length() == 0 then { verb = "GET" }
    if not nethttp_valid_method(verb) then {
        return Result.error(problem: nethttp_invalid("net/http: invalid method"))
    }
    let parsed = neturl.parse(url_text)
    let mutable parsed_url = neturl.zero()
    when parsed is {
        Result.ok(value: u) => { parsed_url = u }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable req = nethttp_blank_request()
    req.method = verb
    req.url = parsed_url
    if parsed_url.host.length() > 0 then {
        req.host = parsed_url.host
        if parsed_url.port > 0 then {
            req.host = req.host + ":" + string(parsed_url.port)
        }
    }
    req.body = bytes.copy(body)
    req.content_length = bytes.length(body)
    req.request_uri = neturl.request_uri(parsed_url)
    req.context = ctx
    if bytes.length(body) > 0 then {
        let snapshot = bytes.copy(body)
        req.get_body = Option.some(value: function () -> Result<Bytes, Error> {
            return Result.ok(value: bytes.copy(snapshot))
        })
    }
    return Result.ok(value: req)
}

function nethttp_parse_request_bytes(data: Bytes) -> Result<NethttpRequest, Error> {
    let parsed = http.parse_request(data)
    when parsed is {
        Result.ok(value: raw) => {
            let mutable req = nethttp_request_from_http(raw)
            // Recover the protocol version from the status/request line.
            let mutable i = 0
            let total = bytes.length(data)
            while i + 8 <= total {
                let window = bytes.slice(data, i, i + 8)
                when bytes.to_string(window) is {
                    Result.ok(value: text) => {
                        if text == "HTTP/1.0" then {
                            req.proto = "HTTP/1.0"
                            req.proto_major = 1
                            req.proto_minor = 0
                            break
                        }
                        if text == "HTTP/1.1" then {
                            req.proto = "HTTP/1.1"
                            req.proto_major = 1
                            req.proto_minor = 1
                            break
                        }
                    }
                    Result.error(problem: e) => { }
                }
                i += 1
            }
            let connection = strings.to_ascii_lower(nethttp_header_get(req.header, "Connection"))
            if strings.contains(connection, "close") then { req.close = true }
            return Result.ok(value: req)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_read_request_from_stream(stream: TcpStream, max_header_bytes: integer = 65536, max_body_bytes: integer = 67108864) -> Result<NethttpRequest, Error> {
    let raw = http.read_request_from_stream(stream, max_header_bytes, max_body_bytes)
    when raw is {
        Result.ok(value: http_req) => {
            let mutable req = nethttp_request_from_http(http_req)
            req.proto = "HTTP/1.1"
            req.proto_major = 1
            req.proto_minor = 1
            let connection = strings.to_ascii_lower(nethttp_header_get(req.header, "Connection"))
            if strings.contains(connection, "close") then { req.close = true }
            return Result.ok(value: req)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_query_values_append(base: QueryValues, extra: QueryValues) -> QueryValues {
    let mutable pairs: [HttpHeader] = []
    let mutable i = 0
    while i < base.pairs.length() {
        pairs.push(HttpHeader(name: base.pairs[i].name, value: base.pairs[i].value))
        i += 1
    }
    i = 0
    while i < extra.pairs.length() {
        pairs.push(HttpHeader(name: extra.pairs[i].name, value: extra.pairs[i].value))
        i += 1
    }
    return QueryValues(pairs: pairs)
}

function nethttp_parse_form_body(body: Bytes) -> Result<QueryValues, Error> {
    if bytes.length(body) == 0 then {
        return Result.ok(value: QueryValues(pairs: []))
    }
    when bytes.to_string(body) is {
        Result.ok(value: text) => {
            let parsed = http.query_parse(text)
            when parsed is {
                Result.ok(value: values) => { return Result.ok(value: values) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Result.error(problem: e) => {
            return Result.error(problem: nethttp_invalid("http: invalid form body"))
        }
    }
}

function nethttp_request_parse_form(mutable req: NethttpRequest) -> Result<unit, Error> {
    if req.form_parsed then { return Result.ok(value: ()) }
    let query_result = http.query_parse(req.url.query)
    let mutable query_values = QueryValues(pairs: [])
    when query_result is {
        Result.ok(value: values) => { query_values = values }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable post_values = QueryValues(pairs: [])
    let method = strings.to_ascii_upper(req.method)
    if method == "POST" or method == "PUT" or method == "PATCH" then {
        let content_type = strings.to_ascii_lower(nethttp_header_get(req.header, "Content-Type"))
        let is_form = strings.starts_with(content_type, "application/x-www-form-urlencoded")
        if is_form or content_type.length() == 0 then {
            let body_values = nethttp_parse_form_body(req.body)
            when body_values is {
                Result.ok(value: values) => { post_values = values }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
    req.form = nethttp_query_values_append(query_values, post_values)
    req.post_form = post_values
    req.form_parsed = true
    req.post_form_parsed = true
    return Result.ok(value: ())
}

function nethttp_query_first(values: QueryValues, key: string) -> string {
    let all = http.query_get_all(values, key)
    if all.length() == 0 then { return "" }
    return all[0]
}

function nethttp_request_form_value(mutable req: NethttpRequest, key: string) -> string {
    let parsed = nethttp_request_parse_form(req)
    when parsed is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return "" }
    }
    return nethttp_query_first(req.form, key)
}

function nethttp_request_post_form_value(mutable req: NethttpRequest, key: string) -> string {
    let parsed = nethttp_request_parse_form(req)
    when parsed is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return "" }
    }
    return nethttp_query_first(req.post_form, key)
}

function nethttp_multipart_boundary(content_type: string) -> Option<string> {
    let lower = strings.to_ascii_lower(content_type)
    if not strings.starts_with(lower, "multipart/") then {
        return Option.none
    }
    let semi = strings.find(content_type, ";")
    when semi is {
        Option.some(value: pos) => {
            let rest = content_type[from pos + 1 until content_type.length()]
            let params = strings.split(rest, ";")
            let mutable i = 0
            while i < params.length() {
                let param = strings.trim(params[i])
                let eq = strings.find(param, "=")
                when eq is {
                    Option.some(value: epos) => {
                        let name = strings.to_ascii_lower(strings.trim(param[from 0 until epos]))
                        if name == "boundary" then {
                            let mutable value_text = strings.trim(param[from epos + 1 until param.length()])
                            if value_text.length() >= 2 and value_text[0] == '"' and value_text[value_text.length() - 1] == '"' then {
                                value_text = value_text[from 1 until value_text.length() - 1]
                            }
                            if value_text.length() > 0 then {
                                return Option.some(value: value_text)
                            }
                        }
                    }
                    Option.none => { }
                }
                i += 1
            }
        }
        Option.none => { }
    }
    return Option.none
}

function nethttp_request_multipart_reader(req: NethttpRequest) -> Result<MultipartReader, Error> {
    let content_type = nethttp_header_get(req.header, "Content-Type")
    let boundary = nethttp_multipart_boundary(content_type)
    when boundary is {
        Option.some(value: b) => {
            return Result.ok(value: multipart.new_reader(b, req.body))
        }
        Option.none => {
            return Result.error(problem: nethttp_verify_sentinel("http: no multipart boundary param in Content-Type"))
        }
    }
}

function nethttp_request_parse_multipart_form(mutable req: NethttpRequest, max_memory: integer) -> Result<unit, Error> {
    when req.multipart_form is {
        Option.some(value: existing) => { return Result.ok(value: ()) }
        Option.none => { }
    }
    let content_type = nethttp_header_get(req.header, "Content-Type")
    let boundary = nethttp_multipart_boundary(content_type)
    let mutable boundary_text = ""
    when boundary is {
        Option.some(value: b) => { boundary_text = b }
        Option.none => {
            return Result.error(problem: nethttp_verify_sentinel("http: no multipart boundary param in Content-Type"))
        }
    }
    let mutable reader = multipart.new_reader(boundary_text, req.body)
    let form_result = multipart.reader_read_form(reader, max_memory)
    when form_result is {
        Result.ok(value: form) => {
            req.multipart_form = Option.some(value: form)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_request_form_file(mutable req: NethttpRequest, key: string) -> Result<Option<(MultipartFile, MultipartFileHeader)>, Error> {
    let parsed = nethttp_request_parse_multipart_form(req, 33554432)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    when req.multipart_form is {
        Option.some(value: form) => {
            if key in form.files then {
                let headers = form.files[key]
                if headers.length() > 0 then {
                    let header = headers[0]
                    let opened = multipart.file_header_open(header)
                    when opened is {
                        Result.ok(value: file) => {
                            return Result.ok(value: Option.some(value: (file, header)))
                        }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
            }
            return Result.ok(value: Option.none)
        }
        Option.none => { return Result.ok(value: Option.none) }
    }
    return Result.ok(value: Option.none)
}

function nethttp_parse_cookie_header_tolerant(line: string) -> [NethttpCookie] {
    let mutable out: [NethttpCookie] = []
    let parts = strings.split(line, ";")
    let mutable i = 0
    while i < parts.length() {
        let part = strings.trim(parts[i])
        if part.length() > 0 then {
            let eq = strings.find(part, "=")
            when eq is {
                Option.some(value: pos) => {
                    let name = strings.trim(part[from 0 until pos])
                    let raw_value = strings.trim(part[from pos + 1 until part.length()])
                    if name.length() > 0 and http.valid_token(name) then {
                        let (value, quoted) = nethttp_unquote_cookie_value(raw_value)
                        let mutable cookie = nethttp_cookie_new(name, value)
                        cookie.quoted = quoted
                        cookie.raw = part
                        out.push(cookie)
                    }
                }
                Option.none => { }
            }
        }
        i += 1
    }
    return out
}

function nethttp_request_cookies(req: NethttpRequest) -> [NethttpCookie] {
    let mutable out: [NethttpCookie] = []
    let mutable i = 0
    while i < req.header.items.length() {
        let item = req.header.items[i]
        if strings.to_ascii_lower(item.name) == "cookie" then {
            let parsed = nethttp_parse_cookie_header_tolerant(item.value)
            let mutable j = 0
            while j < parsed.length() {
                out.push(parsed[j])
                j += 1
            }
        }
        i += 1
    }
    return out
}

function nethttp_request_cookie(req: NethttpRequest, name: string) -> Result<NethttpCookie, Error> {
    let cookies = nethttp_request_cookies(req)
    let mutable i = 0
    while i < cookies.length() {
        if cookies[i].name == name then {
            return Result.ok(value: cookies[i])
        }
        i += 1
    }
    return Result.error(problem: nethttp_verify_sentinel("http: named cookie not present"))
}

function nethttp_request_cookies_named(req: NethttpRequest, name: string) -> [NethttpCookie] {
    let cookies = nethttp_request_cookies(req)
    let mutable out: [NethttpCookie] = []
    let mutable i = 0
    while i < cookies.length() {
        if cookies[i].name == name then { out.push(cookies[i]) }
        i += 1
    }
    return out
}

function nethttp_request_add_cookie(mutable req: NethttpRequest, cookie: NethttpCookie) -> Result<unit, Error> {
    let mutable value = cookie.name + "=" + nethttp_cookie_quote_value(cookie.value)
    let existing = nethttp_header_get(req.header, "Cookie")
    if existing.length() > 0 then { value = existing + "; " + value }
    let updated = http.headers_set(req.header, "Cookie", value)
    when updated is {
        Result.ok(value: headers) => {
            req.header = headers
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_request_basic_auth(req: NethttpRequest) -> (string, string, boolean) {
    let header = nethttp_header_get(req.header, "Authorization")
    if not strings.starts_with(header, "Basic ") then {
        return ("", "", false)
    }
    let payload = header[from 6 until header.length()]
    when base64.decode(payload) is {
        Result.ok(value: raw) => {
            when bytes.to_string(raw) is {
                Result.ok(value: text) => {
                    let colon = strings.find(text, ":")
                    when colon is {
                        Option.some(value: pos) => {
                            let username = text[from 0 until pos]
                            let password = text[from pos + 1 until text.length()]
                            return (username, password, true)
                        }
                        Option.none => { return ("", "", false) }
                    }
                }
                Result.error(problem: e) => { return ("", "", false) }
            }
        }
        Result.error(problem: e) => { return ("", "", false) }
    }
    return ("", "", false)
}

function nethttp_request_set_basic_auth(mutable req: NethttpRequest, username: string, password: string) -> Result<unit, Error> {
    let encoded = base64.encode(bytes.from_string(username + ":" + password))
    let updated = http.headers_set(req.header, "Authorization", "Basic " + encoded)
    when updated is {
        Result.ok(value: headers) => {
            req.header = headers
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_request_referer(req: NethttpRequest) -> string {
    return nethttp_header_get(req.header, "Referer")
}

function nethttp_request_user_agent(req: NethttpRequest) -> string {
    return nethttp_header_get(req.header, "User-Agent")
}

function nethttp_request_proto_at_least(req: NethttpRequest, major: integer, minor: integer) -> boolean {
    if req.proto_major > major then { return true }
    if req.proto_major < major then { return false }
    return req.proto_minor >= minor
}

function nethttp_request_with_context(req: NethttpRequest, ctx: Context) -> NethttpRequest {
    let mutable copy = nethttp_request_copy(req)
    copy.context = ctx
    return copy
}

function nethttp_request_clone(req: NethttpRequest, ctx: Context) -> NethttpRequest {
    let mutable copy = nethttp_request_copy(req)
    copy.context = ctx
    return copy
}

function nethttp_request_context(req: NethttpRequest) -> Context {
    return req.context
}

function nethttp_request_path_value(req: NethttpRequest, name: string) -> string {
    let mutable i = 0
    while i < req.path_values.length() {
        let (key, value) = req.path_values[i]
        if key == name then { return value }
        i += 1
    }
    return ""
}

function nethttp_request_set_path_value(mutable req: NethttpRequest, name: string, value: string) -> unit {
    let mutable i = 0
    while i < req.path_values.length() {
        let (key, existing) = req.path_values[i]
        if key == name then {
            req.path_values[i] = (name, value)
            return ()
        }
        i += 1
    }
    req.path_values.push((name, value))
    return ()
}

function nethttp_request_target(req: NethttpRequest, absolute_form: boolean) -> string {
    if absolute_form then {
        let mutable text = neturl.url_string(req.url)
        let hash = strings.find(text, "#")
        when hash is {
            Option.some(value: pos) => { text = text[from 0 until pos] }
            Option.none => { }
        }
        return text
    }
    let target = neturl.request_uri(req.url)
    if target.length() == 0 then { return "/" }
    return target
}

function nethttp_serialize_request(req: NethttpRequest, absolute_form: boolean, keep_alive: boolean = false) -> Result<Bytes, Error> {
    if not nethttp_valid_method(req.method) then {
        return Result.error(problem: nethttp_invalid("net/http: invalid method"))
    }
    let mutable headers = http.headers_clone(req.header)
    let mutable host_value = req.host
    if host_value.length() == 0 then {
        host_value = req.url.host
        if req.url.port > 0 then {
            host_value = host_value + ":" + string(req.url.port)
        }
    }
    if host_value.length() > 0 then {
        let set_host = http.headers_set(headers, "Host", host_value)
        when set_host is {
            Result.ok(value: h) => { headers = h }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let method_is_bodyless = req.method == "GET" or req.method == "HEAD" or req.method == "DELETE" or req.method == "CONNECT" or req.method == "OPTIONS" or req.method == "TRACE"
    if not method_is_bodyless or bytes.length(req.body) > 0 then {
        if not http.headers_has(headers, "Content-Length") and not http.headers_has(headers, "Transfer-Encoding") then {
            let set_len = http.headers_set(headers, "Content-Length", string(bytes.length(req.body)))
            when set_len is {
                Result.ok(value: h) => { headers = h }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
    if not http.headers_has(headers, "Connection") then {
        if not (keep_alive and (req.proto.length() == 0 or req.proto == "HTTP/1.1")) then {
            let mutable connection = "close"
            if keep_alive then { connection = "keep-alive" }
            let set_conn = http.headers_set(headers, "Connection", connection)
            when set_conn is {
                Result.ok(value: h) => { headers = h }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
    let valid_headers = http.validate_outgoing_headers(headers)
    when valid_headers is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let mutable proto = req.proto
    if proto.length() == 0 then { proto = "HTTP/1.1" }
    let mutable out = new_string_builder()
    out.append(req.method)
    out.append(" ")
    out.append(nethttp_request_target(req, absolute_form))
    out.append(" ")
    out.append(proto)
    out.append("\r\n")
    let mutable i = 0
    while i < headers.items.length() {
        let item = headers.items[i]
        out.append(item.name)
        out.append(": ")
        out.append(item.value)
        out.append("\r\n")
        i += 1
    }
    out.append("\r\n")
    let result = bytes.from_string(out.to_string())
    bytes.append_bytes(result, req.body)
    return Result.ok(value: result)
}

function nethttp_request_write(req: NethttpRequest, handle: integer) -> Result<unit, Error> {
    let serialized = nethttp_serialize_request(req, false)
    when serialized is {
        Result.ok(value: data) => {
            let stream = TcpStream(handle: handle)
            when network.stream_write_all(stream, data) is {
                Result.ok(value: count) => { return Result.ok(value: ()) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_request_write_proxy(req: NethttpRequest, handle: integer) -> Result<unit, Error> {
    let serialized = nethttp_serialize_request(req, true)
    when serialized is {
        Result.ok(value: data) => {
            let stream = TcpStream(handle: handle)
            when network.stream_write_all(stream, data) is {
                Result.ok(value: count) => { return Result.ok(value: ()) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

// ------------------------------------------------------------- responses

function nethttp_blank_response() -> NethttpResponse {
    return NethttpResponse(
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: http.headers(),
        body: bytes.new(),
        content_length: 0,
        transfer_encoding: [],
        close: false,
        uncompressed: false,
        trailer: http.headers(),
        request: Option.none,
        tls: Option.none)
}

function nethttp_response_from_http(raw: HttpResponse, req: Option<NethttpRequest>) -> NethttpResponse {
    let mutable reason = raw.reason
    if reason.length() == 0 then { reason = nethttp_status_text(raw.status_code) }
    let mutable content_length = bytes.length(raw.body)
    let cl = nethttp_header_get(raw.headers, "Content-Length")
    if cl.length() > 0 then {
        when parse.integer(cl) is {
            Result.ok(value: n) => { content_length = n }
            Result.error(problem: e) => { }
        }
    }
    let connection = strings.to_ascii_lower(nethttp_header_get(raw.headers, "Connection"))
    return NethttpResponse(
        status: string(raw.status_code) + " " + reason,
        status_code: raw.status_code,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: http.headers_clone(raw.headers),
        body: bytes.copy(raw.body),
        content_length: content_length,
        transfer_encoding: [],
        close: strings.contains(connection, "close"),
        uncompressed: false,
        trailer: http.headers(),
        request: req,
        tls: Option.none)
}

function nethttp_response_to_http(resp: NethttpResponse) -> HttpResponse {
    let mutable reason = nethttp_status_text(resp.status_code)
    let status_text = resp.status
    let space = strings.find(status_text, " ")
    when space is {
        Option.some(value: pos) => { reason = status_text[from pos + 1 until status_text.length()] }
        Option.none => { }
    }
    return HttpResponse(
        status_code: resp.status_code,
        reason: reason,
        headers: http.headers_clone(resp.header),
        body: bytes.copy(resp.body))
}

function nethttp_response_cookies(resp: NethttpResponse) -> [NethttpCookie] {
    let mutable out: [NethttpCookie] = []
    let mutable i = 0
    while i < resp.header.items.length() {
        let item = resp.header.items[i]
        if strings.to_ascii_lower(item.name) == "set-cookie" then {
            when nethttp_parse_set_cookie(item.value) is {
                Result.ok(value: cookie) => { out.push(cookie) }
                Result.error(problem: e) => { }
            }
        }
        i += 1
    }
    return out
}

function nethttp_response_location(resp: NethttpResponse) -> Result<NeturlUrl, Error> {
    let location = nethttp_header_get(resp.header, "Location")
    if location.length() == 0 then {
        return Result.error(problem: nethttp_verify_sentinel("http: no Location header in response"))
    }
    when resp.request is {
        Option.some(value: req) => {
            return neturl.parse_url(req.url, location)
        }
        Option.none => {
            return neturl.parse(location)
        }
    }
}

function nethttp_response_proto_at_least(resp: NethttpResponse, major: integer, minor: integer) -> boolean {
    if resp.proto_major > major then { return true }
    if resp.proto_major < major then { return false }
    return resp.proto_minor >= minor
}

function nethttp_serialize_response(resp: NethttpResponse) -> Result<Bytes, Error> {
    let http_resp = nethttp_response_to_http(resp)
    let serialized = http.serialize_response(http_resp)
    when serialized is {
        Result.ok(value: data) => {
            if resp.proto_major == 1 and resp.proto_minor == 0 then {
                let text_result = bytes.to_string(data)
                when text_result is {
                    Result.ok(value: text) => {
                        if strings.starts_with(text, "HTTP/1.1 ") then {
                            let rewritten = "HTTP/1.0 " + text[from 9 until text.length()]
                            return Result.ok(value: bytes.from_string(rewritten))
                        }
                    }
                    Result.error(problem: e) => { }
                }
            }
            return Result.ok(value: data)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_response_write(resp: NethttpResponse, handle: integer) -> Result<unit, Error> {
    let serialized = nethttp_serialize_response(resp)
    when serialized is {
        Result.ok(value: data) => {
            if handle <= 0 then {
                return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, "http: invalid connection handle"))
            }
            let stream = TcpStream(handle: handle)
            when network.stream_write_all(stream, data) is {
                Result.ok(value: count) => { return Result.ok(value: ()) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}


// ------------------------------------------------------------- handlers & mux

record NethttpMuxSelection {
    matched: boolean,
    handler: NethttpHandler,
    pattern: string,
    path_values: [(string, string)],
    allow: [string],
    method_not_allowed: boolean,
}

function nethttp_handler_noop(writer: NethttpResponseWriter, req: NethttpRequest) {
    nethttp_not_found(writer, req)
}

function nethttp_handler_fn(f: NethttpHandlerFunc) -> NethttpHandler {
    return NethttpHandler(serve: f)
}

function nethttp_handler_serve_http(handler: NethttpHandler, writer: NethttpResponseWriter, req: NethttpRequest) {
    let callback = handler.serve
    callback(writer, req)
}

function nethttp_new_serve_mux() -> NethttpServeMux {
    return NethttpServeMux(routes: [])
}

function nethttp_split_route_pattern(pattern: string) -> (string, string, string) {
    let mutable method = ""
    let mutable rest = pattern
    let space = strings.find(pattern, " ")
    when space is {
        Option.some(value: pos) => {
            let maybe_method = pattern[from 0 until pos]
            let after = pattern[from pos + 1 until pattern.length()]
            if maybe_method.length() > 0 and after.length() > 0 and after[0] == '/' then {
                method = maybe_method
                rest = after
            }
        }
        Option.none => { }
    }
    let mutable host = ""
    let mutable path_part = rest
    if rest.length() > 0 and rest[0] != '/' then {
        let slash = strings.find(rest, "/")
        when slash is {
            Option.some(value: pos) => {
                host = rest[from 0 until pos]
                path_part = rest[from pos until rest.length()]
            }
            Option.none => {
                host = rest
                path_part = "/"
            }
        }
    }
    if path_part.length() == 0 then { path_part = "/" }
    return (method, host, path_part)
}

function nethttp_mux_handle(mutable mux: NethttpServeMux, pattern: string, handler: NethttpHandler) -> Result<unit, Error> {
    if pattern.length() == 0 then {
        return Result.error(problem: nethttp_invalid("http: invalid pattern"))
    }
    let (method, host, path_part) = nethttp_split_route_pattern(pattern)
    if path_part.length() == 0 or path_part[0] != '/' then {
        return Result.error(problem: nethttp_invalid("http: invalid pattern"))
    }
    let mutable i = 0
    while i < mux.routes.length() {
        if mux.routes[i].pattern == pattern then {
            mux.routes[i] = NethttpRoute(pattern: pattern, method: method, host: host, path: path_part, handler: handler)
            return Result.ok(value: ())
        }
        i += 1
    }
    mux.routes.push(NethttpRoute(pattern: pattern, method: method, host: host, path: path_part, handler: handler))
    return Result.ok(value: ())
}

function nethttp_mux_handle_func(mutable mux: NethttpServeMux, pattern: string, f: NethttpHandlerFunc) -> Result<unit, Error> {
    return nethttp_mux_handle(mux, pattern, NethttpHandler(serve: f))
}

function nethttp_path_segments(text: string) -> [string] {
    let mutable out: [string] = []
    let parts = strings.split(text, "/")
    let mutable i = 0
    while i < parts.length() {
        if parts[i].length() > 0 then { out.push(parts[i]) }
        i += 1
    }
    return out
}

function nethttp_join_segments(parts: [string], start: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = start
    while i < parts.length() {
        if i > start then { out.append("/") }
        out.append(parts[i])
        i += 1
    }
    return out.to_string()
}

function nethttp_match_route_path(pattern_path: string, request_path: string) -> Option<[(string, string)]> {
    let mutable captures: [(string, string)] = []
    if pattern_path == "/" then {
        return Option.some(value: captures)
    }
    let trailing_slash = pattern_path[pattern_path.length() - 1] == '/'
    let p_segs = nethttp_path_segments(pattern_path)
    let r_segs = nethttp_path_segments(request_path)
    let mutable i = 0
    while i < p_segs.length() {
        let p_seg = p_segs[i]
        if strings.starts_with(p_seg, "{{") and strings.ends_with(p_seg, "}}") then {
            let inner = p_seg[from 1 until p_seg.length() - 1]
            if strings.ends_with(inner, "...") then {
                let name = inner[from 0 until inner.length() - 3]
                let rest_value = nethttp_join_segments(r_segs, i)
                if name.length() > 0 then {
                    captures.push((name, rest_value))
                }
                return Option.some(value: captures)
            }
            if i >= r_segs.length() then { return Option.none }
            if inner.length() == 0 then { return Option.none }
            captures.push((inner, r_segs[i]))
        } else {
            if i >= r_segs.length() then { return Option.none }
            if r_segs[i] != p_seg then { return Option.none }
        }
        i += 1
    }
    if trailing_slash then {
        return Option.some(value: captures)
    }
    if i != r_segs.length() then { return Option.none }
    return Option.some(value: captures)
}

function nethttp_route_specificity(route: NethttpRoute) -> integer {
    let mutable score = 0
    let mutable i = 0
    while i < route.path.length() {
        let ch = route.path[i]
        if ch == '{' then {
            // Skip the wildcard name.
            while i < route.path.length() and route.path[i] != '}' {
                i += 1
            }
        } else if ch != '/' then {
            score += 10
        }
        i += 1
    }
    if not strings.ends_with(route.path, "/") then { score += 1000 }
    if route.method.length() > 0 then { score += 1 }
    if route.host.length() > 0 then { score += 2 }
    return score
}

function nethttp_request_host_only(req: NethttpRequest) -> string {
    let mutable host = strings.to_ascii_lower(req.host)
    if host.length() == 0 then {
        host = strings.to_ascii_lower(req.url.host)
        if req.url.port > 0 then { host = host + ":" + string(req.url.port) }
    }
    return host
}

function nethttp_route_host_matches(route_host: string, req: NethttpRequest) -> boolean {
    if route_host.length() == 0 then { return true }
    let pattern_host = strings.to_ascii_lower(route_host)
    let full = nethttp_request_host_only(req)
    if full == pattern_host then { return true }
    // Compare without port when the pattern has no port.
    if not strings.contains(pattern_host, ":") then {
        let colon = strings.last_index_char(full, ':')
        when colon is {
            Option.some(value: pos) => {
                return full[from 0 until pos] == pattern_host
            }
            Option.none => { return false }
        }
    }
    return false
}

function nethttp_mux_select(mux: NethttpServeMux, req: NethttpRequest) -> NethttpMuxSelection {
    let mutable best_score = -1
    let mutable best_route = NethttpRoute(pattern: "", method: "", host: "", path: "/", handler: NethttpHandler(serve: nethttp_handler_noop))
    let mutable best_values: [(string, string)] = []
    let mutable path_matched = false
    let mutable allowed: [string] = []
    let request_path = req.url.path
    let mutable i = 0
    while i < mux.routes.length() {
        let route = mux.routes[i]
        if nethttp_route_host_matches(route.host, req) then {
            let matched = nethttp_match_route_path(route.path, request_path)
            when matched is {
                Option.some(value: captures) => {
                    if route.method.length() == 0 or route.method == req.method then {
                        let score = nethttp_route_specificity(route)
                        if score > best_score then {
                            best_score = score
                            best_route = route
                            best_values = captures
                        }
                    } else {
                        path_matched = true
                        let mutable exists = false
                        let mutable j = 0
                        while j < allowed.length() {
                            if allowed[j] == route.method then { exists = true }
                            j += 1
                        }
                        if not exists then { allowed.push(route.method) }
                        if route.method == "GET" then {
                            let mutable has_head = false
                            let mutable k = 0
                            while k < allowed.length() {
                                if allowed[k] == "HEAD" then { has_head = true }
                                k += 1
                            }
                            if not has_head then { allowed.push("HEAD") }
                        }
                    }
                }
                Option.none => { }
            }
        }
        i += 1
    }
    if best_score >= 0 then {
        return NethttpMuxSelection(
            matched: true,
            handler: best_route.handler,
            pattern: best_route.pattern,
            path_values: best_values,
            allow: [],
            method_not_allowed: false)
    }
    if path_matched then {
        sort.strings(allowed)
        return NethttpMuxSelection(
            matched: false,
            handler: NethttpHandler(serve: nethttp_handler_noop),
            pattern: "",
            path_values: [],
            allow: allowed,
            method_not_allowed: true)
    }
    return NethttpMuxSelection(
        matched: false,
        handler: NethttpHandler(serve: nethttp_handler_noop),
        pattern: "",
        path_values: [],
        allow: [],
        method_not_allowed: false)
}

function nethttp_mux_not_allowed_handler(methods: [string]) -> NethttpHandler {
    let mutable allow_text = ""
    let mutable i = 0
    while i < methods.length() {
        if i > 0 then { allow_text = allow_text + ", " }
        allow_text = allow_text + methods[i]
        i += 1
    }
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        let set_allow = nethttp_response_writer_set_header(writer, "Allow", allow_text)
        nethttp_error(writer, "Method Not Allowed", 405)
    })
}

function nethttp_mux_handler_for(mux: NethttpServeMux, req: NethttpRequest) -> (NethttpHandler, string) {
    let selection = nethttp_mux_select(mux, req)
    if selection.matched then {
        return (selection.handler, selection.pattern)
    }
    if selection.method_not_allowed then {
        return (nethttp_mux_not_allowed_handler(selection.allow), "")
    }
    return (nethttp_not_found_handler(), "")
}

function nethttp_mux_serve_http(mux: NethttpServeMux, writer: NethttpResponseWriter, req: NethttpRequest) {
    let selection = nethttp_mux_select(mux, req)
    if selection.matched then {
        let mutable next_req = nethttp_request_copy(req)
        next_req.pattern = selection.pattern
        next_req.path_values = selection.path_values
        let callback = selection.handler.serve
        callback(writer, next_req)
        return
    }
    if selection.method_not_allowed then {
        let handler = nethttp_mux_not_allowed_handler(selection.allow)
        let callback = handler.serve
        callback(writer, req)
        return
    }
    let handler = nethttp_not_found_handler()
    let callback = handler.serve
    callback(writer, req)
}

function nethttp_handle(pattern: string, handler: NethttpHandler) -> Result<unit, Error> {
    nethttp_global_init(NETHTTP_GLOBAL)
    return nethttp_mux_handle(NETHTTP_GLOBAL.mux, pattern, handler)
}

function nethttp_handle_func(pattern: string, f: NethttpHandlerFunc) -> Result<unit, Error> {
    return nethttp_handle(pattern, NethttpHandler(serve: f))
}

function nethttp_default_serve_mux() -> NethttpServeMux {
    nethttp_global_init(NETHTTP_GLOBAL)
    return NETHTTP_GLOBAL.mux
}

// ------------------------------------------------------------- middleware & helpers

function nethttp_error(writer: NethttpResponseWriter, message: string, code: integer) {
    let mutable text = message
    if text.length() == 0 then {
        text = nethttp_status_text(code)
    }
    let set_ct = nethttp_response_writer_set_header(writer, "Content-Type", "text/plain; charset=utf-8")
    let set_nosniff = nethttp_response_writer_set_header(writer, "X-Content-Type-Options", "nosniff")
    nethttp_response_writer_write_header(writer, code)
    let body_result = nethttp_response_writer_write_string(writer, text + "\n")
}

function nethttp_not_found(writer: NethttpResponseWriter, req: NethttpRequest) {
    nethttp_error(writer, "404 page not found", 404)
}

function nethttp_not_found_handler() -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        nethttp_not_found(writer, req)
    })
}

function nethttp_redirect(writer: NethttpResponseWriter, req: NethttpRequest, url_text: string, code: integer) {
    let mutable target = url_text
    let parsed = neturl.parse(url_text)
    when parsed is {
        Result.ok(value: u) => {
            if u.scheme.length() == 0 and not strings.starts_with(url_text, "/") then {
                let resolved = neturl.parse_url(req.url, url_text)
                when resolved is {
                    Result.ok(value: full) => { target = nethttp_request_target_path_only(full) }
                    Result.error(problem: e) => { }
                }
            }
        }
        Result.error(problem: e) => { }
    }
    let escaped = neturl.escape_fragment(target)
    let set_loc = nethttp_response_writer_set_header(writer, "Location", escaped)
    let method = strings.to_ascii_upper(req.method)
    let body = "<a href=\"" + nethttp_html_escape_attr(escaped) + "\">" + nethttp_status_text(code) + "</a>.\n\n"
    if method == "GET" or method == "HEAD" then {
        let set_ct = nethttp_response_writer_set_header(writer, "Content-Type", "text/html; charset=utf-8")
        nethttp_response_writer_write_header(writer, code)
        let _ = nethttp_response_writer_write_string(writer, body)
    } else {
        let set_ct = nethttp_response_writer_set_header(writer, "Content-Type", "text/html; charset=utf-8")
        nethttp_response_writer_write_header(writer, code)
    }
}

function nethttp_request_target_path_only(url: NeturlUrl) -> string {
    let mutable out = new_string_builder()
    if url.scheme.length() > 0 then {
        out.append(url.scheme)
        out.append("://")
        out.append(url.host)
        if url.port > 0 then {
            out.append(":")
            out.append(string(url.port))
        }
    }
    out.append(neturl.escaped_path(url))
    if url.force_query or url.query.length() > 0 then {
        out.append("?")
        out.append(url.query)
    }
    out.append("#")
    out.append(neturl.escaped_fragment(url))
    return out.to_string()
}

function nethttp_html_escape_attr(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '&' then {
            out.append("&amp;")
        } else if ch == '<' then {
            out.append("&lt;")
        } else if ch == '>' then {
            out.append("&gt;")
        } else if ch == '"' then {
            out.append("&quot;")
        } else if ch == '\'' then {
            out.append("&#39;")
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function nethttp_redirect_handler(url_text: string, code: integer) -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        nethttp_redirect(writer, req, url_text, code)
    })
}

function nethttp_set_cookie(writer: NethttpResponseWriter, cookie: NethttpCookie) {
    when nethttp_cookie_valid(cookie) is {
        Result.ok(value: _) => {
            let serialized = nethttp_cookie_string(cookie)
            if serialized.length() > 0 then {
                let _ = nethttp_response_writer_add_header(writer, "Set-Cookie", serialized)
            }
        }
        Result.error(problem: e) => { }
    }
}

function nethttp_serve_stripped(writer: NethttpResponseWriter, req: NethttpRequest, prefix: string, next: NethttpHandler) {
    if not strings.starts_with(req.url.path, prefix) then {
        nethttp_not_found(writer, req)
        return
    }
    let mutable rest = req.url.path[from prefix.length() until req.url.path.length()]
    let mutable next_req = nethttp_request_copy(req)
    next_req.url.path = rest
    next_req.request_uri = neturl.request_uri(next_req.url)
    let callback = next.serve
    callback(writer, next_req)
}

function nethttp_strip_prefix(prefix: string, handler: NethttpHandler) -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        nethttp_serve_stripped(writer, req, prefix, handler)
    })
}

function nethttp_serve_timeout(writer: NethttpResponseWriter, req: NethttpRequest, next: NethttpHandler, dt: Duration, msg: string) {
    let start = time.monotonic()
    let callback = next.serve
    callback(writer, req)
    let elapsed = time.since(start)
    if elapsed.nanoseconds > dt.nanoseconds and not writer.wrote_header then {
        let mutable text = msg
        if text.length() == 0 then { text = "Service Unavailable" }
        nethttp_error(writer, text, 503)
    }
}

function nethttp_timeout_handler(handler: NethttpHandler, dt: Duration, msg: string) -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        nethttp_serve_timeout(writer, req, handler, dt, msg)
    })
}

function nethttp_max_bytes_handler(handler: NethttpHandler, n: integer) -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        if req.content_length > n or bytes.length(req.body) > n then {
            nethttp_error(writer, "http: request body too large", 413)
            return
        }
        let callback = handler.serve
        callback(writer, req)
    })
}

function nethttp_allow_query_semicolons(handler: NethttpHandler) -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        let mutable next_req = nethttp_request_copy(req)
        let mutable query = new_string_builder()
        let mutable i = 0
        while i < next_req.url.query.length() {
            let ch = next_req.url.query[i]
            if ch == ';' then {
                query.append_char('&')
            } else {
                query.append_char(ch)
            }
            i += 1
        }
        next_req.url.query = query.to_string()
        let callback = handler.serve
        callback(writer, next_req)
    })
}

function nethttp_new_max_bytes_reader(writer: NethttpResponseWriter, body: Bytes, n: integer) -> NethttpMaxBytesReader {
    return NethttpMaxBytesReader(body: bytes.copy(body), limit: n, offset: 0, exceeded: false, closed: false)
}

function nethttp_max_bytes_reader_error(reader: NethttpMaxBytesReader) -> Option<Error> {
    if reader.exceeded then {
        return Option.some(value: nethttp_kind_error(ErrorKind.invalid_input, "http: request body too large"))
    }
    return Option.none
}

function nethttp_max_bytes_reader_read(mutable reader: NethttpMaxBytesReader, max_bytes: integer) -> Result<Bytes, Error> {
    if reader.closed then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, "http: invalid Read on closed Body"))
    }
    let remaining = bytes.length(reader.body) - reader.offset
    if max_bytes < 0 or max_bytes > remaining then {
        if reader.offset + max_bytes > reader.limit or reader.offset + remaining > reader.limit then {
            reader.exceeded = true
            return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_input, "http: request body too large"))
        }
    }
    let mutable count = max_bytes
    if count < 0 then { count = remaining }
    if count > remaining then { count = remaining }
    if reader.offset + count > reader.limit then {
        reader.exceeded = true
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_input, "http: request body too large"))
    }
    let chunk = bytes.slice(reader.body, reader.offset, reader.offset + count)
    reader.offset += count
    return Result.ok(value: chunk)
}

function nethttp_max_bytes_reader_read_all(mutable reader: NethttpMaxBytesReader) -> Result<Bytes, Error> {
    if reader.closed then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, "http: invalid Read on closed Body"))
    }
    let remaining = bytes.length(reader.body) - reader.offset
    if reader.offset + remaining > reader.limit then {
        reader.exceeded = true
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_input, "http: request body too large"))
    }
    let chunk = bytes.slice(reader.body, reader.offset, bytes.length(reader.body))
    reader.offset = bytes.length(reader.body)
    return Result.ok(value: chunk)
}

function nethttp_max_bytes_reader_close(mutable reader: NethttpMaxBytesReader) {
    reader.closed = true
}

function nethttp_max_bytes_error_error(e: NethttpMaxBytesError) -> string {
    return "http: request body too large"
}

// ------------------------------------------------------------- CSRF protection

function nethttp_new_cross_origin_protection() -> NethttpCrossOriginProtection {
    return NethttpCrossOriginProtection(trusted_origins: [], bypass_patterns: [], deny_handler: Option.none)
}

function nethttp_normalize_origin(origin: string) -> Result<string, Error> {
    let parsed = neturl.parse(origin)
    when parsed is {
        Result.ok(value: u) => {
            if u.scheme != "http" and u.scheme != "https" then {
                return Result.error(problem: nethttp_invalid("http: invalid origin scheme"))
            }
            if u.host.length() == 0 then {
                return Result.error(problem: nethttp_invalid("http: invalid origin host"))
            }
            if u.path.length() > 0 and u.path != "/" then {
                return Result.error(problem: nethttp_invalid("http: invalid origin path"))
            }
            if u.query.length() > 0 or u.fragment.length() > 0 then {
                return Result.error(problem: nethttp_invalid("http: invalid origin"))
            }
            let mutable out = u.scheme + "://" + strings.to_ascii_lower(u.host)
            if u.port > 0 then {
                out = out + ":" + string(u.port)
            }
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_cors_add_trusted_origin(mutable protection: NethttpCrossOriginProtection, origin: string) -> Result<unit, Error> {
    let normalized = nethttp_normalize_origin(origin)
    when normalized is {
        Result.ok(value: text) => {
            let mutable exists = false
            let mutable i = 0
            while i < protection.trusted_origins.length() {
                if protection.trusted_origins[i] == text then { exists = true }
                i += 1
            }
            if not exists then { protection.trusted_origins.push(text) }
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_cors_add_bypass_pattern(mutable protection: NethttpCrossOriginProtection, pattern: string) {
    protection.bypass_patterns.push(pattern)
}

function nethttp_path_pattern_match(pattern: string, target: string) -> boolean {
    let mutable pi = 0
    let mutable ti = 0
    let mutable star_pi = -1
    let mutable star_ti = -1
    while ti < target.length() {
        if pi < pattern.length() and pattern[pi] == '*' then {
            star_pi = pi
            star_ti = ti
            pi += 1
        } else if pi < pattern.length() and pattern[pi] == target[ti] then {
            pi += 1
            ti += 1
        } else if star_pi >= 0 then {
            pi = star_pi + 1
            star_ti += 1
            ti = star_ti
        } else {
            return false
        }
    }
    while pi < pattern.length() and pattern[pi] == '*' {
        pi += 1
    }
    return pi == pattern.length()
}

function nethttp_cors_path_bypassed(protection: NethttpCrossOriginProtection, request_path: string) -> boolean {
    let mutable i = 0
    while i < protection.bypass_patterns.length() {
        if nethttp_path_pattern_match(protection.bypass_patterns[i], request_path) then {
            return true
        }
        i += 1
    }
    return false
}

function nethttp_cors_origin_trusted(protection: NethttpCrossOriginProtection, origin: string) -> boolean {
    let normalized = nethttp_normalize_origin(origin)
    let mutable candidate = strings.to_ascii_lower(origin)
    when normalized is {
        Result.ok(value: text) => { candidate = text }
        Result.error(problem: e) => { return false }
    }
    let mutable i = 0
    while i < protection.trusted_origins.length() {
        if protection.trusted_origins[i] == candidate then { return true }
        i += 1
    }
    return false
}

function nethttp_cors_check(protection: NethttpCrossOriginProtection, req: NethttpRequest) -> Result<unit, Error> {
    let method = strings.to_ascii_upper(req.method)
    if method == "GET" or method == "HEAD" or method == "OPTIONS" then {
        return Result.ok(value: ())
    }
    if nethttp_cors_path_bypassed(protection, req.url.path) then {
        return Result.ok(value: ())
    }
    let origin = nethttp_header_get(req.header, "Origin")
    let fetch_site = strings.to_ascii_lower(nethttp_header_get(req.header, "Sec-Fetch-Site"))
    if fetch_site.length() > 0 then {
        if fetch_site == "same-origin" or fetch_site == "none" then {
            return Result.ok(value: ())
        }
        if origin.length() > 0 and nethttp_cors_origin_trusted(protection, origin) then {
            return Result.ok(value: ())
        }
        return Result.error(problem: nethttp_kind_error(ErrorKind.permission_denied, "http: cross-origin request forbidden"))
    }
    if origin.length() > 0 then {
        if nethttp_cors_origin_trusted(protection, origin) then {
            return Result.ok(value: ())
        }
        let parsed_origin = neturl.parse(origin)
        when parsed_origin is {
            Result.ok(value: u) => {
                let origin_host = strings.to_ascii_lower(u.host)
                let request_host = nethttp_request_host_only(req)
                let mutable request_hostname = request_host
                let colon = strings.last_index_char(request_host, ':')
                when colon is {
                    Option.some(value: pos) => { request_hostname = request_host[from 0 until pos] }
                    Option.none => { }
                }
                if origin_host == request_hostname then {
                    return Result.ok(value: ())
                }
            }
            Result.error(problem: e) => { }
        }
        return Result.error(problem: nethttp_kind_error(ErrorKind.permission_denied, "http: cross-origin request forbidden"))
    }
    return Result.ok(value: ())
}

function nethttp_cors_set_deny_handler(mutable protection: NethttpCrossOriginProtection, handler: NethttpHandler) {
    protection.deny_handler = Option.some(value: handler)
}

function nethttp_cors_handler(protection: NethttpCrossOriginProtection, next: NethttpHandler) -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        let checked = nethttp_cors_check(protection, req)
        when checked is {
            Result.ok(value: _) => {
                let callback = next.serve
                callback(writer, req)
            }
            Result.error(problem: e) => {
                let denied = protection.deny_handler
                when denied is {
                    Option.some(value: handler) => {
                        let callback = handler.serve
                        callback(writer, req)
                    }
                    Option.none => { nethttp_error(writer, "Forbidden", 403) }
                }
            }
        }
    })
}

// ------------------------------------------------------------- response controller

function nethttp_new_response_controller(writer: NethttpResponseWriter) -> NethttpResponseController {
    return NethttpResponseController(writer: writer, read_deadline_ms: 0, write_deadline_ms: 0)
}

function nethttp_response_controller_enable_full_duplex(mutable controller: NethttpResponseController) -> Result<unit, Error> {
    controller.writer.full_duplex = true
    return Result.ok(value: ())
}

function nethttp_response_controller_flush(mutable controller: NethttpResponseController) -> Result<unit, Error> {
    return nethttp_flush(controller.writer)
}

function nethttp_response_controller_hijack(mutable controller: NethttpResponseController) -> Result<NethttpHijacked, Error> {
    return nethttp_hijack(controller.writer)
}

function nethttp_deadline_to_timeout_ms(deadline: Instant) -> integer {
    if deadline.nanoseconds == 0 then { return 0 }
    let now = time.monotonic()
    let remaining = time.instant_difference(deadline, now)
    let mutable ms = remaining.nanoseconds / 1000000
    if ms < 1 then { ms = 1 }
    return ms
}

function nethttp_response_controller_set_read_deadline(mutable controller: NethttpResponseController, deadline: Instant) -> Result<unit, Error> {
    let timeout = nethttp_deadline_to_timeout_ms(deadline)
    controller.read_deadline_ms = timeout
    controller.writer.read_deadline_ms = timeout
    if controller.writer.stream_handle != 0 then {
        let stream = TcpStream(handle: controller.writer.stream_handle)
        return network.stream_set_timeout(stream, timeout)
    }
    return Result.ok(value: ())
}

function nethttp_response_controller_set_write_deadline(mutable controller: NethttpResponseController, deadline: Instant) -> Result<unit, Error> {
    let timeout = nethttp_deadline_to_timeout_ms(deadline)
    controller.write_deadline_ms = timeout
    controller.writer.write_deadline_ms = timeout
    if controller.writer.stream_handle != 0 then {
        let stream = TcpStream(handle: controller.writer.stream_handle)
        return network.stream_set_timeout(stream, timeout)
    }
    return Result.ok(value: ())
}

// ------------------------------------------------------------- small types

function nethttp_new_protocols() -> NethttpProtocols {
    return NethttpProtocols(http1: false, http2: false, unencrypted_http2: false)
}

function nethttp_protocols_http1(protocols: NethttpProtocols) -> boolean {
    return protocols.http1
}

function nethttp_protocols_http2(protocols: NethttpProtocols) -> boolean {
    return protocols.http2
}

function nethttp_protocols_unencrypted_http2(protocols: NethttpProtocols) -> boolean {
    return protocols.unencrypted_http2
}

function nethttp_protocols_set_http1(mutable protocols: NethttpProtocols, enabled: boolean) {
    protocols.http1 = enabled
}

function nethttp_protocols_set_http2(mutable protocols: NethttpProtocols, enabled: boolean) {
    protocols.http2 = enabled
}

function nethttp_protocols_set_unencrypted_http2(mutable protocols: NethttpProtocols, enabled: boolean) {
    protocols.unencrypted_http2 = enabled
}

function nethttp_protocols_string(protocols: NethttpProtocols) -> string {
    let mutable out = new_string_builder()
    if protocols.http1 then { out.append("HTTP/1.1") }
    if protocols.http2 then {
        if out.length() > 0 then { out.append(", ") }
        out.append("HTTP/2")
    }
    if protocols.unencrypted_http2 then {
        if out.length() > 0 then { out.append(", ") }
        out.append("unencrypted HTTP/2")
    }
    return out.to_string()
}

function nethttp_new_http2_config() -> NethttpHttp2Config {
    return NethttpHttp2Config(
        max_concurrent_streams: 0,
        strict_max_concurrent_requests: false,
        max_decoder_header_table_size: 0,
        max_encoder_header_table_size: 0,
        max_read_frame_size: 0,
        max_receive_buffer_per_connection: 0,
        max_receive_buffer_per_stream: 0,
        send_ping_timeout: Duration(nanoseconds: 0),
        ping_timeout: Duration(nanoseconds: 0),
        write_byte_timeout: Duration(nanoseconds: 0),
        permit_prohibited_cipher_suites: false,
        count_error: Option.none)
}

function nethttp_conn_state_string(state: NethttpConnState) -> string {
    if state == NETHTTP_STATE_NEW then { return "new" }
    if state == NETHTTP_STATE_ACTIVE then { return "active" }
    if state == NETHTTP_STATE_IDLE then { return "idle" }
    if state == NETHTTP_STATE_HIJACKED then { return "hijacked" }
    if state == NETHTTP_STATE_CLOSED then { return "closed" }
    return "unknown"
}

function nethttp_protocol_error_error(err: NethttpProtocolError) -> string {
    return err.err_string
}

function nethttp_protocol_error_is(err: NethttpProtocolError, target: Error) -> boolean {
    if err.err_string == "feature not supported" then {
        return errors.is_kind(target, ErrorKind.unsupported)
    }
    return target.message == err.err_string
}

function nethttp_new_protocol_error(message: string) -> NethttpProtocolError {
    return NethttpProtocolError(err_string: message, err_message: message, is_timeout: false)
}

function nethttp_push_options_default() -> NethttpPushOptions {
    return NethttpPushOptions(method: "GET", header: http.headers())
}

function nethttp_pusher(writer: NethttpResponseWriter) -> NethttpPusher {
    return NethttpPusher(writer: writer)
}

function nethttp_pusher_push(pusher: NethttpPusher, target: string, options: NethttpPushOptions) -> Result<unit, Error> {
    return Result.error(problem: nethttp_kind_error(ErrorKind.unsupported, "feature not supported"))
}

function nethttp_headers_write(headers: HttpHeaders, handle: integer) -> Result<unit, Error> {
    return nethttp_headers_write_subset(headers, handle, [])
}

function nethttp_headers_write_subset(headers: HttpHeaders, handle: integer, exclude: [string]) -> Result<unit, Error> {
    let mutable items: [HttpHeader] = []
    let mutable i = 0
    while i < headers.items.length() {
        let item = headers.items[i]
        let lower = strings.to_ascii_lower(item.name)
        let mutable skip = false
        let mutable j = 0
        while j < exclude.length() {
            if strings.to_ascii_lower(exclude[j]) == lower then { skip = true }
            j += 1
        }
        if not skip then { items.push(item) }
        i += 1
    }
    // Insertion sort by canonical key for deterministic output.
    let mutable a = 1
    while a < items.length() {
        let current = items[a]
        let current_key = http.canonical_header_key(current.name)
        let mutable b = a
        while b > 0 and current_key < http.canonical_header_key(items[b - 1].name) {
            items[b] = items[b - 1]
            b -= 1
        }
        items[b] = current
        a += 1
    }
    let mutable out = new_string_builder()
    i = 0
    while i < items.length() {
        out.append(items[i].name)
        out.append(": ")
        out.append(items[i].value)
        out.append("\r\n")
        i += 1
    }
    return io.write_all(handle, bytes.from_string(out.to_string()))
}

// ------------------------------------------------------------- error sentinels

function nethttp_err_abort_handler() -> Error {
    return errors.new(kind: ErrorKind.other, message: "net/http: abort Handler")
}

function nethttp_err_body_not_allowed() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "http: request method or response status code does not allow body")
}

function nethttp_err_body_read_after_close() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "http: invalid Read on closed Body")
}

function nethttp_err_content_length() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "http: wrote more than the declared Content-Length")
}

function nethttp_err_handler_timeout() -> Error {
    return errors.new(kind: ErrorKind.other, message: "http: Handler timeout")
}

function nethttp_err_header_too_long() -> Error {
    return errors.new(kind: ErrorKind.out_of_range, message: "header too long")
}

function nethttp_err_hijacked() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "http: connection has been hijacked")
}

function nethttp_err_line_too_long() -> Error {
    return errors.new(kind: ErrorKind.out_of_range, message: "header line too long")
}

function nethttp_err_missing_boundary() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "no multipart boundary param in Content-Type")
}

function nethttp_err_missing_content_length() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "missing ContentLength in HEAD response")
}

function nethttp_err_missing_file() -> Error {
    return errors.new(kind: ErrorKind.not_found, message: "http: no such file")
}

function nethttp_err_no_cookie() -> Error {
    return errors.new(kind: ErrorKind.not_found, message: "http: named cookie not present")
}

function nethttp_err_no_location() -> Error {
    return errors.new(kind: ErrorKind.not_found, message: "http: no Location header in response")
}

function nethttp_err_not_multipart() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "request Content-Type isn't multipart/form-data")
}

function nethttp_err_not_supported() -> Error {
    return errors.new(kind: ErrorKind.unsupported, message: "feature not supported")
}

function nethttp_err_scheme_mismatch() -> Error {
    return errors.new(kind: ErrorKind.other, message: "http: server gave HTTP response to HTTPS client")
}

function nethttp_err_server_closed() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "http: Server closed")
}

function nethttp_err_short_body() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "entity body too short")
}

function nethttp_err_skip_alt_protocol() -> Error {
    return errors.new(kind: ErrorKind.other, message: "net/http: skip alternate protocol")
}

function nethttp_err_unexpected_trailer() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "trailer header without chunked transfer encoding")
}

function nethttp_err_use_last_response() -> Error {
    return errors.new(kind: ErrorKind.other, message: "net/http: use last response")
}

function nethttp_err_write_after_flush() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "unused")
}

function nethttp_no_body() -> Bytes {
    return bytes.new()
}

function nethttp_server_context_key() -> string {
    return NETHTTP_SERVER_CONTEXT_KEY
}

function nethttp_local_addr_context_key() -> string {
    return NETHTTP_LOCAL_ADDR_CONTEXT_KEY
}

// ------------------------------------------------------------- content sniffing

function nethttp_bytes_match(data: Bytes, offset: integer, pattern: string) -> boolean {
    let p = bytes.from_string(pattern)
    let n = bytes.length(p)
    if offset + n > bytes.length(data) then { return false }
    let mutable i = 0
    while i < n {
        let b1 = bytes.get(data, offset + i)
        let b2 = bytes.get(p, i)
        when b1 is {
            Option.some(value: x) => {
                when b2 is {
                    Option.some(value: y) => {
                        if x != y then { return false }
                    }
                    Option.none => { return false }
                }
            }
            Option.none => { return false }
        }
        i += 1
    }
    return true
}

function nethttp_bytes_match_ci(data: Bytes, offset: integer, pattern: string) -> boolean {
    let p = bytes.from_string(pattern)
    let n = bytes.length(p)
    if offset + n > bytes.length(data) then { return false }
    let mutable i = 0
    while i < n {
        let b1 = bytes.get(data, offset + i)
        let b2 = bytes.get(p, i)
        when b1 is {
            Option.some(value: x) => {
                when b2 is {
                    Option.some(value: y) => {
                        let mutable lx = x
                        let mutable ly = y
                        if lx >= 65 and lx <= 90 then { lx += 32 }
                        if ly >= 65 and ly <= 90 then { ly += 32 }
                        if lx != ly then { return false }
                    }
                    Option.none => { return false }
                }
            }
            Option.none => { return false }
        }
        i += 1
    }
    return true
}

function nethttp_mime_by_extension(ext: string) -> string {
    let lower = strings.to_ascii_lower(ext)
    if lower == ".html" or lower == ".htm" then { return "text/html; charset=utf-8" }
    if lower == ".css" then { return "text/css; charset=utf-8" }
    if lower == ".js" or lower == ".mjs" then { return "text/javascript; charset=utf-8" }
    if lower == ".json" then { return "application/json" }
    if lower == ".xml" then { return "application/xml" }
    if lower == ".txt" then { return "text/plain; charset=utf-8" }
    if lower == ".svg" then { return "image/svg+xml" }
    if lower == ".png" then { return "image/png" }
    if lower == ".jpg" or lower == ".jpeg" then { return "image/jpeg" }
    if lower == ".gif" then { return "image/gif" }
    if lower == ".webp" then { return "image/webp" }
    if lower == ".ico" then { return "image/x-icon" }
    if lower == ".pdf" then { return "application/pdf" }
    if lower == ".wasm" then { return "application/wasm" }
    if lower == ".zip" then { return "application/zip" }
    if lower == ".gz" then { return "application/gzip" }
    if lower == ".mp3" then { return "audio/mpeg" }
    if lower == ".mp4" then { return "video/mp4" }
    if lower == ".woff" then { return "font/woff" }
    if lower == ".woff2" then { return "font/woff2" }
    return "application/octet-stream"
}

function nethttp_detect_content_type(data: Bytes) -> string {
    let n = bytes.length(data)
    if n == 0 then { return "text/plain; charset=utf-8" }
    // HTML signatures (leading whitespace allowed).
    let mutable i = 0
    while i < n {
        let b = _runtime_bytes_get(data, i)
        if b == 9 or b == 10 or b == 12 or b == 13 or b == 32 then {
            i += 1
        } else {
            break
        }
    }
    let html_tags = ["<!DOCTYPE HTML", "<HTML", "<HEAD", "<SCRIPT", "<IFRAME", "<H1", "<DIV", "<FONT", "<TABLE", "<A", "<STYLE", "<TITLE", "<B", "<BODY", "<BR", "<P", "<!--"]
    let mutable hi = 0
    while hi < html_tags.length() {
        if nethttp_bytes_match_ci(data, i, html_tags[hi]) then {
            return "text/html; charset=utf-8"
        }
        hi += 1
    }
    if nethttp_bytes_match_ci(data, 0, "<?xml") then { return "text/xml; charset=utf-8" }
    if nethttp_bytes_match(data, 0, "%PDF-") then { return "application/pdf" }
    if nethttp_bytes_match(data, 0, "%!PS-Adobe-") then { return "application/postscript" }
    if nethttp_bytes_match(data, 0, "GIF87a") or nethttp_bytes_match(data, 0, "GIF89a") then { return "image/gif" }
    if nethttp_bytes_match(data, 0, "\x89PNG\r\n\x1a\n") then { return "image/png" }
    if n >= 3 and nethttp_bytes_match(data, 0, "\xff\xd8\xff") then { return "image/jpeg" }
    if nethttp_bytes_match(data, 0, "BM") then { return "image/bmp" }
    if nethttp_bytes_match(data, 0, "RIFF") and nethttp_bytes_match(data, 8, "WEBP") then { return "image/webp" }
    if nethttp_bytes_match(data, 0, "MThd") then { return "audio/midi" }
    if nethttp_bytes_match(data, 0, "ID3") then { return "audio/mpeg" }
    if nethttp_bytes_match(data, 0, "OggS") then { return "application/ogg" }
    if nethttp_bytes_match(data, 0, "RIFF") and nethttp_bytes_match(data, 8, "WAVE") then { return "audio/wave" }
    if nethttp_bytes_match(data, 0, "RIFF") and nethttp_bytes_match(data, 8, "AVI ") then { return "video/avi" }
    if nethttp_bytes_match(data, 0, "PK\x03\x04") then { return "application/zip" }
    if nethttp_bytes_match(data, 0, "Rar!\x1a\x07") then { return "application/x-rar-compressed" }
    if nethttp_bytes_match(data, 0, "\x1f\x8b\x08") then { return "application/x-gzip" }
    if nethttp_bytes_match(data, 0, "\x00asm") then { return "application/wasm" }
    if nethttp_bytes_match(data, 0, "wOFF") then { return "font/woff" }
    if nethttp_bytes_match(data, 0, "wOF2") then { return "font/woff2" }
    if nethttp_bytes_match(data, 0, "OTTO") then { return "font/otf" }
    if nethttp_bytes_match(data, 0, "\x00\x01\x00\x00") then { return "font/ttf" }
    if nethttp_bytes_match(data, 0, "\x1a\x45\xdf\xa3") then { return "video/webm" }
    if n >= 12 and nethttp_bytes_match(data, 4, "ftyp") then { return "video/mp4" }
    // BOM checks.
    if nethttp_bytes_match(data, 0, "\xef\xbb\xbf") then { return "text/plain; charset=utf-8" }
    if nethttp_bytes_match(data, 0, "\xfe\xff") then { return "text/plain; charset=utf-16be" }
    if nethttp_bytes_match(data, 0, "\xff\xfe") then { return "text/plain; charset=utf-16le" }
    // Binary heuristic: if any byte is a disallowed control or high-bit data, treat as octet-stream.
    let mutable text_like = true
    let mutable limit = n
    if n > 512 then { limit = 512 }
    let mutable j = 0
    while j < limit {
        let b = _runtime_bytes_get(data, j)
        let binary = (b < 32 and b != 9 and b != 10 and b != 12 and b != 13) or b == 127
        if binary then {
            text_like = false
            break
        }
        if b >= 128 then {
            // Allow valid UTF-8 sequences; treat isolated high bytes as binary.
            let mutable seq = 1
            if b >= 194 and b <= 223 then { seq = 2 }
            else if b >= 224 and b <= 239 then { seq = 3 }
            else if b >= 240 and b <= 244 then { seq = 4 }
            else { seq = 0 }
            if seq == 0 then {
                text_like = false
                break
            }
            let mutable k = 1
            while k < seq {
                if j + k >= n then { break }
                let c = _runtime_bytes_get(data, j + k)
                if c < 128 or c > 191 then {
                    text_like = false
                    break
                }
                k += 1
            }
            if not text_like then { break }
            j += seq - 1
        }
        j += 1
    }
    if text_like then { return "text/plain; charset=utf-8" }
    return "application/octet-stream"
}


// ------------------------------------------------------------- filesystem & static serving

function nethttp_instant_to_datetime(inst: Instant) -> Option<DateTime> {
    if inst.nanoseconds <= 0 then { return Option.none }
    let seconds = inst.nanoseconds / 1000000000
    let result = time.from_unix_seconds(seconds, 0, 0)
    when result is {
        Result.ok(value: dt) => { return Option.some(value: dt) }
        Result.error(problem: e) => { return Option.none }
    }
    return Option.none
}

function nethttp_clean_fs_name(name: string) -> Result<string, Error> {
    let mutable i = 0
    while i < name.length() {
        if (name[i] as integer) == 0 then {
            return Result.error(problem: nethttp_invalid("http: invalid file name"))
        }
        i += 1
    }
    let cleaned = path.clean_style("/" + name, false)
    let mutable rel = cleaned
    while strings.starts_with(rel, "/") {
        rel = rel[from 1 until rel.length()]
    }
    if rel.length() == 0 then { rel = "." }
    return Result.ok(value: rel)
}

function nethttp_sort_entries(mutable entries: [DirEntry]) {
    let mutable a = 1
    while a < entries.length() {
        let current = entries[a]
        let mutable b = a
        while b > 0 and current.name < entries[b - 1].name {
            entries[b] = entries[b - 1]
            b -= 1
        }
        entries[b] = current
        a += 1
    }
}

function nethttp_dir_open(dir: NethttpDir, name: string) -> Result<NethttpFile, Error> {
    let cleaned = nethttp_clean_fs_name(name)
    let mutable rel = "."
    when cleaned is {
        Result.ok(value: text) => { rel = text }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable root = dir
    if root.length() == 0 then { root = "." }
    let full = path.join([root, rel])
    let metadata = filesystem.metadata(full)
    let mutable info = FileInfo(size: 0, is_file: false, is_directory: false, modified: time.instant_from_unix_nanoseconds(0), name_text: name, mode_value: 0, sys_value: 0)
    when metadata is {
        Result.ok(value: m) => { info = m }
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(
                kind: ErrorKind.not_found,
                message: "open " + name + ": " + e.message))
        }
    }
    if info.is_directory then {
        let listing = filesystem.list_directory(full)
        let mutable entries: [DirEntry] = []
        when listing is {
            Result.ok(value: list) => {
                let mutable i = 0
                while i < list.length() {
                    entries.push(list[i])
                    i += 1
                }
                nethttp_sort_entries(entries)
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let base_name = path.base_name_style(rel, false)
        return Result.ok(value: NethttpFile(
            name: base_name,
            path: full,
            data: bytes.new(),
            offset: 0,
            is_dir: true,
            entries: entries,
            closed: false,
            info: info))
    }
    let contents = filesystem.read_bytes(full)
    let mutable data = bytes.new()
    when contents is {
        Result.ok(value: b) => { data = b }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: NethttpFile(
        name: path.base_name_style(rel, false),
        path: full,
        data: data,
        offset: 0,
        is_dir: false,
        entries: [],
        closed: false,
        info: info))
}

function nethttp_file_read(mutable file: NethttpFile, max_bytes: integer = -1) -> Result<Bytes, Error> {
    if file.closed then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, "http: file already closed"))
    }
    if file.is_dir then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_input, "http: is a directory"))
    }
    let total = bytes.length(file.data)
    let mutable remaining = total - file.offset
    if remaining < 0 then { remaining = 0 }
    let mutable count = remaining
    if max_bytes >= 0 and max_bytes < count then { count = max_bytes }
    let chunk = bytes.slice(file.data, file.offset, file.offset + count)
    file.offset += count
    return Result.ok(value: chunk)
}

function nethttp_file_seek(mutable file: NethttpFile, offset: integer, whence: integer) -> Result<integer, Error> {
    if file.closed then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, "http: file already closed"))
    }
    let mutable base = 0
    if whence == 1 then {
        base = file.offset
    } else if whence == 2 then {
        base = bytes.length(file.data)
    } else if whence != 0 then {
        return Result.error(problem: nethttp_invalid("http: invalid seek whence"))
    }
    let target = base + offset
    if target < 0 then {
        return Result.error(problem: nethttp_invalid("http: negative seek position"))
    }
    file.offset = target
    return Result.ok(value: target)
}

function nethttp_file_close(mutable file: NethttpFile) -> Result<unit, Error> {
    if file.closed then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, "http: file already closed"))
    }
    file.closed = true
    return Result.ok(value: ())
}

function nethttp_file_readdir(mutable file: NethttpFile, count: integer) -> Result<[DirEntry], Error> {
    if file.closed then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, "http: file already closed"))
    }
    if not file.is_dir then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_input, "http: not a directory"))
    }
    let total = file.entries.length()
    let mutable start = file.offset
    if start > total then { start = total }
    let mutable end = total
    if count > 0 and start + count < total then {
        end = start + count
    }
    let mutable out: [DirEntry] = []
    let mutable i = start
    while i < end {
        out.push(file.entries[i])
        i += 1
    }
    file.offset = end
    return Result.ok(value: out)
}

function nethttp_file_stat(file: NethttpFile) -> FileInfo {
    return file.info
}

function nethttp_file_name(file: NethttpFile) -> string {
    return file.name
}

function nethttp_fs(fsys: DirFS) -> NethttpFileSystem {
    return NethttpFileSystem(root: fsys.root, custom_open: Option.none)
}

function nethttp_file_system_open(fs: NethttpFileSystem, name: string) -> Result<NethttpFile, Error> {
    when fs.custom_open is {
        Option.some(value: opener) => { return opener(name) }
        Option.none => { }
    }
    return nethttp_dir_open(fs.root, name)
}

function nethttp_dir_serve_content_type(name: string, content: Bytes) -> string {
    let ext = path.extension(name)
    let ctype = nethttp_mime_by_extension(ext)
    if ext.length() == 0 or ctype == "application/octet-stream" then {
        return nethttp_detect_content_type(content)
    }
    return ctype
}

function nethttp_serve_content(mutable writer: NethttpResponseWriter, req: NethttpRequest, name: string, content: Bytes, modtime: Option<DateTime>) {
    if not http.headers_has(writer.header, "Content-Type") then {
        let ctype = nethttp_dir_serve_content_type(name, content)
        let _ = nethttp_response_writer_set_header(writer, "Content-Type", ctype)
    }
    let _ = nethttp_response_writer_set_header(writer, "Accept-Ranges", "bytes")
    when modtime is {
        Option.some(value: dt) => {
            let formatted = nethttp_format_time(dt)
            let _ = nethttp_response_writer_set_header(writer, "Last-Modified", formatted)
            let ims = nethttp_header_get(req.header, "If-Modified-Since")
            if ims.length() > 0 and ims == formatted then {
                nethttp_response_writer_write_header(writer, 304)
                return
            }
        }
        Option.none => { }
    }
    let total = bytes.length(content)
    let range_header = nethttp_header_get(req.header, "Range")
    let mutable partial = false
    let mutable start = 0
    let mutable end = total - 1
    if strings.starts_with(range_header, "bytes=") then {
        let spec = range_header[from 6 until range_header.length()]
        let comma = strings.find(spec, ",")
        let mutable first = spec
        when comma is {
            Option.some(value: pos) => { first = spec[from 0 until pos] }
            Option.none => { }
        }
        let dash = strings.find(first, "-")
        when dash is {
            Option.some(value: pos) => {
                let start_text = strings.trim(first[from 0 until pos])
                let end_text = strings.trim(first[from pos + 1 until first.length()])
                let mutable valid = true
                let mutable s = 0
                let mutable e = total - 1
                if start_text.length() == 0 then {
                    // Suffix range: last N bytes.
                    when parse.integer(end_text) is {
                        Result.ok(value: suffix_length) => {
                            if suffix_length <= 0 then {
                                valid = false
                            } else if suffix_length < total then {
                                s = total - suffix_length
                            }
                        }
                        Result.error(problem: err) => { valid = false }
                    }
                } else {
                    when parse.integer(start_text) is {
                        Result.ok(value: sv) => { s = sv }
                        Result.error(problem: err) => { valid = false }
                    }
                    if end_text.length() > 0 then {
                        when parse.integer(end_text) is {
                            Result.ok(value: ev) => { e = ev }
                            Result.error(problem: err) => { valid = false }
                        }
                    }
                }
                if valid and (s < 0 or s >= total or e < s) then { valid = false }
                if valid and e >= total then { e = total - 1 }
                if valid then {
                    partial = true
                    start = s
                    end = e
                } else {
                    let _ = nethttp_response_writer_set_header(writer, "Content-Range", "bytes */" + string(total))
                    nethttp_error(writer, "invalid range", 416)
                    return
                }
            }
            Option.none => { }
        }
    }
    let mutable payload = content
    let mutable code = 200
    if partial then {
        payload = bytes.slice(content, start, end + 1)
        let _ = nethttp_response_writer_set_header(writer, "Content-Range", "bytes " + string(start) + "-" + string(end) + "/" + string(total))
        code = 206
    }
    let _ = nethttp_response_writer_set_header(writer, "Content-Length", string(bytes.length(payload)))
    nethttp_response_writer_write_header(writer, code)
    if strings.to_ascii_upper(req.method) != "HEAD" then {
        let _ = nethttp_response_writer_write(writer, payload)
    }
}

function nethttp_list_directory(mutable writer: NethttpResponseWriter, req: NethttpRequest, url_path: string, entries: [DirEntry]) {
    let mutable sorted: [DirEntry] = []
    let mutable i = 0
    while i < entries.length() {
        sorted.push(entries[i])
        i += 1
    }
    nethttp_sort_entries(sorted)
    let mutable out = new_string_builder()
    out.append("<!doctype html>\n")
    out.append("<meta name=\"viewport\" content=\"width=device-width\">\n")
    out.append("<pre>\n")
    if url_path != "/" then {
        out.append("<a href=\"../\">../</a>\n")
    }
    i = 0
    while i < sorted.length() {
        let entry = sorted[i]
        let mutable href = http.percent_encode(entry.name, false)
        let mutable display = entry.name
        if entry.is_directory then {
            href = href + "/"
            display = display + "/"
        }
        out.append("<a href=\"")
        out.append(href)
        out.append("\">")
        out.append(nethttp_html_escape_attr(display))
        out.append("</a>\n")
        i += 1
    }
    out.append("</pre>\n")
    let body = out.to_string()
    let _ = nethttp_response_writer_set_header(writer, "Content-Type", "text/html; charset=utf-8")
    let _ = nethttp_response_writer_set_header(writer, "Content-Length", string(strings.length(body)))
    nethttp_response_writer_write_header(writer, 200)
    if strings.to_ascii_upper(req.method) != "HEAD" then {
        let _ = nethttp_response_writer_write_string(writer, body)
    }
}

function nethttp_serve_opened_file(mutable writer: NethttpResponseWriter, req: NethttpRequest, fs: NethttpFileSystem, file: NethttpFile, open_name: string) -> Result<unit, Error> {
    if file.is_dir then {
        let mutable url_path = req.url.path
        if url_path.length() == 0 then { url_path = "/" }
        if not strings.ends_with(url_path, "/") then {
            let mutable location = url_path + "/"
            if req.url.force_query or req.url.query.length() > 0 then {
                location = location + "?" + req.url.query
            }
            nethttp_redirect(writer, req, location, 301)
            return Result.ok(value: ())
        }
        let mutable rel_dir = open_name
        if rel_dir == "." then { rel_dir = "" }
        let index_name = strings.trim_suffix(rel_dir, "/") + "/index.html"
        let index = nethttp_file_system_open(fs, index_name)
        when index is {
            Result.ok(value: index_file) => {
                if not index_file.is_dir then {
                    let modtime = nethttp_instant_to_datetime(index_file.info.modified)
                    nethttp_serve_content(writer, req, "index.html", index_file.data, modtime)
                    return Result.ok(value: ())
                }
            }
            Result.error(problem: e) => { }
        }
        let entries_copy = file.entries
        nethttp_list_directory(writer, req, url_path, entries_copy)
        return Result.ok(value: ())
    }
    let modtime = nethttp_instant_to_datetime(file.info.modified)
    let name = path.base_name_style(open_name, false)
    nethttp_serve_content(writer, req, name, file.data, modtime)
    return Result.ok(value: ())
}

function nethttp_serve_file_system(mutable writer: NethttpResponseWriter, req: NethttpRequest, fs: NethttpFileSystem) {
    let method = strings.to_ascii_upper(req.method)
    if method != "GET" and method != "HEAD" then {
        let _ = nethttp_response_writer_set_header(writer, "Allow", "GET, HEAD")
        nethttp_error(writer, "Method Not Allowed", 405)
        return
    }
    let cleaned = nethttp_clean_fs_name(req.url.path)
    let mutable open_name = "."
    when cleaned is {
        Result.ok(value: text) => { open_name = text }
        Result.error(problem: e) => {
            nethttp_error(writer, "invalid path", 400)
            return
        }
    }
    let opened = nethttp_file_system_open(fs, open_name)
    when opened is {
        Result.ok(value: file) => {
            let outcome = nethttp_serve_opened_file(writer, req, fs, file, open_name)
        }
        Result.error(problem: e) => {
            if errors.is_kind(e, ErrorKind.not_found) then {
                nethttp_not_found(writer, req)
            } else {
                nethttp_error(writer, e.message, 500)
            }
        }
    }
}

function nethttp_file_server(fs: NethttpFileSystem) -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        nethttp_serve_file_system(writer, req, fs)
    })
}

function nethttp_file_server_dispatch(handler: NethttpHandler, writer: NethttpResponseWriter, req: NethttpRequest) {
    let mutable w = writer
    let callback = handler.serve
    callback(w, req)
}

function nethttp_file_server_fs(fsys: DirFS) -> NethttpHandler {
    return nethttp_file_server(nethttp_fs(fsys))
}

function nethttp_serve_file(writer: NethttpResponseWriter, req: NethttpRequest, name: string) {
    // Serve a file or directory on the local filesystem.
    let dir = path.directory_name_style(name, os.is_windows())
    let base = path.base_name_style(name, os.is_windows())
    let fs = NethttpFileSystem(root: dir, custom_open: Option.none)
    let mutable req_copy = nethttp_request_copy(req)
    if req.url.path.length() == 0 or strings.ends_with(req.url.path, "/") then {
        req_copy.url.path = req_copy.url.path + base
    } else {
        let slash = strings.last_index_char(req_copy.url.path, '/')
        when slash is {
            Option.some(value: pos) => {
                // Keep the URL path directory portion for relative redirects.
            }
            Option.none => { req_copy.url.path = "/" + base }
        }
    }
    nethttp_serve_file_system(writer, req_copy, fs)
}

function nethttp_serve_file_fs(writer: NethttpResponseWriter, req: NethttpRequest, fsys: DirFS, name: string) {
    let fs = nethttp_fs(fsys)
    let cleaned = nethttp_clean_fs_name(name)
    let mutable open_name = "."
    when cleaned is {
        Result.ok(value: text) => { open_name = text }
        Result.error(problem: e) => { nethttp_error(writer, "invalid path", 400); return }
    }
    let opened = nethttp_file_system_open(fs, open_name)
    when opened is {
        Result.ok(value: file) => {
            let outcome = nethttp_serve_opened_file(writer, req, fs, file, open_name)
        }
        Result.error(problem: e) => {
            if errors.is_kind(e, ErrorKind.not_found) then {
                nethttp_not_found(writer, req)
            } else {
                nethttp_error(writer, e.message, 500)
            }
        }
    }
}

function nethttp_file_transport_response(req: NethttpRequest, data: Bytes, name: string) -> NethttpResponse {
    let mutable headers = http.headers()
    let ctype = nethttp_dir_serve_content_type(name, data)
    when http.headers_set(headers, "Content-Type", ctype) is {
        Result.ok(value: h) => { headers = h }
        Result.error(problem: e) => { }
    }
    when http.headers_set(headers, "Content-Length", string(bytes.length(data))) is {
        Result.ok(value: h) => { headers = h }
        Result.error(problem: e) => { }
    }
    return NethttpResponse(
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: headers,
        body: bytes.copy(data),
        content_length: bytes.length(data),
        transfer_encoding: [],
        close: true,
        uncompressed: false,
        trailer: http.headers(),
        request: Option.some(value: req),
        tls: Option.none)
}

function nethttp_file_transport_missing(req: NethttpRequest) -> NethttpResponse {
    let body = bytes.from_string("404 page not found\n")
    let mutable headers = http.headers()
    when http.headers_set(headers, "Content-Type", "text/plain; charset=utf-8") is {
        Result.ok(value: h) => { headers = h }
        Result.error(problem: e) => { }
    }
    return NethttpResponse(
        status: "404 Not Found",
        status_code: 404,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: headers,
        body: body,
        content_length: bytes.length(body),
        transfer_encoding: [],
        close: true,
        uncompressed: false,
        trailer: http.headers(),
        request: Option.some(value: req),
        tls: Option.none)
}

function nethttp_file_transport_round_trip(fs: NethttpFileSystem, req: NethttpRequest) -> Result<NethttpResponse, Error> {
    let cleaned = nethttp_clean_fs_name(req.url.path)
    let mutable open_name = "."
    when cleaned is {
        Result.ok(value: text) => { open_name = text }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let opened = nethttp_file_system_open(fs, open_name)
    when opened is {
        Result.ok(value: file) => {
            if file.is_dir then {
                let index = nethttp_file_system_open(fs, strings.trim_suffix(open_name, "/") + "/index.html")
                when index is {
                    Result.ok(value: idx) => {
                        return Result.ok(value: nethttp_file_transport_response(req, idx.data, idx.name))
                    }
                    Result.error(problem: e) => { return Result.ok(value: nethttp_file_transport_missing(req)) }
                }
            }
            return Result.ok(value: nethttp_file_transport_response(req, file.data, file.name))
        }
        Result.error(problem: e) => {
            return Result.ok(value: nethttp_file_transport_missing(req))
        }
    }
}

function nethttp_new_file_transport(fs: NethttpFileSystem) -> NethttpRoundTripper {
    return NethttpRoundTripper(round_trip: function (req: NethttpRequest) -> Result<NethttpResponse, Error> {
        return nethttp_file_transport_round_trip(fs, req)
    })
}

function nethttp_new_file_transport_fs(fsys: DirFS) -> NethttpRoundTripper {
    return nethttp_new_file_transport(nethttp_fs(fsys))
}


// ------------------------------------------------------------- streaming client readers

function nethttp_status_code_text(text: string) -> Result<integer, Error> {
    if text.length() != 3 then {
        return Result.error(problem: nethttp_verify_sentinel("http: malformed status code"))
    }
    let mutable code = 0
    let mutable i = 0
    while i < 3 {
        let c = text[i] as integer
        if c < 48 or c > 57 then {
            return Result.error(problem: nethttp_verify_sentinel("http: invalid status code"))
        }
        code = code * 10 + (c - 48)
        i += 1
    }
    if code < 100 or code > 599 then {
        return Result.error(problem: nethttp_verify_sentinel("http: status code is out of range"))
    }
    return Result.ok(value: code)
}

function nethttp_status_line_parse(line: string) -> Result<NethttpStatusLine, Error> {
    let first_space = strings.find(line, " ")
    when first_space is {
        Option.none => { return Result.error(problem: nethttp_verify_sentinel("http: malformed status line")) }
        Option.some(value: fpos) => {
            let version = line[from 0 until fpos]
            if version != "HTTP/1.1" and version != "HTTP/1.0" then {
                return Result.error(problem: nethttp_verify_sentinel("http: unsupported HTTP version"))
            }
            let rest = line[from fpos + 1 until line.length()]
            let mutable code_text = rest
            let mutable reason = ""
            let second_space = strings.find(rest, " ")
            when second_space is {
                Option.some(value: spos) => {
                    code_text = rest[from 0 until spos]
                    reason = rest[from spos + 1 until rest.length()]
                }
                Option.none => { }
            }
            let code_result = nethttp_status_code_text(code_text)
            when code_result is {
                Result.ok(value: code) => { return Result.ok(value: NethttpStatusLine(version: version, code: code, reason: reason)) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
    return Result.error(problem: nethttp_verify_sentinel("http: malformed status line"))
}

function nethttp_response_reader_read_more(mutable reader: NethttpResponseReader) -> Result<Bytes, Error> {
    return nethttp_conn_read(reader.stream, reader.tls_conn, 65536)
}

function nethttp_new_response_reader_from_stream(stream: TcpStream, tls_opt: Option<TlsConn>, max_header_bytes: integer = 65536) -> NethttpResponseReader {
    return NethttpResponseReader(
        stream: stream,
        tls_conn: tls_opt,
        buffer: bytes.new(),
        header_read: false,
        head_only: false,
        status: "",
        status_code: 0,
        header: http.headers(),
        chunked: false,
        content_length: -1,
        body_consumed: 0,
        done: false,
        chunk_state: 0,
        chunk_remaining: 0,
        max_header_bytes: max_header_bytes,
        close_on_close: true)
}

function nethttp_response_reader_read_header(mutable reader: NethttpResponseReader) -> Result<unit, Error> {
    if reader.header_read then { return Result.ok(value: ()) }
    let mutable header_end = -1
    while header_end < 0 {
        header_end = nethttp_find_header_end(reader.buffer)
        if header_end < 0 then {
            if bytes.length(reader.buffer) > reader.max_header_bytes then {
                return Result.error(problem: nethttp_verify_sentinel("http: response headers exceed the size limit"))
            }
            let chunk = nethttp_response_reader_read_more(reader)
            when chunk is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: data) => {
                    if bytes.length(data) == 0 then {
                        if bytes.length(reader.buffer) == 0 then {
                            return Result.error(problem: nethttp_eof_error())
                        }
                        return Result.error(problem: nethttp_verify_sentinel("http: unexpected EOF reading response headers"))
                    }
                    bytes.append_bytes(reader.buffer, data)
                }
            }
        }
    }
    if header_end + 4 > reader.max_header_bytes then {
        return Result.error(problem: nethttp_verify_sentinel("http: response headers exceed the size limit"))
    }
    let header_bytes = bytes.slice(reader.buffer, 0, header_end)
    let header_text_result = bytes.to_string(header_bytes)
    let mutable header_text = ""
    when header_text_result is {
        Result.error(problem: e) => { return Result.error(problem: nethttp_verify_sentinel("http: response headers are not valid UTF-8")) }
        Result.ok(value: text) => { header_text = text }
    }
    let lines = strings.split(header_text, "\r\n")
    if lines.length() == 0 then {
        return Result.error(problem: nethttp_verify_sentinel("http: empty response"))
    }
    let parsed_line = nethttp_status_line_parse(lines[0])
    when parsed_line is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: parsed) => {
            reader.status = string(parsed.code) + " " + parsed.reason
            reader.status_code = parsed.code
        }
    }
    let headers_result = http.parse_headers(lines, 1)
    when headers_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: headers) => { reader.header = headers }
    }
    let remaining = bytes.slice(reader.buffer, header_end + 4, bytes.length(reader.buffer))
    reader.buffer = remaining
    reader.header_read = true
    reader.done = false
    reader.body_consumed = 0
    reader.chunk_state = 0
    reader.chunk_remaining = 0
    let te = strings.to_ascii_lower(nethttp_header_get(reader.header, "Transfer-Encoding"))
    if strings.contains(te, "chunked") then {
        reader.chunked = true
        reader.content_length = -1
    } else {
        reader.chunked = false
        let cl = nethttp_header_get(reader.header, "Content-Length")
        if cl.length() > 0 and reader.status_code != 204 and reader.status_code != 304 and reader.status_code >= 200 then {
            when parse.integer(cl) is {
                Result.ok(value: n) => { reader.content_length = n }
                Result.error(problem: e) => { return Result.error(problem: nethttp_invalid("http: invalid Content-Length")) }
            }
        } else {
            reader.content_length = -1
        }
    }
    return Result.ok(value: ())
}

function nethttp_response_reader_read_chunk_line(mutable reader: NethttpResponseReader) -> Result<string, Error> {
    let mutable line_end = -1
    while line_end < 0 {
        let mutable i = 0
        let total = bytes.length(reader.buffer)
        while i < total {
            if _runtime_bytes_get(reader.buffer, i) == 10 then {
                line_end = i
                break
            }
            i += 1
        }
        if line_end < 0 then {
            let chunk = nethttp_response_reader_read_more(reader)
            when chunk is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: data) => {
                    if bytes.length(data) == 0 then {
                        return Result.error(problem: nethttp_verify_sentinel("http: unexpected EOF reading chunked body"))
                    }
                    bytes.append_bytes(reader.buffer, data)
                }
            }
        }
    }
    let piece = bytes.slice(reader.buffer, 0, line_end)
    let rest = bytes.slice(reader.buffer, line_end + 1, bytes.length(reader.buffer))
    reader.buffer = rest
    when bytes.to_string(piece) is {
        Result.ok(value: text) => {
            let mutable trimmed = text
            if trimmed.length() > 0 and trimmed[trimmed.length() - 1] == '\r' then {
                trimmed = trimmed[from 0 until trimmed.length() - 1]
            }
            return Result.ok(value: trimmed)
        }
        Result.error(problem: e) => { return Result.error(problem: nethttp_verify_sentinel("http: invalid chunk header")) }
    }
    return Result.ok(value: "")
}

function nethttp_response_reader_read(mutable reader: NethttpResponseReader, max_bytes: integer) -> Result<Bytes, Error> {
    let mutable limit = max_bytes
    if limit <= 0 then { limit = 65536 }
    if not reader.header_read then {
        let header_chunk = nethttp_response_reader_read_header(reader)
        when header_chunk is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { }
        }
    }
    if reader.done then { return Result.ok(value: bytes.new()) }
    if reader.head_only then {
        reader.done = true
        return Result.ok(value: bytes.new())
    }
    if reader.chunked then {
        if reader.chunk_state == 0 then {
            let line_result = nethttp_response_reader_read_chunk_line(reader)
            let mutable line = ""
            when line_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: t) => { line = t }
            }
            let mutable size_text = line
            let semi = strings.find(line, ";")
            when semi is {
                Option.some(value: p) => { size_text = line[from 0 until p] }
                Option.none => { }
            }
            size_text = strings.trim(size_text)
            if size_text.length() == 0 then {
                return Result.error(problem: nethttp_verify_sentinel("http: missing chunk size"))
            }
            when http.parse_hex_size(size_text) is {
                Result.error(problem: e) => { return Result.error(problem: nethttp_verify_sentinel("http: invalid chunk size")) }
                Result.ok(value: size) => {
                    if size == 0 then {
                        reader.done = true
                        return Result.ok(value: bytes.new())
                    }
                    reader.chunk_remaining = size
                    reader.chunk_state = 1
                }
            }
        }
        let mutable count = limit
        if count > reader.chunk_remaining then { count = reader.chunk_remaining }
        while bytes.length(reader.buffer) < count {
            let chunk = nethttp_response_reader_read_more(reader)
            when chunk is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: data) => {
                    if bytes.length(data) == 0 then {
                        return Result.error(problem: nethttp_verify_sentinel("http: unexpected EOF reading chunk body"))
                    }
                    bytes.append_bytes(reader.buffer, data)
                }
            }
        }
        let piece = bytes.slice(reader.buffer, 0, count)
        reader.buffer = bytes.slice(reader.buffer, count, bytes.length(reader.buffer))
        reader.chunk_remaining -= count
        if reader.chunk_remaining == 0 then {
            // Consume the CRLF that terminates this chunk.
            while bytes.length(reader.buffer) < 2 {
                let chunk = nethttp_response_reader_read_more(reader)
                when chunk is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: data) => {
                        if bytes.length(data) == 0 then { break }
                        bytes.append_bytes(reader.buffer, data)
                    }
                }
            }
            if bytes.length(reader.buffer) >= 2 then {
                if _runtime_bytes_get(reader.buffer, 0) == 13 and _runtime_bytes_get(reader.buffer, 1) == 10 then {
                    reader.buffer = bytes.slice(reader.buffer, 2, bytes.length(reader.buffer))
                } else if _runtime_bytes_get(reader.buffer, 0) == 10 then {
                    reader.buffer = bytes.slice(reader.buffer, 1, bytes.length(reader.buffer))
                }
            }
            reader.chunk_state = 0
        }
        return Result.ok(value: piece)
    }
    if reader.content_length >= 0 then {
        let remaining = reader.content_length - reader.body_consumed
        if remaining <= 0 then {
            reader.done = true
            return Result.ok(value: bytes.new())
        }
        let mutable count = limit
        if count > remaining then { count = remaining }
        while bytes.length(reader.buffer) < count {
            let chunk = nethttp_response_reader_read_more(reader)
            when chunk is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: data) => {
                    if bytes.length(data) == 0 then {
                        reader.done = true
                        return Result.error(problem: nethttp_verify_sentinel("http: unexpected EOF reading body"))
                    }
                    bytes.append_bytes(reader.buffer, data)
                }
            }
        }
        let piece = bytes.slice(reader.buffer, 0, count)
        reader.buffer = bytes.slice(reader.buffer, count, bytes.length(reader.buffer))
        reader.body_consumed += count
        if reader.body_consumed >= reader.content_length then { reader.done = true }
        return Result.ok(value: piece)
    }
    // Identity framing until EOF.
    if bytes.length(reader.buffer) > 0 then {
        let mutable count = limit
        if count > bytes.length(reader.buffer) then { count = bytes.length(reader.buffer) }
        let piece = bytes.slice(reader.buffer, 0, count)
        reader.buffer = bytes.slice(reader.buffer, count, bytes.length(reader.buffer))
        return Result.ok(value: piece)
    }
    let chunk = nethttp_response_reader_read_more(reader)
    when chunk is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            if bytes.length(data) == 0 then {
                reader.done = true
                return Result.ok(value: bytes.new())
            }
            let mutable count = limit
            if count >= bytes.length(data) then { return Result.ok(value: data) }
            let piece = bytes.slice(data, 0, count)
            let leftover = bytes.slice(data, count, bytes.length(data))
            reader.buffer = leftover
            return Result.ok(value: piece)
        }
    }
    return Result.ok(value: bytes.new())
}

function nethttp_response_reader_read_all(mutable reader: NethttpResponseReader, max_bytes: integer = 67108864) -> Result<Bytes, Error> {
    let out = bytes.new()
    while not reader.done {
        let chunk = nethttp_response_reader_read(reader, 65536)
        when chunk is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then { reader.done = true }
                bytes.append_bytes(out, data)
                if bytes.length(out) > max_bytes then {
                    return Result.error(problem: nethttp_kind_error(ErrorKind.out_of_range, "http: response body too large"))
                }
            }
        }
    }
    return Result.ok(value: out)
}

function nethttp_response_reader_result(reader: NethttpResponseReader) -> NethttpResponse {
    let mutable reason = nethttp_status_text(reader.status_code)
    if reason.length() == 0 then { reason = "status code " + string(reader.status_code) }
    let mutable te: [string] = []
    if reader.chunked then { te.push("chunked") }
    let mutable cl = reader.content_length
    if cl < 0 and not reader.chunked and reader.done then { cl = reader.body_consumed }
    return NethttpResponse(
        status: string(reader.status_code) + " " + reason,
        status_code: reader.status_code,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: http.headers_clone(reader.header),
        body: bytes.new(),
        content_length: cl,
        transfer_encoding: te,
        close: true,
        uncompressed: false,
        trailer: http.headers(),
        request: Option.none,
        tls: Option.none)
}

function nethttp_response_reader_close(mutable reader: NethttpResponseReader) {
    if not reader.done and reader.close_on_close then {
        reader.done = true
        let _ = nethttp_conn_close(reader.stream, reader.tls_conn)
    }
    reader.done = true
}

function nethttp_response_read_stream(stream: TcpStream, tls_opt: Option<TlsConn>, max_header_bytes: integer = 65536) -> Result<NethttpResponseReader, Error> {
    let mutable reader = nethttp_new_response_reader_from_stream(stream, tls_opt, max_header_bytes)
    let header = nethttp_response_reader_read_header(reader)
    when header is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { return Result.ok(value: reader) }
    }
    return Result.ok(value: reader)
}

// ---- Server-Sent Events (text/event-stream) client helpers ----

function nethttp_sse_line(mutable sse: NethttpSseReader) -> Result<Option<string>, Error> {
    let mutable line_end = -1
    while line_end < 0 {
        let total = bytes.length(sse.pending)
        let mutable i = 0
        while i < total {
            if _runtime_bytes_get(sse.pending, i) == 10 then {
                line_end = i
                break
            }
            i += 1
        }
        if line_end < 0 then {
            let chunk = nethttp_response_reader_read(sse.reader, 65536)
            when chunk is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: data) => {
                    if bytes.length(data) == 0 then {
                        if bytes.length(sse.pending) == 0 then {
                            return Result.ok(value: Option.none)
                        }
                        line_end = bytes.length(sse.pending)
                        break
                    }
                    bytes.append_bytes(sse.pending, data)
                }
            }
        }
    }
    let piece = bytes.slice(sse.pending, 0, line_end)
    if line_end < bytes.length(sse.pending) then {
        sse.pending = bytes.slice(sse.pending, line_end + 1, bytes.length(sse.pending))
    } else {
        sse.pending = bytes.new()
    }
    when bytes.to_string(piece) is {
        Result.ok(value: text) => {
            let mutable trimmed = text
            if trimmed.length() > 0 and trimmed[trimmed.length() - 1] == '\r' then {
                trimmed = trimmed[from 0 until trimmed.length() - 1]
            }
            return Result.ok(value: Option.some(value: trimmed))
        }
        Result.error(problem: e) => { return Result.error(problem: nethttp_verify_sentinel("http: invalid SSE line")) }
    }
    return Result.ok(value: Option.none)
}

function nethttp_new_sse_reader(reader: NethttpResponseReader) -> NethttpSseReader {
    return NethttpSseReader(
        reader: reader,
        pending: bytes.new(),
        closed: false,
        last_id: "",
        retry_ms: 0)
}

function nethttp_sse_next(mutable sse: NethttpSseReader) -> Result<Option<NethttpSseEvent>, Error> {
    let mutable event_type = ""
    let mutable data = new_string_builder()
    let mutable has_data = false
    let mutable event_id = ""
    let mutable has_id = false
    let mutable retry = 0
    let mutable has_retry = false
    while true {
        let line_result = nethttp_sse_line(sse)
        let mutable maybe_line = Option.none
        when line_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: line) => { maybe_line = line }
        }
        when maybe_line is {
            Option.none => {
                sse.closed = true
                if not has_data then { return Result.ok(value: Option.none) }
            }
            Option.some(value: line) => {
                if line.length() == 0 then {
                    if has_data then {
                        let event = NethttpSseEvent(
                            event_type: event_type,
                            data: data.to_string(),
                            id: event_id,
                            retry: retry,
                            has_retry: has_retry)
                        if has_id then { sse.last_id = event_id }
                        if has_retry then { sse.retry_ms = retry }
                        return Result.ok(value: Option.some(value: event))
                    }
                    event_type = ""
                    has_data = false
                    event_id = ""
                    has_id = false
                    retry = 0
                    has_retry = false
                    continue
                }
                if strings.starts_with(line, ":") then { continue }
                let colon = strings.find(line, ":")
                let mutable field_name = line
                let mutable field_value = ""
                when colon is {
                    Option.some(value: pos) => {
                        field_name = line[from 0 until pos]
                        field_value = line[from pos + 1 until line.length()]
                        if field_value.length() > 0 and field_value[0] == ' ' then {
                            field_value = field_value[from 1 until field_value.length()]
                        }
                    }
                    Option.none => { }
                }
                if field_name == "event" then {
                    event_type = field_value
                } else if field_name == "data" then {
                    if has_data then { data.append_char('\n') }
                    data.append_string(field_value)
                    has_data = true
                } else if field_name == "id" then {
                    if not strings.contains(field_value, "\x00") then {
                        event_id = field_value
                        has_id = true
                    }
                } else if field_name == "retry" then {
                    let mutable digits = true
                    let mutable di = 0
                    while di < field_value.length() {
                        let code = field_value[di] as integer
                        if code < 48 or code > 57 then { digits = false }
                        di += 1
                    }
                    if digits and field_value.length() > 0 then {
                        when parse.integer(field_value) is {
                            Result.ok(value: ms) => {
                                retry = ms
                                has_retry = true
                            }
                            Result.error(problem: e) => { }
                        }
                    }
                }
            }
        }
    }
    return Result.ok(value: Option.none)
}

function nethttp_sse_close(mutable sse: NethttpSseReader) {
    sse.closed = true
    nethttp_response_reader_close(sse.reader)
}

function nethttp_sse_format_event(event: NethttpSseEvent) -> string {
    let mutable out = new_string_builder()
    if event.event_type.length() > 0 then {
        out.append("event: ")
        out.append(event.event_type)
        out.append("\n")
    }
    if event.id.length() > 0 then {
        out.append("id: ")
        out.append(event.id)
        out.append("\n")
    }
    if event.has_retry then {
        out.append("retry: ")
        out.append(string(event.retry))
        out.append("\n")
    }
    let mutable di = 0
    let payload = event.data
    if payload.length() == 0 then {
        out.append("data: \n\n")
        return out.to_string()
    }
    while di < payload.length() {
        let mutable start = di
        while start < payload.length() and payload[start] != '\n' {
            start += 1
        }
        out.append("data: ")
        let mutable line = payload[from di until start]
        if line.length() > 0 and line[line.length() - 1] == '\r' then {
            line = line[from 0 until line.length() - 1]
        }
        out.append(line)
        out.append("\n")
        di = start + 1
    }
    out.append("\n")
    return out.to_string()
}

function nethttp_new_stream_response_reader(stream: TcpStream, tls_opt: Option<TlsConn>, max_header_bytes: integer = 65536) -> Result<NethttpResponseReader, Error> {
    return nethttp_response_read_stream(stream, tls_opt, max_header_bytes)
}

function nethttp_stream_response_read(mutable reader: NethttpResponseReader, max_bytes: integer = 65536) -> Result<Bytes, Error> {
    return nethttp_response_reader_read(reader, max_bytes)
}

function nethttp_stream_response_read_all(mutable reader: NethttpResponseReader, max_bytes: integer = 67108864) -> Result<Bytes, Error> {
    return nethttp_response_reader_read_all(reader, max_bytes)
}

function nethttp_stream_response_result(reader: NethttpResponseReader) -> NethttpResponse {
    return nethttp_response_reader_result(reader)
}

function nethttp_stream_response_close(mutable reader: NethttpResponseReader) {
    nethttp_response_reader_close(reader)
}

function nethttp_new_sse_reader_for(reader: NethttpResponseReader) -> NethttpSseReader {
    return nethttp_new_sse_reader(reader)
}

// ------------------------------------------------------------- transport & client

function nethttp_new_transport() -> NethttpTransport {
    nethttp_idle_pool_ensure(NETHTTP_IDLE_POOL)
    return NethttpTransport(
        proxy: Option.some(value: function (req: NethttpRequest) -> Result<Option<NeturlUrl>, Error> {
            return nethttp_proxy_from_environment(req)
        }),
        on_proxy_connect_response: Option.none,
        dial_context: Option.none,
        dial: Option.none,
        dial_tls_context: Option.none,
        dial_tls: Option.none,
        tls_client_config: Option.none,
        tls_handshake_timeout: Duration(nanoseconds: 10000000000),
        disable_keep_alives: false,
        disable_compression: false,
        max_idle_conns: 100,
        max_idle_conns_per_host: 0,
        max_conns_per_host: 0,
        idle_conn_timeout: Duration(nanoseconds: 90000000000),
        response_header_timeout: Duration(nanoseconds: 0),
        expect_continue_timeout: Duration(nanoseconds: 1000000000),
        tls_next_proto: [],
        proxy_connect_header: http.headers(),
        get_proxy_connect_header: Option.none,
        max_response_header_bytes: 0,
        write_buffer_size: 4096,
        read_buffer_size: 4096,
        force_attempt_http2: false,
        http2: Option.none,
        protocols: Option.none,
        registered_protocols: [])
}

function nethttp_global_init(mutable g: NethttpGlobalState) {
    if g.initialized then { return }
    let transport = nethttp_new_transport()
    g.transport = transport
    g.client = NethttpClient(
        transport: Option.some(value: nethttp_transport_round_tripper(transport)),
        check_redirect: Option.none,
        jar: Option.none,
        timeout: Duration(nanoseconds: 0))
    g.mux = NethttpServeMux(routes: [])
    g.initialized = true
}

function nethttp_default_client() -> NethttpClient {
    nethttp_global_init(NETHTTP_GLOBAL)
    return NETHTTP_GLOBAL.client
}

function nethttp_default_transport_record() -> NethttpTransport {
    nethttp_global_init(NETHTTP_GLOBAL)
    return NETHTTP_GLOBAL.transport
}

function nethttp_transport_clone(transport: NethttpTransport) -> NethttpTransport {
    let mutable protocols_copy: [(string, NethttpRoundTripper)] = []
    let mutable i = 0
    while i < transport.registered_protocols.length() {
        let (scheme, rt) = transport.registered_protocols[i]
        protocols_copy.push((scheme, rt))
        i += 1
    }
    return NethttpTransport(
        proxy: transport.proxy,
        on_proxy_connect_response: transport.on_proxy_connect_response,
        dial_context: transport.dial_context,
        dial: transport.dial,
        dial_tls_context: transport.dial_tls_context,
        dial_tls: transport.dial_tls,
        tls_client_config: transport.tls_client_config,
        tls_handshake_timeout: transport.tls_handshake_timeout,
        disable_keep_alives: transport.disable_keep_alives,
        disable_compression: transport.disable_compression,
        max_idle_conns: transport.max_idle_conns,
        max_idle_conns_per_host: transport.max_idle_conns_per_host,
        max_conns_per_host: transport.max_conns_per_host,
        idle_conn_timeout: transport.idle_conn_timeout,
        response_header_timeout: transport.response_header_timeout,
        expect_continue_timeout: transport.expect_continue_timeout,
        tls_next_proto: transport.tls_next_proto,
        proxy_connect_header: http.headers_clone(transport.proxy_connect_header),
        get_proxy_connect_header: transport.get_proxy_connect_header,
        max_response_header_bytes: transport.max_response_header_bytes,
        write_buffer_size: transport.write_buffer_size,
        read_buffer_size: transport.read_buffer_size,
        force_attempt_http2: transport.force_attempt_http2,
        http2: transport.http2,
        protocols: transport.protocols,
        registered_protocols: protocols_copy)
}

function nethttp_transport_cancel_request(transport: NethttpTransport, mutable req: NethttpRequest) {
    req.cancel = true
}

function nethttp_idle_pool_ensure(mutable pool: NethttpIdlePool) {
    if pool.lock_ready then { return }
    let created = sync.mutex()
    pool.lock_handle = created.handle
    pool.lock_ready = true
}

function nethttp_idle_pool_lock(pool: NethttpIdlePool) {
    let _ = sync.mutex_lock(SyncMutex(handle: pool.lock_handle))
}

function nethttp_idle_pool_unlock(pool: NethttpIdlePool) {
    let _ = sync.mutex_unlock(SyncMutex(handle: pool.lock_handle))
}

function nethttp_idle_pool_close_entry(entry: NethttpIdleConn) {
    let stream = TcpStream(handle: entry.stream_handle)
    nethttp_conn_close(stream, entry.tls_conn)
}

function nethttp_idle_pool_clear(mutable pool: NethttpIdlePool) {
    nethttp_idle_pool_ensure(pool)
    nethttp_idle_pool_lock(pool)
    let mutable to_close: [NethttpIdleConn] = []
    let mutable i = 0
    while i < pool.entries.length() {
        to_close.push(pool.entries[i])
        i += 1
    }
    let mutable legacy: [integer] = []
    i = 0
    while i < pool.handles.length() {
        let handle = pool.handles[i]
        let mutable found = false
        let mutable j = 0
        while j < to_close.length() {
            if to_close[j].stream_handle == handle then { found = true }
            j += 1
        }
        if not found then { legacy.push(handle) }
        i += 1
    }
    let mutable kept: [NethttpIdleConn] = []
    pool.entries = kept
    let mutable kept_handles: [integer] = []
    pool.handles = kept_handles
    nethttp_idle_pool_unlock(pool)
    i = 0
    while i < to_close.length() {
        nethttp_idle_pool_close_entry(to_close[i])
        i += 1
    }
    i = 0
    while i < legacy.length() {
        let stream = TcpStream(handle: legacy[i])
        let _ = network.stream_close(stream)
        i += 1
    }
}

function nethttp_transport_close_idle_connections(transport: NethttpTransport) {
    nethttp_idle_pool_clear(NETHTTP_IDLE_POOL)
    nethttp_h2_pool_clear()
}

function nethttp_idle_pool_take(scheme: string, host: string, port: integer, is_tls: boolean, protocol: string, idle_timeout_ns: integer) -> Option<NethttpIdleConn> {
    nethttp_idle_pool_ensure(NETHTTP_IDLE_POOL)
    nethttp_idle_pool_lock(NETHTTP_IDLE_POOL)
    let now_ns = _runtime_time_monotonic_ns()
    let mutable best = -1
    let mutable i = 0
    while i < NETHTTP_IDLE_POOL.entries.length() {
        let entry = NETHTTP_IDLE_POOL.entries[i]
        let matches = entry.scheme == scheme and entry.host == host and entry.port == port and entry.is_tls == is_tls and entry.protocol == protocol
        let expired = idle_timeout_ns > 0 and now_ns - entry.idle_since_ns > idle_timeout_ns
        if matches and not expired then { best = i }
        i += 1
    }
    let mutable picked: Option<NethttpIdleConn> = Option.none
    let mutable kept: [NethttpIdleConn] = []
    let mutable close_list: [NethttpIdleConn] = []
    let mutable kept_handles: [integer] = []
    i = 0
    while i < NETHTTP_IDLE_POOL.entries.length() {
        let entry = NETHTTP_IDLE_POOL.entries[i]
        let expired = idle_timeout_ns > 0 and now_ns - entry.idle_since_ns > idle_timeout_ns
        if i == best then {
            picked = Option.some(value: entry)
        } else if expired then {
            close_list.push(entry)
        } else {
            kept.push(entry)
            kept_handles.push(entry.stream_handle)
        }
        i += 1
    }
    let mutable pool = NETHTTP_IDLE_POOL
    pool.entries = kept
    pool.handles = kept_handles
    nethttp_idle_pool_unlock(NETHTTP_IDLE_POOL)
    let mutable ci = 0
    while ci < close_list.length() {
        nethttp_idle_pool_close_entry(close_list[ci])
        ci += 1
    }
    return picked
}

function nethttp_idle_pool_put(entry: NethttpIdleConn, max_idle_conns: integer, max_idle_per_host: integer, idle_timeout_ns: integer) -> boolean {
    nethttp_idle_pool_ensure(NETHTTP_IDLE_POOL)
    nethttp_idle_pool_lock(NETHTTP_IDLE_POOL)
    let now_ns = _runtime_time_monotonic_ns()
    let mutable kept: [NethttpIdleConn] = []
    let mutable close_list: [NethttpIdleConn] = []
    let mutable per_host = 0
    let mutable i = 0
    while i < NETHTTP_IDLE_POOL.entries.length() {
        let existing = NETHTTP_IDLE_POOL.entries[i]
        let expired = idle_timeout_ns > 0 and now_ns - existing.idle_since_ns > idle_timeout_ns
        if expired then {
            close_list.push(existing)
        } else {
            kept.push(existing)
            if existing.scheme == entry.scheme and existing.host == entry.host and existing.port == entry.port and existing.is_tls == entry.is_tls and existing.protocol == entry.protocol then {
                per_host += 1
            }
        }
        i += 1
    }
    let total_after = kept.length() + 1
    let mutable stored = true
    let mutable total_limit = 100
    if max_idle_conns > 0 then { total_limit = max_idle_conns }
    let mutable host_limit = NETHTTP_DEFAULT_MAX_IDLE_CONNS_PER_HOST
    if max_idle_per_host > 0 then { host_limit = max_idle_per_host }
    if total_after > total_limit then { stored = false }
    if per_host + 1 > host_limit then { stored = false }
    let mutable kept_handles: [integer] = []
    if stored then {
        kept.push(entry)
        i = 0
        while i < kept.length() {
            kept_handles.push(kept[i].stream_handle)
            i += 1
        }
    } else {
        i = 0
        while i < kept.length() {
            kept_handles.push(kept[i].stream_handle)
            i += 1
        }
    }
    let mutable pool = NETHTTP_IDLE_POOL
    pool.entries = kept
    pool.handles = kept_handles
    nethttp_idle_pool_unlock(NETHTTP_IDLE_POOL)
    let mutable ci = 0
    while ci < close_list.length() {
        nethttp_idle_pool_close_entry(close_list[ci])
        ci += 1
    }
    return stored
}

function nethttp_idle_pool_count() -> integer {
    nethttp_idle_pool_ensure(NETHTTP_IDLE_POOL)
    nethttp_idle_pool_lock(NETHTTP_IDLE_POOL)
    let count = NETHTTP_IDLE_POOL.entries.length()
    nethttp_idle_pool_unlock(NETHTTP_IDLE_POOL)
    return count
}

function nethttp_idle_pool_handles() -> [integer] {
    nethttp_idle_pool_ensure(NETHTTP_IDLE_POOL)
    nethttp_idle_pool_lock(NETHTTP_IDLE_POOL)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < NETHTTP_IDLE_POOL.entries.length() {
        out.push(NETHTTP_IDLE_POOL.entries[i].stream_handle)
        i += 1
    }
    nethttp_idle_pool_unlock(NETHTTP_IDLE_POOL)
    return out
}

function nethttp_transport_register_protocol(mutable transport: NethttpTransport, scheme: string, rt: NethttpRoundTripper) -> Result<unit, Error> {
    let mutable name = strings.to_ascii_lower(scheme)
    name = strings.trim_suffix(name, ":")
    if name.length() == 0 then {
        return Result.error(problem: nethttp_invalid("http: invalid protocol scheme"))
    }
    let mutable i = 0
    while i < transport.registered_protocols.length() {
        let (existing, current) = transport.registered_protocols[i]
        if existing == name then {
            transport.registered_protocols[i] = (name, rt)
            return Result.ok(value: ())
        }
        i += 1
    }
    transport.registered_protocols.push((name, rt))
    return Result.ok(value: ())
}

function nethttp_transport_lookup_protocol(transport: NethttpTransport, scheme: string) -> Option<NethttpRoundTripper> {
    let mutable i = 0
    while i < transport.registered_protocols.length() {
        let (existing, rt) = transport.registered_protocols[i]
        if existing == scheme then {
            return Option.some(value: rt)
        }
        i += 1
    }
    return Option.none
}

function nethttp_round_tripper_round_trip(rt: NethttpRoundTripper, req: NethttpRequest) -> Result<NethttpResponse, Error> {
    let callback = rt.round_trip
    return callback(req)
}

function nethttp_transport_round_tripper(transport: NethttpTransport) -> NethttpRoundTripper {
    return NethttpRoundTripper(round_trip: function (req: NethttpRequest) -> Result<NethttpResponse, Error> {
        return nethttp_transport_round_trip(transport, req)
    })
}

function nethttp_format_host_port(host: string, port: integer) -> string {
    if strings.contains(host, ":") then {
        return "[" + host + "]:" + string(port)
    }
    return host + ":" + string(port)
}

function nethttp_context_timeout_ms(ctx: Context) -> integer {
    let deadline = context.deadline(ctx)
    when deadline is {
        Option.some(value: instant) => { return nethttp_deadline_to_timeout_ms(instant) }
        Option.none => { return 0 }
    }
}

function nethttp_apply_timeout(stream: TcpStream, ctx: Context, response_header_timeout: Duration) {
    let mutable timeout = nethttp_context_timeout_ms(ctx)
    if response_header_timeout.nanoseconds > 0 then {
        let header_ms = response_header_timeout.nanoseconds / 1000000
        if timeout == 0 or header_ms < timeout then { timeout = header_ms }
    }
    if timeout > 0 then {
        let _ = network.stream_set_timeout(stream, timeout)
    }
}

function nethttp_resolve_host(host: string, port: integer, trace: Option<HttptraceClientTrace>) -> Result<[SocketAddress], Error> {
    when trace is {
        Option.some(value: trace_value) => { httptrace.dns_start(trace_value, host) }
        Option.none => { }
    }
    let parsed = network.parse_ip(host)
    when parsed is {
        Result.ok(value: ip) => {
            let mutable addrs: [SocketAddress] = []
            addrs.push(SocketAddress(ip: ip, port: port))
            when trace is {
                Option.some(value: trace_value) => { httptrace.dns_done(trace_value, addrs, false, Option.none) }
                Option.none => { }
            }
            return Result.ok(value: addrs)
        }
        Result.error(problem: ignored) => { }
    }
    let resolved = network.resolve(host, port)
    when resolved is {
        Result.ok(value: addrs) => {
            when trace is {
                Option.some(value: trace_value) => { httptrace.dns_done(trace_value, addrs, false, Option.none) }
                Option.none => { }
            }
            return Result.ok(value: addrs)
        }
        Result.error(problem: e) => {
            let mutable empty: [SocketAddress] = []
            when trace is {
                Option.some(value: trace_value) => { httptrace.dns_done(trace_value, empty, false, Option.some(value: e)) }
                Option.none => { }
            }
            return Result.error(problem: e)
        }
    }
}

function nethttp_dial_stream(transport: NethttpTransport, ctx: Context, address: SocketAddress, trace: Option<HttptraceClientTrace>) -> Result<TcpStream, Error> {
    let address_text = network.address_text(address)
    when trace is {
        Option.some(value: trace_value) => { httptrace.connect_start(trace_value, "tcp", address_text) }
        Option.none => { }
    }
    let mutable result: Result<TcpStream, Error> = network.tcp_connect(address)
    let mutable used_custom = false
    when transport.dial_context is {
        Option.some(value: fn) => {
            result = fn(ctx, "tcp", address_text)
            used_custom = true
        }
        Option.none => { }
    }
    if not used_custom then {
        when transport.dial is {
            Option.some(value: fn) => {
                result = fn("tcp", address_text)
            }
            Option.none => { }
        }
    }
    when result is {
        Result.ok(value: stream) => {
            when trace is {
                Option.some(value: trace_value) => { httptrace.connect_done(trace_value, "tcp", address_text, Option.none) }
                Option.none => { }
            }
        }
        Result.error(problem: e) => {
            when trace is {
                Option.some(value: trace_value) => { httptrace.connect_done(trace_value, "tcp", address_text, Option.some(value: e)) }
                Option.none => { }
            }
        }
    }
    return result
}

function nethttp_tls_config_for(transport: NethttpTransport, host: string) -> TlsConfig {
    let mutable config = tls.default_config(host)
    when transport.tls_client_config is {
        Option.some(value: provided) => { config = provided }
        Option.none => { }
    }
    return config
}

function nethttp_failed_tls_state(host: string) -> TlsConnectionState {
    return TlsConnectionState(
        version: 0,
        cipher_suite: 0,
        handshake_complete: false,
        server_name: host,
        peer_certificates: [],
        verified_chains: false,
        did_resume: false,
        curve_id: 0,
        negotiated_protocol: "",
        local_certificate: Option.none,
        negotiated_protocol_is_mutual: false,
        ech_accepted: false,
        hello_retry_request: false,
        ocsp_response: bytes.new(),
        signed_certificate_timestamps: [],
        tls_unique: bytes.new(),
        exporter_master_secret: bytes.new())
}

function nethttp_tls_config_for_alpn(transport: NethttpTransport, host: string, alpn_protos: [string]) -> TlsConfig {
    let mutable config = nethttp_tls_config_for(transport, host)
    if alpn_protos.length() == 0 then { return config }
    let mutable should_set = true
    when transport.tls_client_config is {
        Option.some(value: provided) => {
            if provided.next_protos.length() > 0 then { should_set = false }
            config = tls.config_clone(config)
        }
        Option.none => { }
    }
    if should_set then {
        tls.config_set_next_protos(config, alpn_protos)
    }
    return config
}

function nethttp_handshake_tls_with_alpn(transport: NethttpTransport, ctx: Context, stream: TcpStream, host: string, trace: Option<HttptraceClientTrace>, alpn_protos: [string]) -> Result<TlsConn, Error> {
    let config = nethttp_tls_config_for_alpn(transport, host, alpn_protos)
    when trace is {
        Option.some(value: trace_value) => { httptrace.tls_handshake_start(trace_value) }
        Option.none => { }
    }
    let result = tls.client_handshake(stream, config)
    when result is {
        Result.ok(value: conn) => {
            when trace is {
                Option.some(value: trace_value) => { httptrace.tls_handshake_done(trace_value, conn.state, Option.none) }
                Option.none => { }
            }
        }
        Result.error(problem: e) => {
            when trace is {
                Option.some(value: trace_value) => {
                    httptrace.tls_handshake_done(trace_value, nethttp_failed_tls_state(host), Option.some(value: e))
                }
                Option.none => { }
            }
        }
    }
    return result
}

function nethttp_handshake_tls(transport: NethttpTransport, ctx: Context, stream: TcpStream, host: string, trace: Option<HttptraceClientTrace>) -> Result<TlsConn, Error> {
    let mutable no_protos: [string] = []
    return nethttp_handshake_tls_with_alpn(transport, ctx, stream, host, trace, no_protos)
}

function nethttp_custom_dial_tls(transport: NethttpTransport, ctx: Context, address_text: string, host: string, trace: Option<HttptraceClientTrace>) -> Result<TlsConn, Error> {
    when trace is {
        Option.some(value: trace_value) => { httptrace.tls_handshake_start(trace_value) }
        Option.none => { }
    }
    let mutable result: Result<TlsConn, Error> = Result.error(problem: nethttp_invalid("http: no TLS dialer"))
    let mutable used = false
    when transport.dial_tls_context is {
        Option.some(value: fn) => {
            result = fn(ctx, "tcp", address_text)
            used = true
        }
        Option.none => { }
    }
    if not used then {
        when transport.dial_tls is {
            Option.some(value: fn) => {
                result = fn("tcp", address_text)
            }
            Option.none => { }
        }
    }
    when result is {
        Result.ok(value: conn) => {
            when trace is {
                Option.some(value: trace_value) => { httptrace.tls_handshake_done(trace_value, conn.state, Option.none) }
                Option.none => { }
            }
        }
        Result.error(problem: e) => {
            when trace is {
                Option.some(value: trace_value) => {
                    httptrace.tls_handshake_done(trace_value, nethttp_failed_tls_state(host), Option.some(value: e))
                }
                Option.none => { }
            }
        }
    }
    return result
}

function nethttp_conn_write(stream: TcpStream, tls_opt: Option<TlsConn>, data: Bytes) -> Result<unit, Error> {
    when tls_opt is {
        Option.some(value: conn) => {
            let mutable tls_conn = conn
            when tls.conn_write(tls_conn, data) is {
                Result.ok(value: count) => { return Result.ok(value: ()) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Option.none => {
            when network.stream_write_all(stream, data) is {
                Result.ok(value: count) => { return Result.ok(value: ()) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
}

function nethttp_conn_read(stream: TcpStream, tls_opt: Option<TlsConn>, max_bytes: integer) -> Result<Bytes, Error> {
    when tls_opt is {
        Option.some(value: conn) => {
            let mutable tls_conn = conn
            return tls.conn_read(tls_conn, max_bytes)
        }
        Option.none => {
            return network.stream_read(stream, max_bytes)
        }
    }
}

function nethttp_conn_close(stream: TcpStream, tls_opt: Option<TlsConn>) {
    when tls_opt is {
        Option.some(value: conn) => {
            let mutable tls_conn = conn
            let _ = tls.conn_close(tls_conn)
        }
        Option.none => { }
    }
    let _ = network.stream_close(stream)
}

function nethttp_proxy_authorization(proxy: NeturlUrl) -> string {
    when neturl.url_user(proxy) is {
        Option.some(value: info) => {
            let (password, has_password) = gurlx.password(info)
            let mutable credentials = gurlx.username(info) + ":"
            if has_password then { credentials = credentials + password }
            return "Basic " + base64.encode(bytes.from_string(credentials))
        }
        Option.none => { return "" }
    }
}

function nethttp_proxy_connect(transport: NethttpTransport, ctx: Context, stream: TcpStream, proxy: NeturlUrl, target_host: string, target_port: integer) -> Result<unit, Error> {
    let authority = nethttp_format_host_port(target_host, target_port)
    let auth = nethttp_proxy_authorization(proxy)
    let mutable out = new_string_builder()
    out.append("CONNECT ")
    out.append(authority)
    out.append(" HTTP/1.1\r\n")
    out.append("Host: ")
    out.append(authority)
    out.append("\r\n")
    if auth.length() > 0 then {
        out.append("Proxy-Authorization: ")
        out.append(auth)
        out.append("\r\n")
    }
    // Include any custom proxy CONNECT headers.
    let mutable i = 0
    while i < transport.proxy_connect_header.items.length() {
        let item = transport.proxy_connect_header.items[i]
        out.append(item.name)
        out.append(": ")
        out.append(item.value)
        out.append("\r\n")
        i += 1
    }
    out.append("\r\n")
    let connect_bytes = bytes.from_string(out.to_string())
    let written = network.stream_write_all(stream, connect_bytes)
    when written is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let header_data = http.read_until_header_end(stream, 65536)
    when header_data is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            let parsed = http.parse_response(data)
            when parsed is {
                Result.ok(value: raw) => {
                    let resp = nethttp_response_from_http(raw, Option.none)
                    let callback_result = transport.on_proxy_connect_response
                    when callback_result is {
                        Option.some(value: callback) => {
                            let checked = callback(ctx, proxy, nethttp_blank_request(), resp)
                            when checked is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                        }
                        Option.none => { }
                    }
                    if raw.status_code != 200 then {
                        return Result.error(problem: nethttp_io_error("proxyconnect tcp: status " + string(raw.status_code)))
                    }
                    return Result.ok(value: ())
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
}

function nethttp_find_header_end(data: Bytes) -> integer {
    let total = bytes.length(data)
    let mutable i = 0
    while i + 3 < total {
        if _runtime_bytes_get(data, i) == 13 and _runtime_bytes_get(data, i + 1) == 10 and _runtime_bytes_get(data, i + 2) == 13 and _runtime_bytes_get(data, i + 3) == 10 then {
            return i
        }
        i += 1
    }
    return -1
}

function nethttp_consume_interim(data: Bytes, trace: Option<HttptraceClientTrace>) -> Option<Bytes> {
    let header_end = nethttp_find_header_end(data)
    if header_end < 0 then { return Option.none }
    let header_section = bytes.slice(data, 0, header_end + 4)
    let parsed = http.parse_response(header_section)
    when parsed is {
        Result.ok(value: raw) => {
            if raw.status_code >= 100 and raw.status_code <= 199 and raw.status_code != 101 then {
                when trace is {
                    Option.some(value: trace_value) => {
                        httptrace.got_1xx_response(trace_value, raw.status_code, raw.headers)
                        if raw.status_code == 100 then {
                            httptrace.got_100_continue(trace_value)
                        }
                    }
                    Option.none => { }
                }
                return Option.some(value: bytes.slice(data, header_end + 4, bytes.length(data)))
            }
        }
        Result.error(problem: e) => { }
    }
    return Option.none
}

function nethttp_parse_client_response(data: Bytes, req: NethttpRequest, tls_state: Option<TlsConnectionState>, disable_compression: boolean) -> Result<NethttpResponse, Error> {
    let parsed = http.parse_response(data)
    when parsed is {
        Result.ok(value: raw) => {
            let mutable resp = nethttp_response_from_http(raw, Option.some(value: req))
            resp.tls = tls_state
            // Detect protocol version from the status line.
            if bytes.length(data) >= 8 then {
                let prefix = bytes.slice(data, 0, 8)
                when bytes.to_string(prefix) is {
                    Result.ok(value: text) => {
                        if text == "HTTP/1.0" then {
                            resp.proto = "HTTP/1.0"
                            resp.proto_major = 1
                            resp.proto_minor = 0
                        }
                    }
                    Result.error(problem: e) => { }
                }
            }
            let encoding = strings.to_ascii_lower(nethttp_header_get(resp.header, "Content-Encoding"))
            if not disable_compression and (encoding == "gzip" or encoding == "x-gzip") and bytes.length(resp.body) > 0 then {
                when compression.gzip_decompress(resp.body) is {
                    Result.ok(value: decoded) => {
                        resp.body = decoded
                        resp.content_length = -1
                        resp.uncompressed = true
                        resp.header = http.headers_remove(resp.header, "Content-Encoding")
                        resp.header = http.headers_remove(resp.header, "Content-Length")
                    }
                    Result.error(problem: e) => {
                        return Result.error(problem: e)
                    }
                }
            }
            return Result.ok(value: resp)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_header_token_present(headers: HttpHeaders, name: string, token: string) -> boolean {
    let values = http.headers_get_all(headers, name)
    let wanted = strings.to_ascii_lower(token)
    let mutable i = 0
    while i < values.length() {
        let parts = strings.split(values[i], ",")
        let mutable j = 0
        while j < parts.length() {
            let part = strings.to_ascii_lower(strings.trim(parts[j]))
            if part == wanted then { return true }
            j += 1
        }
        i += 1
    }
    return false
}

function nethttp_parse_response_head(data: Bytes, max_header_bytes: integer) -> Result<(NethttpStatusLine, HttpHeaders, integer), Error> {
    let header_end = nethttp_find_header_end(data)
    if header_end < 0 then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http: incomplete response headers"))
    }
    let body_start = header_end + 4
    if body_start > max_header_bytes then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.out_of_range, "http: response headers exceed the size limit"))
    }
    let header_text_result = bytes.to_string(bytes.slice(data, 0, header_end))
    let mutable header_text = ""
    when header_text_result is {
        Result.error(problem: e) => {
            return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http: response headers are not valid UTF-8"))
        }
        Result.ok(value: text) => { header_text = text }
    }
    let lines = strings.split(header_text, "\r\n")
    if lines.length() == 0 then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http: empty response"))
    }
    let parsed_line = nethttp_status_line_parse(lines[0])
    let mutable status_line = NethttpStatusLine(version: "HTTP/1.1", code: 0, reason: "")
    when parsed_line is {
        Result.ok(value: parsed) => { status_line = parsed }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let headers_result = http.parse_headers(lines, 1)
    let mutable headers = http.headers()
    when headers_result is {
        Result.ok(value: h) => { headers = h }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: (status_line, headers, body_start))
}

function nethttp_response_is_bodyless(req: NethttpRequest, status_code: integer) -> boolean {
    if strings.to_ascii_upper(req.method) == "HEAD" then { return true }
    if status_code >= 100 and status_code <= 199 then { return true }
    if status_code == 204 or status_code == 304 then { return true }
    return false
}

function nethttp_find_crlf_from(data: Bytes, position: integer) -> integer {
    let total = bytes.length(data)
    let mutable index = position
    while index + 1 < total {
        if _runtime_bytes_get(data, index) == 13 and _runtime_bytes_get(data, index + 1) == 10 then {
            return index
        }
        index += 1
    }
    return -1
}

// Scan a chunked body starting at `start` and return the byte offset just
// after the terminating zero chunk and trailer section.  Returns -1 when the
// data is not complete yet and tolerates trailing bytes after the body.
function nethttp_scan_chunked_end(data: Bytes, start: integer) -> Result<integer, Error> {
    let total = bytes.length(data)
    let mutable position = start
    while true {
        let cr = nethttp_find_crlf_from(data, position)
        if cr < 0 then { return Result.ok(value: -1) }
        let line_bytes = bytes.slice(data, position, cr)
        let line_result = bytes.to_string(line_bytes)
        let mutable line = ""
        when line_result is {
            Result.ok(value: text) => { line = text }
            Result.error(problem: e) => {
                return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http: chunk size line is not valid text"))
            }
        }
        let size_result = http.chunk_size_from_line(line)
        let mutable chunk_size = 0
        when size_result is {
            Result.ok(value: size) => { chunk_size = size }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        position = cr + 2
        if chunk_size == 0 then {
            while true {
                let trailer_cr = nethttp_find_crlf_from(data, position)
                if trailer_cr < 0 then { return Result.ok(value: -1) }
                if trailer_cr == position then {
                    return Result.ok(value: position + 2)
                }
                position = trailer_cr + 2
            }
        }
        if position + chunk_size + 2 > total then {
            return Result.ok(value: -1)
        }
        if _runtime_bytes_get(data, position + chunk_size) != 13 or _runtime_bytes_get(data, position + chunk_size + 1) != 10 then {
            return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http: chunk data is not followed by CRLF"))
        }
        position += chunk_size + 2
    }
    return Result.ok(value: -1)
}

function nethttp_client_response_end(data: Bytes, req: NethttpRequest, eof: boolean, max_header_bytes: integer) -> Result<integer, Error> {
    let header_end = nethttp_find_header_end(data)
    if header_end < 0 then {
        if bytes.length(data) > max_header_bytes then {
            return Result.error(problem: nethttp_kind_error(ErrorKind.out_of_range, "http: response headers exceed the size limit"))
        }
        if eof then {
            return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http: unexpected EOF reading response headers"))
        }
        return Result.ok(value: -1)
    }
    let head_result = nethttp_parse_response_head(data, max_header_bytes)
    let mutable status_line = NethttpStatusLine(version: "HTTP/1.1", code: 0, reason: "")
    let mutable headers = http.headers()
    let mutable body_start = header_end + 4
    when head_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: triple) => {
            let (sl, hs, bs) = triple
            status_line = sl
            headers = hs
            body_start = bs
        }
    }
    if nethttp_response_is_bodyless(req, status_line.code) then {
        return Result.ok(value: body_start)
    }
    let framing_result = http.body_framing(headers)
    let mutable framing = HttpFraming(kind: 0, length: 0)
    when framing_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: f) => { framing = f }
    }
    if framing.kind == 2 then {
        let scan = nethttp_scan_chunked_end(data, body_start)
        when scan is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: end_pos) => {
                if end_pos < 0 then {
                    if eof then {
                        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http: unexpected EOF reading chunked response"))
                    }
                    return Result.ok(value: -1)
                }
                return Result.ok(value: end_pos)
            }
        }
    }
    if framing.kind == 1 then {
        let needed = body_start + framing.length
        if bytes.length(data) < needed then {
            if eof then {
                return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http: unexpected EOF reading response body"))
            }
            return Result.ok(value: -1)
        }
        return Result.ok(value: needed)
    }
    if eof then {
        return Result.ok(value: bytes.length(data))
    }
    return Result.ok(value: -1)
}

function nethttp_parse_client_response_exact(data: Bytes, req: NethttpRequest, tls_state: Option<TlsConnectionState>, disable_compression: boolean, consume_end: integer, max_header_bytes: integer) -> Result<NethttpResponse, Error> {
    let head_result = nethttp_parse_response_head(data, max_header_bytes)
    let mutable status_line = NethttpStatusLine(version: "HTTP/1.1", code: 0, reason: "")
    let mutable headers = http.headers()
    let mutable body_start = 0
    when head_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: triple) => {
            let (sl, hs, bs) = triple
            status_line = sl
            headers = hs
            body_start = bs
        }
    }
    let bodyless = nethttp_response_is_bodyless(req, status_line.code)
    let framing_result = http.body_framing(headers)
    let mutable framing = HttpFraming(kind: 0, length: 0)
    when framing_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: f) => { framing = f }
    }
    let mutable body = bytes.new()
    let mutable transfer_encoding: [string] = []
    if not bodyless then {
        if framing.kind == 1 then {
            body = bytes.slice(data, body_start, body_start + framing.length)
        } else if framing.kind == 2 then {
            let exact = bytes.slice(data, 0, consume_end)
            let decoded = http.decode_chunked(exact, body_start)
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: b) => { body = b }
            }
            transfer_encoding.push("chunked")
        } else {
            body = bytes.slice(data, body_start, consume_end)
        }
    }
    let raw = HttpResponse(
        status_code: status_line.code,
        reason: status_line.reason,
        headers: headers,
        body: body)
    let mutable resp = nethttp_response_from_http(raw, Option.some(value: req))
    resp.proto = status_line.version
    resp.proto_major = 1
    if status_line.version == "HTTP/1.0" then {
        resp.proto_minor = 0
    } else {
        resp.proto_minor = 1
    }
    resp.transfer_encoding = transfer_encoding
    resp.tls = tls_state
    let connection_close = nethttp_header_token_present(resp.header, "Connection", "close")
    let connection_keep = nethttp_header_token_present(resp.header, "Connection", "keep-alive")
    if connection_close then {
        resp.close = true
    } else if status_line.version == "HTTP/1.0" and not connection_keep then {
        resp.close = true
    } else if not bodyless and framing.kind == 0 then {
        // A body delimited by connection close cannot be reused even when the
        // peer did not send an explicit Connection: close header.
        resp.close = true
    } else {
        resp.close = false
    }
    let encoding = strings.to_ascii_lower(nethttp_header_get(resp.header, "Content-Encoding"))
    if not disable_compression and (encoding == "gzip" or encoding == "x-gzip") and bytes.length(resp.body) > 0 then {
        when compression.gzip_decompress(resp.body) is {
            Result.ok(value: decoded) => {
                resp.body = decoded
                resp.content_length = -1
                resp.uncompressed = true
                resp.header = http.headers_remove(resp.header, "Content-Encoding")
                resp.header = http.headers_remove(resp.header, "Content-Length")
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: resp)
}

function nethttp_response_can_reuse(req: NethttpRequest, resp: NethttpResponse, request_keep_alive: boolean) -> boolean {
    if not request_keep_alive then { return false }
    if resp.close then { return false }
    if resp.status_code == 101 then { return false }
    if nethttp_response_is_bodyless(req, resp.status_code) then { return true }
    if nethttp_header_token_present(resp.header, "Transfer-Encoding", "chunked") then { return true }
    if http.headers_get_all(resp.header, "Content-Length").length() > 0 then { return true }
    return false
}

function nethttp_trace_header_fields(trace: HttptraceClientTrace, headers: HttpHeaders) {
    let mutable i = 0
    while i < headers.items.length() {
        let name = headers.items[i].name
        let mutable values: [string] = []
        let mutable j = 0
        while j < headers.items.length() {
            if headers.items[j].name == name then {
                values.push(headers.items[j].value)
            }
            j += 1
        }
        httptrace.wrote_header_field(trace, name, values)
        i += 1
    }
}

function nethttp_protocols_allow_http2(transport: NethttpTransport) -> boolean {
    when transport.protocols is {
        Option.some(value: protocols) => { return protocols.http2 }
        Option.none => { }
    }
    if transport.force_attempt_http2 then { return true }
    when transport.tls_client_config is {
        Option.none => { return true }
        Option.some(value: _) => { }
    }
    return false
}

function nethttp_protocols_allow_h2c(transport: NethttpTransport) -> boolean {
    when transport.protocols is {
        Option.some(value: protocols) => { return protocols.unencrypted_http2 }
        Option.none => { }
    }
    return false
}

function nethttp_transport_alpn_protos(transport: NethttpTransport) -> [string] {
    let mutable want_h2 = false
    when transport.protocols is {
        Option.some(value: protocols) => { want_h2 = protocols.http2 }
        Option.none => {
            want_h2 = nethttp_protocols_allow_http2(transport)
        }
    }
    let mutable protos: [string] = []
    if want_h2 then {
        protos.push("h2")
    }
    protos.push("http/1.1")
    return protos
}

function nethttp_request_wants_close(req: NethttpRequest) -> boolean {
    if req.close then { return true }
    return nethttp_header_token_present(req.header, "Connection", "close")
}

function nethttp_request_is_replayable(req: NethttpRequest) -> boolean {
    if bytes.length(req.body) == 0 then { return true }
    let method = strings.to_ascii_upper(req.method)
    if method == "GET" or method == "HEAD" or method == "OPTIONS" or method == "TRACE" or method == "PUT" or method == "DELETE" then {
        return true
    }
    when req.get_body is {
        Option.some(value: _) => { return true }
        Option.none => { }
    }
    return false
}

function nethttp_transport_dial_conn(transport: NethttpTransport, req: NethttpRequest, is_tls: boolean, host: string, port: integer, use_proxy: boolean, proxy_url: Option<NeturlUrl>, trace: Option<HttptraceClientTrace>, alpn_protos: [string]) -> Result<NethttpOpenedConn, Error> {
    let mutable dial_host = host
    let mutable dial_port = port
    if use_proxy then {
        when proxy_url is {
            Option.some(value: proxy) => {
                dial_host = proxy.host
                if proxy.port > 0 then { dial_port = proxy.port } else { dial_port = 80 }
            }
            Option.none => { }
        }
    }
    let mutable tls_state: Option<TlsConnectionState> = Option.none
    let mutable stream = TcpStream(handle: 0)
    let mutable tls_conn_opt: Option<TlsConn> = Option.none
    let host_port_text = nethttp_format_host_port(host, port)
    let mutable connected = false
    let mutable last_error = nethttp_io_error("http: no addresses to dial")
    let has_custom_tls_dialer = is_tls and not use_proxy and nethttp_transport_has_tls_dialer(transport)
    if has_custom_tls_dialer then {
        let attempt = nethttp_custom_dial_tls(transport, req.context, host_port_text, host, trace)
        when attempt is {
            Result.ok(value: conn) => {
                tls_conn_opt = Option.some(value: conn)
                stream = conn.stream
                tls_state = Option.some(value: conn.state)
                connected = true
            }
            Result.error(problem: e) => { last_error = e }
        }
    } else {
        let addresses_result = nethttp_resolve_host(dial_host, dial_port, trace)
        let mutable addresses: [SocketAddress] = []
        when addresses_result is {
            Result.ok(value: addrs) => { addresses = addrs }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if addresses.length() == 0 then {
            return Result.error(problem: nethttp_kind_error(ErrorKind.not_found, "http: host resolved to no addresses"))
        }
        let mutable index = 0
        while index < addresses.length() and not connected {
            let attempt = nethttp_dial_stream(transport, req.context, addresses[index], trace)
            when attempt is {
                Result.ok(value: candidate_stream) => {
                    stream = candidate_stream
                    connected = true
                }
                Result.error(problem: e) => { last_error = e }
            }
            index += 1
        }
    }
    if not connected then {
        return Result.error(problem: last_error)
    }
    if is_tls then {
        if not has_custom_tls_dialer then {
            if use_proxy then {
                when proxy_url is {
                    Option.some(value: proxy) => {
                        let tunneled = nethttp_proxy_connect(transport, req.context, stream, proxy, host, port)
                        when tunneled is {
                            Result.error(problem: e) => {
                                nethttp_conn_close(stream, Option.none)
                                return Result.error(problem: e)
                            }
                            Result.ok(value: _) => { }
                        }
                    }
                    Option.none => { }
                }
            }
            let handshake = nethttp_handshake_tls_with_alpn(transport, req.context, stream, host, trace, alpn_protos)
            when handshake is {
                Result.ok(value: conn) => {
                    tls_conn_opt = Option.some(value: conn)
                    tls_state = Option.some(value: conn.state)
                }
                Result.error(problem: e) => {
                    nethttp_conn_close(stream, Option.none)
                    return Result.error(problem: e)
                }
            }
        }
    }
    return Result.ok(value: NethttpOpenedConn(
        stream: stream,
        tls_conn: tls_conn_opt,
        tls_state: tls_state,
        reused: false,
        was_idle: false,
        idle_time_ms: 0,
        leftover: bytes.new()))
}

function nethttp_transport_acquire_conn(transport: NethttpTransport, req: NethttpRequest, scheme: string, host: string, port: integer, is_tls: boolean, use_proxy: boolean, proxy_url: Option<NeturlUrl>, trace: Option<HttptraceClientTrace>, allow_pool: boolean, alpn_protos: [string]) -> Result<NethttpOpenedConn, Error> {
    let host_port_text = nethttp_format_host_port(host, port)
    when trace is {
        Option.some(value: trace_value) => { httptrace.get_conn(trace_value, host_port_text) }
        Option.none => { }
    }
    if allow_pool and not use_proxy and not transport.disable_keep_alives then {
        let taken = nethttp_idle_pool_take(scheme, host, port, is_tls, "http/1.1", transport.idle_conn_timeout.nanoseconds)
        when taken is {
            Option.some(value: entry) => {
                let now_ns = _runtime_time_monotonic_ns()
                let mutable idle_ms = (now_ns - entry.idle_since_ns) / 1000000
                if idle_ms < 0 then { idle_ms = 0 }
                let stream = TcpStream(handle: entry.stream_handle)
                let mutable tls_state: Option<TlsConnectionState> = Option.none
                when entry.tls_conn is {
                    Option.some(value: conn) => { tls_state = Option.some(value: conn.state) }
                    Option.none => { }
                }
                when trace is {
                    Option.some(value: trace_value) => {
                        httptrace.got_conn(trace_value, HttptraceGotConnInfo(
                            conn: stream.handle,
                            idle_time: Duration(nanoseconds: idle_ms * 1000000),
                            reused: true,
                            was_idle: true))
                    }
                    Option.none => { }
                }
                return Result.ok(value: NethttpOpenedConn(
                    stream: stream,
                    tls_conn: entry.tls_conn,
                    tls_state: tls_state,
                    reused: true,
                    was_idle: true,
                    idle_time_ms: idle_ms,
                    leftover: entry.leftover))
            }
            Option.none => { }
        }
    }
    let dialed = nethttp_transport_dial_conn(transport, req, is_tls, host, port, use_proxy, proxy_url, trace, alpn_protos)
    when dialed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: opened) => {
            when trace is {
                Option.some(value: trace_value) => {
                    httptrace.got_conn(trace_value, HttptraceGotConnInfo(
                        conn: opened.stream.handle,
                        idle_time: Duration(nanoseconds: 0),
                        reused: false,
                        was_idle: false))
                }
                Option.none => { }
            }
            return Result.ok(value: opened)
        }
    }
    return Result.error(problem: nethttp_io_error("http: failed to acquire connection"))
}

function nethttp_error_option_present(value: Option<Error>) -> boolean {
    when value is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
    return false
}

record NethttpExchangeOutcome {
    response: Option<NethttpResponse>,
    problem: Option<Error>,
    saw_byte: boolean,
}

function nethttp_transport_http1_exchange(transport: NethttpTransport, req: NethttpRequest, out_req: NethttpRequest, request_bytes: Bytes, scheme: string, host: string, port: integer, is_tls: boolean, use_proxy: boolean, opened: NethttpOpenedConn, request_keep_alive: boolean, trace: Option<HttptraceClientTrace>, max_header_bytes: integer) -> NethttpExchangeOutcome {
    let stream = opened.stream
    let tls_conn_opt = opened.tls_conn
    let mutable saw_byte = false
    nethttp_apply_timeout(stream, req.context, transport.response_header_timeout)
    when trace is {
        Option.some(value: trace_value) => {
            nethttp_trace_header_fields(trace_value, out_req.header)
            httptrace.wrote_headers(trace_value)
        }
        Option.none => { }
    }
    let send_result = nethttp_conn_write(stream, tls_conn_opt, request_bytes)
    when send_result is {
        Result.error(problem: e) => {
            when trace is {
                Option.some(value: trace_value) => { httptrace.wrote_request(trace_value, Option.some(value: e)) }
                Option.none => { }
            }
            nethttp_conn_close(stream, tls_conn_opt)
            return NethttpExchangeOutcome(response: Option.none, problem: Option.some(value: e), saw_byte: saw_byte)
        }
        Result.ok(value: _) => {
            when trace is {
                Option.some(value: trace_value) => { httptrace.wrote_request(trace_value, Option.none) }
                Option.none => { }
            }
        }
    }
    let buffer = bytes.new()
    if bytes.length(opened.leftover) > 0 then {
        bytes.append_bytes(buffer, opened.leftover)
        saw_byte = true
    }
    let mutable eof = false
    let mutable read_error: Option<Error> = Option.none
    let mutable parse_error: Option<Error> = Option.none
    let mutable response_ready = false
    let mutable consume_end = -1
    let mutable done = false
    let max_body = 134217728
    while not done {
        let mutable interim_done = false
        while not interim_done {
            let interim = nethttp_consume_interim(buffer, trace)
            when interim is {
                Option.some(value: rest) => {
                    bytes.clear(buffer)
                    bytes.append_bytes(buffer, rest)
                    saw_byte = true
                }
                Option.none => { interim_done = true }
            }
        }
        let end_result = nethttp_client_response_end(buffer, req, eof, max_header_bytes)
        when end_result is {
            Result.error(problem: e) => {
                parse_error = Option.some(value: e)
                done = true
            }
            Result.ok(value: end_pos) => {
                if end_pos >= 0 then {
                    consume_end = end_pos
                    response_ready = true
                    done = true
                }
            }
        }
        if done then { break }
        if eof then {
            parse_error = Option.some(value: nethttp_kind_error(ErrorKind.invalid_data, "http: unexpected EOF reading response"))
            done = true
            break
        }
        let chunk_result = nethttp_conn_read(stream, tls_conn_opt, 65536)
        when chunk_result is {
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then {
                    eof = true
                } else {
                    if not saw_byte then {
                        when trace is {
                            Option.some(value: trace_value) => { httptrace.got_first_response_byte(trace_value) }
                            Option.none => { }
                        }
                    }
                    saw_byte = true
                    bytes.append_bytes(buffer, chunk)
                    if bytes.length(buffer) > max_body then {
                        parse_error = Option.some(value: nethttp_kind_error(ErrorKind.out_of_range, "http: response too large"))
                        done = true
                    }
                }
            }
            Result.error(problem: e) => {
                read_error = Option.some(value: e)
                eof = true
                done = true
            }
        }
    }
    let mutable final_response: Option<NethttpResponse> = Option.none
    if response_ready and not (nethttp_error_option_present(parse_error)) and not (nethttp_error_option_present(read_error)) then {
        let parsed = nethttp_parse_client_response_exact(buffer, req, opened.tls_state, transport.disable_compression, consume_end, max_header_bytes)
        when parsed is {
            Result.ok(value: resp) => { final_response = Option.some(value: resp) }
            Result.error(problem: e) => { parse_error = Option.some(value: e) }
        }
    }
    when final_response is {
        Option.some(value: resp) => {
            let can_reuse = nethttp_response_can_reuse(req, resp, request_keep_alive) and not use_proxy and not transport.disable_keep_alives
            if can_reuse then {
                let leftover = bytes.slice(buffer, consume_end, bytes.length(buffer))
                let now_ns = _runtime_time_monotonic_ns()
                let key = scheme + "://" + host + ":" + string(port) + "|http/1.1"
                let entry = NethttpIdleConn(
                    key: key,
                    scheme: scheme,
                    host: host,
                    port: port,
                    is_tls: is_tls,
                    protocol: "http/1.1",
                    stream_handle: stream.handle,
                    tls_conn: tls_conn_opt,
                    leftover: leftover,
                    idle_since_ns: now_ns)
                let stored = nethttp_idle_pool_put(entry, transport.max_idle_conns, transport.max_idle_conns_per_host, transport.idle_conn_timeout.nanoseconds)
                if stored then {
                    when trace is {
                        Option.some(value: trace_value) => { httptrace.put_idle_conn(trace_value, Option.none) }
                        Option.none => { }
                    }
                } else {
                    nethttp_conn_close(stream, tls_conn_opt)
                }
            } else {
                nethttp_conn_close(stream, tls_conn_opt)
            }
            return NethttpExchangeOutcome(response: Option.some(value: resp), problem: Option.none, saw_byte: saw_byte)
        }
        Option.none => { }
    }
    nethttp_conn_close(stream, tls_conn_opt)
    let mutable problem_out = nethttp_io_error("http: server closed connection without a complete response")
    when read_error is {
        Option.some(value: e) => { problem_out = e }
        Option.none => { }
    }
    when parse_error is {
        Option.some(value: e) => { problem_out = e }
        Option.none => { }
    }
    return NethttpExchangeOutcome(response: Option.none, problem: Option.some(value: problem_out), saw_byte: saw_byte)
}

function nethttp_transport_round_trip(transport: NethttpTransport, req: NethttpRequest) -> Result<NethttpResponse, Error> {
    if req.cancel then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.interrupted, "net/http: request canceled"))
    }
    let scheme = strings.to_ascii_lower(req.url.scheme)
    if scheme.length() == 0 then {
        return Result.error(problem: nethttp_invalid("http: no Host in request URL"))
    }
    let registered = nethttp_transport_lookup_protocol(transport, scheme)
    when registered is {
        Option.some(value: rt) => {
            let callback = rt.round_trip
            return callback(req)
        }
        Option.none => { }
    }
    if scheme != "http" and scheme != "https" then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.unsupported, "net/http: unsupported protocol scheme " + scheme))
    }
    let is_tls = scheme == "https"
    let mutable port = req.url.port
    if port <= 0 then {
        if is_tls then { port = 443 } else { port = 80 }
    }
    let host = req.url.host
    if host.length() == 0 then {
        return Result.error(problem: nethttp_invalid("http: no Host in request URL"))
    }
    let trace = httptrace.context_client_trace(req.context)
    let mutable proxy_url: Option<NeturlUrl> = Option.none
    when transport.proxy is {
        Option.some(value: proxy_fn) => {
            let proxy_result = proxy_fn(req)
            when proxy_result is {
                Result.ok(value: maybe_proxy) => { proxy_url = maybe_proxy }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Option.none => { }
    }
    let mutable use_proxy = false
    let mutable proxy_auth = ""
    when proxy_url is {
        Option.some(value: proxy) => {
            if proxy.host.length() == 0 then {
                return Result.error(problem: nethttp_invalid("http: invalid proxy URL"))
            }
            use_proxy = true
            proxy_auth = nethttp_proxy_authorization(proxy)
        }
        Option.none => { }
    }
    let mutable out_req = nethttp_request_copy(req)
    if out_req.host.length() == 0 then {
        let mutable default_port = 80
        if is_tls then { default_port = 443 }
        if port != default_port then {
            out_req.host = nethttp_format_host_port(host, port)
        } else {
            out_req.host = host
        }
    }
    if not http.headers_has(out_req.header, "User-Agent") then {
        let set_ua = http.headers_set(out_req.header, "User-Agent", "Go-http-client/1.1")
        when set_ua is {
            Result.ok(value: h) => { out_req.header = h }
            Result.error(problem: e) => { }
        }
    }
    if not transport.disable_compression and not http.headers_has(out_req.header, "Accept-Encoding") and not http.headers_has(out_req.header, "Range") then {
        let set_ae = http.headers_set(out_req.header, "Accept-Encoding", "gzip")
        when set_ae is {
            Result.ok(value: h) => { out_req.header = h }
            Result.error(problem: e) => { }
        }
    }
    if use_proxy and not is_tls and proxy_auth.length() > 0 then {
        let set_pa = http.headers_set(out_req.header, "Proxy-Authorization", proxy_auth)
        when set_pa is {
            Result.ok(value: h) => { out_req.header = h }
            Result.error(problem: e) => { }
        }
    }
    let absolute_form = use_proxy and not is_tls
    let mutable max_header_bytes = transport.max_response_header_bytes
    if max_header_bytes <= 0 then { max_header_bytes = NETHTTP_DEFAULT_MAX_HEADER_BYTES }
    let alpn_protos = nethttp_transport_alpn_protos(transport)
    let mutable request_keep_alive = not use_proxy and not transport.disable_keep_alives and not nethttp_request_wants_close(out_req)
    let serialized = nethttp_serialize_request(out_req, absolute_form, request_keep_alive)
    let mutable request_bytes = bytes.new()
    when serialized is {
        Result.ok(value: data) => { request_bytes = data }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not is_tls and not use_proxy and nethttp_protocols_allow_h2c(transport) then {
        return nethttp_h2_transport_round_trip(transport, req, out_req, scheme, host, port, false, "h2c", request_bytes, trace, max_header_bytes, request_keep_alive, alpn_protos)
    }
    if is_tls and not use_proxy and nethttp_protocols_allow_http2(transport) then {
        return nethttp_h2_transport_round_trip(transport, req, out_req, scheme, host, port, true, "h2", request_bytes, trace, max_header_bytes, request_keep_alive, alpn_protos)
    }
    let mutable attempt = 0
    while attempt < 2 {
        let skip_pool = attempt > 0
        let acquired = nethttp_transport_acquire_conn(transport, req, scheme, host, port, is_tls, use_proxy, proxy_url, trace, not skip_pool, alpn_protos)
        let mutable opened_opt: Option<NethttpOpenedConn> = Option.none
        when acquired is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: opened) => { opened_opt = Option.some(value: opened) }
        }
        when opened_opt is {
            Option.some(value: opened) => {
                let was_reused = opened.reused
                let outcome = nethttp_transport_http1_exchange(transport, req, out_req, request_bytes, scheme, host, port, is_tls, use_proxy, opened, request_keep_alive, trace, max_header_bytes)
                when outcome.response is {
                    Option.some(value: resp) => { return Result.ok(value: resp) }
                    Option.none => { }
                }
                let mutable problem_text = "http: request failed"
                let mutable problem_error = nethttp_io_error(problem_text)
                when outcome.problem is {
                    Option.some(value: e) => { problem_error = e }
                    Option.none => { }
                }
                if was_reused and attempt == 0 and not outcome.saw_byte and nethttp_request_is_replayable(req) then {
                    attempt += 1
                } else {
                    return Result.error(problem: problem_error)
                }
            }
            Option.none => { }
        }
    }
    return Result.error(problem: nethttp_io_error("http: request failed"))
}



record NethttpHpackContext {
    dynamic: [HttpHeader],
    dynamic_size: integer,
    max_size: integer,
    allowed_max_size: integer,
}

record NethttpHpackEncoder {
    dynamic: [HttpHeader],
    dynamic_size: integer,
    max_size: integer,
    allowed_max_size: integer,
    pending_size_update: boolean,
}

record NethttpH2Frame {
    length: integer,
    frame_type: integer,
    flags: integer,
    stream_id: integer,
    payload: Bytes,
}

record NethttpH2Conn {
    stream: TcpStream,
    tls_conn: Option<TlsConn>,
    buffer: Bytes,
    peer_max_frame_size: integer,
    peer_initial_window: integer,
    connection_send_window: integer,
    peer_header_table_size: integer,
    pending_frames: [NethttpH2Frame],
    peer_max_concurrent_streams: integer,
    active_streams: integer,
    next_stream_id: integer,
    goaway_last_stream_id: integer,
    goaway_received: boolean,
    goaway_sent: boolean,
    closed: boolean,
    last_processed_stream_id: integer,
    max_encoder_table_size: integer,
    hpack_encoder: NethttpHpackEncoder,
    hpack_context: NethttpHpackContext,
    stashed_frames: [NethttpH2Frame],
}

record NethttpH2ResponseState {
    status_code: integer,
    reason: string,
    header: HttpHeaders,
    body: Bytes,
    trailer: HttpHeaders,
    got_headers: boolean,
}

record NethttpH2ClientStream {
    stream_id: integer,
    active: boolean,
    done: boolean,
    error: Option<Error>,
    saw_byte: boolean,
    send_window: integer,
    initial_window_used: integer,
    resp: NethttpH2ResponseState,
}

record NethttpH2Session {
    key: string,
    scheme: string,
    host: string,
    port: integer,
    is_tls: boolean,
    protocol: string,
    conn: NethttpH2Conn,
    idle_since_ns: integer,
    leases: integer,
    streams: [NethttpH2ClientStream],
    state_mutex: SyncMutex,
    state_cond: Condvar,
    write_mutex: SyncMutex,
    reader_handle: ThreadHandle,
    reader_started: boolean,
    close_requested: boolean,
    shutdown_done: boolean,
}

record NethttpH2Pool {
    entries: [NethttpH2Session],
    lock_handle: integer,
    lock_ready: boolean,
    setup_handle: integer,
    setup_ready: boolean,
}

record NethttpH2CallOutcome {
    response: Option<NethttpResponse>,
    problem: Option<Error>,
    saw_byte: boolean,
}

constant NETHTTP_H2_POOL = NethttpH2Pool(entries: [], lock_handle: 0, lock_ready: false, setup_handle: 0, setup_ready: false)
constant NETHTTP_H2_READER_ACTIVE: [integer] = [0]

function nethttp_h2_static_name_index(name_lower: string) -> integer {
    let mutable i = 0
    while i < NETHTTP_H2_STATIC_NAMES.length() {
        if NETHTTP_H2_STATIC_NAMES[i] == name_lower then { return i + 1 }
        i += 1
    }
    return 0
}

function nethttp_h2_static_exact_index(name_lower: string, value: string) -> integer {
    let mutable i = 0
    while i < NETHTTP_H2_STATIC_NAMES.length() {
        if NETHTTP_H2_STATIC_NAMES[i] == name_lower and NETHTTP_H2_STATIC_VALUES[i] == value then {
            return i + 1
        }
        i += 1
    }
    return 0
}

function nethttp_h2_goaway_last_stream_id(payload: Bytes) -> integer {
    if bytes.length(payload) < 8 then { return 0 }
    let last = ((_runtime_bytes_get(payload, 0) << 24) | (_runtime_bytes_get(payload, 1) << 16) | (_runtime_bytes_get(payload, 2) << 8) | _runtime_bytes_get(payload, 3)) & 2147483647
    return last
}

function nethttp_h2_apply_goaway(mutable conn: NethttpH2Conn, payload: Bytes) -> integer {
    let last = nethttp_h2_goaway_last_stream_id(payload)
    conn.goaway_received = true
    if conn.goaway_last_stream_id < 0 or last < conn.goaway_last_stream_id then {
        conn.goaway_last_stream_id = last
    }
    return conn.goaway_last_stream_id
}

function nethttp_h2_goaway_payload(last_stream_id: integer, error_code: integer) -> Bytes {
    let out = bytes.new()
    let sid = last_stream_id & 2147483647
    bytes.append(out, (sid >> 24) & 255)
    bytes.append(out, (sid >> 16) & 255)
    bytes.append(out, (sid >> 8) & 255)
    bytes.append(out, sid & 255)
    bytes.append(out, (error_code >> 24) & 255)
    bytes.append(out, (error_code >> 16) & 255)
    bytes.append(out, (error_code >> 8) & 255)
    bytes.append(out, error_code & 255)
    return out
}

function nethttp_h2_send_goaway(mutable conn: NethttpH2Conn, last_stream_id: integer, error_code: integer) -> Result<unit, Error> {
    if conn.goaway_sent then { return Result.ok(value: ()) }
    conn.goaway_sent = true
    let payload = nethttp_h2_goaway_payload(last_stream_id, error_code)
    return nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_GOAWAY, 0, 0, payload)
}

function nethttp_h2_send_rst_stream(conn: NethttpH2Conn, stream_id: integer, error_code: integer) -> Result<unit, Error> {
    let out = bytes.new()
    bytes.append(out, (error_code >> 24) & 255)
    bytes.append(out, (error_code >> 16) & 255)
    bytes.append(out, (error_code >> 8) & 255)
    bytes.append(out, error_code & 255)
    return nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_RST_STREAM, 0, stream_id, out)
}

function nethttp_h2_prepend_frames(mutable conn: NethttpH2Conn, frames: [NethttpH2Frame]) {
    if frames.length() == 0 then { return }
    let mutable updated: [NethttpH2Frame] = []
    let mutable i = 0
    while i < frames.length() {
        updated.push(frames[i])
        i += 1
    }
    i = 0
    while i < conn.pending_frames.length() {
        updated.push(conn.pending_frames[i])
        i += 1
    }
    conn.pending_frames = updated
}

// Return the next frame belonging to `stream_id` or the connection (stream 0),
// buffering frames for other streams in `deferred` (in their original order)
// so a future exchange can consume them without dropping or re-reading them.
function nethttp_h2_next_stream_frame(mutable conn: NethttpH2Conn, stream_id: integer, mutable deferred: [NethttpH2Frame]) -> Result<NethttpH2Frame, Error> {
    while true {
        let frame_result = nethttp_h2_next_frame(conn)
        let mutable frame = NethttpH2Frame(length: 0, frame_type: 0, flags: 0, stream_id: 0, payload: bytes.new())
        when frame_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: f) => { frame = f }
        }
        if frame.stream_id == 0 or frame.stream_id == stream_id then {
            return Result.ok(value: frame)
        }
        deferred.push(frame)
    }
    return Result.error(problem: nethttp_io_error("http2: frame selection failed"))
}

function nethttp_h2_sync_conn_encoder(mutable conn: NethttpH2Conn) {
    let mutable allowed = conn.peer_header_table_size
    if allowed < 0 then { allowed = 0 }
    if conn.max_encoder_table_size > 0 and conn.max_encoder_table_size < allowed then {
        allowed = conn.max_encoder_table_size
    }
    let mutable enc = conn.hpack_encoder
    nethttp_hpack_encoder_sync_limit(enc, allowed)
    conn.hpack_encoder = enc
}

function nethttp_h2_session_key(scheme: string, host: string, port: integer, is_tls: boolean, protocol: string) -> string {
    let mutable secure = "0"
    if is_tls then { secure = "1" }
    return scheme + "://" + host + ":" + string(port) + "|" + protocol + "|" + secure
}

function nethttp_h2_lock_mutex(mutex: SyncMutex) {
    when sync.mutex_lock(mutex) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { _runtime_fail("nethttp: mutex lock failed: " + e.message) }
    }
}

function nethttp_h2_unlock_mutex(mutex: SyncMutex) {
    when sync.mutex_unlock(mutex) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { _runtime_fail("nethttp: mutex unlock failed: " + e.message) }
    }
}

function nethttp_h2_session_lock(session: NethttpH2Session) {
    nethttp_h2_lock_mutex(session.state_mutex)
}

function nethttp_h2_session_unlock(session: NethttpH2Session) {
    nethttp_h2_unlock_mutex(session.state_mutex)
}

function nethttp_h2_session_wait(mutable session: NethttpH2Session, deadline_ns: integer) -> boolean {
    if deadline_ns <= 0 then {
        when threadx.condvar_wait(session.state_cond, session.state_mutex) is {
            Result.ok(value: _) => { return true }
            Result.error(problem: e) => { _runtime_fail("nethttp: condvar wait failed: " + e.message) }
        }
        return true
    }
    let now_ns = _runtime_time_monotonic_ns()
    if now_ns >= deadline_ns then { return false }
    let remaining = deadline_ns - now_ns
    when threadx.condvar_wait_timeout(session.state_cond, session.state_mutex, time.nanoseconds(remaining)) is {
        Result.ok(value: woken) => { return woken }
        Result.error(problem: e) => { _runtime_fail("nethttp: condvar wait failed: " + e.message) }
    }
    return false
}

function nethttp_h2_active_readers() -> integer {
    let active = NETHTTP_H2_READER_ACTIVE
    return active[0]
}

function nethttp_h2_pool_ensure(mutable pool: NethttpH2Pool) {
    if pool.lock_ready then { return }
    let created = sync.mutex()
    pool.lock_handle = created.handle
    pool.lock_ready = true
    let setup = sync.mutex()
    pool.setup_handle = setup.handle
    pool.setup_ready = true
}

function nethttp_h2_pool_lock(pool: NethttpH2Pool) {
    nethttp_h2_lock_mutex(SyncMutex(handle: pool.lock_handle))
}

function nethttp_h2_pool_unlock(pool: NethttpH2Pool) {
    nethttp_h2_unlock_mutex(SyncMutex(handle: pool.lock_handle))
}

function nethttp_h2_pool_setup_lock() {
    nethttp_h2_pool_ensure(NETHTTP_H2_POOL)
    nethttp_h2_lock_mutex(SyncMutex(handle: NETHTTP_H2_POOL.setup_handle))
}

function nethttp_h2_pool_setup_unlock() {
    nethttp_h2_unlock_mutex(SyncMutex(handle: NETHTTP_H2_POOL.setup_handle))
}

function nethttp_h2_session_shutdown(mutable session: NethttpH2Session) {
    if session.shutdown_done then { return }
    let mutable conn = session.conn
    nethttp_h2_lock_mutex(session.write_mutex)
    nethttp_h2_lock_mutex(session.state_mutex)
    if session.shutdown_done then {
        nethttp_h2_unlock_mutex(session.state_mutex)
        nethttp_h2_unlock_mutex(session.write_mutex)
        return
    }
    session.shutdown_done = true
    session.close_requested = true
    let mutable send_goaway = false
    if not conn.closed and not conn.goaway_sent then { send_goaway = true }
    nethttp_h2_unlock_mutex(session.state_mutex)
    if send_goaway then {
        let _ = nethttp_h2_send_goaway(conn, 0, 0)
    }
    nethttp_h2_unlock_mutex(session.write_mutex)
    nethttp_h2_lock_mutex(session.state_mutex)
    conn.closed = true
    session.conn = conn
    nethttp_h2_unlock_mutex(session.state_mutex)
    nethttp_conn_close(conn.stream, conn.tls_conn)
    if session.reader_started then {
        let handle = session.reader_handle
        when threadx.join(handle) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { }
        }
        session.reader_started = false
    }
    let _ = sync.mutex_destroy(session.state_mutex)
    let _ = sync.mutex_destroy(session.write_mutex)
    let _ = _runtime_sync_destroy(session.state_cond.handle)
}

function nethttp_h2_pool_close_session(mutable session: NethttpH2Session) {
    nethttp_h2_session_shutdown(session)
}

function nethttp_h2_session_capacity_ok(session: NethttpH2Session) -> boolean {
    let mutable ok = true
    nethttp_h2_lock_mutex(session.state_mutex)
    let conn = session.conn
    if session.close_requested or session.shutdown_done then {
        ok = false
    } else if conn.closed or conn.goaway_received or conn.goaway_sent then {
        ok = false
    } else if conn.active_streams >= conn.peer_max_concurrent_streams then {
        ok = false
    }
    nethttp_h2_unlock_mutex(session.state_mutex)
    return ok
}

function nethttp_h2_pool_add(session: NethttpH2Session) -> boolean {
    nethttp_h2_pool_ensure(NETHTTP_H2_POOL)
    let mutable pool = NETHTTP_H2_POOL
    nethttp_h2_pool_lock(pool)
    let mutable entry = session
    entry.leases = 1
    entry.idle_since_ns = _runtime_time_monotonic_ns()
    let mutable updated: [NethttpH2Session] = []
    let mutable i = 0
    while i < pool.entries.length() {
        updated.push(pool.entries[i])
        i += 1
    }
    updated.push(entry)
    pool.entries = updated
    nethttp_h2_pool_unlock(pool)
    return true
}

function nethttp_h2_pool_clear() {
    nethttp_h2_pool_ensure(NETHTTP_H2_POOL)
    let mutable pool = NETHTTP_H2_POOL
    nethttp_h2_pool_lock(pool)
    let mutable kept: [NethttpH2Session] = []
    let mutable to_close: [NethttpH2Session] = []
    let mutable i = 0
    while i < pool.entries.length() {
        let mutable entry = pool.entries[i]
        if entry.leases > 0 then {
            entry.close_requested = true
            kept.push(entry)
        } else {
            to_close.push(entry)
        }
        i += 1
    }
    pool.entries = kept
    nethttp_h2_pool_unlock(pool)
    i = 0
    while i < to_close.length() {
        let mutable session = to_close[i]
        nethttp_h2_session_shutdown(session)
        i += 1
    }
}

function nethttp_h2_pool_count() -> integer {
    nethttp_h2_pool_ensure(NETHTTP_H2_POOL)
    let mutable pool = NETHTTP_H2_POOL
    nethttp_h2_pool_lock(pool)
    let count = pool.entries.length()
    nethttp_h2_pool_unlock(pool)
    return count
}

function nethttp_h2_pool_take(key: string, idle_timeout_ns: integer) -> Option<NethttpH2Session> {
    nethttp_h2_pool_ensure(NETHTTP_H2_POOL)
    let mutable pool = NETHTTP_H2_POOL
    nethttp_h2_pool_lock(pool)
    let now_ns = _runtime_time_monotonic_ns()
    let mutable best = -1
    let mutable best_idle = false
    let mutable i = 0
    while i < pool.entries.length() {
        let entry = pool.entries[i]
        if entry.key == key and not entry.close_requested and not entry.shutdown_done then {
            let expired = entry.leases == 0 and idle_timeout_ns > 0 and now_ns - entry.idle_since_ns > idle_timeout_ns
            if not expired and nethttp_h2_session_capacity_ok(entry) then {
                let is_idle = entry.leases == 0
                if best < 0 or (is_idle and not best_idle) then {
                    best = i
                    best_idle = is_idle
                }
            }
        }
        i += 1
    }
    let mutable picked: Option<NethttpH2Session> = Option.none
    let mutable kept: [NethttpH2Session] = []
    let mutable close_list: [NethttpH2Session] = []
    i = 0
    while i < pool.entries.length() {
        let mutable entry = pool.entries[i]
        if i == best then {
            entry.leases += 1
            picked = Option.some(value: entry)
            kept.push(entry)
        } else {
            let unusable = entry.close_requested or entry.shutdown_done or entry.conn.closed or entry.conn.goaway_received or entry.conn.goaway_sent
            let expired = entry.leases == 0 and idle_timeout_ns > 0 and now_ns - entry.idle_since_ns > idle_timeout_ns
            let zero_capacity = entry.key == key and entry.leases == 0 and entry.conn.peer_max_concurrent_streams <= 0
            if unusable or expired or zero_capacity then {
                if entry.leases == 0 then {
                    close_list.push(entry)
                } else {
                    if not entry.close_requested then { entry.close_requested = true }
                    kept.push(entry)
                }
            } else {
                kept.push(entry)
            }
        }
        i += 1
    }
    pool.entries = kept
    nethttp_h2_pool_unlock(pool)
    i = 0
    while i < close_list.length() {
        let mutable entry = close_list[i]
        nethttp_h2_session_shutdown(entry)
        i += 1
    }
    return picked
}

function nethttp_h2_pool_put(mutable session: NethttpH2Session, max_idle_conns: integer, max_idle_per_host: integer, idle_timeout_ns: integer) -> boolean {
    nethttp_h2_pool_ensure(NETHTTP_H2_POOL)
    let now_ns = _runtime_time_monotonic_ns()
    let handle = session.conn.stream.handle
    let mutable pool = NETHTTP_H2_POOL
    nethttp_h2_pool_lock(pool)
    let mutable idx = -1
    let mutable i = 0
    while i < pool.entries.length() {
        if pool.entries[i].conn.stream.handle == handle then { idx = i }
        i += 1
    }
    let mutable stored = false
    let mutable close_session = false
    let mutable kept: [NethttpH2Session] = []
    let mutable close_list: [NethttpH2Session] = []
    if idx < 0 then {
        if session.leases > 0 then { session.leases -= 1 }
        if session.leases == 0 and session.close_requested then { close_session = true }
        i = 0
        while i < pool.entries.length() {
            kept.push(pool.entries[i])
            i += 1
        }
    } else {
        let mutable current = pool.entries[idx]
        if current.leases > 0 then { current.leases -= 1 }
        if current.leases > 0 then {
            pool.entries[idx] = current
            i = 0
            while i < pool.entries.length() {
                kept.push(pool.entries[i])
                i += 1
            }
        } else {
            current.leases = 0
            let usable = not current.close_requested and not current.shutdown_done and not current.conn.closed and not current.conn.goaway_received and not current.conn.goaway_sent
            i = 0
            while i < pool.entries.length() {
                if i != idx then {
                    let mutable other = pool.entries[i]
                    let other_unusable = other.close_requested or other.shutdown_done or other.conn.closed or other.conn.goaway_received or other.conn.goaway_sent
                    let other_expired = other.leases == 0 and idle_timeout_ns > 0 and now_ns - other.idle_since_ns > idle_timeout_ns
                    if other_unusable or other_expired then {
                        if other.leases == 0 then {
                            close_list.push(other)
                        } else {
                            if not other.close_requested then { other.close_requested = true }
                            kept.push(other)
                        }
                    } else {
                        kept.push(other)
                    }
                }
                i += 1
            }
            if not usable then {
                close_list.push(current)
            } else {
                let mutable total_limit = 100
                if max_idle_conns > 0 then { total_limit = max_idle_conns }
                let mutable host_limit = NETHTTP_DEFAULT_MAX_IDLE_CONNS_PER_HOST
                if max_idle_per_host > 0 then { host_limit = max_idle_per_host }
                let mutable idle_count = 0
                let mutable host_count = 0
                i = 0
                while i < kept.length() {
                    if kept[i].leases == 0 then {
                        idle_count += 1
                        if kept[i].key == current.key then { host_count += 1 }
                    }
                    i += 1
                }
                if idle_count + 1 > total_limit or host_count + 1 > host_limit then {
                    close_list.push(current)
                } else {
                    current.idle_since_ns = now_ns
                    kept.push(current)
                    stored = true
                }
            }
        }
    }
    pool.entries = kept
    nethttp_h2_pool_unlock(pool)
    if close_session then {
        nethttp_h2_session_shutdown(session)
    }
    i = 0
    while i < close_list.length() {
        let mutable entry = close_list[i]
        nethttp_h2_session_shutdown(entry)
        i += 1
    }
    return stored
}

function nethttp_hpack_decode_int(data: Bytes, start: integer, prefix_bits: integer) -> Result<(integer, integer), Error> {
    let total = bytes.length(data)
    if start < 0 or start >= total then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: truncated integer"))
    }
    let mask = (1 << prefix_bits) - 1
    let first = _runtime_bytes_get(data, start) & mask
    if first < mask then {
        return Result.ok(value: (first, start + 1))
    }
    let mutable value = first
    let mutable pos = start + 1
    let mutable shift = 0
    while true {
        if pos >= total then {
            return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: truncated integer"))
        }
        let b = _runtime_bytes_get(data, pos)
        pos += 1
        value = value + ((b & 127) << shift)
        if (b & 128) == 0 then {
            return Result.ok(value: (value, pos))
        }
        shift += 7
        if shift > 28 then {
            return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: integer overflow"))
        }
    }
    return Result.ok(value: (value, pos))
}

function nethttp_h2_huffman_decode(data: Bytes, start: integer, end: integer) -> Result<string, Error> {
    let out = bytes.new()
    let mutable cur = 0
    let mutable nbits = 0
    let mutable pos = start
    while pos < end {
        let b = _runtime_bytes_get(data, pos)
        pos += 1
        let mutable bit_index = 7
        while bit_index >= 0 {
            let bit = (b >> bit_index) & 1
            cur = (cur << 1) | bit
            nbits += 1
            let mutable matched = -1
            let mutable sym = 0
            while sym < 256 {
                if NETHTTP_H2_HUFF_LENS[sym] == nbits and NETHTTP_H2_HUFF_CODES[sym] == cur then {
                    matched = sym
                    sym = 256
                } else {
                    sym += 1
                }
            }
            if matched >= 0 then {
                bytes.append(out, matched)
                cur = 0
                nbits = 0
            } else if nbits > 30 then {
                return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: invalid huffman code"))
            }
            bit_index -= 1
        }
    }
    if nbits > 7 then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: invalid huffman padding"))
    }
    if nbits > 0 then {
        let mask = (1 << nbits) - 1
        if (cur & mask) != mask then {
            return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: invalid huffman padding"))
        }
    }
    when bytes.to_string(out) is {
        Result.ok(value: text) => { return Result.ok(value: text) }
        Result.error(problem: e) => {
            return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: decoded string is not valid UTF-8"))
        }
    }
    return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: huffman decode failed"))
}

function nethttp_hpack_decode_string(data: Bytes, start: integer) -> Result<(string, integer), Error> {
    if start < 0 or start >= bytes.length(data) then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: truncated string"))
    }
    let first = _runtime_bytes_get(data, start)
    let huffman = (first & 128) != 0
    let len_result = nethttp_hpack_decode_int(data, start, 7)
    let mutable length = 0
    let mutable content_start = 0
    when len_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (l, p) = pair
            length = l
            content_start = p
        }
    }
    if length < 0 or content_start + length > bytes.length(data) then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: truncated string content"))
    }
    let content_end = content_start + length
    if huffman then {
        let decoded = nethttp_h2_huffman_decode(data, content_start, content_end)
        when decoded is {
            Result.ok(value: text) => { return Result.ok(value: (text, content_end)) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else {
        when bytes.to_string(bytes.slice(data, content_start, content_end)) is {
            Result.ok(value: text) => { return Result.ok(value: (text, content_end)) }
            Result.error(problem: e) => {
                return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: string is not valid UTF-8"))
            }
        }
    }
    return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: string decode failed"))
}

function nethttp_hpack_lookup(ctx: NethttpHpackContext, index: integer) -> Result<HttpHeader, Error> {
    if index >= 1 and index <= 61 then {
        return Result.ok(value: HttpHeader(name: NETHTTP_H2_STATIC_NAMES[index - 1], value: NETHTTP_H2_STATIC_VALUES[index - 1]))
    }
    let dynamic_index = index - 62
    if dynamic_index >= 0 and dynamic_index < ctx.dynamic.length() then {
        return Result.ok(value: ctx.dynamic[dynamic_index])
    }
    return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: invalid header index"))
}

function nethttp_hpack_evict(mutable ctx: NethttpHpackContext) {
    while ctx.dynamic_size > ctx.max_size and ctx.dynamic.length() > 0 {
        let last_index = ctx.dynamic.length() - 1
        let h = ctx.dynamic[last_index]
        let entry_size = h.name.length() + h.value.length() + 32
        let mutable kept: [HttpHeader] = []
        let mutable i = 0
        while i < last_index {
            kept.push(ctx.dynamic[i])
            i += 1
        }
        ctx.dynamic = kept
        ctx.dynamic_size -= entry_size
        if ctx.dynamic_size < 0 then { ctx.dynamic_size = 0 }
    }
}

function nethttp_hpack_add_dynamic(mutable ctx: NethttpHpackContext, name: string, value: string) {
    let entry_size = name.length() + value.length() + 32
    if entry_size > ctx.max_size then {
        let mutable empty: [HttpHeader] = []
        ctx.dynamic = empty
        ctx.dynamic_size = 0
        return
    }
    let mutable updated: [HttpHeader] = [HttpHeader(name: name, value: value)]
    let mutable i = 0
    while i < ctx.dynamic.length() {
        updated.push(ctx.dynamic[i])
        i += 1
    }
    ctx.dynamic = updated
    ctx.dynamic_size += entry_size
    nethttp_hpack_evict(ctx)
}

function nethttp_hpack_decode_headers(mutable ctx: NethttpHpackContext, data: Bytes) -> Result<[HttpHeader], Error> {
    let mutable out: [HttpHeader] = []
    let mutable pos = 0
    let mutable saw_header_field = false
    let total = bytes.length(data)
    while pos < total {
        let b = _runtime_bytes_get(data, pos)
        if (b & 128) != 0 then {
            saw_header_field = true
            let idx_result = nethttp_hpack_decode_int(data, pos, 7)
            let mutable idx = 0
            when idx_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (v, p) = pair
                    idx = v
                    pos = p
                }
            }
            let looked = nethttp_hpack_lookup(ctx, idx)
            when looked is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: h) => { out.push(h) }
            }
        } else if (b & 64) != 0 then {
            saw_header_field = true
            let idx_result = nethttp_hpack_decode_int(data, pos, 6)
            let mutable idx = 0
            when idx_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (v, p) = pair
                    idx = v
                    pos = p
                }
            }
            let mutable name = ""
            if idx == 0 then {
                let name_result = nethttp_hpack_decode_string(data, pos)
                when name_result is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: pair) => {
                        let (n, p) = pair
                        name = n
                        pos = p
                    }
                }
            } else {
                let looked = nethttp_hpack_lookup(ctx, idx)
                when looked is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: h) => { name = h.name }
                }
            }
            let value_result = nethttp_hpack_decode_string(data, pos)
            let mutable value = ""
            when value_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (v, p) = pair
                    value = v
                    pos = p
                }
            }
            nethttp_hpack_add_dynamic(ctx, name, value)
            out.push(HttpHeader(name: name, value: value))
        } else if (b & 32) != 0 then {
            if saw_header_field then {
                return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: dynamic table size update after header field"))
            }
            let size_result = nethttp_hpack_decode_int(data, pos, 5)
            let mutable new_size = 0
            when size_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (v, p) = pair
                    new_size = v
                    pos = p
                }
            }
            if new_size > ctx.allowed_max_size then {
                return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: dynamic table size update exceeds limit"))
            }
            ctx.max_size = new_size
            nethttp_hpack_evict(ctx)
        } else {
            saw_header_field = true
            let idx_result = nethttp_hpack_decode_int(data, pos, 4)
            let mutable idx = 0
            when idx_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (v, p) = pair
                    idx = v
                    pos = p
                }
            }
            let mutable name = ""
            if idx == 0 then {
                let name_result = nethttp_hpack_decode_string(data, pos)
                when name_result is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: pair) => {
                        let (n, p) = pair
                        name = n
                        pos = p
                    }
                }
            } else {
                let looked = nethttp_hpack_lookup(ctx, idx)
                when looked is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: h) => { name = h.name }
                }
            }
            let value_result = nethttp_hpack_decode_string(data, pos)
            let mutable value = ""
            when value_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (v, p) = pair
                    value = v
                    pos = p
                }
            }
            out.push(HttpHeader(name: name, value: value))
        }
    }
    return Result.ok(value: out)
}

function nethttp_hpack_append_int(out: Bytes, first_bits: integer, prefix_bits: integer, value: integer) {
    let mask = (1 << prefix_bits) - 1
    if value < mask then {
        bytes.append(out, first_bits | value)
    } else {
        bytes.append(out, first_bits | mask)
        let mutable v = value - mask
        while v >= 128 {
            bytes.append(out, 128 | (v & 127))
            v = v >> 7
        }
        bytes.append(out, v)
    }
}

function nethttp_hpack_append_string(out: Bytes, text: string) {
    let data = bytes.from_string(text)
    nethttp_hpack_append_int(out, 0, 7, bytes.length(data))
    bytes.append_bytes(out, data)
}

function nethttp_h2_huffman_encoded_length(data: Bytes) -> integer {
    let mutable total = 0
    let mutable i = 0
    let n = bytes.length(data)
    while i < n {
        total += NETHTTP_H2_HUFF_LENS[_runtime_bytes_get(data, i)]
        i += 1
    }
    return total
}

function nethttp_h2_huffman_encode(data: Bytes) -> Bytes {
    let out = bytes.new()
    let mutable acc = 0
    let mutable nbits = 0
    let mutable i = 0
    let n = bytes.length(data)
    while i < n {
        let b = _runtime_bytes_get(data, i)
        let l = NETHTTP_H2_HUFF_LENS[b]
        acc = (acc << l) | NETHTTP_H2_HUFF_CODES[b]
        nbits += l
        while nbits >= 8 {
            nbits -= 8
            bytes.append(out, (acc >> nbits) & 255)
            if nbits > 0 then {
                acc = acc & ((1 << nbits) - 1)
            } else {
                acc = 0
            }
        }
        i += 1
    }
    if nbits > 0 then {
        let pad = 8 - nbits
        acc = (acc << pad) | ((1 << pad) - 1)
        bytes.append(out, acc & 255)
    }
    return out
}

function nethttp_hpack_append_string_huffman(out: Bytes, text: string) {
    let data = bytes.from_string(text)
    let encoded = nethttp_h2_huffman_encode(data)
    nethttp_hpack_append_int(out, 128, 7, bytes.length(encoded))
    bytes.append_bytes(out, encoded)
}

function nethttp_hpack_append_string_auto(out: Bytes, text: string) {
    let data = bytes.from_string(text)
    let huffman_bits = nethttp_h2_huffman_encoded_length(data)
    let huffman_len = (huffman_bits + 7) / 8
    if huffman_len < bytes.length(data) then {
        let encoded = nethttp_h2_huffman_encode(data)
        nethttp_hpack_append_int(out, 128, 7, bytes.length(encoded))
        bytes.append_bytes(out, encoded)
    } else {
        nethttp_hpack_append_string(out, text)
    }
}

function nethttp_hpack_encoder_new() -> NethttpHpackEncoder {
    return NethttpHpackEncoder(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 4096, pending_size_update: false)
}

function nethttp_hpack_encoder_new_with_limit(limit: integer) -> NethttpHpackEncoder {
    let mutable cap = limit
    if cap < 0 then { cap = 0 }
    // The peer's SETTINGS_HEADER_TABLE_SIZE is the ceiling, not a hard 4096
    // cap.  Begin at that ceiling (or at the RFC default when it is 4096) and
    // announce the chosen size at the start of the first header block whenever
    // it differs from the decoder's initial 4096-byte table.
    let table_size = cap
    let mutable pending = true
    if cap == 4096 then { pending = false }
    return NethttpHpackEncoder(dynamic: [], dynamic_size: 0, max_size: table_size, allowed_max_size: cap, pending_size_update: pending)
}

function nethttp_hpack_encoder_evict(mutable enc: NethttpHpackEncoder) {
    while enc.dynamic_size > enc.max_size and enc.dynamic.length() > 0 {
        let last_index = enc.dynamic.length() - 1
        let h = enc.dynamic[last_index]
        let entry_size = h.name.length() + h.value.length() + 32
        let mutable kept: [HttpHeader] = []
        let mutable i = 0
        while i < last_index {
            kept.push(enc.dynamic[i])
            i += 1
        }
        enc.dynamic = kept
        enc.dynamic_size -= entry_size
        if enc.dynamic_size < 0 then { enc.dynamic_size = 0 }
    }
}

function nethttp_hpack_encoder_add_dynamic(mutable enc: NethttpHpackEncoder, name: string, value: string) {
    let entry_size = name.length() + value.length() + 32
    if entry_size > enc.max_size then {
        let mutable empty: [HttpHeader] = []
        enc.dynamic = empty
        enc.dynamic_size = 0
        return
    }
    let mutable updated: [HttpHeader] = [HttpHeader(name: name, value: value)]
    let mutable i = 0
    while i < enc.dynamic.length() {
        updated.push(enc.dynamic[i])
        i += 1
    }
    enc.dynamic = updated
    enc.dynamic_size += entry_size
    nethttp_hpack_encoder_evict(enc)
}

function nethttp_hpack_encoder_set_max_size(mutable enc: NethttpHpackEncoder, size: integer) -> Result<unit, Error> {
    if size < 0 or size > enc.allowed_max_size then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "hpack: encoder dynamic table size update exceeds limit"))
    }
    enc.max_size = size
    nethttp_hpack_encoder_evict(enc)
    enc.pending_size_update = true
    return Result.ok(value: ())
}

function nethttp_hpack_encoder_sync_limit(mutable enc: NethttpHpackEncoder, allowed: integer) {
    let mutable cap = allowed
    if cap < 0 then { cap = 0 }
    let previous_allowed = enc.allowed_max_size
    enc.allowed_max_size = cap
    if enc.max_size > cap then {
        enc.max_size = cap
        nethttp_hpack_encoder_evict(enc)
        enc.pending_size_update = true
    } else if cap > enc.max_size and cap > previous_allowed and enc.max_size == previous_allowed then {
        // A larger peer SETTINGS_HEADER_TABLE_SIZE permits growing the
        // encoder's dynamic table; evict nothing (the old table fits) and
        // emit a dynamic table size update before the next header field.
        enc.max_size = cap
        enc.pending_size_update = true
    }
}

function nethttp_hpack_encoder_find_dynamic(enc: NethttpHpackEncoder, name_lower: string, value: string) -> integer {
    let mutable i = 0
    while i < enc.dynamic.length() {
        let h = enc.dynamic[i]
        if strings.to_ascii_lower(h.name) == name_lower and h.value == value then {
            return 62 + i
        }
        i += 1
    }
    return 0
}

function nethttp_hpack_encoder_find_dynamic_name(enc: NethttpHpackEncoder, name_lower: string) -> integer {
    let mutable i = 0
    while i < enc.dynamic.length() {
        let h = enc.dynamic[i]
        if strings.to_ascii_lower(h.name) == name_lower then {
            return 62 + i
        }
        i += 1
    }
    return 0
}

function nethttp_hpack_encode_literal(out: Bytes, prefix_bits: integer, first_bits: integer, name_index: integer, name: string, value: string) {
    nethttp_hpack_append_int(out, first_bits, prefix_bits, name_index)
    if name_index == 0 then {
        nethttp_hpack_append_string_auto(out, name)
    }
    nethttp_hpack_append_string_auto(out, value)
}

function nethttp_hpack_is_sensitive(name_lower: string) -> boolean {
    if name_lower == "authorization" or name_lower == "proxy-authorization" then { return true }
    if name_lower == "www-authenticate" or name_lower == "proxy-authenticate" then { return true }
    if name_lower == "cookie" or name_lower == "set-cookie" then { return true }
    return false
}

function nethttp_hpack_encoder_encode_headers(mutable enc: NethttpHpackEncoder, headers: [HttpHeader]) -> Bytes {
    let out = bytes.new()
    if enc.pending_size_update then {
        nethttp_hpack_append_int(out, 32, 5, enc.max_size)
        enc.pending_size_update = false
    }
    let mutable i = 0
    while i < headers.length() {
        let item = headers[i]
        let name = strings.to_ascii_lower(item.name)
        let value = item.value
        let exact_static = nethttp_h2_static_exact_index(name, value)
        if exact_static > 0 then {
            nethttp_hpack_append_int(out, 128, 7, exact_static)
        } else {
            let exact_dynamic = nethttp_hpack_encoder_find_dynamic(enc, name, value)
            if exact_dynamic > 0 then {
                nethttp_hpack_append_int(out, 128, 7, exact_dynamic)
            } else {
                let mutable name_index = nethttp_h2_static_name_index(name)
                if name_index == 0 then {
                    name_index = nethttp_hpack_encoder_find_dynamic_name(enc, name)
                }
                if nethttp_hpack_is_sensitive(name) then {
                    nethttp_hpack_encode_literal(out, 4, 16, name_index, name, value)
                } else {
                    let entry_size = name.length() + value.length() + 32
                    if entry_size > enc.max_size then {
                        nethttp_hpack_encode_literal(out, 4, 0, name_index, name, value)
                    } else {
                        nethttp_hpack_encode_literal(out, 6, 64, name_index, name, value)
                        nethttp_hpack_encoder_add_dynamic(enc, name, value)
                    }
                }
            }
        }
        i += 1
    }
    return out
}

function nethttp_hpack_encode_headers(headers: [HttpHeader]) -> Bytes {
    let mutable enc = nethttp_hpack_encoder_new()
    return nethttp_hpack_encoder_encode_headers(enc, headers)
}

function nethttp_h2_write_frame(conn: NethttpH2Conn, frame_type: integer, flags: integer, stream_id: integer, payload: Bytes) -> Result<unit, Error> {
    let length = bytes.length(payload)
    let out = bytes.new()
    bytes.append(out, (length >> 16) & 255)
    bytes.append(out, (length >> 8) & 255)
    bytes.append(out, length & 255)
    bytes.append(out, frame_type & 255)
    bytes.append(out, flags & 255)
    let sid = stream_id & 2147483647
    bytes.append(out, (sid >> 24) & 255)
    bytes.append(out, (sid >> 16) & 255)
    bytes.append(out, (sid >> 8) & 255)
    bytes.append(out, sid & 255)
    bytes.append_bytes(out, payload)
    return nethttp_conn_write(conn.stream, conn.tls_conn, out)
}

function nethttp_h2_read_frame(mutable conn: NethttpH2Conn) -> Result<NethttpH2Frame, Error> {
    let mutable need = 9
    while bytes.length(conn.buffer) < need {
        let read_result = nethttp_conn_read(conn.stream, conn.tls_conn, 65536)
        when read_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then {
                    return Result.error(problem: nethttp_io_error("http2: unexpected EOF"))
                }
                bytes.append_bytes(conn.buffer, chunk)
            }
        }
        if bytes.length(conn.buffer) > 33554432 then {
            return Result.error(problem: nethttp_kind_error(ErrorKind.out_of_range, "http2: frame buffer too large"))
        }
    }
    let length = (_runtime_bytes_get(conn.buffer, 0) << 16) | (_runtime_bytes_get(conn.buffer, 1) << 8) | _runtime_bytes_get(conn.buffer, 2)
    let frame_type = _runtime_bytes_get(conn.buffer, 3)
    let flags = _runtime_bytes_get(conn.buffer, 4)
    let stream_id = ((_runtime_bytes_get(conn.buffer, 5) << 24) | (_runtime_bytes_get(conn.buffer, 6) << 16) | (_runtime_bytes_get(conn.buffer, 7) << 8) | _runtime_bytes_get(conn.buffer, 8)) & 2147483647
    if length > 16777215 then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http2: invalid frame length"))
    }
    need = 9 + length
    while bytes.length(conn.buffer) < need {
        let read_result = nethttp_conn_read(conn.stream, conn.tls_conn, 65536)
        when read_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then {
                    return Result.error(problem: nethttp_io_error("http2: unexpected EOF in frame"))
                }
                bytes.append_bytes(conn.buffer, chunk)
            }
        }
        if bytes.length(conn.buffer) > 33554432 then {
            return Result.error(problem: nethttp_kind_error(ErrorKind.out_of_range, "http2: frame too large"))
        }
    }
    let payload = bytes.slice(conn.buffer, 9, need)
    let rest = bytes.slice(conn.buffer, need, bytes.length(conn.buffer))
    bytes.clear(conn.buffer)
    bytes.append_bytes(conn.buffer, rest)
    return Result.ok(value: NethttpH2Frame(length: length, frame_type: frame_type, flags: flags, stream_id: stream_id, payload: payload))
}

function nethttp_h2_next_frame(mutable conn: NethttpH2Conn) -> Result<NethttpH2Frame, Error> {
    if conn.pending_frames.length() > 0 then {
        let frame = conn.pending_frames[0]
        let mutable rest: [NethttpH2Frame] = []
        let mutable i = 1
        while i < conn.pending_frames.length() {
            rest.push(conn.pending_frames[i])
            i += 1
        }
        conn.pending_frames = rest
        return Result.ok(value: frame)
    }
    return nethttp_h2_read_frame(conn)
}

function nethttp_h2_settings_payload(entries: [(integer, integer)]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < entries.length() {
        let (key, value) = entries[i]
        bytes.append(out, (key >> 8) & 255)
        bytes.append(out, key & 255)
        bytes.append(out, (value >> 24) & 255)
        bytes.append(out, (value >> 16) & 255)
        bytes.append(out, (value >> 8) & 255)
        bytes.append(out, value & 255)
        i += 1
    }
    return out
}

function nethttp_h2_window_update_payload(increment: integer) -> Bytes {
    let out = bytes.new()
    bytes.append(out, (increment >> 24) & 255)
    bytes.append(out, (increment >> 16) & 255)
    bytes.append(out, (increment >> 8) & 255)
    bytes.append(out, increment & 255)
    return out
}

function nethttp_h2_send_settings_ack(conn: NethttpH2Conn) -> Result<unit, Error> {
    let empty = bytes.new()
    return nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_SETTINGS, NETHTTP_H2_FLAG_ACK, 0, empty)
}

function nethttp_h2_send_ping_ack(conn: NethttpH2Conn, payload: Bytes) -> Result<unit, Error> {
    return nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_PING, NETHTTP_H2_FLAG_ACK, 0, payload)
}

function nethttp_h2_parse_settings(mutable conn: NethttpH2Conn, payload: Bytes) {
    let mutable pos = 0
    let total = bytes.length(payload)
    while pos + 6 <= total {
        let key = (_runtime_bytes_get(payload, pos) << 8) | _runtime_bytes_get(payload, pos + 1)
        let value = (_runtime_bytes_get(payload, pos + 2) << 24) | (_runtime_bytes_get(payload, pos + 3) << 16) | (_runtime_bytes_get(payload, pos + 4) << 8) | _runtime_bytes_get(payload, pos + 5)
        if key == NETHTTP_H2_SETTINGS_MAX_FRAME_SIZE and value >= 16384 and value <= 16777215 then {
            conn.peer_max_frame_size = value
        }
        if key == NETHTTP_H2_SETTINGS_INITIAL_WINDOW_SIZE and value <= 2147483647 then {
            conn.peer_initial_window = value
        }
        if key == NETHTTP_H2_SETTINGS_HEADER_TABLE_SIZE and value >= 0 then {
            conn.peer_header_table_size = value
        }
        if key == NETHTTP_H2_SETTINGS_MAX_CONCURRENT_STREAMS and value >= 0 and value <= 2147483647 then {
            conn.peer_max_concurrent_streams = value
        }
        pos += 6
    }
    nethttp_h2_sync_conn_encoder(conn)
}

function nethttp_h2_read_preface(stream: TcpStream, tls_conn: Option<TlsConn>) -> Result<(boolean, Bytes), Error> {
    let buffer = bytes.new()
    while bytes.length(buffer) < 24 {
        let read_result = nethttp_conn_read(stream, tls_conn, 65536)
        when read_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then {
                    return Result.ok(value: (false, bytes.new()))
                }
                bytes.append_bytes(buffer, chunk)
            }
        }
    }
    let text_result = bytes.to_string(bytes.slice(buffer, 0, 24))
    let mutable matched = false
    when text_result is {
        Result.ok(value: text) => {
            if text == NETHTTP_H2_PREFACE then { matched = true }
        }
        Result.error(problem: e) => { }
    }
    let leftover = bytes.slice(buffer, 24, bytes.length(buffer))
    return Result.ok(value: (matched, leftover))
}

function nethttp_h2_apply_response_headers(mutable ctx: NethttpHpackContext, mutable state: NethttpH2ResponseState, block: Bytes, is_trailer: boolean) -> Result<unit, Error> {
    let decoded = nethttp_hpack_decode_headers(ctx, block)
    let mutable list: [HttpHeader] = []
    when decoded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: items) => { list = items }
    }
    let mutable i = 0
    while i < list.length() {
        let item = list[i]
        let name = item.name
        if strings.starts_with(name, ":") then {
            if not is_trailer and name == ":status" then {
                when parse.integer(item.value) is {
                    Result.ok(value: code) => {
                        if code < 100 or code > 599 then {
                            return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http2: invalid :status"))
                        }
                        state.status_code = code
                    }
                    Result.error(problem: e) => {
                        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http2: malformed :status"))
                    }
                }
            }
        } else if is_trailer then {
            when http.headers_add(state.trailer, name, item.value) is {
                Result.ok(value: h) => { state.trailer = h }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else {
            when http.headers_add(state.header, name, item.value) is {
                Result.ok(value: h) => { state.header = h }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        i += 1
    }
    if not is_trailer then {
        if state.status_code == 0 then {
            return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http2: missing :status"))
        }
        state.reason = nethttp_status_text(state.status_code)
        state.got_headers = true
    }
    return Result.ok(value: ())
}

function nethttp_h2_client_send_body(mutable conn: NethttpH2Conn, body: Bytes, stream_id: integer, initial_stream_window: integer) -> Result<integer, Error> {
    let total = bytes.length(body)
    let mutable stream_window = initial_stream_window
    let mutable pos = 0
    let mutable deferred: [NethttpH2Frame] = []
    while pos < total {
        let mutable available = conn.connection_send_window
        if stream_window < available then { available = stream_window }
        if conn.peer_max_frame_size < available then { available = conn.peer_max_frame_size }
        if available <= 0 then {
            let frame_result = nethttp_h2_next_stream_frame(conn, stream_id, deferred)
            let mutable frame = NethttpH2Frame(length: 0, frame_type: 0, flags: 0, stream_id: 0, payload: bytes.new())
            when frame_result is {
                Result.error(problem: e) => {
                    nethttp_h2_prepend_frames(conn, deferred)
                    return Result.error(problem: e)
                }
                Result.ok(value: f) => { frame = f }
            }
            if frame.frame_type == NETHTTP_H2_FRAME_WINDOW_UPDATE then {
                if bytes.length(frame.payload) >= 4 then {
                    let inc = ((_runtime_bytes_get(frame.payload, 0) << 24) | (_runtime_bytes_get(frame.payload, 1) << 16) | (_runtime_bytes_get(frame.payload, 2) << 8) | _runtime_bytes_get(frame.payload, 3)) & 2147483647
                    if inc == 0 then {
                        nethttp_h2_prepend_frames(conn, deferred)
                        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http2: zero window update"))
                    }
                    if frame.stream_id == 0 then {
                        conn.connection_send_window += inc
                    } else if frame.stream_id == stream_id then {
                        stream_window += inc
                    }
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_SETTINGS then {
                if (frame.flags & NETHTTP_H2_FLAG_ACK) == 0 then {
                    let old_window = conn.peer_initial_window
                    nethttp_h2_parse_settings(conn, frame.payload)
                    stream_window += conn.peer_initial_window - old_window
                    let _ = nethttp_h2_send_settings_ack(conn)
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_PING then {
                if (frame.flags & NETHTTP_H2_FLAG_ACK) == 0 then {
                    let _ = nethttp_h2_send_ping_ack(conn, frame.payload)
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_GOAWAY then {
                let last = nethttp_h2_apply_goaway(conn, frame.payload)
                if last < stream_id then {
                    nethttp_h2_prepend_frames(conn, deferred)
                    return Result.error(problem: nethttp_io_error("http2: server sent GOAWAY"))
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_RST_STREAM then {
                if frame.stream_id == stream_id then {
                    nethttp_h2_prepend_frames(conn, deferred)
                    return Result.error(problem: nethttp_io_error("http2: stream reset by server"))
                }
            } else {
                // HEADERS/DATA for this stream can be an early response; keep
                // it for the response loop after the request body completes.
                deferred.push(frame)
            }
        } else {
            let mutable remaining = total - pos
            if remaining > available then { remaining = available }
            let payload = bytes.slice(body, pos, pos + remaining)
            let mutable flags = 0
            if pos + remaining >= total then { flags = NETHTTP_H2_FLAG_END_STREAM }
            when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_DATA, flags, stream_id, payload) is {
                Result.error(problem: e) => {
                    nethttp_h2_prepend_frames(conn, deferred)
                    return Result.error(problem: e)
                }
                Result.ok(value: _) => { }
            }
            conn.connection_send_window -= remaining
            stream_window -= remaining
            pos += remaining
        }
    }
    nethttp_h2_prepend_frames(conn, deferred)
    return Result.ok(value: stream_window)
}

function nethttp_h2_stream_error(mutable conn: NethttpH2Conn, e: Error, saw_byte: boolean) -> NethttpH2CallOutcome {
    if conn.active_streams > 0 then { conn.active_streams -= 1 }
    return NethttpH2CallOutcome(response: Option.none, problem: Option.some(value: e), saw_byte: saw_byte)
}

function nethttp_h2_new_client_session(transport: NethttpTransport, ctx: Context, opened: NethttpOpenedConn, scheme: string, host: string, port: integer, is_tls: boolean, protocol: string) -> Result<NethttpH2Session, Error> {
    let mutable decoder_table = 4096
    let mutable encoder_cap = 0
    when transport.http2 is {
        Option.some(value: cfg) => {
            if cfg.max_decoder_header_table_size > 0 then { decoder_table = cfg.max_decoder_header_table_size }
            if cfg.max_encoder_header_table_size > 0 then { encoder_cap = cfg.max_encoder_header_table_size }
        }
        Option.none => { }
    }
    let mutable decoder_initial = 4096
    if decoder_table < decoder_initial then { decoder_initial = decoder_table }
    let mutable conn = NethttpH2Conn(
        stream: opened.stream,
        tls_conn: opened.tls_conn,
        buffer: bytes.new(),
        peer_max_frame_size: NETHTTP_H2_DEFAULT_MAX_FRAME,
        peer_initial_window: NETHTTP_H2_DEFAULT_WINDOW,
        connection_send_window: NETHTTP_H2_DEFAULT_WINDOW,
        peer_header_table_size: 4096,
        pending_frames: [],
        peer_max_concurrent_streams: 2147483647,
        active_streams: 0,
        next_stream_id: 1,
        goaway_last_stream_id: -1,
        goaway_received: false,
        goaway_sent: false,
        closed: false,
        last_processed_stream_id: 0,
        max_encoder_table_size: encoder_cap,
        hpack_encoder: nethttp_hpack_encoder_new_with_limit(4096),
        hpack_context: NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: decoder_initial, allowed_max_size: decoder_table),
        stashed_frames: [])
    if bytes.length(opened.leftover) > 0 then {
        bytes.append_bytes(conn.buffer, opened.leftover)
    }
    let preface = bytes.from_string(NETHTTP_H2_PREFACE)
    when nethttp_conn_write(conn.stream, conn.tls_conn, preface) is {
        Result.error(problem: e) => {
            conn.closed = true
            nethttp_conn_close(opened.stream, opened.tls_conn)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    let mutable settings_entries: [(integer, integer)] = [
        (NETHTTP_H2_SETTINGS_ENABLE_PUSH, 0),
        (NETHTTP_H2_SETTINGS_INITIAL_WINDOW_SIZE, NETHTTP_H2_LARGE_WINDOW),
        (NETHTTP_H2_SETTINGS_HEADER_TABLE_SIZE, decoder_table)]
    let settings_payload = nethttp_h2_settings_payload(settings_entries)
    when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_SETTINGS, 0, 0, settings_payload) is {
        Result.error(problem: e) => {
            conn.closed = true
            nethttp_conn_close(opened.stream, opened.tls_conn)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    let conn_increment = NETHTTP_H2_LARGE_WINDOW - NETHTTP_H2_DEFAULT_WINDOW
    let conn_window_payload = nethttp_h2_window_update_payload(conn_increment)
    when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_WINDOW_UPDATE, 0, 0, conn_window_payload) is {
        Result.error(problem: e) => {
            conn.closed = true
            nethttp_conn_close(opened.stream, opened.tls_conn)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    let key = nethttp_h2_session_key(scheme, host, port, is_tls, protocol)
    let state_mutex = sync.mutex()
    let state_cond = threadx.condvar_new()
    let write_mutex = sync.mutex()
    let mutable session = NethttpH2Session(
        key: key,
        scheme: scheme,
        host: host,
        port: port,
        is_tls: is_tls,
        protocol: protocol,
        conn: conn,
        idle_since_ns: 0,
        leases: 0,
        streams: [],
        state_mutex: state_mutex,
        state_cond: state_cond,
        write_mutex: write_mutex,
        reader_handle: ThreadHandle(handle: 0),
        reader_started: false,
        close_requested: false,
        shutdown_done: false)
    let reader_task = function () -> integer {
        nethttp_h2_reader_main(session)
        return 0
    }
    when threadx.spawn(reader_task) is {
        Result.error(problem: e) => {
            conn.closed = true
            nethttp_conn_close(opened.stream, opened.tls_conn)
            let _ = sync.mutex_destroy(state_mutex)
            let _ = sync.mutex_destroy(write_mutex)
            let _ = _runtime_sync_destroy(state_cond.handle)
            return Result.error(problem: e)
        }
        Result.ok(value: handle) => {
            session.reader_handle = handle
            session.reader_started = true
        }
    }
    return Result.ok(value: session)
}

function nethttp_h2_client_exchange_on_conn(transport: NethttpTransport, req: NethttpRequest, out_req: NethttpRequest, scheme: string, host: string, port: integer, is_tls: boolean, protocol: string, mutable conn: NethttpH2Conn, trace: Option<HttptraceClientTrace>, max_header_bytes: integer) -> NethttpH2CallOutcome {
    if conn.closed or conn.goaway_received or conn.goaway_sent then {
        return NethttpH2CallOutcome(response: Option.none, problem: Option.some(value: nethttp_io_error("http2: connection is closed")), saw_byte: false)
    }
    if conn.peer_max_concurrent_streams <= conn.active_streams then {
        return NethttpH2CallOutcome(response: Option.none, problem: Option.some(value: nethttp_kind_error(ErrorKind.invalid_state, "http2: max concurrent streams exceeded")), saw_byte: false)
    }
    nethttp_apply_timeout(conn.stream, req.context, transport.response_header_timeout)
    let stream_id = conn.next_stream_id
    conn.next_stream_id = stream_id + 2
    conn.active_streams += 1
    nethttp_h2_sync_conn_encoder(conn)
    let mutable authority = out_req.host
    if authority.length() == 0 then {
        authority = host
        let mutable default_port = 80
        if is_tls then { default_port = 443 }
        if port != default_port then { authority = authority + ":" + string(port) }
    }
    let mutable target = nethttp_request_target(out_req, false)
    if target.length() == 0 then { target = "/" }
    let mutable req_headers: [HttpHeader] = []
    req_headers.push(HttpHeader(name: ":method", value: out_req.method))
    req_headers.push(HttpHeader(name: ":scheme", value: scheme))
    req_headers.push(HttpHeader(name: ":authority", value: authority))
    req_headers.push(HttpHeader(name: ":path", value: target))
    let mutable i = 0
    while i < out_req.header.items.length() {
        let item = out_req.header.items[i]
        let lower_name = strings.to_ascii_lower(item.name)
        let mutable skip = false
        if strings.starts_with(lower_name, ":") then { skip = true }
        if lower_name == "host" or lower_name == "connection" or lower_name == "proxy-connection" or lower_name == "keep-alive" or lower_name == "transfer-encoding" or lower_name == "upgrade" or lower_name == "content-length" then { skip = true }
        if lower_name == "te" then {
            if strings.to_ascii_lower(strings.trim(item.value)) != "trailers" then { skip = true }
        }
        if not skip then {
            req_headers.push(HttpHeader(name: lower_name, value: item.value))
        }
        i += 1
    }
    let body_length = bytes.length(out_req.body)
    if body_length > 0 then {
        req_headers.push(HttpHeader(name: "content-length", value: string(body_length)))
    }
    let mutable req_encoder = conn.hpack_encoder
    let header_block = nethttp_hpack_encoder_encode_headers(req_encoder, req_headers)
    conn.hpack_encoder = req_encoder
    let max_frame = conn.peer_max_frame_size
    let mutable block_pos = 0
    let block_len = bytes.length(header_block)
    let first_end_headers = block_len <= max_frame
    let mutable first_flags = 0
    if first_end_headers then { first_flags = first_flags | NETHTTP_H2_FLAG_END_HEADERS }
    if body_length == 0 then { first_flags = first_flags | NETHTTP_H2_FLAG_END_STREAM }
    let mutable first_payload = header_block
    if not first_end_headers then {
        first_payload = bytes.slice(header_block, 0, max_frame)
        block_pos = max_frame
    }
    when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_HEADERS, first_flags, stream_id, first_payload) is {
        Result.error(problem: e) => { return nethttp_h2_stream_error(conn, e, false) }
        Result.ok(value: _) => { }
    }
    if not first_end_headers then {
        while block_pos < block_len {
            let chunk_end = block_pos + max_frame
            let mutable end_pos = chunk_end
            if end_pos > block_len then { end_pos = block_len }
            let payload = bytes.slice(header_block, block_pos, end_pos)
            let mutable flags = 0
            if end_pos >= block_len then { flags = NETHTTP_H2_FLAG_END_HEADERS }
            when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_CONTINUATION, flags, stream_id, payload) is {
                Result.error(problem: e) => { return nethttp_h2_stream_error(conn, e, false) }
                Result.ok(value: _) => { }
            }
            block_pos = end_pos
        }
    }
    let body_result = nethttp_h2_client_send_body(conn, out_req.body, stream_id, conn.peer_initial_window)
    when body_result is {
        Result.error(problem: e) => { return nethttp_h2_stream_error(conn, e, true) }
        Result.ok(value: _) => { }
    }
    when trace is {
        Option.some(value: trace_value) => {
            nethttp_trace_header_fields(trace_value, out_req.header)
            httptrace.wrote_headers(trace_value)
            httptrace.wrote_request(trace_value, Option.none)
        }
        Option.none => { }
    }
    let mutable hpack_ctx = conn.hpack_context
    let mutable state = NethttpH2ResponseState(
        status_code: 0,
        reason: "",
        header: http.headers(),
        body: bytes.new(),
        trailer: http.headers(),
        got_headers: false)
    let mutable done = false
    let mutable collecting_headers = false
    let mutable header_block_bytes = bytes.new()
    let mutable header_end_stream = false
    let mutable header_is_trailer = false
    let mutable first_byte_seen = false
    let mutable saw_byte = false
    let mutable deferred: [NethttpH2Frame] = []
    while not done {
        let frame_result = nethttp_h2_next_stream_frame(conn, stream_id, deferred)
        let mutable frame = NethttpH2Frame(length: 0, frame_type: 0, flags: 0, stream_id: 0, payload: bytes.new())
        when frame_result is {
            Result.error(problem: e) => {
                conn.hpack_context = hpack_ctx
                nethttp_h2_prepend_frames(conn, deferred)
                return nethttp_h2_stream_error(conn, e, saw_byte)
            }
            Result.ok(value: f) => { frame = f }
        }
        saw_byte = true
        if not first_byte_seen then {
            first_byte_seen = true
            when trace is {
                Option.some(value: trace_value) => { httptrace.got_first_response_byte(trace_value) }
                Option.none => { }
            }
        }
        if frame.frame_type == NETHTTP_H2_FRAME_SETTINGS then {
            if (frame.flags & NETHTTP_H2_FLAG_ACK) == 0 then {
                nethttp_h2_parse_settings(conn, frame.payload)
                let _ = nethttp_h2_send_settings_ack(conn)
            }
        } else if frame.frame_type == NETHTTP_H2_FRAME_PING then {
            if (frame.flags & NETHTTP_H2_FLAG_ACK) == 0 then {
                let _ = nethttp_h2_send_ping_ack(conn, frame.payload)
            }
        } else if frame.frame_type == NETHTTP_H2_FRAME_WINDOW_UPDATE then {
            if frame.stream_id == 0 and bytes.length(frame.payload) >= 4 then {
                let inc = ((_runtime_bytes_get(frame.payload, 0) << 24) | (_runtime_bytes_get(frame.payload, 1) << 16) | (_runtime_bytes_get(frame.payload, 2) << 8) | _runtime_bytes_get(frame.payload, 3)) & 2147483647
                if inc == 0 then {
                    conn.hpack_context = hpack_ctx
                    nethttp_h2_prepend_frames(conn, deferred)
                    return nethttp_h2_stream_error(conn, nethttp_kind_error(ErrorKind.invalid_data, "http2: zero window update"), saw_byte)
                }
                conn.connection_send_window += inc
            }
        } else if frame.frame_type == NETHTTP_H2_FRAME_GOAWAY then {
            let last = nethttp_h2_apply_goaway(conn, frame.payload)
            if last < stream_id then {
                conn.hpack_context = hpack_ctx
                nethttp_h2_prepend_frames(conn, deferred)
                return nethttp_h2_stream_error(conn, nethttp_io_error("http2: server sent GOAWAY"), saw_byte)
            }
        } else if frame.frame_type == NETHTTP_H2_FRAME_RST_STREAM then {
            if frame.stream_id == stream_id then {
                conn.hpack_context = hpack_ctx
                nethttp_h2_prepend_frames(conn, deferred)
                return nethttp_h2_stream_error(conn, nethttp_io_error("http2: stream reset by server"), saw_byte)
            }
        } else if frame.frame_type == NETHTTP_H2_FRAME_HEADERS then {
            if frame.stream_id == stream_id then {
                if collecting_headers then {
                    conn.hpack_context = hpack_ctx
                    nethttp_h2_prepend_frames(conn, deferred)
                    return nethttp_h2_stream_error(conn, nethttp_kind_error(ErrorKind.invalid_data, "http2: unexpected HEADERS during continuation"), saw_byte)
                }
                let mutable start = 0
                let mutable end = bytes.length(frame.payload)
                if (frame.flags & NETHTTP_H2_FLAG_PADDED) != 0 then {
                    if end < 1 then {
                        conn.hpack_context = hpack_ctx
                        nethttp_h2_prepend_frames(conn, deferred)
                        return nethttp_h2_stream_error(conn, nethttp_kind_error(ErrorKind.invalid_data, "http2: malformed padded HEADERS"), saw_byte)
                    }
                    let pad = _runtime_bytes_get(frame.payload, 0)
                    start = 1
                    end = end - pad
                }
                if (frame.flags & NETHTTP_H2_FLAG_PRIORITY) != 0 then {
                    start += 5
                }
                if end < start then {
                    conn.hpack_context = hpack_ctx
                    nethttp_h2_prepend_frames(conn, deferred)
                    return nethttp_h2_stream_error(conn, nethttp_kind_error(ErrorKind.invalid_data, "http2: malformed HEADERS padding"), saw_byte)
                }
                bytes.clear(header_block_bytes)
                bytes.append_bytes(header_block_bytes, bytes.slice(frame.payload, start, end))
                collecting_headers = true
                header_end_stream = (frame.flags & NETHTTP_H2_FLAG_END_STREAM) != 0
                header_is_trailer = state.got_headers
                if (frame.flags & NETHTTP_H2_FLAG_END_HEADERS) != 0 then {
                    collecting_headers = false
                    let applied = nethttp_h2_apply_response_headers(hpack_ctx, state, header_block_bytes, header_is_trailer)
                    when applied is {
                        Result.error(problem: e) => {
                            conn.hpack_context = hpack_ctx
                            nethttp_h2_prepend_frames(conn, deferred)
                            return nethttp_h2_stream_error(conn, e, saw_byte)
                        }
                        Result.ok(value: _) => { }
                    }
                    if not header_is_trailer and state.status_code >= 100 and state.status_code <= 199 then {
                        state.status_code = 0
                        state.got_headers = false
                        state.header = http.headers()
                        let mutable fresh_body = bytes.new()
                        state.body = fresh_body
                        header_end_stream = false
                    }
                    if header_end_stream then { done = true }
                }
            }
        } else if frame.frame_type == NETHTTP_H2_FRAME_CONTINUATION then {
            if frame.stream_id == stream_id and collecting_headers then {
                bytes.append_bytes(header_block_bytes, frame.payload)
                if (frame.flags & NETHTTP_H2_FLAG_END_HEADERS) != 0 then {
                    collecting_headers = false
                    let applied = nethttp_h2_apply_response_headers(hpack_ctx, state, header_block_bytes, header_is_trailer)
                    when applied is {
                        Result.error(problem: e) => {
                            conn.hpack_context = hpack_ctx
                            nethttp_h2_prepend_frames(conn, deferred)
                            return nethttp_h2_stream_error(conn, e, saw_byte)
                        }
                        Result.ok(value: _) => { }
                    }
                    if not header_is_trailer and state.status_code >= 100 and state.status_code <= 199 then {
                        state.status_code = 0
                        state.got_headers = false
                        state.header = http.headers()
                        let mutable fresh_body = bytes.new()
                        state.body = fresh_body
                        header_end_stream = false
                    }
                    if header_end_stream then { done = true }
                }
            }
        } else if frame.frame_type == NETHTTP_H2_FRAME_DATA then {
            if frame.stream_id == stream_id then {
                let raw_length = bytes.length(frame.payload)
                let mutable start = 0
                let mutable end = raw_length
                if (frame.flags & NETHTTP_H2_FLAG_PADDED) != 0 then {
                    if end < 1 then {
                        conn.hpack_context = hpack_ctx
                        nethttp_h2_prepend_frames(conn, deferred)
                        return nethttp_h2_stream_error(conn, nethttp_kind_error(ErrorKind.invalid_data, "http2: malformed padded DATA"), saw_byte)
                    }
                    let pad = _runtime_bytes_get(frame.payload, 0)
                    start = 1
                    end = end - pad
                }
                if end < start then {
                    conn.hpack_context = hpack_ctx
                    nethttp_h2_prepend_frames(conn, deferred)
                    return nethttp_h2_stream_error(conn, nethttp_kind_error(ErrorKind.invalid_data, "http2: malformed DATA padding"), saw_byte)
                }
                if end > start then {
                    bytes.append_bytes(state.body, bytes.slice(frame.payload, start, end))
                }
                if raw_length > 0 then {
                    let wu = nethttp_h2_window_update_payload(raw_length)
                    let _ = nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_WINDOW_UPDATE, 0, 0, wu)
                    let _ = nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_WINDOW_UPDATE, 0, stream_id, wu)
                }
                if (frame.flags & NETHTTP_H2_FLAG_END_STREAM) != 0 then { done = true }
            }
        }
    }
    nethttp_h2_prepend_frames(conn, deferred)
    conn.hpack_context = hpack_ctx
    if conn.active_streams > 0 then { conn.active_streams -= 1 }
    if conn.last_processed_stream_id < stream_id then { conn.last_processed_stream_id = stream_id }
    if not state.got_headers then {
        return NethttpH2CallOutcome(response: Option.none, problem: Option.some(value: nethttp_kind_error(ErrorKind.invalid_data, "http2: response missing headers")), saw_byte: saw_byte)
    }
    let mutable tls_state: Option<TlsConnectionState> = Option.none
    when conn.tls_conn is {
        Option.some(value: tls_conn_value) => { tls_state = Option.some(value: tls_conn_value.state) }
        Option.none => { }
    }
    let raw = HttpResponse(
        status_code: state.status_code,
        reason: state.reason,
        headers: state.header,
        body: state.body)
    let mutable resp = nethttp_response_from_http(raw, Option.some(value: req))
    resp.proto = "HTTP/2.0"
    resp.proto_major = 2
    resp.proto_minor = 0
    resp.close = false
    resp.transfer_encoding = []
    resp.trailer = state.trailer
    resp.tls = tls_state
    let encoding = strings.to_ascii_lower(nethttp_header_get(resp.header, "Content-Encoding"))
    if not transport.disable_compression and (encoding == "gzip" or encoding == "x-gzip") and bytes.length(resp.body) > 0 then {
        when compression.gzip_decompress(resp.body) is {
            Result.ok(value: decoded) => {
                resp.body = decoded
                resp.content_length = -1
                resp.uncompressed = true
                resp.header = http.headers_remove(resp.header, "Content-Encoding")
                resp.header = http.headers_remove(resp.header, "Content-Length")
            }
            Result.error(problem: e) => {
                return NethttpH2CallOutcome(response: Option.none, problem: Option.some(value: e), saw_byte: saw_byte)
            }
        }
    }
    return NethttpH2CallOutcome(response: Option.some(value: resp), problem: Option.none, saw_byte: saw_byte)
}

function nethttp_h2_client_exchange(transport: NethttpTransport, req: NethttpRequest, out_req: NethttpRequest, scheme: string, host: string, port: integer, is_tls: boolean, opened: NethttpOpenedConn, trace: Option<HttptraceClientTrace>, max_header_bytes: integer) -> Result<NethttpResponse, Error> {
    let mutable protocol = "h2c"
    if is_tls then { protocol = "h2" }
    let created = nethttp_h2_new_client_session(transport, req.context, opened, scheme, host, port, is_tls, protocol)
    when created is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: session_value) => {
            let mutable session = session_value
            let mutable conn = session.conn
            let outcome = nethttp_h2_client_exchange_on_conn(transport, req, out_req, scheme, host, port, is_tls, protocol, conn, trace, max_header_bytes)
            session.conn = conn
            nethttp_h2_pool_close_session(session)
            when outcome.response is {
                Option.some(value: resp) => { return Result.ok(value: resp) }
                Option.none => { }
            }
            let mutable final_error = nethttp_io_error("http2: request failed")
            when outcome.problem is {
                Option.some(value: e) => { final_error = e }
                Option.none => { }
            }
            return Result.error(problem: final_error)
        }
    }
    return Result.error(problem: nethttp_io_error("http2: failed to open session"))
}

// ------------------------------------------------- HTTP/2 client multiplexing

function nethttp_h2_blank_response_state() -> NethttpH2ResponseState {
    return NethttpH2ResponseState(
        status_code: 0,
        reason: "",
        header: http.headers(),
        body: bytes.new(),
        trailer: http.headers(),
        got_headers: false)
}

function nethttp_h2_client_stream_new(stream_id: integer, initial_window: integer) -> NethttpH2ClientStream {
    return NethttpH2ClientStream(
        stream_id: stream_id,
        active: true,
        done: false,
        error: Option.none,
        saw_byte: false,
        send_window: initial_window,
        initial_window_used: initial_window,
        resp: nethttp_h2_blank_response_state())
}

function nethttp_h2_client_find_stream(streams: [NethttpH2ClientStream], stream_id: integer) -> integer {
    let mutable i = 0
    while i < streams.length() {
        if streams[i].stream_id == stream_id then { return i }
        i += 1
    }
    return -1
}

function nethttp_h2_client_remove_stream(streams: [NethttpH2ClientStream], index: integer) -> [NethttpH2ClientStream] {
    let mutable out: [NethttpH2ClientStream] = []
    let mutable i = 0
    while i < streams.length() {
        if i != index then { out.push(streams[i]) }
        i += 1
    }
    return out
}

function nethttp_h2_mark_stream_failed_locked(mutable conn: NethttpH2Conn, mutable streams: [NethttpH2ClientStream], index: integer, e: Error) {
    let mutable ss = streams[index]
    if not ss.done then {
        let mutable have_error = false
        when ss.error is {
            Option.some(value: _) => { have_error = true }
            Option.none => { }
        }
        if not have_error then { ss.error = Option.some(value: e) }
        ss.done = true
        if ss.active then {
            ss.active = false
            if conn.active_streams > 0 then { conn.active_streams -= 1 }
        }
    }
    streams[index] = ss
}

function nethttp_h2_mark_stream_done_locked(mutable conn: NethttpH2Conn, mutable streams: [NethttpH2ClientStream], index: integer) {
    let mutable ss = streams[index]
    if not ss.done then {
        ss.done = true
        if ss.active then {
            ss.active = false
            if conn.active_streams > 0 then { conn.active_streams -= 1 }
        }
    }
    streams[index] = ss
}

function nethttp_h2_fail_all_locked(mutable conn: NethttpH2Conn, mutable streams: [NethttpH2ClientStream], e: Error) {
    let mutable i = 0
    while i < streams.length() {
        if not streams[i].done then {
            nethttp_h2_mark_stream_failed_locked(conn, streams, i, e)
        }
        i += 1
    }
}

function nethttp_h2_apply_client_settings_locked(mutable conn: NethttpH2Conn, mutable streams: [NethttpH2ClientStream], payload: Bytes) {
    let mutable pos = 0
    let total = bytes.length(payload)
    while pos + 6 <= total {
        let key = (_runtime_bytes_get(payload, pos) << 8) | _runtime_bytes_get(payload, pos + 1)
        let value = (_runtime_bytes_get(payload, pos + 2) << 24) | (_runtime_bytes_get(payload, pos + 3) << 16) | (_runtime_bytes_get(payload, pos + 4) << 8) | _runtime_bytes_get(payload, pos + 5)
        if key == NETHTTP_H2_SETTINGS_MAX_FRAME_SIZE and value >= 16384 and value <= 16777215 then {
            conn.peer_max_frame_size = value
        }
        if key == NETHTTP_H2_SETTINGS_INITIAL_WINDOW_SIZE and value <= 2147483647 then {
            let old_window = conn.peer_initial_window
            let delta = value - old_window
            conn.peer_initial_window = value
            if delta != 0 then {
                let mutable i = 0
                while i < streams.length() {
                    let mutable ss = streams[i]
                    if ss.active and not ss.done and ss.initial_window_used != value then {
                        ss.send_window += value - ss.initial_window_used
                        ss.initial_window_used = value
                        streams[i] = ss
                    }
                    i += 1
                }
            }
        }
        if key == NETHTTP_H2_SETTINGS_HEADER_TABLE_SIZE and value >= 0 then {
            conn.peer_header_table_size = value
        }
        if key == NETHTTP_H2_SETTINGS_MAX_CONCURRENT_STREAMS and value >= 0 and value <= 2147483647 then {
            conn.peer_max_concurrent_streams = value
        }
        pos += 6
    }
}

function nethttp_h2_apply_client_goaway_locked(mutable conn: NethttpH2Conn, mutable streams: [NethttpH2ClientStream], payload: Bytes) {
    let last = nethttp_h2_goaway_last_stream_id(payload)
    conn.goaway_received = true
    if conn.goaway_last_stream_id < 0 or last < conn.goaway_last_stream_id then {
        conn.goaway_last_stream_id = last
    }
    let mutable i = 0
    while i < streams.length() {
        if streams[i].stream_id > conn.goaway_last_stream_id and not streams[i].done then {
            nethttp_h2_mark_stream_failed_locked(conn, streams, i, nethttp_io_error("http2: server sent GOAWAY"))
        }
        i += 1
    }
}

function nethttp_h2_apply_client_header_block_locked(mutable conn: NethttpH2Conn, mutable streams: [NethttpH2ClientStream], stream_id: integer, block: Bytes, end_stream: boolean) -> Result<unit, Error> {
    let mutable ctx = conn.hpack_context
    let idx = nethttp_h2_client_find_stream(streams, stream_id)
    if idx < 0 then {
        let decoded = nethttp_hpack_decode_headers(ctx, block)
        conn.hpack_context = ctx
        when decoded is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
        return Result.ok(value: ())
    }
    let mutable ss = streams[idx]
    let mutable state = ss.resp
    let is_trailer = state.got_headers
    let applied = nethttp_h2_apply_response_headers(ctx, state, block, is_trailer)
    when applied is {
        Result.error(problem: e) => {
            conn.hpack_context = ctx
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    let mutable final_end = end_stream
    if not is_trailer and state.status_code >= 100 and state.status_code <= 199 then {
        state.status_code = 0
        state.reason = ""
        state.header = http.headers()
        let fresh_body = bytes.new()
        state.body = fresh_body
        state.got_headers = false
        final_end = false
    }
    ss.resp = state
    streams[idx] = ss
    conn.hpack_context = ctx
    if final_end and not ss.done then {
        nethttp_h2_mark_stream_done_locked(conn, streams, idx)
    }
    return Result.ok(value: ())
}

function nethttp_h2_stash_has_stream(frames: [NethttpH2Frame], stream_id: integer) -> boolean {
    let mutable i = 0
    while i < frames.length() {
        if frames[i].stream_id == stream_id then { return true }
        i += 1
    }
    return false
}

function nethttp_h2_fail_session(mutable session: NethttpH2Session, e: Error) {
    nethttp_h2_session_lock(session)
    let mutable conn = session.conn
    conn.closed = true
    session.conn = conn
    nethttp_h2_fail_all_locked(conn, session.streams, e)
    threadx.condvar_notify_all(session.state_cond)
    nethttp_h2_session_unlock(session)
}

function nethttp_h2_reader_write_frames(mutable session: NethttpH2Session, frames: [NethttpH2Frame]) -> Result<unit, Error> {
    if frames.length() == 0 then { return Result.ok(value: ()) }
    nethttp_h2_lock_mutex(session.write_mutex)
    let conn = session.conn
    let mutable result: Result<unit, Error> = Result.ok(value: ())
    let mutable ok = true
    let mutable i = 0
    while i < frames.length() and ok {
        when nethttp_h2_write_frame(conn, frames[i].frame_type, frames[i].flags, frames[i].stream_id, frames[i].payload) is {
            Result.error(problem: e) => {
                result = Result.error(problem: e)
                ok = false
            }
            Result.ok(value: _) => { }
        }
        i += 1
    }
    nethttp_h2_unlock_mutex(session.write_mutex)
    return result
}

function nethttp_h2_reader_main(mutable session: NethttpH2Session) {
    let mutable active_readers = NETHTTP_H2_READER_ACTIVE
    active_readers[0] += 1
    let mutable conn = session.conn
    let mutable collecting = false
    let mutable collecting_stream_id = 0
    let mutable header_block = bytes.new()
    let mutable header_end_stream = false
    let mutable running = true
    while running {
        let frame_result = nethttp_h2_read_frame(conn)
        let mutable frame = NethttpH2Frame(length: 0, frame_type: 0, flags: 0, stream_id: 0, payload: bytes.new())
        let mutable read_problem: Option<Error> = Option.none
        when frame_result is {
            Result.error(problem: e) => { read_problem = Option.some(value: e) }
            Result.ok(value: f) => { frame = f }
        }
        let mutable have_problem = false
        let mutable problem_error = nethttp_io_error("http2: reader failed")
        when read_problem is {
            Option.some(value: e) => { have_problem = true; problem_error = e }
            Option.none => { }
        }
        if have_problem then {
            nethttp_h2_fail_session(session, problem_error)
            running = false
        } else {
            let mutable control_frames: [NethttpH2Frame] = []
            let mutable fail_error: Option<Error> = Option.none
            nethttp_h2_session_lock(session)
            let ftype = frame.frame_type
            let sid = frame.stream_id
            let mutable future = false
            if (ftype == NETHTTP_H2_FRAME_HEADERS or ftype == NETHTTP_H2_FRAME_DATA or ftype == NETHTTP_H2_FRAME_CONTINUATION) and sid != 0 then {
                if not (ftype == NETHTTP_H2_FRAME_CONTINUATION and collecting) then {
                    let fidx = nethttp_h2_client_find_stream(session.streams, sid)
                    if fidx < 0 and (sid >= conn.next_stream_id or nethttp_h2_stash_has_stream(conn.stashed_frames, sid)) then {
                        future = true
                    }
                }
            }
            if future then {
                let mutable stashed: [NethttpH2Frame] = []
                let mutable si = 0
                while si < conn.stashed_frames.length() {
                    stashed.push(conn.stashed_frames[si])
                    si += 1
                }
                stashed.push(frame)
                conn.stashed_frames = stashed
            } else {
                let mutable si = 0
                while si < session.streams.length() {
                    let mutable ss = session.streams[si]
                    if ss.active and not ss.done and not ss.saw_byte then {
                        ss.saw_byte = true
                        session.streams[si] = ss
                    }
                    si += 1
                }
                if ftype == NETHTTP_H2_FRAME_SETTINGS then {
                    if (frame.flags & NETHTTP_H2_FLAG_ACK) == 0 then {
                        nethttp_h2_apply_client_settings_locked(conn, session.streams, frame.payload)
                        let empty = bytes.new()
                        control_frames.push(NethttpH2Frame(length: 0, frame_type: NETHTTP_H2_FRAME_SETTINGS, flags: NETHTTP_H2_FLAG_ACK, stream_id: 0, payload: empty))
                    }
                } else if ftype == NETHTTP_H2_FRAME_PING then {
                    if (frame.flags & NETHTTP_H2_FLAG_ACK) == 0 then {
                        control_frames.push(NethttpH2Frame(length: bytes.length(frame.payload), frame_type: NETHTTP_H2_FRAME_PING, flags: NETHTTP_H2_FLAG_ACK, stream_id: 0, payload: frame.payload))
                    }
                } else if ftype == NETHTTP_H2_FRAME_WINDOW_UPDATE then {
                    if bytes.length(frame.payload) >= 4 then {
                        let inc = ((_runtime_bytes_get(frame.payload, 0) << 24) | (_runtime_bytes_get(frame.payload, 1) << 16) | (_runtime_bytes_get(frame.payload, 2) << 8) | _runtime_bytes_get(frame.payload, 3)) & 2147483647
                        if inc == 0 then {
                            fail_error = Option.some(value: nethttp_kind_error(ErrorKind.invalid_data, "http2: zero window update"))
                        } else if sid == 0 then {
                            conn.connection_send_window += inc
                        } else {
                            let widx = nethttp_h2_client_find_stream(session.streams, sid)
                            if widx >= 0 then {
                                let mutable ss = session.streams[widx]
                                if ss.active and not ss.done then {
                                    ss.send_window += inc
                                    session.streams[widx] = ss
                                }
                            }
                        }
                    }
                } else if ftype == NETHTTP_H2_FRAME_GOAWAY then {
                    nethttp_h2_apply_client_goaway_locked(conn, session.streams, frame.payload)
                } else if ftype == NETHTTP_H2_FRAME_RST_STREAM then {
                    let ridx = nethttp_h2_client_find_stream(session.streams, sid)
                    if ridx >= 0 then {
                        nethttp_h2_mark_stream_failed_locked(conn, session.streams, ridx, nethttp_io_error("http2: stream reset by server"))
                    }
                } else if ftype == NETHTTP_H2_FRAME_HEADERS then {
                    if sid == 0 then {
                        fail_error = Option.some(value: nethttp_kind_error(ErrorKind.invalid_data, "http2: invalid HEADERS stream id"))
                    } else {
                        let mutable start = 0
                        let mutable end = bytes.length(frame.payload)
                        let mutable malformed = false
                        if (frame.flags & NETHTTP_H2_FLAG_PADDED) != 0 then {
                            if end < 1 then {
                                malformed = true
                            } else {
                                let pad = _runtime_bytes_get(frame.payload, 0)
                                start = 1
                                end = end - pad
                            }
                        }
                        if (frame.flags & NETHTTP_H2_FLAG_PRIORITY) != 0 then { start += 5 }
                        if end < start then { malformed = true }
                        if malformed then {
                            fail_error = Option.some(value: nethttp_kind_error(ErrorKind.invalid_data, "http2: malformed HEADERS"))
                        } else {
                            let block = bytes.slice(frame.payload, start, end)
                            let end_stream = (frame.flags & NETHTTP_H2_FLAG_END_STREAM) != 0
                            if (frame.flags & NETHTTP_H2_FLAG_END_HEADERS) == 0 then {
                                collecting = true
                                collecting_stream_id = sid
                                bytes.clear(header_block)
                                bytes.append_bytes(header_block, block)
                                header_end_stream = end_stream
                            } else {
                                let applied = nethttp_h2_apply_client_header_block_locked(conn, session.streams, sid, block, end_stream)
                                when applied is {
                                    Result.error(problem: e) => { fail_error = Option.some(value: e) }
                                    Result.ok(value: _) => { }
                                }
                            }
                        }
                    }
                } else if ftype == NETHTTP_H2_FRAME_CONTINUATION then {
                    if not collecting or sid != collecting_stream_id then {
                        fail_error = Option.some(value: nethttp_kind_error(ErrorKind.invalid_data, "http2: unexpected CONTINUATION"))
                    } else {
                        bytes.append_bytes(header_block, frame.payload)
                        if (frame.flags & NETHTTP_H2_FLAG_END_HEADERS) != 0 then {
                            collecting = false
                            let applied = nethttp_h2_apply_client_header_block_locked(conn, session.streams, collecting_stream_id, header_block, header_end_stream)
                            bytes.clear(header_block)
                            when applied is {
                                Result.error(problem: e) => { fail_error = Option.some(value: e) }
                                Result.ok(value: _) => { }
                            }
                        }
                    }
                } else if ftype == NETHTTP_H2_FRAME_DATA then {
                    if sid == 0 then {
                        fail_error = Option.some(value: nethttp_kind_error(ErrorKind.invalid_data, "http2: invalid DATA stream id"))
                    } else {
                        let raw_length = bytes.length(frame.payload)
                        let mutable start = 0
                        let mutable end = raw_length
                        let mutable malformed = false
                        if (frame.flags & NETHTTP_H2_FLAG_PADDED) != 0 then {
                            if end < 1 then {
                                malformed = true
                            } else {
                                let pad = _runtime_bytes_get(frame.payload, 0)
                                start = 1
                                end = end - pad
                            }
                        }
                        if end < start then { malformed = true }
                        if malformed then {
                            fail_error = Option.some(value: nethttp_kind_error(ErrorKind.invalid_data, "http2: malformed DATA padding"))
                        } else {
                            if raw_length > 0 then {
                                let wu = nethttp_h2_window_update_payload(raw_length)
                                control_frames.push(NethttpH2Frame(length: bytes.length(wu), frame_type: NETHTTP_H2_FRAME_WINDOW_UPDATE, flags: 0, stream_id: 0, payload: wu))
                                control_frames.push(NethttpH2Frame(length: bytes.length(wu), frame_type: NETHTTP_H2_FRAME_WINDOW_UPDATE, flags: 0, stream_id: sid, payload: wu))
                            }
                            let didx = nethttp_h2_client_find_stream(session.streams, sid)
                            if didx >= 0 then {
                                let mutable ss = session.streams[didx]
                                if not ss.done then {
                                    if end > start then {
                                        let chunk = bytes.slice(frame.payload, start, end)
                                        bytes.append_bytes(ss.resp.body, chunk)
                                    }
                                    if (frame.flags & NETHTTP_H2_FLAG_END_STREAM) != 0 then {
                                        session.streams[didx] = ss
                                        nethttp_h2_mark_stream_done_locked(conn, session.streams, didx)
                                    } else {
                                        session.streams[didx] = ss
                                    }
                                }
                            }
                        }
                    }
                }
            }
            session.conn = conn
            nethttp_h2_session_unlock(session)
            let mutable failed = false
            let mutable failed_error = nethttp_io_error("http2: frame processing failed")
            when fail_error is {
                Option.some(value: e) => { failed = true; failed_error = e }
                Option.none => { }
            }
            if failed then {
                nethttp_h2_fail_session(session, failed_error)
                running = false
            } else {
                if control_frames.length() > 0 then {
                    let written = nethttp_h2_reader_write_frames(session, control_frames)
                    when written is {
                        Result.error(problem: e) => {
                            nethttp_h2_fail_session(session, e)
                            running = false
                        }
                        Result.ok(value: _) => { }
                    }
                }
                if running then {
                    nethttp_h2_session_lock(session)
                    threadx.condvar_notify_all(session.state_cond)
                    nethttp_h2_session_unlock(session)
                }
            }
        }
    }
    let mutable active_readers_done = NETHTTP_H2_READER_ACTIVE
    if active_readers_done[0] > 0 then { active_readers_done[0] -= 1 }
}

function nethttp_h2_timeout_error() -> Error {
    return errors.new(kind: ErrorKind.would_block, message: "http2: request timed out")
}

function nethttp_h2_request_deadline_ns(req: NethttpRequest, transport: NethttpTransport) -> integer {
    let mutable timeout_ms = nethttp_context_timeout_ms(req.context)
    if transport.response_header_timeout.nanoseconds > 0 then {
        let mutable header_ms = transport.response_header_timeout.nanoseconds / 1000000
        if header_ms <= 0 then { header_ms = 1 }
        if timeout_ms == 0 or header_ms < timeout_ms then { timeout_ms = header_ms }
    }
    if timeout_ms <= 0 then { return 0 }
    return _runtime_time_monotonic_ns() + timeout_ms * 1000000
}

function nethttp_h2_mux_discard_stream(mutable session: NethttpH2Session, stream_id: integer) {
    nethttp_h2_session_lock(session)
    let mutable conn = session.conn
    let idx = nethttp_h2_client_find_stream(session.streams, stream_id)
    if idx >= 0 then {
        let mutable ss = session.streams[idx]
        if ss.active then {
            ss.active = false
            if conn.active_streams > 0 then { conn.active_streams -= 1 }
        }
        session.streams = nethttp_h2_client_remove_stream(session.streams, idx)
        session.conn = conn
    }
    nethttp_h2_session_unlock(session)
}

function nethttp_h2_mux_force_fail_stream(mutable session: NethttpH2Session, stream_id: integer, e: Error) {
    nethttp_h2_session_lock(session)
    let mutable conn = session.conn
    let idx = nethttp_h2_client_find_stream(session.streams, stream_id)
    if idx >= 0 then {
        nethttp_h2_mark_stream_failed_locked(conn, session.streams, idx, e)
        session.conn = conn
    }
    nethttp_h2_session_unlock(session)
}

function nethttp_h2_mux_begin_request(mutable session: NethttpH2Session, req: NethttpRequest, out_req: NethttpRequest, scheme: string, host: string, port: integer, is_tls: boolean) -> Result<integer, Error> {
    let mutable authority = out_req.host
    if authority.length() == 0 then {
        authority = host
        let mutable default_port = 80
        if is_tls then { default_port = 443 }
        if port != default_port then { authority = authority + ":" + string(port) }
    }
    let mutable target = nethttp_request_target(out_req, false)
    if target.length() == 0 then { target = "/" }
    let mutable req_headers: [HttpHeader] = []
    req_headers.push(HttpHeader(name: ":method", value: out_req.method))
    req_headers.push(HttpHeader(name: ":scheme", value: scheme))
    req_headers.push(HttpHeader(name: ":authority", value: authority))
    req_headers.push(HttpHeader(name: ":path", value: target))
    let mutable hi = 0
    while hi < out_req.header.items.length() {
        let item = out_req.header.items[hi]
        let lower_name = strings.to_ascii_lower(item.name)
        let mutable skip = false
        if strings.starts_with(lower_name, ":") then { skip = true }
        if lower_name == "host" or lower_name == "connection" or lower_name == "proxy-connection" or lower_name == "keep-alive" or lower_name == "transfer-encoding" or lower_name == "upgrade" or lower_name == "content-length" then { skip = true }
        if lower_name == "te" then {
            if strings.to_ascii_lower(strings.trim(item.value)) != "trailers" then { skip = true }
        }
        if not skip then {
            req_headers.push(HttpHeader(name: lower_name, value: item.value))
        }
        hi += 1
    }
    let body_length = bytes.length(out_req.body)
    if body_length > 0 then {
        req_headers.push(HttpHeader(name: "content-length", value: string(body_length)))
    }
    nethttp_h2_lock_mutex(session.write_mutex)
    nethttp_h2_session_lock(session)
    let mutable conn = session.conn
    if session.close_requested or session.shutdown_done or conn.closed or conn.goaway_received or conn.goaway_sent then {
        nethttp_h2_session_unlock(session)
        nethttp_h2_unlock_mutex(session.write_mutex)
        return Result.error(problem: nethttp_io_error("http2: connection is closed"))
    }
    if conn.active_streams >= conn.peer_max_concurrent_streams then {
        nethttp_h2_session_unlock(session)
        nethttp_h2_unlock_mutex(session.write_mutex)
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, "http2: max concurrent streams exceeded"))
    }
    let stream_id = conn.next_stream_id
    conn.next_stream_id = stream_id + 2
    conn.active_streams += 1
    let new_stream = nethttp_h2_client_stream_new(stream_id, conn.peer_initial_window)
    let mutable streams = session.streams
    streams.push(new_stream)
    session.streams = streams
    nethttp_h2_sync_conn_encoder(conn)
    let mutable enc = conn.hpack_encoder
    let header_block = nethttp_hpack_encoder_encode_headers(enc, req_headers)
    conn.hpack_encoder = enc
    let mutable max_frame = conn.peer_max_frame_size
    if max_frame <= 0 then { max_frame = NETHTTP_H2_DEFAULT_MAX_FRAME }
    session.conn = conn
    nethttp_h2_session_unlock(session)
    let block_len = bytes.length(header_block)
    let first_end_headers = block_len <= max_frame
    let mutable first_flags = 0
    if first_end_headers then { first_flags = first_flags | NETHTTP_H2_FLAG_END_HEADERS }
    if body_length == 0 then { first_flags = first_flags | NETHTTP_H2_FLAG_END_STREAM }
    let mutable first_payload = header_block
    let mutable block_pos = 0
    if not first_end_headers then {
        first_payload = bytes.slice(header_block, 0, max_frame)
        block_pos = max_frame
    }
    let mutable write_ok = true
    let mutable write_error = nethttp_io_error("http2: header write failed")
    when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_HEADERS, first_flags, stream_id, first_payload) is {
        Result.error(problem: e) => { write_ok = false; write_error = e }
        Result.ok(value: _) => { }
    }
    if not first_end_headers and write_ok then {
        while block_pos < block_len {
            let mutable chunk_end = block_pos + max_frame
            if chunk_end > block_len then { chunk_end = block_len }
            let payload = bytes.slice(header_block, block_pos, chunk_end)
            let mutable flags = 0
            if chunk_end >= block_len then { flags = NETHTTP_H2_FLAG_END_HEADERS }
            when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_CONTINUATION, flags, stream_id, payload) is {
                Result.error(problem: e) => { write_ok = false; write_error = e }
                Result.ok(value: _) => { }
            }
            if not write_ok then { block_pos = block_len } else { block_pos = chunk_end }
        }
    }
    nethttp_h2_unlock_mutex(session.write_mutex)
    if not write_ok then {
        nethttp_h2_fail_session(session, write_error)
        nethttp_h2_mux_discard_stream(session, stream_id)
        return Result.error(problem: write_error)
    }
    return Result.ok(value: stream_id)
}

function nethttp_h2_mux_send_body(mutable session: NethttpH2Session, stream_id: integer, body: Bytes, deadline_ns: integer) -> Result<unit, Error> {
    let total = bytes.length(body)
    if total <= 0 then { return Result.ok(value: ()) }
    let mutable pos = 0
    while pos < total {
        let mutable proceed = false
        let mutable timed_out = false
        let mutable error_opt: Option<Error> = Option.none
        let mutable chunk = 0
        let mutable chunk_flags = 0
        let mutable payload = bytes.new()
        nethttp_h2_session_lock(session)
        let mutable conn = session.conn
        let idx = nethttp_h2_client_find_stream(session.streams, stream_id)
        if idx < 0 then {
            error_opt = Option.some(value: nethttp_io_error("http2: stream no longer active"))
        } else {
            let mutable ss = session.streams[idx]
            if ss.done then {
                when ss.error is {
                    Option.some(value: e) => { error_opt = Option.some(value: e) }
                    Option.none => { error_opt = Option.some(value: nethttp_io_error("http2: stream closed before request body was sent")) }
                }
            } else if conn.closed or session.shutdown_done or session.close_requested then {
                error_opt = Option.some(value: nethttp_io_error("http2: connection is closed"))
            } else {
                let mutable available = conn.connection_send_window
                if ss.send_window < available then { available = ss.send_window }
                let mutable max_frame = conn.peer_max_frame_size
                if max_frame <= 0 then { max_frame = NETHTTP_H2_DEFAULT_MAX_FRAME }
                if max_frame < available then { available = max_frame }
                let remaining = total - pos
                if remaining < available then { available = remaining }
                if available > 0 then {
                    chunk = available
                    payload = bytes.slice(body, pos, pos + chunk)
                    chunk_flags = 0
                    if pos + chunk >= total then { chunk_flags = NETHTTP_H2_FLAG_END_STREAM }
                    conn.connection_send_window -= chunk
                    ss.send_window -= chunk
                    session.streams[idx] = ss
                    session.conn = conn
                    proceed = true
                } else {
                    let now_ns = _runtime_time_monotonic_ns()
                    if deadline_ns > 0 and now_ns >= deadline_ns then {
                        let te = nethttp_h2_timeout_error()
                        error_opt = Option.some(value: te)
                        timed_out = true
                        nethttp_h2_mark_stream_failed_locked(conn, session.streams, idx, te)
                        session.conn = conn
                    } else {
                        let woke = nethttp_h2_session_wait(session, deadline_ns)
                        if not woke then {
                            let after_ns = _runtime_time_monotonic_ns()
                            if deadline_ns > 0 and after_ns >= deadline_ns then {
                                let te = nethttp_h2_timeout_error()
                                error_opt = Option.some(value: te)
                                timed_out = true
                                nethttp_h2_mark_stream_failed_locked(conn, session.streams, idx, te)
                                session.conn = conn
                            }
                        }
                    }
                }
            }
        }
        nethttp_h2_session_unlock(session)
        let mutable have_error = false
        let mutable err_value = nethttp_io_error("http2: request body send failed")
        when error_opt is {
            Option.some(value: e) => { have_error = true; err_value = e }
            Option.none => { }
        }
        if have_error then {
            if timed_out then {
                nethttp_h2_lock_mutex(session.write_mutex)
                let conn2 = session.conn
                if not conn2.closed then {
                    let _ = nethttp_h2_send_rst_stream(conn2, stream_id, 8)
                }
                nethttp_h2_unlock_mutex(session.write_mutex)
            }
            return Result.error(problem: err_value)
        }
        if proceed then {
            nethttp_h2_lock_mutex(session.write_mutex)
            let write_conn = session.conn
            let mutable write_ok = true
            let mutable write_error = nethttp_io_error("http2: data write failed")
            when nethttp_h2_write_frame(write_conn, NETHTTP_H2_FRAME_DATA, chunk_flags, stream_id, payload) is {
                Result.error(problem: e) => { write_ok = false; write_error = e }
                Result.ok(value: _) => { }
            }
            nethttp_h2_unlock_mutex(session.write_mutex)
            if not write_ok then {
                nethttp_h2_fail_session(session, write_error)
                return Result.error(problem: write_error)
            }
            pos += chunk
        }
    }
    return Result.ok(value: ())
}

function nethttp_h2_client_take_stashed(mutable conn: NethttpH2Conn, stream_id: integer) -> [NethttpH2Frame] {
    let mutable taken: [NethttpH2Frame] = []
    let mutable rest: [NethttpH2Frame] = []
    let mutable i = 0
    while i < conn.stashed_frames.length() {
        let frame = conn.stashed_frames[i]
        if frame.stream_id == stream_id then { taken.push(frame) } else { rest.push(frame) }
        i += 1
    }
    conn.stashed_frames = rest
    return taken
}

function nethttp_h2_apply_stashed_frames_locked(mutable conn: NethttpH2Conn, mutable streams: [NethttpH2ClientStream], taken: [NethttpH2Frame]) -> Result<unit, Error> {
    let mutable collecting = false
    let mutable header_block = bytes.new()
    let mutable header_end_stream = false
    let mutable header_stream_id = 0
    let mutable i = 0
    while i < taken.length() {
        let frame = taken[i]
        if frame.frame_type == NETHTTP_H2_FRAME_HEADERS then {
            let mutable start = 0
            let mutable end = bytes.length(frame.payload)
            let mutable malformed = false
            if (frame.flags & NETHTTP_H2_FLAG_PADDED) != 0 then {
                if end < 1 then {
                    malformed = true
                } else {
                    let pad = _runtime_bytes_get(frame.payload, 0)
                    start = 1
                    end = end - pad
                }
            }
            if (frame.flags & NETHTTP_H2_FLAG_PRIORITY) != 0 then { start += 5 }
            if end < start then { malformed = true }
            if malformed then {
                return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http2: malformed stashed HEADERS"))
            }
            let end_stream = (frame.flags & NETHTTP_H2_FLAG_END_STREAM) != 0
            if (frame.flags & NETHTTP_H2_FLAG_END_HEADERS) == 0 then {
                collecting = true
                header_stream_id = frame.stream_id
                bytes.clear(header_block)
                bytes.append_bytes(header_block, bytes.slice(frame.payload, start, end))
                header_end_stream = end_stream
            } else {
                let applied = nethttp_h2_apply_client_header_block_locked(conn, streams, frame.stream_id, bytes.slice(frame.payload, start, end), end_stream)
                when applied is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: _) => { }
                }
            }
        } else if frame.frame_type == NETHTTP_H2_FRAME_CONTINUATION then {
            if collecting and frame.stream_id == header_stream_id then {
                bytes.append_bytes(header_block, frame.payload)
                if (frame.flags & NETHTTP_H2_FLAG_END_HEADERS) != 0 then {
                    collecting = false
                    let applied = nethttp_h2_apply_client_header_block_locked(conn, streams, header_stream_id, header_block, header_end_stream)
                    bytes.clear(header_block)
                    when applied is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: _) => { }
                    }
                }
            }
        } else if frame.frame_type == NETHTTP_H2_FRAME_DATA then {
            let raw_length = bytes.length(frame.payload)
            let mutable start = 0
            let mutable end = raw_length
            let mutable malformed = false
            if (frame.flags & NETHTTP_H2_FLAG_PADDED) != 0 then {
                if end < 1 then {
                    malformed = true
                } else {
                    let pad = _runtime_bytes_get(frame.payload, 0)
                    start = 1
                    end = end - pad
                }
            }
            if end < start then { malformed = true }
            if malformed then {
                return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http2: malformed stashed DATA"))
            }
            let didx = nethttp_h2_client_find_stream(streams, frame.stream_id)
            if didx >= 0 then {
                let mutable ss = streams[didx]
                if not ss.done then {
                    ss.saw_byte = true
                    if end > start then {
                        bytes.append_bytes(ss.resp.body, bytes.slice(frame.payload, start, end))
                    }
                    if (frame.flags & NETHTTP_H2_FLAG_END_STREAM) != 0 then {
                        streams[didx] = ss
                        nethttp_h2_mark_stream_done_locked(conn, streams, didx)
                    } else {
                        streams[didx] = ss
                    }
                }
            }
        } else if frame.frame_type == NETHTTP_H2_FRAME_RST_STREAM then {
            let ridx = nethttp_h2_client_find_stream(streams, frame.stream_id)
            if ridx >= 0 then {
                nethttp_h2_mark_stream_failed_locked(conn, streams, ridx, nethttp_io_error("http2: stream reset by server"))
            }
        }
        i += 1
    }
    return Result.ok(value: ())
}

function nethttp_h2_mux_replay_stashed(mutable session: NethttpH2Session, stream_id: integer) -> Result<unit, Error> {
    let mutable raw_total = 0
    let mutable taken: [NethttpH2Frame] = []
    let mutable conn = session.conn
    nethttp_h2_session_lock(session)
    taken = nethttp_h2_client_take_stashed(conn, stream_id)
    let mutable result: Result<unit, Error> = Result.ok(value: ())
    if taken.length() > 0 then {
        let mutable i = 0
        while i < taken.length() {
            if taken[i].frame_type == NETHTTP_H2_FRAME_DATA then {
                raw_total += bytes.length(taken[i].payload)
            }
            i += 1
        }
        result = nethttp_h2_apply_stashed_frames_locked(conn, session.streams, taken)
        session.conn = conn
    }
    nethttp_h2_session_unlock(session)
    let mutable failed = false
    let mutable failed_error = nethttp_io_error("http2: stashed frame processing failed")
    when result is {
        Result.error(problem: e) => { failed = true; failed_error = e }
        Result.ok(value: _) => { }
    }
    if failed then {
        nethttp_h2_fail_session(session, failed_error)
        return Result.error(problem: failed_error)
    }
    if raw_total > 0 then {
        nethttp_h2_lock_mutex(session.write_mutex)
        let write_conn = session.conn
        if not write_conn.closed then {
            let wu = nethttp_h2_window_update_payload(raw_total)
            let _ = nethttp_h2_write_frame(write_conn, NETHTTP_H2_FRAME_WINDOW_UPDATE, 0, 0, wu)
            let _ = nethttp_h2_write_frame(write_conn, NETHTTP_H2_FRAME_WINDOW_UPDATE, 0, stream_id, wu)
        }
        nethttp_h2_unlock_mutex(session.write_mutex)
    }
    return Result.ok(value: ())
}

function nethttp_h2_build_response_outcome(transport: NethttpTransport, req: NethttpRequest, tls_opt: Option<TlsConn>, resp_state: NethttpH2ResponseState, saw_byte: boolean) -> NethttpH2CallOutcome {
    let mutable tls_state: Option<TlsConnectionState> = Option.none
    when tls_opt is {
        Option.some(value: conn_value) => { tls_state = Option.some(value: conn_value.state) }
        Option.none => { }
    }
    let raw = HttpResponse(
        status_code: resp_state.status_code,
        reason: resp_state.reason,
        headers: resp_state.header,
        body: resp_state.body)
    let mutable resp = nethttp_response_from_http(raw, Option.some(value: req))
    resp.proto = "HTTP/2.0"
    resp.proto_major = 2
    resp.proto_minor = 0
    resp.close = false
    resp.transfer_encoding = []
    resp.trailer = resp_state.trailer
    resp.tls = tls_state
    let encoding = strings.to_ascii_lower(nethttp_header_get(resp.header, "Content-Encoding"))
    if not transport.disable_compression and (encoding == "gzip" or encoding == "x-gzip") and bytes.length(resp.body) > 0 then {
        when compression.gzip_decompress(resp.body) is {
            Result.ok(value: decoded) => {
                resp.body = decoded
                resp.content_length = -1
                resp.uncompressed = true
                resp.header = http.headers_remove(resp.header, "Content-Encoding")
                resp.header = http.headers_remove(resp.header, "Content-Length")
            }
            Result.error(problem: e) => {
                return NethttpH2CallOutcome(response: Option.none, problem: Option.some(value: e), saw_byte: saw_byte)
            }
        }
    }
    return NethttpH2CallOutcome(response: Option.some(value: resp), problem: Option.none, saw_byte: saw_byte)
}

function nethttp_h2_mux_take_outcome(mutable session: NethttpH2Session, transport: NethttpTransport, req: NethttpRequest, stream_id: integer, fallback: Error, trace: Option<HttptraceClientTrace>) -> NethttpH2CallOutcome {
    let mutable found = false
    let mutable failed = false
    let mutable err = fallback
    let mutable saw = false
    let mutable resp_state = nethttp_h2_blank_response_state()
    let mutable tls_opt: Option<TlsConn> = Option.none
    nethttp_h2_session_lock(session)
    let mutable conn = session.conn
    let idx = nethttp_h2_client_find_stream(session.streams, stream_id)
    if idx >= 0 then {
        found = true
        let mutable ss = session.streams[idx]
        saw = ss.saw_byte
        resp_state = ss.resp
        when ss.error is {
            Option.some(value: e) => { failed = true; err = e }
            Option.none => { }
        }
        if ss.active then {
            ss.active = false
            if conn.active_streams > 0 then { conn.active_streams -= 1 }
        }
        session.streams = nethttp_h2_client_remove_stream(session.streams, idx)
    }
    tls_opt = conn.tls_conn
    session.conn = conn
    nethttp_h2_session_unlock(session)
    if saw then {
        when trace is {
            Option.some(value: trace_value) => { httptrace.got_first_response_byte(trace_value) }
            Option.none => { }
        }
    }
    if not found then {
        return NethttpH2CallOutcome(response: Option.none, problem: Option.some(value: fallback), saw_byte: false)
    }
    if failed then {
        return NethttpH2CallOutcome(response: Option.none, problem: Option.some(value: err), saw_byte: saw)
    }
    if not resp_state.got_headers then {
        return NethttpH2CallOutcome(response: Option.none, problem: Option.some(value: nethttp_kind_error(ErrorKind.invalid_data, "http2: response missing headers")), saw_byte: saw)
    }
    return nethttp_h2_build_response_outcome(transport, req, tls_opt, resp_state, saw)
}

function nethttp_h2_mux_wait_response(mutable session: NethttpH2Session, transport: NethttpTransport, req: NethttpRequest, stream_id: integer, deadline_ns: integer, trace: Option<HttptraceClientTrace>) -> NethttpH2CallOutcome {
    nethttp_h2_session_lock(session)
    while true {
        let idx = nethttp_h2_client_find_stream(session.streams, stream_id)
        if idx < 0 then {
            nethttp_h2_session_unlock(session)
            return nethttp_h2_mux_take_outcome(session, transport, req, stream_id, nethttp_io_error("http2: stream no longer active"), trace)
        }
        let ss = session.streams[idx]
        if ss.done then {
            nethttp_h2_session_unlock(session)
            return nethttp_h2_mux_take_outcome(session, transport, req, stream_id, nethttp_io_error("http2: request failed"), trace)
        }
        let now_ns = _runtime_time_monotonic_ns()
        if deadline_ns > 0 and now_ns >= deadline_ns then {
            let mutable conn = session.conn
            let te = nethttp_h2_timeout_error()
            nethttp_h2_mark_stream_failed_locked(conn, session.streams, idx, te)
            session.conn = conn
            nethttp_h2_session_unlock(session)
            nethttp_h2_lock_mutex(session.write_mutex)
            let conn2 = session.conn
            if not conn2.closed then {
                let _ = nethttp_h2_send_rst_stream(conn2, stream_id, 8)
            }
            nethttp_h2_unlock_mutex(session.write_mutex)
            return nethttp_h2_mux_take_outcome(session, transport, req, stream_id, te, trace)
        }
        let _ = nethttp_h2_session_wait(session, deadline_ns)
    }
    return NethttpH2CallOutcome(response: Option.none, problem: Option.some(value: nethttp_io_error("http2: response wait failed")), saw_byte: false)
}

function nethttp_h2_mux_exchange(mutable session: NethttpH2Session, transport: NethttpTransport, req: NethttpRequest, out_req: NethttpRequest, scheme: string, host: string, port: integer, is_tls: boolean, trace: Option<HttptraceClientTrace>, max_header_bytes: integer, request_keep_alive: boolean) -> NethttpH2CallOutcome {
    let deadline_ns = nethttp_h2_request_deadline_ns(req, transport)
    let begun = nethttp_h2_mux_begin_request(session, req, out_req, scheme, host, port, is_tls)
    let mutable stream_id = 0
    when begun is {
        Result.error(problem: e) => {
            return NethttpH2CallOutcome(response: Option.none, problem: Option.some(value: e), saw_byte: false)
        }
        Result.ok(value: started_id) => { stream_id = started_id }
    }
    let mutable body_error: Option<Error> = Option.none
    if bytes.length(out_req.body) > 0 then {
        let sent = nethttp_h2_mux_send_body(session, stream_id, out_req.body, deadline_ns)
        when sent is {
            Result.error(problem: e) => { body_error = Option.some(value: e) }
            Result.ok(value: _) => { }
        }
    }
    let mutable have_body_error = false
    let mutable body_err_value = nethttp_io_error("http2: request body failed")
    when body_error is {
        Option.some(value: e) => { have_body_error = true; body_err_value = e }
        Option.none => { }
    }
    if have_body_error then {
        nethttp_h2_mux_force_fail_stream(session, stream_id, body_err_value)
        return nethttp_h2_mux_take_outcome(session, transport, req, stream_id, body_err_value, trace)
    }
    let replayed = nethttp_h2_mux_replay_stashed(session, stream_id)
    let mutable replay_error: Option<Error> = Option.none
    when replayed is {
        Result.error(problem: e) => { replay_error = Option.some(value: e) }
        Result.ok(value: _) => { }
    }
    when replay_error is {
        Option.some(value: e) => {
            return nethttp_h2_mux_take_outcome(session, transport, req, stream_id, e, trace)
        }
        Option.none => { }
    }
    when trace is {
        Option.some(value: trace_value) => {
            nethttp_trace_header_fields(trace_value, out_req.header)
            httptrace.wrote_headers(trace_value)
            httptrace.wrote_request(trace_value, Option.none)
        }
        Option.none => { }
    }
    return nethttp_h2_mux_wait_response(session, transport, req, stream_id, deadline_ns, trace)
}

function nethttp_h2_run_session(transport: NethttpTransport, req: NethttpRequest, out_req: NethttpRequest, scheme: string, host: string, port: integer, is_tls: boolean, protocol: string, mutable session: NethttpH2Session, trace: Option<HttptraceClientTrace>, max_header_bytes: integer, request_keep_alive: boolean) -> NethttpH2CallOutcome {
    let mutable conn = session.conn
    let outcome = nethttp_h2_client_exchange_on_conn(transport, req, out_req, scheme, host, port, is_tls, protocol, conn, trace, max_header_bytes)
    session.conn = conn
    when outcome.response is {
        Option.some(value: resp) => {
            let reusable = request_keep_alive and not transport.disable_keep_alives and not conn.closed and not conn.goaway_received and not conn.goaway_sent and conn.active_streams == 0
            if reusable then {
                let stored = nethttp_h2_pool_put(session, transport.max_idle_conns, transport.max_idle_conns_per_host, transport.idle_conn_timeout.nanoseconds)
                if stored then {
                    when trace is {
                        Option.some(value: trace_value) => { httptrace.put_idle_conn(trace_value, Option.none) }
                        Option.none => { }
                    }
                } else {
                    nethttp_h2_pool_close_session(session)
                }
            } else {
                nethttp_h2_pool_close_session(session)
            }
            return outcome
        }
        Option.none => { }
    }
    nethttp_h2_pool_close_session(session)
    return outcome
}

function nethttp_h2_try_pooled_session(transport: NethttpTransport, req: NethttpRequest, out_req: NethttpRequest, scheme: string, host: string, port: integer, is_tls: boolean, protocol: string, trace: Option<HttptraceClientTrace>, max_header_bytes: integer, request_keep_alive: boolean) -> Option<NethttpH2CallOutcome> {
    if not request_keep_alive or transport.disable_keep_alives then { return Option.none }
    let key = nethttp_h2_session_key(scheme, host, port, is_tls, protocol)
    let taken = nethttp_h2_pool_take(key, transport.idle_conn_timeout.nanoseconds)
    when taken is {
        Option.none => { return Option.none }
        Option.some(value: session_value) => {
            let now_ns = _runtime_time_monotonic_ns()
            let mutable idle_ms = (now_ns - session_value.idle_since_ns) / 1000000
            if idle_ms < 0 then { idle_ms = 0 }
            let stream_handle = session_value.conn.stream.handle
            when trace is {
                Option.some(value: trace_value) => {
                    httptrace.got_conn(trace_value, HttptraceGotConnInfo(
                        conn: stream_handle,
                        idle_time: Duration(nanoseconds: idle_ms * 1000000),
                        reused: true,
                        was_idle: true))
                }
                Option.none => { }
            }
            let mutable session = session_value
            let outcome = nethttp_h2_run_session(transport, req, out_req, scheme, host, port, is_tls, protocol, session, trace, max_header_bytes, request_keep_alive)
            return Option.some(value: outcome)
        }
    }
    return Option.none
}

function nethttp_h2_transport_round_trip(transport: NethttpTransport, req: NethttpRequest, out_req: NethttpRequest, scheme: string, host: string, port: integer, is_tls: boolean, protocol: string, request_bytes: Bytes, trace: Option<HttptraceClientTrace>, max_header_bytes: integer, request_keep_alive: boolean, alpn_protos: [string]) -> Result<NethttpResponse, Error> {
    let key = nethttp_h2_session_key(scheme, host, port, is_tls, protocol)
    let keep_alive_ok = request_keep_alive and not transport.disable_keep_alives
    while true {
        nethttp_h2_pool_setup_lock()
        let taken = nethttp_h2_pool_take(key, transport.idle_conn_timeout.nanoseconds)
        let mutable session_opt: Option<NethttpH2Session> = Option.none
        let mutable was_fresh = false
        let mutable was_idle = false
        let mutable create_error: Option<Error> = Option.none
        when taken is {
            Option.some(value: session_value) => {
                session_opt = Option.some(value: session_value)
                was_idle = session_value.leases == 1
            }
            Option.none => {
                let mutable no_proxy: Option<NeturlUrl> = Option.none
                let acquired = nethttp_transport_acquire_conn(transport, req, scheme, host, port, is_tls, false, no_proxy, trace, false, alpn_protos)
                let mutable opened = NethttpOpenedConn(stream: TcpStream(handle: 0), tls_conn: Option.none, tls_state: Option.none, reused: false, was_idle: false, idle_time_ms: 0, leftover: bytes.new())
                let mutable acquired_ok = false
                when acquired is {
                    Result.error(problem: e) => { create_error = Option.some(value: e) }
                    Result.ok(value: o) => { opened = o; acquired_ok = true }
                }
                if acquired_ok then {
                    let mutable need_h1 = false
                    if is_tls then {
                        let mutable negotiated = ""
                        when opened.tls_state is {
                            Option.some(value: tls_st) => { negotiated = tls_st.negotiated_protocol }
                            Option.none => { }
                        }
                        if negotiated != "h2" then { need_h1 = true }
                    }
                    if need_h1 then {
                        nethttp_h2_pool_setup_unlock()
                        let outcome = nethttp_transport_http1_exchange(transport, req, out_req, request_bytes, scheme, host, port, is_tls, false, opened, request_keep_alive, trace, max_header_bytes)
                        when outcome.response is {
                            Option.some(value: resp) => { return Result.ok(value: resp) }
                            Option.none => { }
                        }
                        let mutable problem_error = nethttp_io_error("http: request failed")
                        when outcome.problem is {
                            Option.some(value: e) => { problem_error = e }
                            Option.none => { }
                        }
                        return Result.error(problem: problem_error)
                    }
                    let created = nethttp_h2_new_client_session(transport, req.context, opened, scheme, host, port, is_tls, protocol)
                    when created is {
                        Result.error(problem: e) => { create_error = Option.some(value: e) }
                        Result.ok(value: session_value) => {
                            let mutable new_session = session_value
                            let _ = nethttp_h2_pool_add(new_session)
                            session_opt = Option.some(value: new_session)
                            was_fresh = true
                        }
                    }
                }
            }
        }
        nethttp_h2_pool_setup_unlock()
        let mutable have_create_error = false
        let mutable create_error_value = nethttp_io_error("http2: failed to open session")
        when create_error is {
            Option.some(value: e) => { have_create_error = true; create_error_value = e }
            Option.none => { }
        }
        if have_create_error then {
            return Result.error(problem: create_error_value)
        }
        when session_opt is {
            Option.none => { return Result.error(problem: nethttp_io_error("http2: failed to open session")) }
            Option.some(value: session_value) => {
                let mutable session = session_value
                if not was_fresh then {
                    let now_ns = _runtime_time_monotonic_ns()
                    let mutable idle_ms = (now_ns - session.idle_since_ns) / 1000000
                    if idle_ms < 0 then { idle_ms = 0 }
                    let stream_handle = session.conn.stream.handle
                    when trace is {
                        Option.some(value: trace_value) => {
                            httptrace.got_conn(trace_value, HttptraceGotConnInfo(
                                conn: stream_handle,
                                idle_time: Duration(nanoseconds: idle_ms * 1000000),
                                reused: true,
                                was_idle: was_idle))
                        }
                        Option.none => { }
                    }
                }
                let outcome = nethttp_h2_mux_exchange(session, transport, req, out_req, scheme, host, port, is_tls, trace, max_header_bytes, request_keep_alive)
                if not keep_alive_ok then { session.close_requested = true }
                let stored = nethttp_h2_pool_put(session, transport.max_idle_conns, transport.max_idle_conns_per_host, transport.idle_conn_timeout.nanoseconds)
                let mutable got_response = false
                let mutable response_value = nethttp_blank_response()
                when outcome.response is {
                    Option.some(value: resp) => {
                        got_response = true
                        response_value = resp
                        if stored then {
                            when trace is {
                                Option.some(value: trace_value) => { httptrace.put_idle_conn(trace_value, Option.none) }
                                Option.none => { }
                            }
                        }
                    }
                    Option.none => { }
                }
                if got_response then {
                    return Result.ok(value: response_value)
                }
                let mutable final_error = nethttp_io_error("http2: request failed")
                when outcome.problem is {
                    Option.some(value: e) => { final_error = e }
                    Option.none => { }
                }
                if not was_fresh and not outcome.saw_byte and nethttp_request_is_replayable(req) then {
                    continue
                }
                return Result.error(problem: final_error)
            }
        }
    }
    return Result.error(problem: nethttp_io_error("http2: request failed"))
}

function nethttp_no_proxy_matches(no_proxy: string, host: string) -> boolean {
    if no_proxy.length() == 0 then { return false }
    let lower_host = strings.to_ascii_lower(host)
    let entries = strings.split(no_proxy, ",")
    let mutable i = 0
    while i < entries.length() {
        let entry = strings.trim(strings.to_ascii_lower(entries[i]))
        if entry.length() > 0 then {
            if entry == "*" then { return true }
            if entry == lower_host then { return true }
            let mutable suffix = entry
            if strings.starts_with(suffix, ".") then {
                suffix = suffix[from 1 until suffix.length()]
            }
            if strings.ends_with(lower_host, "." + suffix) or lower_host == suffix then {
                return true
            }
            let colon = strings.find(entry, ":")
            when colon is {
                Option.some(value: pos) => {
                    let entry_host = entry[from 0 until pos]
                    if entry_host == lower_host then { return true }
                }
                Option.none => { }
            }
        }
        i += 1
    }
    return false
}

function nethttp_proxy_from_environment(req: NethttpRequest) -> Result<Option<NeturlUrl>, Error> {
    let scheme = strings.to_ascii_lower(req.url.scheme)
    let mutable raw = ""
    if scheme == "https" then {
        let primary = os.environment("HTTPS_PROXY")
        when primary is {
            Option.some(value: text) => { raw = text }
            Option.none => { }
        }
        if raw.length() == 0 then {
            let fallback = os.environment("https_proxy")
            when fallback is {
                Option.some(value: text) => { raw = text }
                Option.none => { }
            }
        }
    } else {
        let primary = os.environment("HTTP_PROXY")
        when primary is {
            Option.some(value: text) => { raw = text }
            Option.none => { }
        }
        if raw.length() == 0 then {
            let fallback = os.environment("http_proxy")
            when fallback is {
                Option.some(value: text) => { raw = text }
                Option.none => { }
            }
        }
    }
    if raw.length() == 0 then { return Result.ok(value: Option.none) }
    let no_proxy = os.environment_or("NO_PROXY", "")
    let no_proxy_lower = os.environment_or("no_proxy", no_proxy)
    let mutable no_proxy_value = no_proxy
    if no_proxy_lower.length() > 0 then { no_proxy_value = no_proxy_lower }
    if nethttp_no_proxy_matches(no_proxy_value, req.url.host) then {
        return Result.ok(value: Option.none)
    }
    let mutable text = raw
    if not strings.contains(text, "://") then {
        text = "http://" + text
    }
    let parsed = neturl.parse(text)
    when parsed is {
        Result.ok(value: proxy) => {
            if proxy.host.length() == 0 then {
                return Result.error(problem: nethttp_invalid("http: invalid proxy URL"))
            }
            return Result.ok(value: Option.some(value: proxy))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_proxy_url(fixed_url: NeturlUrl) -> function(NethttpRequest) -> Result<Option<NeturlUrl>, Error> {
    return function (req: NethttpRequest) -> Result<Option<NeturlUrl>, Error> {
        return Result.ok(value: Option.some(value: fixed_url))
    }
}

// ---- client ----

function nethttp_client_transport_round_trip(client: NethttpClient, req: NethttpRequest) -> Result<NethttpResponse, Error> {
    when client.transport is {
        Option.some(value: rt) => {
            let callback = rt.round_trip
            return callback(req)
        }
        Option.none => {
            let transport = nethttp_default_transport_record()
            return nethttp_transport_round_trip(transport, req)
        }
    }
}

function nethttp_cookie_header_from_jar(jar: NethttpCookieJar, url: NeturlUrl) -> string {
    let cookies = nethttp_cookie_jar_cookies(jar, url)
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < cookies.length() {
        if i > 0 then { out.append("; ") }
        out.append(cookies[i].name)
        out.append("=")
        out.append(nethttp_cookie_quote_value(cookies[i].value))
        i += 1
    }
    return out.to_string()
}

function nethttp_redirect_method(method: string, status: integer) -> string {
    let upper = strings.to_ascii_upper(method)
    if status == 301 or status == 302 or status == 303 then {
        if upper == "GET" or upper == "HEAD" then { return upper }
        return "GET"
    }
    return method
}

function nethttp_client_do(client: NethttpClient, req: NethttpRequest) -> Result<NethttpResponse, Error> {
    let mutable current = nethttp_request_copy(req)
    let mutable via: [NethttpRequest] = []
    let mutable redirects = 0
    while true {
        // Attach cookies from the jar.
        when client.jar is {
            Option.some(value: jar) => {
                let cookie_value = nethttp_cookie_header_from_jar(jar, current.url)
                if cookie_value.length() > 0 then {
                    let existing = nethttp_header_get(current.header, "Cookie")
                    let mutable combined = cookie_value
                    if existing.length() > 0 then { combined = existing + "; " + cookie_value }
                    let updated = http.headers_set(current.header, "Cookie", combined)
                    when updated is {
                        Result.ok(value: h) => { current.header = h }
                        Result.error(problem: e) => { }
                    }
                }
            }
            Option.none => { }
        }
        // Apply client timeout to the context.
        if client.timeout.nanoseconds > 0 then {
            let existing_deadline = context.deadline(current.context)
            when existing_deadline is {
                Option.none => {
                    current.context = context.with_timeout(current.context, client.timeout)
                }
                Option.some(value: existing_instant) => {
                    let deadline = time.instant_add(time.monotonic(), client.timeout)
                    if time.instant_compare(deadline, existing_instant) < 0 then {
                        current.context = context.with_timeout(current.context, client.timeout)
                    }
                }
            }
        }
        let outcome = nethttp_client_transport_round_trip(client, current)
        let mutable resp = nethttp_blank_response()
        when outcome is {
            Result.ok(value: received) => { resp = received }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        // Update cookie jar from Set-Cookie headers.
        when client.jar is {
            Option.some(value: jar) => {
                let cookies = nethttp_response_cookies(resp)
                if cookies.length() > 0 then {
                    let mutable mut_jar = jar
                    nethttp_cookie_jar_set_cookies(mut_jar, current.url, cookies)
                }
            }
            Option.none => { }
        }
        let status = resp.status_code
        let is_redirect = status == 301 or status == 302 or status == 303 or status == 307 or status == 308
        let location = nethttp_header_get(resp.header, "Location")
        if not is_redirect or location.length() == 0 then {
            return Result.ok(value: resp)
        }
        let next_url_result = neturl.parse_url(current.url, location)
        let mutable next_url = neturl.zero()
        when next_url_result is {
            Result.ok(value: u) => { next_url = u }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
        let next_method = nethttp_redirect_method(current.method, status)
        let mutable next_req = nethttp_request_copy(current)
        let previous_host = strings.to_ascii_lower(current.url.host)
        let next_host = strings.to_ascii_lower(next_url.host)
        next_req.method = next_method
        next_req.url = next_url
        next_req.host = next_url.host
        if next_url.port > 0 then {
            let mutable default_port = 80
            if strings.to_ascii_lower(next_url.scheme) == "https" then { default_port = 443 }
            if next_url.port != default_port then {
                next_req.host = nethttp_format_host_port(next_url.host, next_url.port)
            }
        }
        next_req.request_uri = neturl.request_uri(next_url)
        next_req.response = Option.some(value: resp)
        if next_method != current.method then {
            next_req.body = bytes.new()
            next_req.content_length = 0
            next_req.header = http.headers_remove(next_req.header, "Content-Length")
            next_req.header = http.headers_remove(next_req.header, "Content-Type")
        }
        if previous_host != next_host then {
            next_req.header = http.headers_remove(next_req.header, "Authorization")
            next_req.header = http.headers_remove(next_req.header, "Cookie")
        } else {
            next_req.header = http.headers_remove(next_req.header, "Cookie")
        }
        // Ask CheckRedirect before following.
        when client.check_redirect is {
            Option.some(value: check_fn) => {
                let checked = check_fn(next_req, via)
                when checked is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => {
                        if e.message == "net/http: use last response" then {
                            return Result.ok(value: resp)
                        }
                        return Result.error(problem: e)
                    }
                }
            }
            Option.none => {
                if redirects >= 10 then {
                    return Result.error(problem: nethttp_kind_error(ErrorKind.other, "stopped after 10 redirects"))
                }
            }
        }
        via.push(current)
        current = next_req
        redirects += 1
    }
    return Result.error(problem: nethttp_io_error("http: redirect loop"))
}

function nethttp_client_get(client: NethttpClient, url_text: string) -> Result<NethttpResponse, Error> {
    let built = nethttp_new_request("GET", url_text, bytes.new())
    when built is {
        Result.ok(value: req) => { return nethttp_client_do(client, req) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_client_head(client: NethttpClient, url_text: string) -> Result<NethttpResponse, Error> {
    let built = nethttp_new_request("HEAD", url_text, bytes.new())
    when built is {
        Result.ok(value: req) => { return nethttp_client_do(client, req) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_client_post(client: NethttpClient, url_text: string, content_type: string, body: Bytes) -> Result<NethttpResponse, Error> {
    let built = nethttp_new_request("POST", url_text, body)
    when built is {
        Result.ok(value: req) => {
            let mutable out_req = nethttp_request_copy(req)
            if content_type.length() > 0 then {
                let updated = http.headers_set(out_req.header, "Content-Type", content_type)
                when updated is {
                    Result.ok(value: h) => { out_req.header = h }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            return nethttp_client_do(client, out_req)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_client_post_form(client: NethttpClient, url_text: string, data: QueryValues) -> Result<NethttpResponse, Error> {
    let body_text = http.query_encode(data)
    return nethttp_client_post(client, url_text, "application/x-www-form-urlencoded", bytes.from_string(body_text))
}

function nethttp_client_close_idle_connections(client: NethttpClient) {
    nethttp_idle_pool_clear(NETHTTP_IDLE_POOL)
    nethttp_h2_pool_clear()
}

function nethttp_get(url_text: string) -> Result<NethttpResponse, Error> {
    let client = nethttp_default_client()
    return nethttp_client_get(client, url_text)
}

function nethttp_head(url_text: string) -> Result<NethttpResponse, Error> {
    let client = nethttp_default_client()
    return nethttp_client_head(client, url_text)
}

function nethttp_post(url_text: string, content_type: string, body: Bytes) -> Result<NethttpResponse, Error> {
    let client = nethttp_default_client()
    return nethttp_client_post(client, url_text, content_type, body)
}

function nethttp_post_form(url_text: string, data: QueryValues) -> Result<NethttpResponse, Error> {
    let client = nethttp_default_client()
    return nethttp_client_post_form(client, url_text, data)
}

// ---- ClientConn ----

function nethttp_transport_new_client_conn(transport: NethttpTransport, ctx: Context, scheme: string, address: string) -> Result<NethttpClientConn, Error> {
    let conn = NethttpClientConn(
        transport: nethttp_transport_clone(transport),
        scheme: scheme,
        address: address,
        available: true,
        closed: false,
        closed_error: "",
        in_flight: 0,
        reserved: false,
        state_hook: Option.none,
        conn_handle: 0)
    return Result.ok(value: conn)
}

function nethttp_client_conn_available(cc: NethttpClientConn) -> boolean {
    return cc.available and not cc.closed and not cc.reserved
}

function nethttp_client_conn_close(mutable cc: NethttpClientConn) {
    cc.closed = true
    cc.available = false
    cc.closed_error = "use of closed network connection"
}

function nethttp_client_conn_err(cc: NethttpClientConn) -> Option<Error> {
    if cc.closed then {
        return Option.some(value: nethttp_kind_error(ErrorKind.invalid_state, cc.closed_error))
    }
    return Option.none
}

function nethttp_client_conn_in_flight(cc: NethttpClientConn) -> integer {
    return cc.in_flight
}

function nethttp_client_conn_release(mutable cc: NethttpClientConn) {
    if cc.in_flight > 0 then { cc.in_flight -= 1 }
    if not cc.closed then { cc.available = true }
}

function nethttp_client_conn_reserve(mutable cc: NethttpClientConn) -> Result<unit, Error> {
    if cc.closed then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, cc.closed_error))
    }
    if cc.reserved then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, "http: connection already reserved"))
    }
    cc.reserved = true
    cc.available = false
    return Result.ok(value: ())
}

function nethttp_client_conn_round_trip(mutable cc: NethttpClientConn, req: NethttpRequest) -> Result<NethttpResponse, Error> {
    if cc.closed then {
        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_state, cc.closed_error))
    }
    cc.in_flight += 1
    when cc.state_hook is {
        Option.some(value: hook) => { hook(NETHTTP_STATE_ACTIVE) }
        Option.none => { }
    }
    let outcome = nethttp_transport_round_trip(cc.transport, req)
    cc.in_flight -= 1
    when cc.state_hook is {
        Option.some(value: hook) => { hook(NETHTTP_STATE_IDLE) }
        Option.none => { }
    }
    return outcome
}

function nethttp_client_conn_set_state_hook(mutable cc: NethttpClientConn, hook: function(NethttpConnState) -> unit) {
    cc.state_hook = Option.some(value: hook)
}

record NethttpH2ServerStream {
    active: boolean,
    refused: boolean,
    stream_id: integer,
    send_window: integer,
    initial_window_used: integer,
    headers_done: boolean,
    collecting_headers: boolean,
    end_stream: boolean,
    handling: boolean,
    cancelled: boolean,
    header_block: Bytes,
    method: string,
    scheme: string,
    authority: string,
    path: string,
    header: HttpHeaders,
    body: Bytes,
    trailer: HttpHeaders,
}

record NethttpH2ServerShared {
    conn: NethttpH2Conn,
    streams: [NethttpH2ServerStream],
    state_mutex: SyncMutex,
    state_cond: Condvar,
    write_mutex: SyncMutex,
    closed: boolean,
    workers: [ThreadHandle],
}

function nethttp_server_h2_enabled(server: NethttpServer) -> boolean {
    when server.protocols is {
        Option.some(value: protocols) => {
            if protocols.http2 then { return true }
        }
        Option.none => { }
    }
    when server.http2 is {
        Option.some(value: _) => { return true }
        Option.none => { }
    }
    return false
}

function nethttp_server_allow_h2c(server: NethttpServer) -> boolean {
    when server.protocols is {
        Option.some(value: protocols) => { return protocols.unencrypted_http2 }
        Option.none => { }
    }
    return false
}

function nethttp_h2_server_stream_reset(mutable ss: NethttpH2ServerStream) {
    ss.active = false
    ss.refused = false
    ss.stream_id = 0
    ss.send_window = 0
    ss.initial_window_used = 0
    ss.headers_done = false
    ss.collecting_headers = false
    ss.end_stream = false
    ss.handling = false
    ss.cancelled = false
    bytes.clear(ss.header_block)
    ss.method = ""
    ss.scheme = ""
    ss.authority = ""
    ss.path = ""
    ss.header = http.headers()
    bytes.clear(ss.body)
    ss.trailer = http.headers()
}

function nethttp_h2_server_stream_new(stream_id: integer, initial_window: integer) -> NethttpH2ServerStream {
    let mutable ss = NethttpH2ServerStream(
        active: false,
        refused: false,
        stream_id: 0,
        send_window: 0,
        initial_window_used: 0,
        headers_done: false,
        collecting_headers: false,
        end_stream: false,
        handling: false,
        cancelled: false,
        header_block: bytes.new(),
        method: "",
        scheme: "",
        authority: "",
        path: "",
        header: http.headers(),
        body: bytes.new(),
        trailer: http.headers())
    ss.active = true
    ss.stream_id = stream_id
    ss.send_window = initial_window
    ss.initial_window_used = initial_window
    return ss
}

function nethttp_h2_server_find_stream(streams: [NethttpH2ServerStream], stream_id: integer) -> integer {
    let mutable i = 0
    while i < streams.length() {
        if streams[i].stream_id == stream_id then { return i }
        i += 1
    }
    return -1
}

function nethttp_h2_server_next_ready(streams: [NethttpH2ServerStream]) -> integer {
    let mutable i = 0
    while i < streams.length() {
        let ss = streams[i]
        if ss.active and not ss.refused and not ss.handling and not ss.cancelled and ss.headers_done and ss.end_stream then { return i }
        i += 1
    }
    return -1
}

function nethttp_h2_server_sync_stream_windows(mutable streams: [NethttpH2ServerStream], new_window: integer) {
    let mutable i = 0
    while i < streams.length() {
        let mutable ss = streams[i]
        if ss.active and not ss.refused and ss.initial_window_used != new_window then {
            ss.send_window += new_window - ss.initial_window_used
            ss.initial_window_used = new_window
            streams[i] = ss
        }
        i += 1
    }
}

function nethttp_h2_server_remove_stream(streams: [NethttpH2ServerStream], index: integer) -> [NethttpH2ServerStream] {
    let mutable out: [NethttpH2ServerStream] = []
    let mutable i = 0
    while i < streams.length() {
        if i != index then { out.push(streams[i]) }
        i += 1
    }
    return out
}

function nethttp_h2_server_finish_headers(mutable conn: NethttpH2Conn, mutable ss: NethttpH2ServerStream, mutable ctx: NethttpHpackContext) -> Result<unit, Error> {
    ss.collecting_headers = false
    let finalized = nethttp_h2_server_finalize_headers(ctx, ss)
    when finalized is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if ss.refused then {
        ss.active = false
    }
    return Result.ok(value: ())
}

function nethttp_h2_server_finalize_headers(mutable ctx: NethttpHpackContext, mutable ss: NethttpH2ServerStream) -> Result<unit, Error> {
    let decoded = nethttp_hpack_decode_headers(ctx, ss.header_block)
    let mutable list: [HttpHeader] = []
    when decoded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: items) => { list = items }
    }
    let is_trailer = ss.headers_done
    let mutable i = 0
    while i < list.length() {
        let item = list[i]
        let name = item.name
        if strings.starts_with(name, ":") then {
            if not is_trailer then {
                if name == ":method" then { ss.method = item.value }
                else if name == ":scheme" then { ss.scheme = item.value }
                else if name == ":authority" then { ss.authority = item.value }
                else if name == ":path" then { ss.path = item.value }
            }
        } else if strings.to_ascii_lower(name) == "host" then {
            if ss.authority.length() == 0 then { ss.authority = item.value }
        } else if is_trailer then {
            let added = http.headers_add(ss.trailer, name, item.value)
            when added is {
                Result.ok(value: h) => { ss.trailer = h }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else {
            let added = http.headers_add(ss.header, name, item.value)
            when added is {
                Result.ok(value: h) => { ss.header = h }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        i += 1
    }
    if not is_trailer then {
        if ss.method.length() == 0 then {
            return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http2: missing :method"))
        }
        if ss.path.length() == 0 then { ss.path = "/" }
        ss.headers_done = true
    }
    return Result.ok(value: ())
}

function nethttp_h2_send_header_block(mutable conn: NethttpH2Conn, mutable enc: NethttpHpackEncoder, stream_id: integer, headers: [HttpHeader], end_stream: boolean) -> Result<unit, Error> {
    let mutable allowed = conn.peer_header_table_size
    if allowed < 0 then { allowed = 0 }
    if conn.max_encoder_table_size > 0 and conn.max_encoder_table_size < allowed then {
        allowed = conn.max_encoder_table_size
    }
    nethttp_hpack_encoder_sync_limit(enc, allowed)
    let block = nethttp_hpack_encoder_encode_headers(enc, headers)
    let max_frame = conn.peer_max_frame_size
    let total = bytes.length(block)
    let first_end_headers = total <= max_frame
    let mutable flags = 0
    if first_end_headers then { flags = flags | NETHTTP_H2_FLAG_END_HEADERS }
    if end_stream then { flags = flags | NETHTTP_H2_FLAG_END_STREAM }
    let mutable first_payload = block
    let mutable pos = 0
    if not first_end_headers then {
        first_payload = bytes.slice(block, 0, max_frame)
        pos = max_frame
    }
    when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_HEADERS, flags, stream_id, first_payload) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if not first_end_headers then {
        while pos < total {
            let mutable end_pos = pos + max_frame
            if end_pos > total then { end_pos = total }
            let payload = bytes.slice(block, pos, end_pos)
            let mutable cflags = 0
            if end_pos >= total then { cflags = NETHTTP_H2_FLAG_END_HEADERS }
            when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_CONTINUATION, cflags, stream_id, payload) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
            pos = end_pos
        }
    }
    return Result.ok(value: ())
}

function nethttp_h2_server_send_body(mutable conn: NethttpH2Conn, mutable ss: NethttpH2ServerStream, body: Bytes) -> Result<unit, Error> {
    let total = bytes.length(body)
    if total == 0 then { return Result.ok(value: ()) }
    let stream_id = ss.stream_id
    let mutable pos = 0
    let mutable deferred: [NethttpH2Frame] = []
    while pos < total {
        while conn.connection_send_window <= 0 or ss.send_window <= 0 {
            let frame_result = nethttp_h2_next_stream_frame(conn, stream_id, deferred)
            let mutable frame = NethttpH2Frame(length: 0, frame_type: 0, flags: 0, stream_id: 0, payload: bytes.new())
            when frame_result is {
                Result.error(problem: e) => {
                    nethttp_h2_prepend_frames(conn, deferred)
                    return Result.error(problem: e)
                }
                Result.ok(value: f) => { frame = f }
            }
            if frame.frame_type == NETHTTP_H2_FRAME_WINDOW_UPDATE then {
                if bytes.length(frame.payload) >= 4 then {
                    let inc = ((_runtime_bytes_get(frame.payload, 0) << 24) | (_runtime_bytes_get(frame.payload, 1) << 16) | (_runtime_bytes_get(frame.payload, 2) << 8) | _runtime_bytes_get(frame.payload, 3)) & 2147483647
                    if inc == 0 then {
                        nethttp_h2_prepend_frames(conn, deferred)
                        return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http2: zero window update"))
                    }
                    if frame.stream_id == 0 then {
                        conn.connection_send_window += inc
                    } else if frame.stream_id == stream_id then {
                        ss.send_window += inc
                    }
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_SETTINGS then {
                if (frame.flags & NETHTTP_H2_FLAG_ACK) == 0 then {
                    let old_window = conn.peer_initial_window
                    nethttp_h2_parse_settings(conn, frame.payload)
                    ss.send_window += conn.peer_initial_window - old_window
                    ss.initial_window_used = conn.peer_initial_window
                    let _ = nethttp_h2_send_settings_ack(conn)
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_PING then {
                if (frame.flags & NETHTTP_H2_FLAG_ACK) == 0 then {
                    let _ = nethttp_h2_send_ping_ack(conn, frame.payload)
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_GOAWAY then {
                // The client may still consume the in-flight response for a
                // stream it has already opened; drain this response instead of
                // failing immediately.
                let _ = nethttp_h2_apply_goaway(conn, frame.payload)
            } else if frame.frame_type == NETHTTP_H2_FRAME_RST_STREAM then {
                if frame.stream_id == stream_id then {
                    nethttp_h2_prepend_frames(conn, deferred)
                    return Result.error(problem: nethttp_io_error("http2: client reset stream"))
                }
            } else {
                deferred.push(frame)
            }
        }
        let mutable available = conn.connection_send_window
        if ss.send_window < available then { available = ss.send_window }
        if conn.peer_max_frame_size < available then { available = conn.peer_max_frame_size }
        let mutable remaining = total - pos
        if remaining > available then { remaining = available }
        if remaining > 0 then {
            let payload = bytes.slice(body, pos, pos + remaining)
            let mutable flags = 0
            if pos + remaining >= total then { flags = NETHTTP_H2_FLAG_END_STREAM }
            when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_DATA, flags, stream_id, payload) is {
                Result.error(problem: e) => {
                    nethttp_h2_prepend_frames(conn, deferred)
                    return Result.error(problem: e)
                }
                Result.ok(value: _) => { }
            }
            conn.connection_send_window -= remaining
            ss.send_window -= remaining
            pos += remaining
        }
    }
    nethttp_h2_prepend_frames(conn, deferred)
    return Result.ok(value: ())
}

function nethttp_h2_server_send_response(mutable conn: NethttpH2Conn, mutable ss: NethttpH2ServerStream, mutable enc: NethttpHpackEncoder, resp: NethttpResponse, send_body: Bytes) -> Result<unit, Error> {
    let stream_id = ss.stream_id
    let mutable out_headers: [HttpHeader] = []
    out_headers.push(HttpHeader(name: ":status", value: string(resp.status_code)))
    let mutable i = 0
    while i < resp.header.items.length() {
        let item = resp.header.items[i]
        let lower_name = strings.to_ascii_lower(item.name)
        let mutable skip = false
        if strings.starts_with(lower_name, ":") then { skip = true }
        if lower_name == "connection" or lower_name == "proxy-connection" or lower_name == "keep-alive" or lower_name == "transfer-encoding" or lower_name == "upgrade" then { skip = true }
        if lower_name == "te" then {
            if strings.to_ascii_lower(strings.trim(item.value)) != "trailers" then { skip = true }
        }
        if not skip then {
            out_headers.push(HttpHeader(name: lower_name, value: item.value))
        }
        i += 1
    }
    let no_body = bytes.length(send_body) == 0
    when nethttp_h2_send_header_block(conn, enc, stream_id, out_headers, no_body) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if not no_body then {
        return nethttp_h2_server_send_body(conn, ss, send_body)
    }
    return Result.ok(value: ())
}

function nethttp_h2_server_dispatch(mutable server: NethttpServer, mutable conn: NethttpH2Conn, mutable ss: NethttpH2ServerStream, mutable hpack_enc: NethttpHpackEncoder, tls_conn_opt: Option<TlsConn>, peer_text: string, local_text_in: string) -> Result<unit, Error> {
    let mutable scheme = ss.scheme
    let mutable is_tls_conn = false
    when tls_conn_opt is {
        Option.some(value: _) => { is_tls_conn = true }
        Option.none => { }
    }
    if scheme.length() == 0 then {
        if is_tls_conn then { scheme = "https" } else { scheme = "http" }
    }
    let mutable authority = ss.authority
    if authority.length() == 0 then { authority = "localhost" }
    let mutable target_path = ss.path
    if target_path.length() == 0 then { target_path = "/" }
    let full_url = scheme + "://" + authority + target_path
    let created = nethttp_new_request_with_context(context.background(), ss.method, full_url, ss.body)
    let mutable req = nethttp_blank_request()
    let mutable created_ok = false
    when created is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: r) => { req = r; created_ok = true }
    }
    if not created_ok then {
        return Result.error(problem: nethttp_invalid("http2: invalid request"))
    }
    req.header = http.headers_clone(ss.header)
    req.host = authority
    req.request_uri = target_path
    req.proto = "HTTP/2.0"
    req.proto_major = 2
    req.proto_minor = 0
    req.remote_addr = peer_text
    req.trailer = http.headers_clone(ss.trailer)
    when tls_conn_opt is {
        Option.some(value: tls_conn) => { req.tls = Option.some(value: tls_conn.state) }
        Option.none => { }
    }
    let mutable base_ctx = context.background()
    when server.base_context is {
        Option.some(value: base_fn) => {
            let dummy_ip = IpAddress(text: "0.0.0.0", family: IpFamily.ipv4)
            let dummy_addr = SocketAddress(ip: dummy_ip, port: 0)
            let dummy_listener = TcpListener(handle: server.listener_handle, address: dummy_addr)
            base_ctx = base_fn(dummy_listener)
        }
        Option.none => { }
    }
    let mut_ctx = context.with_value(base_ctx, NETHTTP_SERVER_CONTEXT_KEY, context.text_value("nethttp"))
    let local_ctx = context.with_value(mut_ctx, NETHTTP_LOCAL_ADDR_CONTEXT_KEY, context.text_value(local_text_in))
    let mutable req_ctx = local_ctx
    when server.conn_context is {
        Option.some(value: conn_fn) => { req_ctx = conn_fn(req_ctx, conn.stream.handle) }
        Option.none => { }
    }
    req.context = req_ctx
    let handler = nethttp_server_effective_handler(server)
    let mutable writer = nethttp_new_response_writer()
    writer.full_duplex = true
    nethttp_server_call_state_hook(server, conn.stream.handle, NETHTTP_STATE_ACTIVE)
    let callback = handler.serve
    try {
        callback(writer, req)
    } catch problem {
        if not writer.wrote_header then {
            nethttp_error(writer, "500 Internal Server Error", 500)
        }
    }
    let resp = nethttp_response_writer_result(writer)
    let mutable send_body = resp.body
    if strings.to_ascii_upper(ss.method) == "HEAD" then {
        let mutable empty_body = bytes.new()
        send_body = empty_body
    }
    let sent = nethttp_h2_server_send_response(conn, ss, hpack_enc, resp, send_body)
    when sent is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    nethttp_server_call_state_hook(server, conn.stream.handle, NETHTTP_STATE_IDLE)
    return Result.ok(value: ())
}

function nethttp_h2_server_serve_legacy(mutable server: NethttpServer, stream: TcpStream, tls_conn_opt: Option<TlsConn>, peer_text: string, local_text_in: string, initial_buffer: Bytes) {
    let mutable decoder_table = 4096
    let mutable max_concurrent = NETHTTP_H2_DEFAULT_MAX_CONCURRENT_STREAMS
    let mutable encoder_cap = 0
    when server.http2 is {
        Option.some(value: cfg) => {
            if cfg.max_decoder_header_table_size > 0 then { decoder_table = cfg.max_decoder_header_table_size }
            if cfg.max_concurrent_streams > 0 then { max_concurrent = cfg.max_concurrent_streams }
            if cfg.max_encoder_header_table_size > 0 then { encoder_cap = cfg.max_encoder_header_table_size }
        }
        Option.none => { }
    }
    let mutable decoder_initial = 4096
    if decoder_table < decoder_initial then { decoder_initial = decoder_table }
    let mutable conn = NethttpH2Conn(
        stream: stream,
        tls_conn: tls_conn_opt,
        buffer: bytes.new(),
        peer_max_frame_size: NETHTTP_H2_DEFAULT_MAX_FRAME,
        peer_initial_window: NETHTTP_H2_DEFAULT_WINDOW,
        connection_send_window: NETHTTP_H2_DEFAULT_WINDOW,
        peer_header_table_size: 4096,
        pending_frames: [],
        peer_max_concurrent_streams: 2147483647,
        active_streams: 0,
        next_stream_id: 2,
        goaway_last_stream_id: -1,
        goaway_received: false,
        goaway_sent: false,
        closed: false,
        last_processed_stream_id: 0,
        max_encoder_table_size: encoder_cap,
        hpack_encoder: nethttp_hpack_encoder_new(),
        hpack_context: NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: decoder_initial, allowed_max_size: decoder_table),
        stashed_frames: [])
    if bytes.length(initial_buffer) > 0 then {
        bytes.append_bytes(conn.buffer, initial_buffer)
    }
    let mutable running = true
    let mutable settings_entries: [(integer, integer)] = [
        (NETHTTP_H2_SETTINGS_INITIAL_WINDOW_SIZE, NETHTTP_H2_LARGE_WINDOW),
        (NETHTTP_H2_SETTINGS_MAX_CONCURRENT_STREAMS, max_concurrent),
        (NETHTTP_H2_SETTINGS_HEADER_TABLE_SIZE, decoder_table)]
    let settings_payload = nethttp_h2_settings_payload(settings_entries)
    when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_SETTINGS, 0, 0, settings_payload) is {
        Result.error(problem: e) => { running = false }
        Result.ok(value: _) => { }
    }
    if running then {
        let conn_window_payload = nethttp_h2_window_update_payload(NETHTTP_H2_LARGE_WINDOW - NETHTTP_H2_DEFAULT_WINDOW)
        when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_WINDOW_UPDATE, 0, 0, conn_window_payload) is {
            Result.error(problem: e) => { running = false }
            Result.ok(value: _) => { }
        }
    }
    let mutable hpack_ctx = conn.hpack_context
    let mutable hpack_enc = conn.hpack_encoder
    let mutable streams: [NethttpH2ServerStream] = []
    let mutable last_client_stream_id = 0
    let mutable draining = false
    while running {
        nethttp_h2_server_sync_stream_windows(streams, conn.peer_initial_window)
        let frame_result = nethttp_h2_next_frame(conn)
        let mutable frame = NethttpH2Frame(length: 0, frame_type: 0, flags: 0, stream_id: 0, payload: bytes.new())
        let mutable have_frame = true
        when frame_result is {
            Result.error(problem: e) => { have_frame = false; running = false }
            Result.ok(value: f) => { frame = f }
        }
        if have_frame then {
            if frame.frame_type == NETHTTP_H2_FRAME_SETTINGS then {
                if (frame.flags & NETHTTP_H2_FLAG_ACK) == 0 then {
                    let _ = nethttp_h2_parse_settings(conn, frame.payload)
                    nethttp_h2_server_sync_stream_windows(streams, conn.peer_initial_window)
                    let _ = nethttp_h2_send_settings_ack(conn)
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_PING then {
                if (frame.flags & NETHTTP_H2_FLAG_ACK) == 0 then {
                    let _ = nethttp_h2_send_ping_ack(conn, frame.payload)
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_WINDOW_UPDATE then {
                if bytes.length(frame.payload) >= 4 then {
                    let inc = ((_runtime_bytes_get(frame.payload, 0) << 24) | (_runtime_bytes_get(frame.payload, 1) << 16) | (_runtime_bytes_get(frame.payload, 2) << 8) | _runtime_bytes_get(frame.payload, 3)) & 2147483647
                    if inc == 0 then {
                        running = false
                    } else if frame.stream_id == 0 then {
                        conn.connection_send_window += inc
                    } else {
                        let idx = nethttp_h2_server_find_stream(streams, frame.stream_id)
                        if idx >= 0 then {
                            let mutable ss = streams[idx]
                            ss.send_window += inc
                            streams[idx] = ss
                        }
                    }
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_GOAWAY then {
                let _ = nethttp_h2_apply_goaway(conn, frame.payload)
                draining = true
            } else if frame.frame_type == NETHTTP_H2_FRAME_RST_STREAM then {
                let idx = nethttp_h2_server_find_stream(streams, frame.stream_id)
                if idx >= 0 then {
                    streams = nethttp_h2_server_remove_stream(streams, idx)
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_HEADERS then {
                if frame.stream_id == 0 or frame.stream_id % 2 == 0 then {
                    running = false
                } else {
                    let mutable idx = nethttp_h2_server_find_stream(streams, frame.stream_id)
                    if idx < 0 then {
                        if draining then {
                            // New streams are not accepted after GOAWAY.
                            let _ = nethttp_h2_send_rst_stream(conn, frame.stream_id, 7)
                        } else if frame.stream_id <= last_client_stream_id then {
                            running = false
                        } else {
                            last_client_stream_id = frame.stream_id
                            let mutable new_ss = nethttp_h2_server_stream_new(frame.stream_id, conn.peer_initial_window)
                            if streams.length() >= max_concurrent then { new_ss.refused = true }
                            streams.push(new_ss)
                            idx = streams.length() - 1
                        }
                    } else if streams[idx].collecting_headers then {
                        running = false
                    }
                    if running and idx >= 0 then {
                        let mutable ss = streams[idx]
                        let mutable start = 0
                        let mutable end = bytes.length(frame.payload)
                        let mutable malformed = false
                        if (frame.flags & NETHTTP_H2_FLAG_PADDED) != 0 then {
                            if end < 1 then {
                                malformed = true
                            } else {
                                let pad = _runtime_bytes_get(frame.payload, 0)
                                start = 1
                                end = end - pad
                            }
                        }
                        if (frame.flags & NETHTTP_H2_FLAG_PRIORITY) != 0 then {
                            start += 5
                        }
                        if end < start then { malformed = true }
                        if malformed then {
                            running = false
                        } else if ss.end_stream and ss.headers_done then {
                            running = false
                        } else {
                            bytes.clear(ss.header_block)
                            bytes.append_bytes(ss.header_block, bytes.slice(frame.payload, start, end))
                            ss.collecting_headers = true
                            if (frame.flags & NETHTTP_H2_FLAG_END_STREAM) != 0 then { ss.end_stream = true }
                            streams[idx] = ss
                            if (frame.flags & NETHTTP_H2_FLAG_END_HEADERS) != 0 then {
                                let finished = nethttp_h2_server_finish_headers(conn, ss, hpack_ctx)
                                let mutable finish_ok = true
                                when finished is {
                                    Result.error(problem: e) => { finish_ok = false }
                                    Result.ok(value: _) => { }
                                }
                                if not finish_ok then {
                                    running = false
                                } else {
                                    streams[idx] = ss
                                    if ss.refused then {
                                        streams = nethttp_h2_server_remove_stream(streams, idx)
                                    }
                                }
                            }
                        }
                    }
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_CONTINUATION then {
                if frame.stream_id == 0 or frame.stream_id % 2 == 0 then {
                    running = false
                } else {
                    let idx = nethttp_h2_server_find_stream(streams, frame.stream_id)
                    if idx < 0 then {
                        running = false
                    } else {
                        let mutable ss = streams[idx]
                        if not ss.collecting_headers then {
                            running = false
                        } else {
                            bytes.append_bytes(ss.header_block, frame.payload)
                            streams[idx] = ss
                            if (frame.flags & NETHTTP_H2_FLAG_END_HEADERS) != 0 then {
                                let finished = nethttp_h2_server_finish_headers(conn, ss, hpack_ctx)
                                let mutable finish_ok = true
                                when finished is {
                                    Result.error(problem: e) => { finish_ok = false }
                                    Result.ok(value: _) => { }
                                }
                                if not finish_ok then {
                                    running = false
                                } else {
                                    streams[idx] = ss
                                    if ss.refused then {
                                        streams = nethttp_h2_server_remove_stream(streams, idx)
                                    }
                                }
                            }
                        }
                    }
                }
            } else if frame.frame_type == NETHTTP_H2_FRAME_DATA then {
                if frame.stream_id == 0 or frame.stream_id % 2 == 0 then {
                    running = false
                } else {
                    let idx = nethttp_h2_server_find_stream(streams, frame.stream_id)
                    if idx < 0 then {
                        let _ = nethttp_h2_send_rst_stream(conn, frame.stream_id, 5)
                    } else {
                        let mutable ss = streams[idx]
                        if not ss.refused then {
                            let raw_length = bytes.length(frame.payload)
                            let mutable start = 0
                            let mutable end = raw_length
                            let mutable malformed = false
                            if (frame.flags & NETHTTP_H2_FLAG_PADDED) != 0 then {
                                if end < 1 then {
                                    malformed = true
                                } else {
                                    let pad = _runtime_bytes_get(frame.payload, 0)
                                    start = 1
                                    end = end - pad
                                }
                            }
                            if end < start then { malformed = true }
                            if malformed then {
                                running = false
                            } else {
                                if end > start then {
                                    bytes.append_bytes(ss.body, bytes.slice(frame.payload, start, end))
                                }
                                if raw_length > 0 then {
                                    let wu = nethttp_h2_window_update_payload(raw_length)
                                    let _ = nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_WINDOW_UPDATE, 0, 0, wu)
                                    let _ = nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_WINDOW_UPDATE, 0, ss.stream_id, wu)
                                }
                                if (frame.flags & NETHTTP_H2_FLAG_END_STREAM) != 0 then { ss.end_stream = true }
                                streams[idx] = ss
                            }
                        }
                    }
                }
            }
            if running then {
                let mutable dispatching = true
                while dispatching {
                    let idx = nethttp_h2_server_next_ready(streams)
                    if idx < 0 then {
                        dispatching = false
                    } else {
                        let mutable ss = streams[idx]
                        let stream_id = ss.stream_id
                        let dispatched = nethttp_h2_server_dispatch(server, conn, ss, hpack_enc, tls_conn_opt, peer_text, local_text_in)
                        let mutable dispatch_ok = true
                        when dispatched is {
                            Result.error(problem: e) => { dispatch_ok = false }
                            Result.ok(value: _) => { }
                        }
                        if not dispatch_ok then {
                            running = false
                            dispatching = false
                        } else {
                            if conn.last_processed_stream_id < stream_id then { conn.last_processed_stream_id = stream_id }
                            streams = nethttp_h2_server_remove_stream(streams, idx)
                        }
                    }
                }
            }
            if running and draining and streams.length() == 0 then {
                running = false
            }
        }
    }
    conn.closed = true
    nethttp_conn_close(stream, tls_conn_opt)
    nethttp_server_call_state_hook(server, stream.handle, NETHTTP_STATE_CLOSED)
}

function nethttp_h2_rst_payload_local(code: integer) -> Bytes {
    let out = bytes.new()
    bytes.append(out, (code >> 24) & 255)
    bytes.append(out, (code >> 16) & 255)
    bytes.append(out, (code >> 8) & 255)
    bytes.append(out, code & 255)
    return out
}

function nethttp_h2_server_apply_settings_locked(mutable conn: NethttpH2Conn, mutable streams: [NethttpH2ServerStream], payload: Bytes) {
    let mutable pos = 0
    let total = bytes.length(payload)
    while pos + 6 <= total {
        let key = (_runtime_bytes_get(payload, pos) << 8) | _runtime_bytes_get(payload, pos + 1)
        let value = (_runtime_bytes_get(payload, pos + 2) << 24) | (_runtime_bytes_get(payload, pos + 3) << 16) | (_runtime_bytes_get(payload, pos + 4) << 8) | _runtime_bytes_get(payload, pos + 5)
        if key == NETHTTP_H2_SETTINGS_MAX_FRAME_SIZE and value >= 16384 and value <= 16777215 then {
            conn.peer_max_frame_size = value
        }
        if key == NETHTTP_H2_SETTINGS_INITIAL_WINDOW_SIZE and value <= 2147483647 then {
            let old_window = conn.peer_initial_window
            conn.peer_initial_window = value
            if value != old_window then {
                let mutable i = 0
                while i < streams.length() {
                    let mutable ss = streams[i]
                    if ss.active and not ss.refused and not ss.cancelled and ss.initial_window_used != value then {
                        ss.send_window += value - ss.initial_window_used
                        ss.initial_window_used = value
                        streams[i] = ss
                    }
                    i += 1
                }
            }
        }
        if key == NETHTTP_H2_SETTINGS_HEADER_TABLE_SIZE and value >= 0 then {
            conn.peer_header_table_size = value
        }
        if key == NETHTTP_H2_SETTINGS_MAX_CONCURRENT_STREAMS and value >= 0 and value <= 2147483647 then {
            conn.peer_max_concurrent_streams = value
        }
        pos += 6
    }
}

function nethttp_h2_server_send_control_frames(shared: NethttpH2ServerShared, frames: [NethttpH2Frame]) -> Result<unit, Error> {
    if frames.length() == 0 then { return Result.ok(value: ()) }
    nethttp_h2_lock_mutex(shared.write_mutex)
    let conn = shared.conn
    let mutable result: Result<unit, Error> = Result.ok(value: ())
    let mutable ok = true
    let mutable i = 0
    while i < frames.length() and ok {
        when nethttp_h2_write_frame(conn, frames[i].frame_type, frames[i].flags, frames[i].stream_id, frames[i].payload) is {
            Result.error(problem: e) => {
                result = Result.error(problem: e)
                ok = false
            }
            Result.ok(value: _) => { }
        }
        i += 1
    }
    nethttp_h2_unlock_mutex(shared.write_mutex)
    return result
}

function nethttp_h2_server_write_header_block(mutable shared: NethttpH2ServerShared, stream_id: integer, headers: [HttpHeader], end_stream: boolean) -> Result<unit, Error> {
    nethttp_h2_lock_mutex(shared.write_mutex)
    let mutable conn = shared.conn
    nethttp_h2_lock_mutex(shared.state_mutex)
    let idx = nethttp_h2_server_find_stream(shared.streams, stream_id)
    let mutable allowed_ok = true
    if shared.closed or conn.closed or idx < 0 then {
        allowed_ok = false
    } else if shared.streams[idx].cancelled then {
        allowed_ok = false
    }
    let mutable peer_table = conn.peer_header_table_size
    let mutable max_encoder = conn.max_encoder_table_size
    let mutable max_frame = conn.peer_max_frame_size
    nethttp_h2_unlock_mutex(shared.state_mutex)
    if not allowed_ok then {
        nethttp_h2_unlock_mutex(shared.write_mutex)
        return Result.error(problem: nethttp_io_error("http2: stream cancelled"))
    }
    if peer_table < 0 then { peer_table = 0 }
    if max_encoder > 0 and max_encoder < peer_table then { peer_table = max_encoder }
    let mutable enc = conn.hpack_encoder
    nethttp_hpack_encoder_sync_limit(enc, peer_table)
    let block = nethttp_hpack_encoder_encode_headers(enc, headers)
    conn.hpack_encoder = enc
    shared.conn = conn
    if max_frame <= 0 then { max_frame = NETHTTP_H2_DEFAULT_MAX_FRAME }
    let total_len = bytes.length(block)
    let first_end_headers = total_len <= max_frame
    let mutable flags = 0
    if first_end_headers then { flags = flags | NETHTTP_H2_FLAG_END_HEADERS }
    if end_stream then { flags = flags | NETHTTP_H2_FLAG_END_STREAM }
    let mutable first_payload = block
    let mutable pos = 0
    if not first_end_headers then {
        first_payload = bytes.slice(block, 0, max_frame)
        pos = max_frame
    }
    let mutable result: Result<unit, Error> = Result.ok(value: ())
    let mutable ok = true
    when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_HEADERS, flags, stream_id, first_payload) is {
        Result.error(problem: e) => { result = Result.error(problem: e); ok = false }
        Result.ok(value: _) => { }
    }
    if not first_end_headers and ok then {
        while pos < total_len and ok {
            let mutable end_pos = pos + max_frame
            if end_pos > total_len then { end_pos = total_len }
            let payload = bytes.slice(block, pos, end_pos)
            let mutable cflags = 0
            if end_pos >= total_len then { cflags = NETHTTP_H2_FLAG_END_HEADERS }
            when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_CONTINUATION, cflags, stream_id, payload) is {
                Result.error(problem: e) => { result = Result.error(problem: e); ok = false }
                Result.ok(value: _) => { }
            }
            pos = end_pos
        }
    }
    nethttp_h2_unlock_mutex(shared.write_mutex)
    return result
}

function nethttp_h2_server_send_body_mux(mutable shared: NethttpH2ServerShared, stream_id: integer, body: Bytes) -> Result<unit, Error> {
    let total = bytes.length(body)
    if total <= 0 then { return Result.ok(value: ()) }
    let mutable pos = 0
    while pos < total {
        let mutable proceed = false
        let mutable chunk = 0
        let mutable chunk_flags = 0
        let mutable payload = bytes.new()
        let mutable error_opt: Option<Error> = Option.none
        nethttp_h2_lock_mutex(shared.state_mutex)
        let mutable conn = shared.conn
        if shared.closed or conn.closed then {
            error_opt = Option.some(value: nethttp_io_error("http2: connection closed"))
        } else {
            let idx = nethttp_h2_server_find_stream(shared.streams, stream_id)
            if idx < 0 then {
                error_opt = Option.some(value: nethttp_io_error("http2: stream closed"))
            } else if shared.streams[idx].cancelled then {
                error_opt = Option.some(value: nethttp_io_error("http2: stream cancelled"))
            } else {
                let mutable ss = shared.streams[idx]
                let mutable available = conn.connection_send_window
                if ss.send_window < available then { available = ss.send_window }
                let mutable max_frame = conn.peer_max_frame_size
                if max_frame <= 0 then { max_frame = NETHTTP_H2_DEFAULT_MAX_FRAME }
                if max_frame < available then { available = max_frame }
                let remaining = total - pos
                if remaining < available then { available = remaining }
                if available > 0 then {
                    chunk = available
                    payload = bytes.slice(body, pos, pos + chunk)
                    chunk_flags = 0
                    if pos + chunk >= total then { chunk_flags = NETHTTP_H2_FLAG_END_STREAM }
                    conn.connection_send_window -= chunk
                    ss.send_window -= chunk
                    shared.streams[idx] = ss
                    shared.conn = conn
                    proceed = true
                } else {
                    when threadx.condvar_wait(shared.state_cond, shared.state_mutex) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { error_opt = Option.some(value: e) }
                    }
                }
            }
        }
        nethttp_h2_unlock_mutex(shared.state_mutex)
        let mutable have_error = false
        let mutable err_value = nethttp_io_error("http2: response body failed")
        when error_opt is {
            Option.some(value: e) => { have_error = true; err_value = e }
            Option.none => { }
        }
        if have_error then {
            return Result.error(problem: err_value)
        }
        if proceed then {
            nethttp_h2_lock_mutex(shared.write_mutex)
            let conn2 = shared.conn
            let mutable write_ok = true
            let mutable write_error = nethttp_io_error("http2: response data write failed")
            when nethttp_h2_write_frame(conn2, NETHTTP_H2_FRAME_DATA, chunk_flags, stream_id, payload) is {
                Result.error(problem: e) => { write_ok = false; write_error = e }
                Result.ok(value: _) => { }
            }
            nethttp_h2_unlock_mutex(shared.write_mutex)
            if not write_ok then {
                return Result.error(problem: write_error)
            }
            pos += chunk
        }
    }
    return Result.ok(value: ())
}

function nethttp_h2_server_send_response_mux(mutable shared: NethttpH2ServerShared, stream_id: integer, resp: NethttpResponse, send_body: Bytes) -> Result<unit, Error> {
    let mutable out_headers: [HttpHeader] = []
    out_headers.push(HttpHeader(name: ":status", value: string(resp.status_code)))
    let mutable i = 0
    while i < resp.header.items.length() {
        let item = resp.header.items[i]
        let lower_name = strings.to_ascii_lower(item.name)
        let mutable skip = false
        if strings.starts_with(lower_name, ":") then { skip = true }
        if lower_name == "connection" or lower_name == "proxy-connection" or lower_name == "keep-alive" or lower_name == "transfer-encoding" or lower_name == "upgrade" then { skip = true }
        if lower_name == "te" then {
            if strings.to_ascii_lower(strings.trim(item.value)) != "trailers" then { skip = true }
        }
        if not skip then {
            out_headers.push(HttpHeader(name: lower_name, value: item.value))
        }
        i += 1
    }
    let no_body = bytes.length(send_body) == 0
    let header_result = nethttp_h2_server_write_header_block(shared, stream_id, out_headers, no_body)
    when header_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if not no_body then {
        return nethttp_h2_server_send_body_mux(shared, stream_id, send_body)
    }
    return Result.ok(value: ())
}

function nethttp_h2_server_make_worker(server: NethttpServer, shared: NethttpH2ServerShared, stream_id: integer, tls_conn_opt: Option<TlsConn>, peer_text: string, local_text_in: string) -> function() -> integer {
    return function () -> integer {
        nethttp_h2_server_worker(server, shared, stream_id, tls_conn_opt, peer_text, local_text_in)
        return 0
    }
}

function nethttp_h2_server_worker(mutable server: NethttpServer, mutable shared: NethttpH2ServerShared, stream_id: integer, tls_conn_opt: Option<TlsConn>, peer_text: string, local_text_in: string) {
    let mutable found = false
    let mutable method = ""
    let mutable scheme = ""
    let mutable authority = ""
    let mutable target_path = "/"
    let mutable header = http.headers()
    let mutable body = bytes.new()
    let mutable trailer = http.headers()
    nethttp_h2_lock_mutex(shared.state_mutex)
    let idx = nethttp_h2_server_find_stream(shared.streams, stream_id)
    if idx >= 0 then {
        let ss = shared.streams[idx]
        if not ss.cancelled and not ss.refused then {
            found = true
            method = ss.method
            scheme = ss.scheme
            authority = ss.authority
            target_path = ss.path
            header = http.headers_clone(ss.header)
            body = bytes.copy(ss.body)
            trailer = http.headers_clone(ss.trailer)
        }
    }
    nethttp_h2_unlock_mutex(shared.state_mutex)
    if found then {
        let mutable is_tls_conn = false
        when tls_conn_opt is {
            Option.some(value: _) => { is_tls_conn = true }
            Option.none => { }
        }
        if scheme.length() == 0 then {
            if is_tls_conn then { scheme = "https" } else { scheme = "http" }
        }
        if authority.length() == 0 then { authority = "localhost" }
        if target_path.length() == 0 then { target_path = "/" }
        let full_url = scheme + "://" + authority + target_path
        let created = nethttp_new_request_with_context(context.background(), method, full_url, body)
        let mutable req = nethttp_blank_request()
        let mutable created_ok = true
        when created is {
            Result.error(problem: e) => { created_ok = false }
            Result.ok(value: r) => { req = r }
        }
        if created_ok then {
            req.header = header
            req.host = authority
            req.request_uri = target_path
            req.proto = "HTTP/2.0"
            req.proto_major = 2
            req.proto_minor = 0
            req.remote_addr = peer_text
            req.trailer = trailer
            when tls_conn_opt is {
                Option.some(value: tls_conn) => { req.tls = Option.some(value: tls_conn.state) }
                Option.none => { }
            }
            let mutable base_ctx = context.background()
            when server.base_context is {
                Option.some(value: base_fn) => {
                    let dummy_ip = IpAddress(text: "0.0.0.0", family: IpFamily.ipv4)
                    let dummy_addr = SocketAddress(ip: dummy_ip, port: 0)
                    let dummy_listener = TcpListener(handle: server.listener_handle, address: dummy_addr)
                    base_ctx = base_fn(dummy_listener)
                }
                Option.none => { }
            }
            let mut_ctx = context.with_value(base_ctx, NETHTTP_SERVER_CONTEXT_KEY, context.text_value("nethttp"))
            let local_ctx = context.with_value(mut_ctx, NETHTTP_LOCAL_ADDR_CONTEXT_KEY, context.text_value(local_text_in))
            let stream_handle = shared.conn.stream.handle
            let mutable req_ctx = local_ctx
            when server.conn_context is {
                Option.some(value: conn_fn) => { req_ctx = conn_fn(req_ctx, stream_handle) }
                Option.none => { }
            }
            req.context = req_ctx
            let handler = nethttp_server_effective_handler(server)
            let mutable writer = nethttp_new_response_writer()
            writer.full_duplex = true
            nethttp_server_call_state_hook(server, stream_handle, NETHTTP_STATE_ACTIVE)
            let callback = handler.serve
            try {
                callback(writer, req)
            } catch problem {
                if not writer.wrote_header then {
                    nethttp_error(writer, "500 Internal Server Error", 500)
                }
            }
            let resp = nethttp_response_writer_result(writer)
            let mutable send_body = resp.body
            if strings.to_ascii_upper(method) == "HEAD" then {
                let empty_body = bytes.new()
                send_body = empty_body
            }
            let sent = nethttp_h2_server_send_response_mux(shared, stream_id, resp, send_body)
            when sent is {
                Result.error(problem: e) => { }
                Result.ok(value: _) => { }
            }
            nethttp_server_call_state_hook(server, stream_handle, NETHTTP_STATE_IDLE)
        }
    }
    nethttp_h2_lock_mutex(shared.state_mutex)
    let mutable conn_out = shared.conn
    let ridx = nethttp_h2_server_find_stream(shared.streams, stream_id)
    if ridx >= 0 then {
        shared.streams = nethttp_h2_server_remove_stream(shared.streams, ridx)
    }
    if conn_out.last_processed_stream_id < stream_id then { conn_out.last_processed_stream_id = stream_id }
    shared.conn = conn_out
    threadx.condvar_notify_all(shared.state_cond)
    nethttp_h2_unlock_mutex(shared.state_mutex)
}

function nethttp_h2_server_reap_workers(mutable shared: NethttpH2ServerShared) {
    let mutable finished: [ThreadHandle] = []
    nethttp_h2_lock_mutex(shared.state_mutex)
    let mutable keep: [ThreadHandle] = []
    let mutable i = 0
    while i < shared.workers.length() {
        let handle = shared.workers[i]
        if threadx.is_finished(handle) then {
            finished.push(handle)
        } else {
            keep.push(handle)
        }
        i += 1
    }
    shared.workers = keep
    nethttp_h2_unlock_mutex(shared.state_mutex)
    i = 0
    while i < finished.length() {
        let handle = finished[i]
        when threadx.join(handle) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { }
        }
        i += 1
    }
}

function nethttp_h2_server_serve(mutable server: NethttpServer, stream: TcpStream, tls_conn_opt: Option<TlsConn>, peer_text: string, local_text_in: string, initial_buffer: Bytes) {
    let mutable decoder_table = 4096
    let mutable max_concurrent = NETHTTP_H2_DEFAULT_MAX_CONCURRENT_STREAMS
    let mutable encoder_cap = 0
    when server.http2 is {
        Option.some(value: cfg) => {
            if cfg.max_decoder_header_table_size > 0 then { decoder_table = cfg.max_decoder_header_table_size }
            if cfg.max_concurrent_streams > 0 then { max_concurrent = cfg.max_concurrent_streams }
            if cfg.max_encoder_header_table_size > 0 then { encoder_cap = cfg.max_encoder_header_table_size }
        }
        Option.none => { }
    }
    let mutable decoder_initial = 4096
    if decoder_table < decoder_initial then { decoder_initial = decoder_table }
    let mutable conn = NethttpH2Conn(
        stream: stream,
        tls_conn: tls_conn_opt,
        buffer: bytes.new(),
        peer_max_frame_size: NETHTTP_H2_DEFAULT_MAX_FRAME,
        peer_initial_window: NETHTTP_H2_DEFAULT_WINDOW,
        connection_send_window: NETHTTP_H2_DEFAULT_WINDOW,
        peer_header_table_size: 4096,
        pending_frames: [],
        peer_max_concurrent_streams: 2147483647,
        active_streams: 0,
        next_stream_id: 2,
        goaway_last_stream_id: -1,
        goaway_received: false,
        goaway_sent: false,
        closed: false,
        last_processed_stream_id: 0,
        max_encoder_table_size: encoder_cap,
        hpack_encoder: nethttp_hpack_encoder_new(),
        hpack_context: NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: decoder_initial, allowed_max_size: decoder_table),
        stashed_frames: [])
    if bytes.length(initial_buffer) > 0 then {
        bytes.append_bytes(conn.buffer, initial_buffer)
    }
    let mutable running = true
    let mutable settings_entries: [(integer, integer)] = [
        (NETHTTP_H2_SETTINGS_INITIAL_WINDOW_SIZE, NETHTTP_H2_LARGE_WINDOW),
        (NETHTTP_H2_SETTINGS_MAX_CONCURRENT_STREAMS, max_concurrent),
        (NETHTTP_H2_SETTINGS_HEADER_TABLE_SIZE, decoder_table)]
    let settings_payload = nethttp_h2_settings_payload(settings_entries)
    when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_SETTINGS, 0, 0, settings_payload) is {
        Result.error(problem: e) => { running = false }
        Result.ok(value: _) => { }
    }
    if running then {
        let conn_window_payload = nethttp_h2_window_update_payload(NETHTTP_H2_LARGE_WINDOW - NETHTTP_H2_DEFAULT_WINDOW)
        when nethttp_h2_write_frame(conn, NETHTTP_H2_FRAME_WINDOW_UPDATE, 0, 0, conn_window_payload) is {
            Result.error(problem: e) => { running = false }
            Result.ok(value: _) => { }
        }
    }
    let state_mutex = sync.mutex()
    let state_cond = threadx.condvar_new()
    let write_mutex = sync.mutex()
    let mutable shared = NethttpH2ServerShared(
        conn: conn,
        streams: [],
        state_mutex: state_mutex,
        state_cond: state_cond,
        write_mutex: write_mutex,
        closed: false,
        workers: [])
    let mutable hpack_ctx = conn.hpack_context
    let mutable last_client_stream_id = 0
    let mutable draining = false
    while running {
        let frame_result = nethttp_h2_read_frame(conn)
        let mutable frame = NethttpH2Frame(length: 0, frame_type: 0, flags: 0, stream_id: 0, payload: bytes.new())
        let mutable have_problem = false
        when frame_result is {
            Result.error(problem: e) => { have_problem = true; running = false }
            Result.ok(value: f) => { frame = f }
        }
        if not have_problem then {
            let mutable control_frames: [NethttpH2Frame] = []
            let mutable ready_ids: [integer] = []
            let mutable protocol_fail = false
            nethttp_h2_lock_mutex(shared.state_mutex)
            let mutable c = shared.conn
            let mutable streams = shared.streams
            let ftype = frame.frame_type
            let sid = frame.stream_id
            if ftype == NETHTTP_H2_FRAME_SETTINGS then {
                if (frame.flags & NETHTTP_H2_FLAG_ACK) == 0 then {
                    nethttp_h2_server_apply_settings_locked(c, streams, frame.payload)
                    let empty = bytes.new()
                    control_frames.push(NethttpH2Frame(length: 0, frame_type: NETHTTP_H2_FRAME_SETTINGS, flags: NETHTTP_H2_FLAG_ACK, stream_id: 0, payload: empty))
                }
            } else if ftype == NETHTTP_H2_FRAME_PING then {
                if (frame.flags & NETHTTP_H2_FLAG_ACK) == 0 then {
                    control_frames.push(NethttpH2Frame(length: bytes.length(frame.payload), frame_type: NETHTTP_H2_FRAME_PING, flags: NETHTTP_H2_FLAG_ACK, stream_id: 0, payload: frame.payload))
                }
            } else if ftype == NETHTTP_H2_FRAME_WINDOW_UPDATE then {
                if bytes.length(frame.payload) >= 4 then {
                    let inc = ((_runtime_bytes_get(frame.payload, 0) << 24) | (_runtime_bytes_get(frame.payload, 1) << 16) | (_runtime_bytes_get(frame.payload, 2) << 8) | _runtime_bytes_get(frame.payload, 3)) & 2147483647
                    if inc == 0 then {
                        protocol_fail = true
                    } else if sid == 0 then {
                        c.connection_send_window += inc
                    } else {
                        let idx = nethttp_h2_server_find_stream(streams, sid)
                        if idx >= 0 then {
                            let mutable ss = streams[idx]
                            ss.send_window += inc
                            streams[idx] = ss
                        }
                    }
                }
            } else if ftype == NETHTTP_H2_FRAME_GOAWAY then {
                let _ = nethttp_h2_apply_goaway(c, frame.payload)
                draining = true
            } else if ftype == NETHTTP_H2_FRAME_RST_STREAM then {
                let idx = nethttp_h2_server_find_stream(streams, sid)
                if idx >= 0 then {
                    streams = nethttp_h2_server_remove_stream(streams, idx)
                }
            } else if ftype == NETHTTP_H2_FRAME_HEADERS then {
                if sid == 0 or sid % 2 == 0 then {
                    protocol_fail = true
                } else {
                    let mutable idx = nethttp_h2_server_find_stream(streams, sid)
                    let mutable accept_stream = true
                    if idx < 0 then {
                        if draining then {
                            control_frames.push(NethttpH2Frame(length: 4, frame_type: NETHTTP_H2_FRAME_RST_STREAM, flags: 0, stream_id: sid, payload: nethttp_h2_rst_payload_local(7)))
                            accept_stream = false
                        } else if sid <= last_client_stream_id then {
                            protocol_fail = true
                            accept_stream = false
                        } else {
                            last_client_stream_id = sid
                            let mutable new_ss = nethttp_h2_server_stream_new(sid, c.peer_initial_window)
                            if streams.length() >= max_concurrent then { new_ss.refused = true }
                            streams.push(new_ss)
                            idx = streams.length() - 1
                        }
                    } else if streams[idx].collecting_headers then {
                        protocol_fail = true
                        accept_stream = false
                    }
                    if accept_stream and not protocol_fail and idx >= 0 then {
                        let mutable ss = streams[idx]
                        let mutable start = 0
                        let mutable end = bytes.length(frame.payload)
                        let mutable malformed = false
                        if (frame.flags & NETHTTP_H2_FLAG_PADDED) != 0 then {
                            if end < 1 then {
                                malformed = true
                            } else {
                                let pad = _runtime_bytes_get(frame.payload, 0)
                                start = 1
                                end = end - pad
                            }
                        }
                        if (frame.flags & NETHTTP_H2_FLAG_PRIORITY) != 0 then { start += 5 }
                        if end < start then { malformed = true }
                        if malformed then {
                            protocol_fail = true
                        } else if ss.end_stream and ss.headers_done then {
                            protocol_fail = true
                        } else {
                            bytes.clear(ss.header_block)
                            bytes.append_bytes(ss.header_block, bytes.slice(frame.payload, start, end))
                            ss.collecting_headers = true
                            if (frame.flags & NETHTTP_H2_FLAG_END_STREAM) != 0 then { ss.end_stream = true }
                            streams[idx] = ss
                            if (frame.flags & NETHTTP_H2_FLAG_END_HEADERS) != 0 then {
                                let finished = nethttp_h2_server_finish_headers(c, ss, hpack_ctx)
                                let mutable finish_ok = true
                                when finished is {
                                    Result.error(problem: e) => { finish_ok = false }
                                    Result.ok(value: _) => { }
                                }
                                if not finish_ok then {
                                    protocol_fail = true
                                } else {
                                    streams[idx] = ss
                                    if ss.refused then {
                                        control_frames.push(NethttpH2Frame(length: 4, frame_type: NETHTTP_H2_FRAME_RST_STREAM, flags: 0, stream_id: ss.stream_id, payload: nethttp_h2_rst_payload_local(7)))
                                        streams = nethttp_h2_server_remove_stream(streams, idx)
                                    }
                                }
                            }
                        }
                    }
                }
            } else if ftype == NETHTTP_H2_FRAME_CONTINUATION then {
                if sid == 0 or sid % 2 == 0 then {
                    protocol_fail = true
                } else {
                    let idx = nethttp_h2_server_find_stream(streams, sid)
                    if idx < 0 then {
                        protocol_fail = true
                    } else {
                        let mutable ss = streams[idx]
                        if not ss.collecting_headers then {
                            protocol_fail = true
                        } else {
                            bytes.append_bytes(ss.header_block, frame.payload)
                            streams[idx] = ss
                            if (frame.flags & NETHTTP_H2_FLAG_END_HEADERS) != 0 then {
                                let finished = nethttp_h2_server_finish_headers(c, ss, hpack_ctx)
                                let mutable finish_ok = true
                                when finished is {
                                    Result.error(problem: e) => { finish_ok = false }
                                    Result.ok(value: _) => { }
                                }
                                if not finish_ok then {
                                    protocol_fail = true
                                } else {
                                    streams[idx] = ss
                                    if ss.refused then {
                                        control_frames.push(NethttpH2Frame(length: 4, frame_type: NETHTTP_H2_FRAME_RST_STREAM, flags: 0, stream_id: ss.stream_id, payload: nethttp_h2_rst_payload_local(7)))
                                        streams = nethttp_h2_server_remove_stream(streams, idx)
                                    }
                                }
                            }
                        }
                    }
                }
            } else if ftype == NETHTTP_H2_FRAME_DATA then {
                if sid == 0 or sid % 2 == 0 then {
                    protocol_fail = true
                } else {
                    let idx = nethttp_h2_server_find_stream(streams, sid)
                    if idx < 0 then {
                        control_frames.push(NethttpH2Frame(length: 4, frame_type: NETHTTP_H2_FRAME_RST_STREAM, flags: 0, stream_id: sid, payload: nethttp_h2_rst_payload_local(5)))
                    } else {
                        let mutable ss = streams[idx]
                        if not ss.refused then {
                            let raw_length = bytes.length(frame.payload)
                            let mutable start = 0
                            let mutable end = raw_length
                            let mutable malformed = false
                            if (frame.flags & NETHTTP_H2_FLAG_PADDED) != 0 then {
                                if end < 1 then {
                                    malformed = true
                                } else {
                                    let pad = _runtime_bytes_get(frame.payload, 0)
                                    start = 1
                                    end = end - pad
                                }
                            }
                            if end < start then { malformed = true }
                            if malformed then {
                                protocol_fail = true
                            } else {
                                if end > start then {
                                    bytes.append_bytes(ss.body, bytes.slice(frame.payload, start, end))
                                }
                                if raw_length > 0 then {
                                    let wu = nethttp_h2_window_update_payload(raw_length)
                                    control_frames.push(NethttpH2Frame(length: bytes.length(wu), frame_type: NETHTTP_H2_FRAME_WINDOW_UPDATE, flags: 0, stream_id: 0, payload: wu))
                                    control_frames.push(NethttpH2Frame(length: bytes.length(wu), frame_type: NETHTTP_H2_FRAME_WINDOW_UPDATE, flags: 0, stream_id: ss.stream_id, payload: wu))
                                }
                                if (frame.flags & NETHTTP_H2_FLAG_END_STREAM) != 0 then { ss.end_stream = true }
                                streams[idx] = ss
                            }
                        }
                    }
                }
            }
            if not protocol_fail then {
                let mutable dispatching = true
                while dispatching {
                    let ridx = nethttp_h2_server_next_ready(streams)
                    if ridx < 0 then {
                        dispatching = false
                    } else {
                        let mutable rss = streams[ridx]
                        rss.handling = true
                        streams[ridx] = rss
                        ready_ids.push(rss.stream_id)
                    }
                }
                if draining and streams.length() == 0 and ready_ids.length() == 0 then {
                    running = false
                }
            }
            shared.streams = streams
            shared.conn = c
            hpack_ctx = c.hpack_context
            threadx.condvar_notify_all(shared.state_cond)
            if protocol_fail then { running = false }
            nethttp_h2_unlock_mutex(shared.state_mutex)
            if running then {
                if control_frames.length() > 0 then {
                    let sent = nethttp_h2_server_send_control_frames(shared, control_frames)
                    when sent is {
                        Result.error(problem: e) => { running = false }
                        Result.ok(value: _) => { }
                    }
                }
            }
            if running then {
                let mutable ri = 0
                while ri < ready_ids.length() {
                    let worker_fn = nethttp_h2_server_make_worker(server, shared, ready_ids[ri], tls_conn_opt, peer_text, local_text_in)
                    when threadx.spawn(worker_fn) is {
                        Result.ok(value: handle) => {
                            nethttp_h2_lock_mutex(shared.state_mutex)
                            let mutable ws = shared.workers
                            ws.push(handle)
                            shared.workers = ws
                            nethttp_h2_unlock_mutex(shared.state_mutex)
                        }
                        Result.error(problem: e) => {
                            nethttp_h2_server_worker(server, shared, ready_ids[ri], tls_conn_opt, peer_text, local_text_in)
                        }
                    }
                    ri += 1
                }
                nethttp_h2_server_reap_workers(shared)
            }
        }
    }
    nethttp_h2_lock_mutex(shared.state_mutex)
    shared.closed = true
    let mutable final_conn = shared.conn
    final_conn.closed = true
    shared.conn = final_conn
    threadx.condvar_notify_all(shared.state_cond)
    let mutable handles = shared.workers
    let mutable no_workers: [ThreadHandle] = []
    shared.workers = no_workers
    nethttp_h2_unlock_mutex(shared.state_mutex)
    nethttp_conn_close(stream, tls_conn_opt)
    let mutable hi = 0
    while hi < handles.length() {
        let handle = handles[hi]
        when threadx.join(handle) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { }
        }
        hi += 1
    }
    let _ = sync.mutex_destroy(state_mutex)
    let _ = sync.mutex_destroy(write_mutex)
    let _ = _runtime_sync_destroy(state_cond.handle)
    nethttp_server_call_state_hook(server, stream.handle, NETHTTP_STATE_CLOSED)
}

// ------------------------------------------------------------- server

function nethttp_new_server() -> NethttpServer {
    return NethttpServer(
        addr: "",
        handler: Option.none,
        disable_general_options_handler: false,
        tls_config: Option.none,
        read_timeout: Duration(nanoseconds: 0),
        read_header_timeout: Duration(nanoseconds: 0),
        write_timeout: Duration(nanoseconds: 0),
        idle_timeout: Duration(nanoseconds: 0),
        max_header_bytes: 0,
        max_header_value_count: 0,
        tls_next_proto: [],
        conn_state: Option.none,
        error_log: 0,
        base_context: Option.none,
        conn_context: Option.none,
        http2: Option.none,
        protocols: Option.none,
        disable_client_priority: false,
        closed: false,
        shutdown: false,
        running: false,
        keep_alives: true,
        listener_handle: 0,
        shutdown_callbacks: [],
        shutdown_done: false)
}

function nethttp_mux_as_handler(mux: NethttpServeMux) -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        nethttp_mux_serve_http(mux, writer, req)
    })
}

function nethttp_server_effective_handler(server: NethttpServer) -> NethttpHandler {
    when server.handler is {
        Option.some(value: handler) => { return handler }
        Option.none => { }
    }
    return nethttp_mux_as_handler(nethttp_default_serve_mux())
}

function nethttp_read_request_tls(mutable conn: TlsConn, max_header_bytes: integer, max_body_bytes: integer) -> Result<NethttpRequest, Error> {
    let buffer = bytes.new()
    let mutable header_end = -1
    let mutable content_length = 0
    let mutable chunked = false
    let mutable header_ready = false
    while true {
        if header_ready then {
            if chunked then {
                let parsed = nethttp_parse_request_bytes(buffer)
                when parsed is {
                    Result.ok(value: req) => { return Result.ok(value: req) }
                    Result.error(problem: e) => {
                        if bytes.length(buffer) > max_body_bytes then {
                            return Result.error(problem: nethttp_kind_error(ErrorKind.out_of_range, "http: request body too large"))
                        }
                    }
                }
            } else {
                let needed = header_end + 4 + content_length
                if bytes.length(buffer) >= needed then {
                    let data = bytes.slice(buffer, 0, needed)
                    return nethttp_parse_request_bytes(data)
                }
                if bytes.length(buffer) > max_body_bytes then {
                    return Result.error(problem: nethttp_kind_error(ErrorKind.out_of_range, "http: request body too large"))
                }
            }
        }
        let chunk = nethttp_conn_read(conn.stream, Option.some(value: conn), 65536)
        when chunk is {
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    if bytes.length(buffer) == 0 then {
                        return Result.error(problem: nethttp_io_error("http: EOF"))
                    }
                    if chunked then {
                        return nethttp_parse_request_bytes(buffer)
                    }
                    if header_ready and bytes.length(buffer) >= header_end + 4 + content_length then {
                        return nethttp_parse_request_bytes(bytes.slice(buffer, 0, header_end + 4 + content_length))
                    }
                    return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http: unexpected EOF reading request"))
                }
                bytes.append_bytes(buffer, data)
                if not header_ready then {
                    header_end = nethttp_find_header_end(buffer)
                    if header_end >= 0 then {
                        if header_end + 4 > max_header_bytes then {
                            return Result.error(problem: nethttp_kind_error(ErrorKind.out_of_range, "http: headers exceed the size limit"))
                        }
                        let headers_result = http.inspect_headers(buffer, header_end)
                        when headers_result is {
                            Result.ok(value: headers) => {
                                let cl = nethttp_header_get(headers, "Content-Length")
                                if cl.length() > 0 then {
                                    when parse.integer(cl) is {
                                        Result.ok(value: n) => { content_length = n }
                                        Result.error(problem: e) => {
                                            return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http: invalid Content-Length"))
                                        }
                                    }
                                }
                                let te = strings.to_ascii_lower(nethttp_header_get(headers, "Transfer-Encoding"))
                                if strings.contains(te, "chunked") then { chunked = true }
                                header_ready = true
                            }
                            Result.error(problem: e) => { return Result.error(problem: e) }
                        }
                    }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
}

function nethttp_server_call_state_hook(server: NethttpServer, handle: integer, state: NethttpConnState) {
    when server.conn_state is {
        Option.some(value: hook) => { hook(handle, state) }
        Option.none => { }
    }
}

function nethttp_read_request_buffered(stream: TcpStream, tls_opt: Option<TlsConn>, mutable pending: Bytes, max_header_bytes: integer, max_body_bytes: integer) -> Result<NethttpRequest, Error> {
    while true {
        let total = bytes.length(pending)
        let header_end = nethttp_find_header_end(pending)
        if header_end >= 0 then {
            if header_end + 4 > max_header_bytes then {
                return Result.error(problem: nethttp_kind_error(ErrorKind.out_of_range, "http: headers exceed the size limit"))
            }
            let headers_result = http.inspect_headers(pending, header_end)
            let mutable headers = http.headers()
            when headers_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: h) => { headers = h }
            }
            let framing_result = http.body_framing(headers)
            let mutable framing = HttpFraming(kind: 0, length: 0)
            when framing_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: f) => { framing = f }
            }
            let body_start = header_end + 4
            let mutable needed = -1
            if framing.kind == 0 then {
                needed = body_start
            } else if framing.kind == 1 then {
                if framing.length > max_body_bytes then {
                    return Result.error(problem: nethttp_kind_error(ErrorKind.out_of_range, "http: request body too large"))
                }
                let full = body_start + framing.length
                if bytes.length(pending) >= full then { needed = full }
            } else {
                let scan = nethttp_scan_chunked_end(pending, body_start)
                when scan is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: end_pos) => {
                        if end_pos >= 0 then {
                            if end_pos - body_start > max_body_bytes + 65536 then {
                                return Result.error(problem: nethttp_kind_error(ErrorKind.out_of_range, "http: request body too large"))
                            }
                            needed = end_pos
                        }
                    }
                }
            }
            if needed >= 0 then {
                let request_bytes = bytes.slice(pending, 0, needed)
                let rest = bytes.slice(pending, needed, bytes.length(pending))
                bytes.clear(pending)
                bytes.append_bytes(pending, rest)
                return nethttp_parse_request_bytes(request_bytes)
            }
        } else {
            if total > max_header_bytes then {
                return Result.error(problem: nethttp_kind_error(ErrorKind.out_of_range, "http: headers exceed the size limit"))
            }
        }
        let chunk_result = nethttp_conn_read(stream, tls_opt, 65536)
        when chunk_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then {
                    if bytes.length(pending) == 0 then {
                        return Result.error(problem: nethttp_io_error("http: EOF"))
                    }
                    return Result.error(problem: nethttp_kind_error(ErrorKind.invalid_data, "http: unexpected EOF reading request"))
                }
                bytes.append_bytes(pending, chunk)
            }
        }
    }
    return Result.error(problem: nethttp_io_error("http: request read failed"))
}

function nethttp_server_request_keep_alive(server: NethttpServer, req: NethttpRequest) -> boolean {
    if not server.keep_alives then { return false }
    if req.close then { return false }
    if nethttp_header_token_present(req.header, "Connection", "close") then { return false }
    if req.proto == "HTTP/1.0" then {
        return nethttp_header_token_present(req.header, "Connection", "keep-alive")
    }
    return true
}

function nethttp_server_handle_connection_addr(mutable server: NethttpServer, stream: TcpStream, tls_conn_opt: Option<TlsConn>, peer_text: string, local_text_in: string) {
    nethttp_server_call_state_hook(server, stream.handle, NETHTTP_STATE_NEW)
    let mutable tls_h2 = false
    when tls_conn_opt is {
        Option.some(value: conn) => {
            if conn.state.negotiated_protocol == "h2" then { tls_h2 = true }
        }
        Option.none => { }
    }
    if tls_h2 then {
        let preface = nethttp_h2_read_preface(stream, tls_conn_opt)
        let mutable matched = false
        let mutable leftover = bytes.new()
        when preface is {
            Result.ok(value: pair) => {
                let (ok, rest) = pair
                matched = ok
                leftover = rest
            }
            Result.error(problem: e) => { matched = false }
        }
        if matched then {
            nethttp_h2_server_serve(server, stream, tls_conn_opt, peer_text, local_text_in, leftover)
            return
        }
        nethttp_conn_close(stream, tls_conn_opt)
        nethttp_server_call_state_hook(server, stream.handle, NETHTTP_STATE_CLOSED)
        return
    }
    let mutable is_plain = false
    when tls_conn_opt is {
        Option.none => { is_plain = true }
        Option.some(value: _) => { }
    }
    if is_plain and nethttp_server_allow_h2c(server) then {
        let preface = nethttp_h2_read_preface(stream, Option.none)
        let mutable matched = false
        let mutable leftover = bytes.new()
        when preface is {
            Result.ok(value: pair) => {
                let (ok, rest) = pair
                matched = ok
                leftover = rest
            }
            Result.error(problem: e) => { matched = false }
        }
        if matched then {
            nethttp_h2_server_serve(server, stream, Option.none, peer_text, local_text_in, leftover)
            return
        }
        nethttp_conn_close(stream, Option.none)
        nethttp_server_call_state_hook(server, stream.handle, NETHTTP_STATE_CLOSED)
        return
    }
    let mutable max_header = server.max_header_bytes
    if max_header <= 0 then { max_header = NETHTTP_DEFAULT_MAX_HEADER_BYTES }
    let pending = bytes.new()
    let handler = nethttp_server_effective_handler(server)
    let mutable base_ctx = context.background()
    when server.base_context is {
        Option.some(value: base_fn) => {
            let dummy_ip = IpAddress(text: "0.0.0.0", family: IpFamily.ipv4)
            let dummy_addr = SocketAddress(ip: dummy_ip, port: 0)
            let dummy_listener = TcpListener(handle: server.listener_handle, address: dummy_addr)
            base_ctx = base_fn(dummy_listener)
        }
        Option.none => { }
    }
    let mut_ctx = context.with_value(base_ctx, NETHTTP_SERVER_CONTEXT_KEY, context.text_value("nethttp"))
    let local_ctx = context.with_value(mut_ctx, NETHTTP_LOCAL_ADDR_CONTEXT_KEY, context.text_value(local_text_in))
    let mutable base_req_ctx = local_ctx
    when server.conn_context is {
        Option.some(value: conn_fn) => { base_req_ctx = conn_fn(base_req_ctx, stream.handle) }
        Option.none => { }
    }
    let mutable keep_serving = true
    while keep_serving {
        let request_result = nethttp_read_request_buffered(stream, tls_conn_opt, pending, max_header, 67108864)
        let mutable req = nethttp_blank_request()
        let mutable read_ok = false
        when request_result is {
            Result.ok(value: parsed_req) => { req = parsed_req; read_ok = true }
            Result.error(problem: e) => { read_ok = false }
        }
        if not read_ok then {
            nethttp_conn_close(stream, tls_conn_opt)
            nethttp_server_call_state_hook(server, stream.handle, NETHTTP_STATE_CLOSED)
            return
        }
        req.remote_addr = peer_text
        req.context = base_req_ctx
        let method_is_head = strings.to_ascii_upper(req.method) == "HEAD"
        let mutable writer = nethttp_new_response_writer()
        when tls_conn_opt is {
            Option.some(value: conn) => {
                writer = nethttp_new_tls_stream_writer(conn, method_is_head)
            }
            Option.none => {
                writer = nethttp_new_stream_writer(stream, method_is_head)
            }
        }
        writer.close_after = not nethttp_server_request_keep_alive(server, req)
        writer.http10 = req.proto == "HTTP/1.0"
        if bytes.length(pending) > 0 then { writer.buffered = bytes.copy(pending) }
        writer.full_duplex = true
        nethttp_server_call_state_hook(server, stream.handle, NETHTTP_STATE_ACTIVE)
        let callback = handler.serve
        try {
            callback(writer, req)
        } catch problem {
            if not writer.wrote_header then {
                nethttp_error(writer, "500 Internal Server Error", 500)
            }
        }
        if nethttp_header_token_present(writer.header, "Connection", "close") then {
            writer.close_after = true
        }
        let finished = nethttp_response_writer_finish(writer)
        if writer.hijacked then {
            nethttp_server_call_state_hook(server, stream.handle, NETHTTP_STATE_HIJACKED)
            return
        }
        nethttp_server_call_state_hook(server, stream.handle, NETHTTP_STATE_IDLE)
        let mutable finish_ok = true
        when finished is {
            Result.error(problem: e) => { finish_ok = false }
            Result.ok(value: _) => { }
        }
        if writer.close_after or not finish_ok then {
            keep_serving = false
        }
    }
    nethttp_conn_close(stream, tls_conn_opt)
    nethttp_server_call_state_hook(server, stream.handle, NETHTTP_STATE_CLOSED)
}

function nethttp_server_handle_connection(mutable server: NethttpServer, stream: TcpStream, tls_conn_opt: Option<TlsConn>, peer_text: string) {
    nethttp_server_handle_connection_addr(server, stream, tls_conn_opt, peer_text, peer_text)
}

function nethttp_server_serve_stream(mutable server: NethttpServer, stream: TcpStream, peer_text: string) -> Result<unit, Error> {
    nethttp_server_handle_connection(server, stream, Option.none, peer_text)
    return Result.ok(value: ())
}

function nethttp_server_serve(mutable server: NethttpServer, listener: TcpListener) -> Result<unit, Error> {
    server.running = true
    server.closed = false
    server.shutdown = false
    server.listener_handle = listener.handle
    let local_addr_text = network.address_text(network.listener_address(listener))
    while not server.closed and not server.shutdown {
        let accepted = network.tcp_accept(listener)
        when accepted is {
            Result.ok(value: conn) => {
                let peer_text = network.address_text(conn.peer)
                let accepted_stream = conn.stream
                let mutable server_shared = server
                let worker = function () -> integer {
                    nethttp_server_handle_connection_addr(server_shared, accepted_stream, Option.none, peer_text, local_addr_text)
                    return 0
                }
                let spawned = threadx.spawn(worker)
                when spawned is {
                    Result.ok(value: handle) => {
                        let _ = threadx.detach(handle)
                    }
                    Result.error(problem: spare) => {
                        nethttp_server_handle_connection_addr(server_shared, accepted_stream, Option.none, peer_text, local_addr_text)
                    }
                }
            }
            Result.error(problem: e) => {
                if server.closed or server.shutdown then { break }
                server.running = false
                return Result.error(problem: e)
            }
        }
    }
    server.running = false
    return Result.error(problem: nethttp_err_server_closed())
}

function nethttp_split_listen_addr(addr: string) -> Result<(string, integer), Error> {
    let mutable text = addr
    if text.length() == 0 then { text = ":http" }
    let mutable host = ""
    let mutable port_text = ""
    if text[0] == '[' then {
        let close = strings.find(text, "]")
        when close is {
            Option.some(value: pos) => {
                host = text[from 1 until pos]
                if pos + 1 < text.length() and text[pos + 1] == ':' then {
                    port_text = text[from pos + 2 until text.length()]
                }
            }
            Option.none => { return Result.error(problem: nethttp_invalid("http: invalid listen address")) }
        }
    } else {
        let colon = strings.last_index_char(text, ':')
        when colon is {
            Option.some(value: pos) => {
                host = text[from 0 until pos]
                port_text = text[from pos + 1 until text.length()]
            }
            Option.none => {
                return Result.error(problem: nethttp_invalid("http: missing port in address"))
            }
        }
    }
    let mutable port = 0
    if port_text == "http" or port_text == "https" then {
        if port_text == "http" then { port = 80 } else { port = 443 }
    } else {
        when parse.integer(port_text) is {
            Result.ok(value: p) => { port = p }
            Result.error(problem: e) => { return Result.error(problem: nethttp_invalid("http: invalid listen port")) }
        }
    }
    if port < 0 or port > 65535 then {
        return Result.error(problem: nethttp_invalid("http: invalid listen port"))
    }
    return Result.ok(value: (host, port))
}

function nethttp_listen_tcp(addr: string) -> Result<TcpListener, Error> {
    let parsed = nethttp_split_listen_addr(addr)
    let mutable host = ""
    let mutable port = 0
    when parsed is {
        Result.ok(value: parts) => {
            let (h, p) = parts
            host = h
            port = p
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable address_ip = IpAddress(text: "0.0.0.0", family: IpFamily.ipv4)
    if host.length() == 0 then {
        // Listen on all interfaces.
        address_ip = IpAddress(text: "0.0.0.0", family: IpFamily.ipv4)
    } else {
        let ip_result = network.parse_ip(host)
        when ip_result is {
            Result.ok(value: ip) => { address_ip = ip }
            Result.error(problem: ignored) => {
                let resolved = network.resolve(host, port)
                when resolved is {
                    Result.ok(value: addrs) => {
                        if addrs.length() == 0 then {
                            return Result.error(problem: nethttp_kind_error(ErrorKind.not_found, "http: host resolved to no addresses"))
                        }
                        address_ip = addrs[0].ip
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
        }
    }
    let address_result = network.socket_address(address_ip, port)
    let mutable address = SocketAddress(ip: IpAddress(text: "0.0.0.0", family: IpFamily.ipv4), port: port)
    when address_result is {
        Result.ok(value: a) => { address = a }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return network.tcp_listen(address, 128)
}

function nethttp_server_listen_and_serve(mutable server: NethttpServer) -> Result<unit, Error> {
    let listener_result = nethttp_listen_tcp(server.addr)
    let mutable listener = TcpListener(handle: 0, address: SocketAddress(ip: IpAddress(text: "0.0.0.0", family: IpFamily.ipv4), port: 0))
    when listener_result is {
        Result.ok(value: l) => { listener = l }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return nethttp_server_serve(server, listener)
}

function nethttp_listen_and_serve(addr: string, handler: NethttpHandler) -> Result<unit, Error> {
    let mutable server = nethttp_new_server()
    server.addr = addr
    server.handler = Option.some(value: handler)
    return nethttp_server_listen_and_serve(server)
}

function nethttp_load_tls_config(server: NethttpServer, cert_file: string, key_file: string) -> Result<TlsConfig, Error> {
    let cert_data = filesystem.read_text(cert_file)
    let mutable cert_pem = ""
    when cert_data is {
        Result.ok(value: text) => { cert_pem = text }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let key_data = filesystem.read_text(key_file)
    let mutable key_pem = ""
    when key_data is {
        Result.ok(value: text) => { key_pem = text }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let cert_result = tls.load_x509_key_pair(cert_pem, key_pem)
    when cert_result is {
        Result.ok(value: certificate) => {
            let mutable config = tls.server_config([certificate])
            when server.tls_config is {
                Option.some(value: provided) => {
                    let mutable clone = tls.config_clone(provided)
                    clone.certificates = [certificate]
                    config = clone
                }
                Option.none => { }
            }
            if nethttp_server_h2_enabled(server) then {
                let mutable protos: [string] = []
                protos.push("h2")
                protos.push("http/1.1")
                tls.config_set_next_protos(config, protos)
            }
            return Result.ok(value: config)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function nethttp_server_serve_tls(mutable server: NethttpServer, listener: TcpListener, cert_file: string, key_file: string) -> Result<unit, Error> {
    let config_result = nethttp_load_tls_config(server, cert_file, key_file)
    let mutable config = tls.default_config("")
    when config_result is {
        Result.ok(value: c) => { config = c }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable tls_listener = tls.new_listener(listener, config)
    server.running = true
    server.closed = false
    server.shutdown = false
    server.listener_handle = listener.handle
    let local_addr_text = network.address_text(network.listener_address(listener))
    while not server.closed and not server.shutdown {
        let accepted = tls.listener_accept(tls_listener)
        when accepted is {
            Result.ok(value: tls_conn) => {
                let mutable server_shared = server
                let shared_tls = tls_conn
                let worker = function () -> integer {
                    nethttp_server_handle_connection_addr(server_shared, shared_tls.stream, Option.some(value: shared_tls), "", local_addr_text)
                    return 0
                }
                let spawned = threadx.spawn(worker)
                when spawned is {
                    Result.ok(value: handle) => {
                        let _ = threadx.detach(handle)
                    }
                    Result.error(problem: spare) => {
                        nethttp_server_handle_connection_addr(server_shared, shared_tls.stream, Option.some(value: shared_tls), "", local_addr_text)
                    }
                }
            }
            Result.error(problem: e) => {
                if server.closed or server.shutdown then { break }
                server.running = false
                return Result.error(problem: e)
            }
        }
    }
    server.running = false
    return Result.error(problem: nethttp_err_server_closed())
}

function nethttp_server_listen_and_serve_tls(mutable server: NethttpServer, cert_file: string, key_file: string) -> Result<unit, Error> {
    let listener_result = nethttp_listen_tcp(server.addr)
    let mutable listener = TcpListener(handle: 0, address: SocketAddress(ip: IpAddress(text: "0.0.0.0", family: IpFamily.ipv4), port: 0))
    when listener_result is {
        Result.ok(value: l) => { listener = l }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return nethttp_server_serve_tls(server, listener, cert_file, key_file)
}

function nethttp_serve(listener: TcpListener, handler: NethttpHandler) -> Result<unit, Error> {
    let mutable server = nethttp_new_server()
    server.handler = Option.some(value: handler)
    return nethttp_server_serve(server, listener)
}

function nethttp_serve_tls(listener: TcpListener, handler: NethttpHandler, cert_file: string, key_file: string) -> Result<unit, Error> {
    let mutable server = nethttp_new_server()
    server.handler = Option.some(value: handler)
    return nethttp_server_serve_tls(server, listener, cert_file, key_file)
}

function nethttp_listen_and_serve_tls(addr: string, cert_file: string, key_file: string, handler: NethttpHandler) -> Result<unit, Error> {
    let mutable server = nethttp_new_server()
    server.addr = addr
    server.handler = Option.some(value: handler)
    return nethttp_server_listen_and_serve_tls(server, cert_file, key_file)
}

function nethttp_server_close(mutable server: NethttpServer) -> Result<unit, Error> {
    server.closed = true
    server.shutdown = true
    server.running = false
    if server.listener_handle != 0 then {
        let dummy_ip = IpAddress(text: "0.0.0.0", family: IpFamily.ipv4)
        let dummy = TcpListener(handle: server.listener_handle, address: SocketAddress(ip: dummy_ip, port: 0))
        let _ = network.listener_close(dummy)
        server.listener_handle = 0
    }
    return Result.ok(value: ())
}

function nethttp_server_shutdown(mutable server: NethttpServer, ctx: Context) -> Result<unit, Error> {
    server.shutdown = true
    server.closed = true
    server.running = false
    if server.listener_handle != 0 then {
        let dummy_ip = IpAddress(text: "0.0.0.0", family: IpFamily.ipv4)
        let dummy = TcpListener(handle: server.listener_handle, address: SocketAddress(ip: dummy_ip, port: 0))
        let _ = network.listener_close(dummy)
        server.listener_handle = 0
    }
    let mutable i = 0
    while i < server.shutdown_callbacks.length() {
        let callback = server.shutdown_callbacks[i]
        callback()
        i += 1
    }
    server.shutdown_done = true
    return Result.ok(value: ())
}

function nethttp_server_register_on_shutdown(mutable server: NethttpServer, callback: function() -> unit) {
    server.shutdown_callbacks.push(callback)
}

function nethttp_server_set_keep_alives_enabled(mutable server: NethttpServer, enabled: boolean) {
    server.keep_alives = enabled
}

function nethttp_default_transport() -> NethttpTransport {
    return nethttp_default_transport_record()
}

function nethttp_transport_has_tls_dialer(transport: NethttpTransport) -> boolean {
    when transport.dial_tls_context is {
        Option.some(value: fn) => { return true }
        Option.none => { }
    }
    when transport.dial_tls is {
        Option.some(value: fn) => { return true }
        Option.none => { }
    }
    return false
}

function nethttp_eof_error() -> Error {
    return nethttp_io_error("EOF")
}

function nethttp_new_default_handler() -> NethttpHandler {
    return nethttp_mux_as_handler(nethttp_default_serve_mux())
}

