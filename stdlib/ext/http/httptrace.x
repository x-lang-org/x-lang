// X standard library: Go net/http/httptrace compatibility (module httptrace)
//
// ClientTrace holds optional hooks for the phases of a client HTTP request.
// WithClientTrace installs a trace in a context.Context value (backed by a
// module registry keyed by an integer token), composing with any existing
// trace; ContextClientTrace retrieves it.  The httptrace_* hook helpers are
// invoked by the nethttp transport/client at the corresponding phases and
// safely do nothing for unset hooks.

module httptrace

import context
import errors
import http
import network
import time
import tls

record HttptraceDnsStartInfo {
    host: string,
}

record HttptraceDnsDoneInfo {
    addrs: [SocketAddress],
    coalesced: boolean,
    err: Option<Error>,
}

record HttptraceGotConnInfo {
    conn: integer,
    idle_time: Duration,
    reused: boolean,
    was_idle: boolean,
}

record HttptraceWroteRequestInfo {
    err: Option<Error>,
}

record HttptraceClientTrace {
    connect_start: Option<function(string, string) -> unit>,
    connect_done: Option<function(string, string, Option<Error>) -> unit>,
    dns_start: Option<function(HttptraceDnsStartInfo) -> unit>,
    dns_done: Option<function(HttptraceDnsDoneInfo) -> unit>,
    get_conn: Option<function(string) -> unit>,
    got_100_continue: Option<function() -> unit>,
    got_1xx_response: Option<function(integer, HttpHeaders) -> unit>,
    got_conn: Option<function(HttptraceGotConnInfo) -> unit>,
    got_first_response_byte: Option<function() -> unit>,
    put_idle_conn: Option<function(Option<Error>) -> unit>,
    tls_handshake_start: Option<function() -> unit>,
    tls_handshake_done: Option<function(TlsConnectionState, Option<Error>) -> unit>,
    wait_100_continue: Option<function() -> unit>,
    wrote_header_field: Option<function(string, [string]) -> unit>,
    wrote_headers: Option<function() -> unit>,
    wrote_request: Option<function(HttptraceWroteRequestInfo) -> unit>,
}

record HttptraceRegistry {
    traces: {integer: HttptraceClientTrace},
    next_id: integer,
}

constant HTTPTRACE_REGISTRY = HttptraceRegistry(traces: {}, next_id: 1)
constant HTTPTRACE_CONTEXT_KEY = "net/http/httptrace.ClientTrace"

function httptrace_new_client_trace() -> HttptraceClientTrace {
    return HttptraceClientTrace(
        connect_start: Option.none,
        connect_done: Option.none,
        dns_start: Option.none,
        dns_done: Option.none,
        get_conn: Option.none,
        got_100_continue: Option.none,
        got_1xx_response: Option.none,
        got_conn: Option.none,
        got_first_response_byte: Option.none,
        put_idle_conn: Option.none,
        tls_handshake_start: Option.none,
        tls_handshake_done: Option.none,
        wait_100_continue: Option.none,
        wrote_header_field: Option.none,
        wrote_headers: Option.none,
        wrote_request: Option.none)
}

function httptrace_registry_put(mutable registry: HttptraceRegistry, trace: HttptraceClientTrace) -> integer {
    let id = registry.next_id
    registry.next_id = id + 1
    registry.traces[id] = trace
    return id
}

function httptrace_register(trace: HttptraceClientTrace) -> integer {
    return httptrace_registry_put(HTTPTRACE_REGISTRY, trace)
}

function httptrace_lookup(id: integer) -> Option<HttptraceClientTrace> {
    if id in HTTPTRACE_REGISTRY.traces then {
        return Option.some(value: HTTPTRACE_REGISTRY.traces[id])
    }
    return Option.none
}

function httptrace_compose(new_trace: HttptraceClientTrace, old_trace: HttptraceClientTrace) -> HttptraceClientTrace {
    let mutable connect_start: Option<function(string, string) -> unit> = Option.none
    when new_trace.connect_start is {
        Option.some(value: nf) => {
            when old_trace.connect_start is {
                Option.some(value: of) => {
                    connect_start = Option.some(value: function (a: string, b: string) -> unit { nf(a, b); of(a, b) })
                }
                Option.none => { connect_start = Option.some(value: nf) }
            }
        }
        Option.none => { connect_start = old_trace.connect_start }
    }
    let mutable connect_done: Option<function(string, string, Option<Error>) -> unit> = Option.none
    when new_trace.connect_done is {
        Option.some(value: nf) => {
            when old_trace.connect_done is {
                Option.some(value: of) => {
                    connect_done = Option.some(value: function (a: string, b: string, e: Option<Error>) -> unit { nf(a, b, e); of(a, b, e) })
                }
                Option.none => { connect_done = Option.some(value: nf) }
            }
        }
        Option.none => { connect_done = old_trace.connect_done }
    }
    let mutable dns_start: Option<function(HttptraceDnsStartInfo) -> unit> = Option.none
    when new_trace.dns_start is {
        Option.some(value: nf) => {
            when old_trace.dns_start is {
                Option.some(value: of) => {
                    dns_start = Option.some(value: function (i: HttptraceDnsStartInfo) -> unit { nf(i); of(i) })
                }
                Option.none => { dns_start = Option.some(value: nf) }
            }
        }
        Option.none => { dns_start = old_trace.dns_start }
    }
    let mutable dns_done: Option<function(HttptraceDnsDoneInfo) -> unit> = Option.none
    when new_trace.dns_done is {
        Option.some(value: nf) => {
            when old_trace.dns_done is {
                Option.some(value: of) => {
                    dns_done = Option.some(value: function (i: HttptraceDnsDoneInfo) -> unit { nf(i); of(i) })
                }
                Option.none => { dns_done = Option.some(value: nf) }
            }
        }
        Option.none => { dns_done = old_trace.dns_done }
    }
    let mutable get_conn: Option<function(string) -> unit> = Option.none
    when new_trace.get_conn is {
        Option.some(value: nf) => {
            when old_trace.get_conn is {
                Option.some(value: of) => {
                    get_conn = Option.some(value: function (s: string) -> unit { nf(s); of(s) })
                }
                Option.none => { get_conn = Option.some(value: nf) }
            }
        }
        Option.none => { get_conn = old_trace.get_conn }
    }
    let mutable got_100_continue: Option<function() -> unit> = Option.none
    when new_trace.got_100_continue is {
        Option.some(value: nf) => {
            when old_trace.got_100_continue is {
                Option.some(value: of) => {
                    got_100_continue = Option.some(value: function () -> unit { nf(); of() })
                }
                Option.none => { got_100_continue = Option.some(value: nf) }
            }
        }
        Option.none => { got_100_continue = old_trace.got_100_continue }
    }
    let mutable got_1xx_response: Option<function(integer, HttpHeaders) -> unit> = Option.none
    when new_trace.got_1xx_response is {
        Option.some(value: nf) => {
            when old_trace.got_1xx_response is {
                Option.some(value: of) => {
                    got_1xx_response = Option.some(value: function (code: integer, h: HttpHeaders) -> unit { nf(code, h); of(code, h) })
                }
                Option.none => { got_1xx_response = Option.some(value: nf) }
            }
        }
        Option.none => { got_1xx_response = old_trace.got_1xx_response }
    }
    let mutable got_conn: Option<function(HttptraceGotConnInfo) -> unit> = Option.none
    when new_trace.got_conn is {
        Option.some(value: nf) => {
            when old_trace.got_conn is {
                Option.some(value: of) => {
                    got_conn = Option.some(value: function (i: HttptraceGotConnInfo) -> unit { nf(i); of(i) })
                }
                Option.none => { got_conn = Option.some(value: nf) }
            }
        }
        Option.none => { got_conn = old_trace.got_conn }
    }
    let mutable got_first_response_byte: Option<function() -> unit> = Option.none
    when new_trace.got_first_response_byte is {
        Option.some(value: nf) => {
            when old_trace.got_first_response_byte is {
                Option.some(value: of) => {
                    got_first_response_byte = Option.some(value: function () -> unit { nf(); of() })
                }
                Option.none => { got_first_response_byte = Option.some(value: nf) }
            }
        }
        Option.none => { got_first_response_byte = old_trace.got_first_response_byte }
    }
    let mutable put_idle_conn: Option<function(Option<Error>) -> unit> = Option.none
    when new_trace.put_idle_conn is {
        Option.some(value: nf) => {
            when old_trace.put_idle_conn is {
                Option.some(value: of) => {
                    put_idle_conn = Option.some(value: function (e: Option<Error>) -> unit { nf(e); of(e) })
                }
                Option.none => { put_idle_conn = Option.some(value: nf) }
            }
        }
        Option.none => { put_idle_conn = old_trace.put_idle_conn }
    }
    let mutable tls_handshake_start: Option<function() -> unit> = Option.none
    when new_trace.tls_handshake_start is {
        Option.some(value: nf) => {
            when old_trace.tls_handshake_start is {
                Option.some(value: of) => {
                    tls_handshake_start = Option.some(value: function () -> unit { nf(); of() })
                }
                Option.none => { tls_handshake_start = Option.some(value: nf) }
            }
        }
        Option.none => { tls_handshake_start = old_trace.tls_handshake_start }
    }
    let mutable tls_handshake_done: Option<function(TlsConnectionState, Option<Error>) -> unit> = Option.none
    when new_trace.tls_handshake_done is {
        Option.some(value: nf) => {
            when old_trace.tls_handshake_done is {
                Option.some(value: of) => {
                    tls_handshake_done = Option.some(value: function (s: TlsConnectionState, e: Option<Error>) -> unit { nf(s, e); of(s, e) })
                }
                Option.none => { tls_handshake_done = Option.some(value: nf) }
            }
        }
        Option.none => { tls_handshake_done = old_trace.tls_handshake_done }
    }
    let mutable wait_100_continue: Option<function() -> unit> = Option.none
    when new_trace.wait_100_continue is {
        Option.some(value: nf) => {
            when old_trace.wait_100_continue is {
                Option.some(value: of) => {
                    wait_100_continue = Option.some(value: function () -> unit { nf(); of() })
                }
                Option.none => { wait_100_continue = Option.some(value: nf) }
            }
        }
        Option.none => { wait_100_continue = old_trace.wait_100_continue }
    }
    let mutable wrote_header_field: Option<function(string, [string]) -> unit> = Option.none
    when new_trace.wrote_header_field is {
        Option.some(value: nf) => {
            when old_trace.wrote_header_field is {
                Option.some(value: of) => {
                    wrote_header_field = Option.some(value: function (k: string, v: [string]) -> unit { nf(k, v); of(k, v) })
                }
                Option.none => { wrote_header_field = Option.some(value: nf) }
            }
        }
        Option.none => { wrote_header_field = old_trace.wrote_header_field }
    }
    let mutable wrote_headers: Option<function() -> unit> = Option.none
    when new_trace.wrote_headers is {
        Option.some(value: nf) => {
            when old_trace.wrote_headers is {
                Option.some(value: of) => {
                    wrote_headers = Option.some(value: function () -> unit { nf(); of() })
                }
                Option.none => { wrote_headers = Option.some(value: nf) }
            }
        }
        Option.none => { wrote_headers = old_trace.wrote_headers }
    }
    let mutable wrote_request: Option<function(HttptraceWroteRequestInfo) -> unit> = Option.none
    when new_trace.wrote_request is {
        Option.some(value: nf) => {
            when old_trace.wrote_request is {
                Option.some(value: of) => {
                    wrote_request = Option.some(value: function (i: HttptraceWroteRequestInfo) -> unit { nf(i); of(i) })
                }
                Option.none => { wrote_request = Option.some(value: nf) }
            }
        }
        Option.none => { wrote_request = old_trace.wrote_request }
    }
    return HttptraceClientTrace(
        connect_start: connect_start,
        connect_done: connect_done,
        dns_start: dns_start,
        dns_done: dns_done,
        get_conn: get_conn,
        got_100_continue: got_100_continue,
        got_1xx_response: got_1xx_response,
        got_conn: got_conn,
        got_first_response_byte: got_first_response_byte,
        put_idle_conn: put_idle_conn,
        tls_handshake_start: tls_handshake_start,
        tls_handshake_done: tls_handshake_done,
        wait_100_continue: wait_100_continue,
        wrote_header_field: wrote_header_field,
        wrote_headers: wrote_headers,
        wrote_request: wrote_request)
}

function httptrace_with_client_trace(ctx: Context, trace: HttptraceClientTrace) -> Context {
    let mutable combined = trace
    let existing = httptrace_context_client_trace(ctx)
    when existing is {
        Option.some(value: old_trace) => {
            combined = httptrace_compose(trace, old_trace)
        }
        Option.none => { }
    }
    let id = httptrace_register(combined)
    return context.with_value(ctx, HTTPTRACE_CONTEXT_KEY, context.integer_value(id))
}

function httptrace_context_client_trace(ctx: Context) -> Option<HttptraceClientTrace> {
    let found = context.value(ctx, HTTPTRACE_CONTEXT_KEY)
    when found is {
        Option.some(value: stored) => {
            if stored.kind == "integer" then {
                return httptrace_lookup(stored.integer_value)
            }
        }
        Option.none => { }
    }
    return Option.none
}

// ---- hook invocation helpers used by nethttp ----

function httptrace_connect_start(trace: HttptraceClientTrace, network_name: string, address: string) {
    when trace.connect_start is {
        Option.some(value: hook) => { hook(network_name, address) }
        Option.none => { }
    }
}

function httptrace_connect_done(trace: HttptraceClientTrace, network_name: string, address: string, err: Option<Error>) {
    when trace.connect_done is {
        Option.some(value: hook) => { hook(network_name, address, err) }
        Option.none => { }
    }
}

function httptrace_dns_start(trace: HttptraceClientTrace, host: string) {
    let info = HttptraceDnsStartInfo(host: host)
    when trace.dns_start is {
        Option.some(value: hook) => { hook(info) }
        Option.none => { }
    }
}

function httptrace_dns_done(trace: HttptraceClientTrace, addrs: [SocketAddress], coalesced: boolean, err: Option<Error>) {
    let info = HttptraceDnsDoneInfo(addrs: addrs, coalesced: coalesced, err: err)
    when trace.dns_done is {
        Option.some(value: hook) => { hook(info) }
        Option.none => { }
    }
}

function httptrace_get_conn(trace: HttptraceClientTrace, host_port: string) {
    when trace.get_conn is {
        Option.some(value: hook) => { hook(host_port) }
        Option.none => { }
    }
}

function httptrace_got_conn(trace: HttptraceClientTrace, info: HttptraceGotConnInfo) {
    when trace.got_conn is {
        Option.some(value: hook) => { hook(info) }
        Option.none => { }
    }
}

function httptrace_got_100_continue(trace: HttptraceClientTrace) {
    when trace.got_100_continue is {
        Option.some(value: hook) => { hook() }
        Option.none => { }
    }
}

function httptrace_got_1xx_response(trace: HttptraceClientTrace, code: integer, header: HttpHeaders) {
    when trace.got_1xx_response is {
        Option.some(value: hook) => { hook(code, header) }
        Option.none => { }
    }
}

function httptrace_got_first_response_byte(trace: HttptraceClientTrace) {
    when trace.got_first_response_byte is {
        Option.some(value: hook) => { hook() }
        Option.none => { }
    }
}

function httptrace_put_idle_conn(trace: HttptraceClientTrace, err: Option<Error>) {
    when trace.put_idle_conn is {
        Option.some(value: hook) => { hook(err) }
        Option.none => { }
    }
}

function httptrace_tls_handshake_start(trace: HttptraceClientTrace) {
    when trace.tls_handshake_start is {
        Option.some(value: hook) => { hook() }
        Option.none => { }
    }
}

function httptrace_tls_handshake_done(trace: HttptraceClientTrace, state: TlsConnectionState, err: Option<Error>) {
    when trace.tls_handshake_done is {
        Option.some(value: hook) => { hook(state, err) }
        Option.none => { }
    }
}

function httptrace_wait_100_continue(trace: HttptraceClientTrace) {
    when trace.wait_100_continue is {
        Option.some(value: hook) => { hook() }
        Option.none => { }
    }
}

function httptrace_wrote_header_field(trace: HttptraceClientTrace, key: string, values: [string]) {
    when trace.wrote_header_field is {
        Option.some(value: hook) => { hook(key, values) }
        Option.none => { }
    }
}

function httptrace_wrote_headers(trace: HttptraceClientTrace) {
    when trace.wrote_headers is {
        Option.some(value: hook) => { hook() }
        Option.none => { }
    }
}

function httptrace_wrote_request(trace: HttptraceClientTrace, err: Option<Error>) {
    let info = HttptraceWroteRequestInfo(err: err)
    when trace.wrote_request is {
        Option.some(value: hook) => { hook(info) }
        Option.none => { }
    }
}
