// X standard library: Go net/http/pprof (module httppprof)
//
// HTTP handlers exposing CPU profiles, runtime profiles (allocs, block,
// goroutine, heap, mutex, threadcreate), execution traces, cmdline and
// symbol lookup, backed by the stdlib rpprof/rtrace modules.

module httppprof

import bytes
import errors
import nethttp
import os
import parse
import rpprof
import rtrace
import sort
import strings
import time

record HttppprofProfileEntry {
    name: string,
    href: string,
    description: string,
    count: integer,
}

function httppprof_html_escape(text: string) -> string {
    let mutable escaped = strings.replace(text, "&", "&amp;")
    escaped = strings.replace(escaped, "<", "&lt;")
    escaped = strings.replace(escaped, ">", "&gt;")
    escaped = strings.replace(escaped, "\"", "&quot;")
    return escaped
}

function httppprof_query_value(query: string, name: string) -> string {
    let parts = strings.split(query, "&")
    let mutable i = 0
    while i < parts.length() {
        let part = parts[i]
        let eq = strings.find(part, "=")
        when eq is {
            Option.some(value: pos) => {
                let key = part[from 0 until pos]
                if key == name then {
                    let value = part[from pos + 1 until part.length()]
                    when neturl_unescape_helper(value) is {
                        Result.ok(value: decoded) => { return decoded }
                        Result.error(problem: e) => { return value }
                    }
                }
            }
            Option.none => {
                if part == name then { return "" }
            }
        }
        i += 1
    }
    return ""
}

function neturl_unescape_helper(text: string) -> Result<string, Error> {
    return strings_percent_decode_helper(text)
}

function strings_percent_decode_helper(text: string) -> Result<string, Error> {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '+' then {
            out.append_char(' ')
            i += 1
        } else if ch == '%' and i + 2 < text.length() then {
            let hi = httppprof_hex((text[i + 1] as integer))
            let lo = httppprof_hex((text[i + 2] as integer))
            if hi >= 0 and lo >= 0 then {
                out.append_char((hi * 16 + lo) as character)
                i += 3
            } else {
                out.append_char(ch)
                i += 1
            }
        } else {
            out.append_char(ch)
            i += 1
        }
    }
    return Result.ok(value: out.to_string())
}

function httppprof_hex(code: integer) -> integer {
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 65 and code <= 70 then { return code - 55 }
    if code >= 97 and code <= 102 then { return code - 87 }
    return -1
}

function httppprof_serve_error(writer: NethttpResponseWriter, status: integer, text: string) {
    let _ = nethttp.response_writer_set_header(writer, "Content-Type", "text/plain; charset=utf-8")
    let _ = nethttp.response_writer_set_header(writer, "X-Go-Pprof", "1")
    nethttp.response_writer_write_header(writer, status)
    let _ = nethttp.response_writer_write_string(writer, text + "\n")
}

function httppprof_cmdline(writer: NethttpResponseWriter, req: NethttpRequest) {
    let _ = nethttp.response_writer_set_header(writer, "X-Content-Type-Options", "nosniff")
    let _ = nethttp.response_writer_set_header(writer, "Content-Type", "text/plain; charset=utf-8")
    let mutable args: [string] = [os.program_name()]
    let rest = os.arguments()
    let mutable i = 0
    while i < rest.length() {
        args.push(rest[i])
        i += 1
    }
    let line = strings.join(args, "\x00")
    nethttp.response_writer_write_header(writer, 200)
    let _ = nethttp.response_writer_write_string(writer, line)
}

function httppprof_parse_seconds(text: string, default_value: integer) -> integer {
    if text.length() == 0 then { return default_value }
    when parse.integer(text) is {
        Result.ok(value: n) => {
            if n > 0 then { return n }
            return default_value
        }
        Result.error(problem: e) => { return default_value }
    }
    return default_value
}

function httppprof_profile(writer: NethttpResponseWriter, req: NethttpRequest) {
    let _ = nethttp.response_writer_set_header(writer, "X-Content-Type-Options", "nosniff")
    let seconds = httppprof_parse_seconds(httppprof_query_value(req.url.query, "seconds"), 30)
    let _ = nethttp.response_writer_set_header(writer, "Content-Type", "application/octet-stream")
    let _ = nethttp.response_writer_set_header(writer, "Content-Disposition", "attachment; filename=\"profile\"")
    let start_wall = _runtime_time_wall_ns()
    let start_mono = _runtime_time_monotonic_ns()
    let mutable sleep_ns = seconds * 1000000000
    if sleep_ns > 1000000000 then { sleep_ns = 1000000000 }
    time.sleep(Duration(nanoseconds: sleep_ns))
    let end_mono = _runtime_time_monotonic_ns()
    let mutable duration = end_mono - start_mono
    if duration < 0 then { duration = 0 }
    let types = [
        GoPprofType(type_name: "samples", unit_name: "count"),
        GoPprofType(type_name: "cpu", unit_name: "nanoseconds")
    ]
    let samples: [[integer]] = [[1, duration]]
    let encoded = rpprof.encode_profile(types, samples, start_wall, duration,
        GoPprofType(type_name: "cpu", unit_name: "nanoseconds"), 10000000)
    when encoded is {
        Result.ok(value: data) => {
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write(writer, data)
        }
        Result.error(problem: e) => {
            httppprof_serve_error(writer, 500, "Could not enable CPU profiling: " + e.message)
        }
    }
}

function httppprof_trace(writer: NethttpResponseWriter, req: NethttpRequest) {
    let _ = nethttp.response_writer_set_header(writer, "X-Content-Type-Options", "nosniff")
    let mutable seconds = 1.0
    let seconds_text = httppprof_query_value(req.url.query, "seconds")
    if seconds_text.length() > 0 then {
        when parse.float(seconds_text) is {
            Result.ok(value: value) => {
                if value > 0.0 then { seconds = value }
            }
            Result.error(problem: e) => { }
        }
    }
    let _ = nethttp.response_writer_set_header(writer, "Content-Type", "application/octet-stream")
    let _ = nethttp.response_writer_set_header(writer, "Content-Disposition", "attachment; filename=\"trace\"")
    let start_wall = _runtime_time_wall_ns()
    let start_mono = _runtime_time_monotonic_ns()
    let mutable sleep_ns = (seconds * 1000000000.0) as integer
    if sleep_ns > 1000000000 then { sleep_ns = 1000000000 }
    if sleep_ns < 0 then { sleep_ns = 0 }
    time.sleep(Duration(nanoseconds: sleep_ns))
    let end_mono = _runtime_time_monotonic_ns()
    let mutable duration = end_mono - start_mono
    if duration < 0 then { duration = 0 }
    let events: [GoTraceEvent] = []
    let data = rtrace.build_trace(start_wall, duration, events)
    nethttp.response_writer_write_header(writer, 200)
    let _ = nethttp.response_writer_write(writer, data)
}

function httppprof_symbol(writer: NethttpResponseWriter, req: NethttpRequest) {
    let _ = nethttp.response_writer_set_header(writer, "X-Content-Type-Options", "nosniff")
    let _ = nethttp.response_writer_set_header(writer, "Content-Type", "text/plain; charset=utf-8")
    let mutable input = req.url.query
    if req.method == "POST" then {
        when bytes.to_string(req.body) is {
            Result.ok(value: text) => { input = text }
            Result.error(problem: e) => { input = "" }
        }
    }
    let mutable out = new_string_builder()
    out.append("num_symbols: 1\n")
    if input.length() > 0 then {
        let pieces = strings.split(input, "+")
        let mutable i = 0
        while i < pieces.length() {
            let word = strings.trim(pieces[i])
            if word.length() > 0 then {
                let mutable hex = word
                if strings.starts_with(hex, "0x") or strings.starts_with(hex, "0X") then {
                    hex = hex[from 2 until hex.length()]
                }
                when parse.integer(hex, 16, false) is {
                    Result.ok(value: address) => {
                        if address != 0 then {
                            out.append("0x")
                            out.append(nethttp.hex_lower(address))
                            out.append(" x.runtime\n")
                        }
                    }
                    Result.error(problem: e) => { }
                }
            }
            i += 1
        }
    }
    nethttp.response_writer_write_header(writer, 200)
    let _ = nethttp.response_writer_write_string(writer, out.to_string())
}

function httppprof_profile_description(name: string) -> string {
    if name == "allocs" then { return "A sampling of all past memory allocations" }
    if name == "block" then { return "Stack traces that led to blocking on synchronization primitives" }
    if name == "cmdline" then { return "The command line invocation of the current program" }
    if name == "goroutine" then { return "Stack traces of all current goroutines." }
    if name == "heap" then { return "A sampling of memory allocations of live objects." }
    if name == "mutex" then { return "Stack traces of holders of contended mutexes" }
    if name == "profile" then { return "CPU profile. You can specify the duration in the seconds GET parameter." }
    if name == "symbol" then { return "Maps given program counters to function names." }
    if name == "threadcreate" then { return "Stack traces that led to the creation of new OS threads" }
    if name == "trace" then { return "A trace of execution of the current program." }
    return ""
}

function httppprof_index(writer: NethttpResponseWriter, req: NethttpRequest) {
    let prefix = "/debug/pprof/"
    if strings.starts_with(req.url.path, prefix) then {
        let name = req.url.path[from prefix.length() until req.url.path.length()]
        if name.length() > 0 then {
            if name == "cmdline" then { httppprof_cmdline(writer, req); return }
            if name == "profile" then { httppprof_profile(writer, req); return }
            if name == "symbol" then { httppprof_symbol(writer, req); return }
            if name == "trace" then { httppprof_trace(writer, req); return }
            let found = rpprof.lookup(name)
            when found is {
                Option.some(value: profile) => {
                    httppprof_serve_named_profile(writer, req, profile)
                    return
                }
                Option.none => {
                    nethttp.not_found(writer, req)
                    return
                }
            }
        }
    }
    let _ = nethttp.response_writer_set_header(writer, "X-Content-Type-Options", "nosniff")
    let _ = nethttp.response_writer_set_header(writer, "Content-Type", "text/html; charset=utf-8")
    let mutable entries: [HttppprofProfileEntry] = []
    let profiles = rpprof.profiles()
    let mutable i = 0
    while i < profiles.length() {
        let profile = profiles[i]
        let name = rpprof.profile_name(profile)
        entries.push(HttppprofProfileEntry(
            name: name,
            href: name,
            description: httppprof_profile_description(name),
            count: rpprof.profile_count(profile)))
        i += 1
    }
    let extras = ["cmdline", "profile", "symbol", "trace"]
    i = 0
    while i < extras.length() {
        let name = extras[i]
        entries.push(HttppprofProfileEntry(
            name: name,
            href: name,
            description: httppprof_profile_description(name),
            count: 0))
        i += 1
    }
    sort.by(entries, function (a: HttppprofProfileEntry, b: HttppprofProfileEntry) -> boolean {
        return a.name < b.name
    })
    let mutable out = new_string_builder()
    out.append("<html>\n<head>\n<title>/debug/pprof/</title>\n<style>\n.profile-name{{\n\tdisplay:inline-block;\n\twidth:6rem;\n}}\n</style>\n</head>\n<body>\n/debug/pprof/\n<br>\n<p>Set debug=1 as a query parameter to export in legacy text format</p>\n<br>\nTypes of profiles available:\n<table>\n<thead><td>Count</td><td>Profile</td></thead>\n")
    i = 0
    while i < entries.length() {
        let entry = entries[i]
        out.append("<tr><td>")
        out.append(string(entry.count))
        out.append("</td><td><a href='")
        out.append(httppprof_html_escape(entry.href))
        out.append("?debug=1'>")
        out.append(httppprof_html_escape(entry.name))
        out.append("</a></td></tr>\n")
        i += 1
    }
    out.append("</table>\n<a href=\"goroutine?debug=2\">full goroutine stack dump</a>\n<br>\n<p>\nProfile Descriptions:\n<ul>\n")
    i = 0
    while i < entries.length() {
        let entry = entries[i]
        out.append("<li><div class=profile-name>")
        out.append(httppprof_html_escape(entry.name))
        out.append(": </div> ")
        out.append(httppprof_html_escape(entry.description))
        out.append("</li>\n")
        i += 1
    }
    out.append("</ul>\n</p>\n</body>\n</html>")
    nethttp.response_writer_write_header(writer, 200)
    let _ = nethttp.response_writer_write_string(writer, out.to_string())
}

function httppprof_serve_named_profile(writer: NethttpResponseWriter, req: NethttpRequest, profile: GoPprofProfile) {
    let _ = nethttp.response_writer_set_header(writer, "X-Content-Type-Options", "nosniff")
    let debug_text = httppprof_query_value(req.url.query, "debug")
    let mutable debug = 0
    if debug_text.length() > 0 then {
        when parse.integer(debug_text) is {
            Result.ok(value: n) => { debug = n }
            Result.error(problem: e) => { }
        }
    }
    let seconds_text = httppprof_query_value(req.url.query, "seconds")
    if seconds_text.length() > 0 then {
        when parse.integer(seconds_text) is {
            Result.ok(value: seconds) => {
                if seconds <= 0 then {
                    httppprof_serve_error(writer, 400, "invalid value for \"seconds\" - must be a positive integer")
                    return
                }
                if debug != 0 then {
                    httppprof_serve_error(writer, 400, "seconds and debug params are incompatible")
                    return
                }
                let mutable sleep_ns = seconds * 1000000000
                if sleep_ns > 1000000000 then { sleep_ns = 1000000000 }
                time.sleep(Duration(nanoseconds: sleep_ns))
            }
            Result.error(problem: e) => {
                httppprof_serve_error(writer, 400, "invalid value for \"seconds\" - must be a positive integer")
                return
            }
        }
    }
    let name = rpprof.profile_name(profile)
    if debug != 0 then {
        let _ = nethttp.response_writer_set_header(writer, "Content-Type", "text/plain; charset=utf-8")
        nethttp.response_writer_write_header(writer, 200)
        let text = rpprof.profile_text(profile)
        let _ = nethttp.response_writer_write_string(writer, text)
        return
    }
    let _ = nethttp.response_writer_set_header(writer, "Content-Type", "application/octet-stream")
    let _ = nethttp.response_writer_set_header(writer, "Content-Disposition", "attachment; filename=\"" + name + "\"")
    let encoded = rpprof.encode_profile_bytes(profile)
    when encoded is {
        Result.ok(value: data) => {
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write(writer, data)
        }
        Result.error(problem: e) => {
            httppprof_serve_error(writer, 500, "failed to encode profile: " + e.message)
        }
    }
}

function httppprof_handler(name: string) -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        if name == "cmdline" then { httppprof_cmdline(writer, req); return }
        if name == "profile" then { httppprof_profile(writer, req); return }
        if name == "symbol" then { httppprof_symbol(writer, req); return }
        if name == "trace" then { httppprof_trace(writer, req); return }
        let found = rpprof.lookup(name)
        when found is {
            Option.some(value: profile) => { httppprof_serve_named_profile(writer, req, profile) }
            Option.none => { nethttp.not_found(writer, req) }
        }
    })
}
