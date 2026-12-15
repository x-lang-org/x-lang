// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package pprof serves via its HTTP server runtime profiling data
// in the format expected by the pprof visualization tool.
//
// The package is typically only imported for the side effect of
// registering its HTTP handlers.
// The handled paths all begin with /debug/pprof/.
// As of Go 1.22, all the paths must be requested with GET.
//
// To use pprof, link this package into your program:
//
//	import _ "net/http/pprof"
//
// If your application is not already running an http server, you
// need to start one. Add "net/http" and "log" to your imports and
// the following code to your main function:
//
//	go func() {
//		log.Println(http.ListenAndServe("localhost:6060", nil))
//	}()
//
// By default, all the profiles listed in [runtime/pprof.Profile] are
// available (via [Handler]), in addition to the [Cmdline], [Profile], [Symbol],
// and [Trace] profiles defined in this package.
// If you are not using DefaultServeMux, you will have to register handlers
// with the mux you are using.
//
// # Parameters
//
// Parameters can be passed via GET query params:
//
//   - debug=N (all profiles): response format: N = 0: binary (default), N > 0: plaintext
//   - gc=N (heap profile): N > 0: run a garbage collection cycle before profiling
//   - seconds=N (allocs, block, goroutine, heap, mutex, threadcreate profiles): return a delta profile
//   - seconds=N (cpu (profile), trace profiles): profile for the given duration
//
// # Usage examples
//
// Use the pprof tool to look at the heap profile:
//
//	go tool pprof http://localhost:6060/debug/pprof/heap
//
// Or to look at a 30-second CPU profile:
//
//	go tool pprof http://localhost:6060/debug/pprof/profile?seconds=30
//
// Or to look at the goroutine blocking profile, after calling
// [runtime.SetBlockProfileRate] in your program:
//
//	go tool pprof http://localhost:6060/debug/pprof/block
//
// Or to look at the holders of contended mutexes, after calling
// [runtime.SetMutexProfileFraction] in your program:
//
//	go tool pprof http://localhost:6060/debug/pprof/mutex
//
// The package also exports a handler that serves execution trace data
// for the "go tool trace" command. To collect a 5-second execution trace:
//
//	curl -o trace.out http://localhost:6060/debug/pprof/trace?seconds=5
//	go tool trace trace.out
//
// To view all available profiles, open http://localhost:6060/debug/pprof/
// in your browser.
//
// For a study of the facility in action, visit
// https://go.dev/blog/pprof.

// X 0.0.1 — src/net/http/pprof/pprof.x
module pprof

import bufio
import bytes
import context
import fmt
import html
import internal.godebug
import internal.profile as profile_pkg
import io
import log
import net.http
import net.url
import os
import runtime
import runtime.pprof
import runtime.trace as trace_pkg
import slices
import strconv
import strings
import time

function init() {
    let mutable prefix = ""
    if godebug::new("httpmuxgo121").value() != "1" {
        prefix = "GET "
    }
    http::handle_func(prefix + "/debug/pprof/", index)
    http::handle_func(prefix + "/debug/pprof/cmdline", cmdline)
    http::handle_func(prefix + "/debug/pprof/profile", profile)
    http::handle_func(prefix + "/debug/pprof/symbol", symbol)
    http::handle_func(prefix + "/debug/pprof/trace", trace)
}

// cmdline responds with the running program's
// command line, with arguments separated by NUL bytes.
// The package initialization registers it as /debug/pprof/cmdline.
export function cmdline(w: http::ResponseWriter, r: &http::Request) {
    w.header().set("X-Content-Type-Options", "nosniff")
    w.header().set("Content-Type", "text/plain; charset=utf-8")
    fmt::fprint(w, strings::join(os::args, "\x00"))
}

function sleep(mutable r: &http::Request, d: time::Duration) {
    wait race {
        time::after(d).receive() => {
        }
        r.context().done().receive() => {
        }
    }
}

function configure_write_deadline(w: http::ResponseWriter, mutable r: &http::Request, seconds: float) {
    let (srv, ok) = try_as<&http::Server>(r.context().value(http::server_context_key))
    if ok and srv.write_timeout > 0 {
        let timeout = srv.write_timeout + ((seconds * (time::SECOND as float)) as time::Duration)
        let mutable rc = http::new_response_controller(w)
        rc.set_write_deadline(time::now().add(timeout))
    }
}

function serve_error(w: http::ResponseWriter, status: integer, txt: string) {
    w.header().set("Content-Type", "text/plain; charset=utf-8")
    w.header().set("X-Go-Pprof", "1")
    w.header().del("Content-Disposition")
    w.write_header(status)
    fmt::fprintln(w, txt)
}

// profile responds with the pprof-formatted cpu profile.
// Profiling lasts for duration specified in seconds GET parameter, or for 30 seconds if not specified.
// The package initialization registers it as /debug/pprof/profile.
export function profile(w: http::ResponseWriter, mutable r: &http::Request) {
    w.header().set("X-Content-Type-Options", "nosniff")
    let (mutable sec, err) = strconv::parse_int(r.form_value("seconds"), 10, 64)
    if sec <= 0 or err != nil {
        sec = 30
    }
    configure_write_deadline(w, r, sec as float)
    w.header().set("Content-Type", "application/octet-stream")
    w.header().set("Content-Disposition", "attachment; filename=\"profile\"")
    {
        let err = pprof::start_cpu_profile(w)
        if err != nil {
            serve_error(w, http::STATUS_INTERNAL_SERVER_ERROR, fmt::sprintf("Could not enable CPU profiling: %s", err))
            return
        }
    }
    sleep(r, (sec as time::Duration) * time::SECOND)
    pprof::stop_cpu_profile()
}

// trace responds with the execution trace in binary form.
// Tracing lasts for duration specified in seconds GET parameter, or for 1 second if not specified.
// The package initialization registers it as /debug/pprof/trace.
export function trace(w: http::ResponseWriter, mutable r: &http::Request) {
    w.header().set("X-Content-Type-Options", "nosniff")
    let (mutable sec, err) = strconv::parse_float(r.form_value("seconds"), 64)
    if sec <= 0 or err != nil {
        sec = 1
    }
    configure_write_deadline(w, r, sec)
    w.header().set("Content-Type", "application/octet-stream")
    w.header().set("Content-Disposition", "attachment; filename=\"trace\"")
    {
        let err = trace_pkg::start(w)
        if err != nil {
            serve_error(w, http::STATUS_INTERNAL_SERVER_ERROR, fmt::sprintf("Could not enable tracing: %s", err))
            return
        }
    }
    sleep(r, (sec * (time::SECOND as float)) as time::Duration)
    trace_pkg::stop()
}

// symbol looks up the program counters listed in the request,
// responding with a table mapping program counters to function names.
// The package initialization registers it as /debug/pprof/symbol.
export function symbol(w: http::ResponseWriter, r: &http::Request) {
    w.header().set("X-Content-Type-Options", "nosniff")
    w.header().set("Content-Type", "text/plain; charset=utf-8")
    let mutable buf = bytes::Buffer {}
    fmt::fprintf(&buf, "num_symbols: 1\n")
    let mutable b: &bufio::Reader = nil
    if r.method == "POST" {
        b = bufio::new_reader(r.body)
    } else {
        b = bufio::new_reader(strings::new_reader(r.url.raw_query))
    }
    loop {
        let (mutable word, err) = b.read_slice('+')
        if err == nil {
            word = word[0..<word.length() - 1]
        }
        let (pc, _) = strconv::parse_uint(word as string, 0, 64)
        if pc != 0 {
            let mutable f = runtime::func_for_pc(pc as uintptr)
            if f != nil {
                fmt::fprintf(&buf, "%#x %s\n", pc, f.name())
            }
        }
        if err != nil {
            if err != io::eof {
                fmt::fprintf(&buf, "reading request: %v\n", err)
            }
            break
        }
    }
    w.write(buf.bytes())
}

// handler returns an HTTP handler that serves the named profile.
// Available profiles can be found in [runtime/pprof.Profile].
export function handler(name: string) -> http::Handler {
    return name as Handler
}

type Handler = string

export function (name: Handler).serve_http(w: http::ResponseWriter, mutable r: &http::Request) {
    w.header().set("X-Content-Type-Options", "nosniff")
    let mutable p = pprof::lookup(name as string)
    if p == nil {
        serve_error(w, http::STATUS_NOT_FOUND, "Unknown profile")
        return
    }
    {
        let sec = r.form_value("seconds")
        if sec != "" {
            name.serve_delta_profile(w, r, p, sec)
            return
        }
    }
    let (gc, _) = strconv::atoi(r.form_value("gc"))
    if name == "heap" and gc > 0 {
        runtime::gc()
    }
    let (debug, _) = strconv::atoi(r.form_value("debug"))
    if debug != 0 {
        w.header().set("Content-Type", "text/plain; charset=utf-8")
    } else {
        w.header().set("Content-Type", "application/octet-stream")
        w.header().set("Content-Disposition", fmt::sprintf("attachment; filename=\"%s\"", name))
    }
    p.write_to(w, debug)
}

function (name: Handler).serve_delta_profile(w: http::ResponseWriter, mutable r: &http::Request, p: &pprof::Profile, sec_str: string) {
    let (sec, mutable err) = strconv::parse_int(sec_str, 10, 64)
    if err != nil or sec <= 0 {
        serve_error(w, http::STATUS_BAD_REQUEST, "invalid value for \"seconds\" - must be a positive integer")
        return
    }
    if not profile_supports_delta[name] {
        serve_error(w, http::STATUS_BAD_REQUEST, "\"seconds\" parameter is not supported for this profile type")
        return
    }
    configure_write_deadline(w, r, sec as float)
    let (debug, _) = strconv::atoi(r.form_value("debug"))
    if debug != 0 {
        serve_error(w, http::STATUS_BAD_REQUEST, "seconds and debug params are incompatible")
        return
    }
    let (mutable p0, _re_0_1) = collect_profile(p)
    err = _re_0_1
    if err != nil {
        serve_error(w, http::STATUS_INTERNAL_SERVER_ERROR, "failed to collect profile")
        return
    }
    let mutable t = time::new_timer((sec as time::Duration) * time::SECOND)
    defer t.stop()
    wait race {
        r.context().done().receive() => {
            let err = r.context().err()
            if err == context::deadline_exceeded {
                serve_error(w, http::STATUS_REQUEST_TIMEOUT, err.error())
            } else {
                serve_error(w, http::STATUS_INTERNAL_SERVER_ERROR, err.error())
            }
            return
        }
        t.c.receive() => {
        }
    }
    let (mutable p1, _re_1_1) = collect_profile(p)
    err = _re_1_1
    if err != nil {
        serve_error(w, http::STATUS_INTERNAL_SERVER_ERROR, "failed to collect profile")
        return
    }
    let ts = p1.time_nanos
    let dur = p1.time_nanos - p0.time_nanos
    p0.scale(-1)
    (p1, err) = profile_pkg::merge([p0, p1])
    if err != nil {
        serve_error(w, http::STATUS_INTERNAL_SERVER_ERROR, "failed to compute delta")
        return
    }
    p1.time_nanos = ts
    p1.duration_nanos = dur
    w.header().set("Content-Type", "application/octet-stream")
    w.header().set("Content-Disposition", fmt::sprintf("attachment; filename=\"%s-delta\"", name))
    p1.write(w)
}

function collect_profile(mutable p: &pprof::Profile) -> (&profile_pkg::Profile, Error) {
    let mutable buf = bytes::Buffer {}
    {
        let err = p.write_to(&buf, 0)
        if err != nil {
            return (nil, err)
        }
    }
    let ts = time::now().unix_nano()
    let (mutable p0, err) = profile_pkg::parse(&buf)
    if err != nil {
        return (nil, err)
    }
    p0.time_nanos = ts
    return (p0, nil)
}

let profile_supports_delta: {Handler: boolean} = {
    "allocs": true,
    "block": true,
    "goroutineleak": true,
    "goroutine": true,
    "heap": true,
    "mutex": true,
    "threadcreate": true,
}

let profile_descriptions: {string: string} = {
    "allocs": "A sampling of all past memory allocations",
    "block": "Stack traces that led to blocking on synchronization primitives",
    "cmdline": "The command line invocation of the current program",
    "goroutine": "Stack traces of all current goroutines. Use debug=2 as a query parameter to export in the same format as an unrecovered panic.",
    "heap": "A sampling of memory allocations of live objects. You can specify the gc GET parameter to run GC before taking the heap sample.",
    "mutex": "Stack traces of holders of contended mutexes",
    "profile": "CPU profile. You can specify the duration in the seconds GET parameter. After you get the profile file, use the go tool pprof command to investigate the profile.",
    "symbol": "Maps given program counters to function names. Counters can be specified in a GET raw query or POST body, multiple counters are separated by '+'.",
    "threadcreate": "Stack traces that led to the creation of new OS threads",
    "trace": "A trace of execution of the current program. You can specify the duration in the seconds GET parameter. After you get the trace file, use the go tool trace command to investigate the trace.",
    "goroutineleak": "Stack traces of all leaked goroutines. Use debug=2 as a query parameter to export in the same format as an unrecovered panic.",
}

struct ProfileEntry {
    export name: string,
    export href: string,
    export desc: string,
    export count: integer,
}

// index responds with the pprof-formatted profile named by the request.
// For example, "/debug/pprof/heap" serves the "heap" profile.
// Index responds to a request for "/debug/pprof/" with an HTML page
// listing the available profiles.
export function index(w: http::ResponseWriter, r: &http::Request) {
    {
        let (name, found) = strings::cut_prefix(r.url.path, "/debug/pprof/")
        if found {
            if name != "" {
                (name as Handler).serve_http(w, r)
                return
            }
        }
    }
    w.header().set("X-Content-Type-Options", "nosniff")
    w.header().set("Content-Type", "text/html; charset=utf-8")
    let mutable profiles: [ProfileEntry] = nil
    for p in pprof::profiles() {
        profiles = profiles.appending(ProfileEntry { name: p.name(), href: p.name(), desc: profile_descriptions[p.name()], count: p.count() })
    }
    for p in (([string]) { "cmdline", "profile", "symbol", "trace" }) {
        profiles = profiles.appending(ProfileEntry { name: p, href: p, desc: profile_descriptions[p] })
    }
    slices::sort_func(profiles, function(a: ProfileEntry, b: ProfileEntry) -> integer {
        return strings::compare(a.name, b.name)
    })
    {
        let err = index_tmpl_execute(w, profiles)
        if err != nil {
            log::print(err)
        }
    }
}

function index_tmpl_execute(w: io::Writer, profiles: [ProfileEntry]) -> Error {
    let mutable b = bytes::Buffer {}
    b.write_string("<html>\n<head>\n<title>/debug/pprof/</title>\n<style>\n.profile-name{\n\tdisplay:inline-block;\n\twidth:6rem;\n}\n</style>\n</head>\n<body>\n/debug/pprof/\n<br>\n<p>Set debug=1 as a query parameter to export in legacy text format</p>\n<br>\nTypes of profiles available:\n<table>\n<thead><td>Count</td><td>Profile</td></thead>\n")
    for profile in profiles {
        let link = &url::URL { path: profile.href, raw_query: "debug=1" }
        fmt::fprintf(&b, "<tr><td>%d</td><td><a href='%s'>%s</a></td></tr>\n", profile.count, link, html::escape_string(profile.name))
    }
    b.write_string("</table>\n<a href=\"goroutine?debug=2\">full goroutine stack dump</a>\n<br>\n<p>\nProfile Descriptions:\n<ul>\n")
    for profile in profiles {
        fmt::fprintf(&b, "<li><div class=profile-name>%s: </div> %s</li>\n", html::escape_string(profile.name), html::escape_string(profile.desc))
    }
    b.write_string("</ul>\n</p>\n</body>\n</html>")
    let (_, err) = w.write(b.bytes())
    return err
}
