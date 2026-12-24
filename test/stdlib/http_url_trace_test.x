import bytes
import context
import errors
import gurlx
import http
import httptrace
import neturl
import strings
import testing

function main() {
    // Absolute URL parsing with userinfo, port, dot segments, query and fragment.
    let parsed = neturl.parse("https://alice:secret@example.com:8443/a/../b/c?x=1&y=2#frag")
    when parsed is {
        Result.ok(value: u) => {
            testing.equal(u.scheme, "https")
            testing.equal(u.host, "example.com")
            testing.equal(u.port, 8443)
            testing.equal(u.path, "/a/../b/c")
            testing.equal(u.query, "x=1&y=2")
            testing.equal(u.fragment, "frag")
            testing.is_true(neturl.is_abs(u))
            testing.equal(neturl.hostname(u), "example.com")
            testing.equal(neturl.port_string(u), "8443")
            testing.equal(neturl.request_uri(u), "/a/../b/c?x=1&y=2")
            let redacted = neturl.redacted(u)
            testing.is_true(strings.contains(redacted, "alice:xxxxx@example.com"))
            testing.is_false(strings.contains(redacted, "secret"))
            when u.user is {
                Option.some(value: info) => {
                    testing.equal(gurlx.username(info), "alice")
                    let (password, has_password) = gurlx.password(info)
                    testing.is_true(has_password)
                    testing.equal(password, "secret")
                    testing.equal(gurlx.userinfo_string(info), "alice:secret")
                }
                Option.none => { testing.fail("userinfo missing") }
            }
            // Escaped path/fragment and binary marshaling.
            testing.equal(neturl.escaped_path(u), "/a/../b/c")
            testing.equal(neturl.escaped_fragment(u), "frag")
            let binary = neturl.marshal_binary(u)
            when neturl.unmarshal_binary(binary) is {
                Result.ok(value: u2) => {
                    testing.equal(neturl.url_string(u2), neturl.url_string(u))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Query escaping/unescaping.
    let escaped = neturl.query_escape("a b&c=d")
    testing.equal(escaped, "a+b%26c%3Dd")
    when neturl.query_unescape(escaped) is {
        Result.ok(value: text) => { testing.equal(text, "a b&c=d") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_error(neturl.query_unescape("%zz")))
    testing.equal(neturl.escape_path("a b/c"), "a%20b/c")
    when neturl.unescape_component("a%20b%2Fc") is {
        Result.ok(value: text2) => { testing.equal(text2, "a b/c") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Force query and omit host accessors.
    when neturl.parse("http://example.com/path?") is {
        Result.ok(value: u) => {
            testing.is_true(u.force_query)
            testing.equal(neturl.url_string(u), "http://example.com/path?")
            let no_host = neturl.url_with_omit_host(u, true)
            testing.is_true(no_host.omit_host)
            let forced = neturl.url_with_force_query(u, false)
            testing.is_false(forced.force_query)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Relative reference resolution.
    when neturl.parse("http://example.com/a/b/c") is {
        Result.ok(value: base) => {
            when neturl.parse_url(base, "../x?q=1") is {
                Result.ok(value: resolved) => {
                    testing.equal(neturl.url_string(resolved), "http://example.com/a/x?q=1")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when neturl.parse_url(base, "//other.example/y") is {
                Result.ok(value: resolved2) => {
                    testing.equal(neturl.url_string(resolved2), "http://other.example/y")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when neturl.parse_url(base, "#section") is {
                Result.ok(value: resolved3) => {
                    testing.equal(resolved3.path, "/a/b/c")
                    testing.equal(resolved3.fragment, "section")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Request URI parsing and invalid URLs.
    when neturl.parse_request_uri("/path?x=1") is {
        Result.ok(value: ru) => {
            testing.equal(ru.path, "/path")
            testing.equal(ru.query, "x=1")
            testing.equal(ru.scheme, "")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_error(neturl.parse("http://example.com/%zz")))
    testing.is_true(errors.is_error(neturl.parse("http://example.com:notaport/")))
    // URL error model.
    let url_err = neturl.error_new("Get", "http://example.com", "dial failed")
    testing.equal(neturl.error_op(url_err), "Get")
    testing.equal(neturl.error_url(url_err), "http://example.com")
    testing.is_false(neturl.error_temporary(url_err))
    testing.is_false(neturl.error_timeout(url_err))
    testing.equal(gurlx.url_error_error(url_err), "Get \"http://example.com\": dial failed")
    testing.equal(gurlx.url_error_unwrap(url_err), "dial failed")
    let esc_err = gurlx.escape_error_new("invalid URL escape")
    testing.equal(gurlx.escape_error_error(esc_err), "invalid URL escape")
    let host_err = gurlx.invalid_host_error_new("invalid host")
    testing.equal(gurlx.invalid_host_error_error(host_err), "invalid host")

    // httptrace hooks, composition, and context storage.
    let mutable events: [string] = []
    let mutable trace1 = httptrace.new_client_trace()
    trace1.connect_start = Option.some(value: function (network_name: string, address: string) -> unit {
        events.push("connect_start:" + address)
    })
    trace1.got_conn = Option.some(value: function (info: HttptraceGotConnInfo) -> unit {
        events.push("got_conn:reused=" + string(info.reused))
    })
    trace1.wrote_request = Option.some(value: function (info: HttptraceWroteRequestInfo) -> unit {
        events.push("wrote_request")
    })
    let mutable trace2 = httptrace.new_client_trace()
    trace2.wrote_headers = Option.some(value: function () -> unit {
        events.push("wrote_headers")
    })
    let composed = httptrace.compose(trace2, trace1)
    let ctx = httptrace.with_client_trace(context.background(), composed)
    when httptrace.context_client_trace(ctx) is {
        Option.some(value: found) => {
            httptrace.connect_start(found, "tcp", "127.0.0.1:80")
            httptrace.wrote_headers(found)
            let info = HttptraceGotConnInfo(conn: 1, idle_time: Duration(nanoseconds: 0), reused: true, was_idle: false)
            httptrace.got_conn(found, info)
            httptrace.wrote_request(found, HttptraceWroteRequestInfo(err: Option.none))
        }
        Option.none => { testing.fail("trace missing from context") }
    }
    testing.equal(events.length(), 4)
    testing.equal(events[0], "connect_start:127.0.0.1:80")
    testing.equal(events[1], "wrote_headers")
    testing.equal(events[2], "got_conn:reused=true")
    testing.equal(events[3], "wrote_request")
    // DNS and TLS hook info records.
    let dns_start = HttptraceDnsStartInfo(host: "example.com")
    testing.equal(dns_start.host, "example.com")
    let dns_done = HttptraceDnsDoneInfo(addrs: [], coalesced: false, err: Option.none)
    testing.is_false(dns_done.coalesced)
    let explicit_trace = httptrace.new_client_trace()
    let explicit_ctx = httptrace.with_client_trace(context.background(), explicit_trace)
    when httptrace.context_client_trace(explicit_ctx) is {
        Option.some(value: value) => { }
        Option.none => { testing.fail("explicit trace missing") }
    }
}
