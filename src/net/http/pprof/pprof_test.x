// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/pprof/pprof_test.go
module pprof

import bytes
import encoding.base64
import fmt
import internal.profile
import internal.testenv
import io
import net.http
import net.http.httptest
import path.filepath
import runtime
import runtime.pprof
import strings
import sync
import sync.atomic
import testing
import time

// test_descriptions checks that the profile names under runtime/pprof package
// have a key in the description map.
export function test_descriptions(mutable t: &testing::T) {
    for p in pprof::profiles() {
        let (_, ok) = profile_descriptions[p.name()]
        if ok != true {
            t.common.errorf("%s does not exist in profileDescriptions map\n", p.name())
        }
    }
}

export function test_handlers(mutable t: &testing::T) {
    let test_cases: [struct { path: string, handler: http::HandlerFunc, status_code: integer, content_type: string, content_disposition: string, resp: [byte] }] = [struct { path: string, handler: http::HandlerFunc, status_code: integer, content_type: string, content_disposition: string, resp: [byte] } {
        path: "/debug/pprof/<script>scripty<script>",
        handler: index,
        status_code: http::STATUS_NOT_FOUND,
        content_type: "text/plain; charset=utf-8",
        content_disposition: "",
        resp: "Unknown profile\n" as [byte],
    }, struct { path: string, handler: http::HandlerFunc, status_code: integer, content_type: string, content_disposition: string, resp: [byte] } {
        path: "/debug/pprof/heap",
        handler: index,
        status_code: http::STATUS_OK,
        content_type: "application/octet-stream",
        content_disposition: "attachment; filename=\"heap\"",
        resp: nil,
    }, struct { path: string, handler: http::HandlerFunc, status_code: integer, content_type: string, content_disposition: string, resp: [byte] } {
        path: "/debug/pprof/heap?debug=1",
        handler: index,
        status_code: http::STATUS_OK,
        content_type: "text/plain; charset=utf-8",
        content_disposition: "",
        resp: nil,
    }, struct { path: string, handler: http::HandlerFunc, status_code: integer, content_type: string, content_disposition: string, resp: [byte] } {
        path: "/debug/pprof/cmdline",
        handler: cmdline,
        status_code: http::STATUS_OK,
        content_type: "text/plain; charset=utf-8",
        content_disposition: "",
        resp: nil,
    }, struct { path: string, handler: http::HandlerFunc, status_code: integer, content_type: string, content_disposition: string, resp: [byte] } {
        path: "/debug/pprof/profile?seconds=1",
        handler: profile,
        status_code: http::STATUS_OK,
        content_type: "application/octet-stream",
        content_disposition: "attachment; filename=\"profile\"",
        resp: nil,
    }, struct { path: string, handler: http::HandlerFunc, status_code: integer, content_type: string, content_disposition: string, resp: [byte] } {
        path: "/debug/pprof/symbol",
        handler: symbol,
        status_code: http::STATUS_OK,
        content_type: "text/plain; charset=utf-8",
        content_disposition: "",
        resp: nil,
    }, struct { path: string, handler: http::HandlerFunc, status_code: integer, content_type: string, content_disposition: string, resp: [byte] } {
        path: "/debug/pprof/trace",
        handler: trace,
        status_code: http::STATUS_OK,
        content_type: "application/octet-stream",
        content_disposition: "attachment; filename=\"trace\"",
        resp: nil,
    }, struct { path: string, handler: http::HandlerFunc, status_code: integer, content_type: string, content_disposition: string, resp: [byte] } {
        path: "/debug/pprof/mutex",
        handler: index,
        status_code: http::STATUS_OK,
        content_type: "application/octet-stream",
        content_disposition: "attachment; filename=\"mutex\"",
        resp: nil,
    }, struct { path: string, handler: http::HandlerFunc, status_code: integer, content_type: string, content_disposition: string, resp: [byte] } {
        path: "/debug/pprof/block?seconds=1",
        handler: index,
        status_code: http::STATUS_OK,
        content_type: "application/octet-stream",
        content_disposition: "attachment; filename=\"block-delta\"",
        resp: nil,
    }, struct { path: string, handler: http::HandlerFunc, status_code: integer, content_type: string, content_disposition: string, resp: [byte] } {
        path: "/debug/pprof/goroutine?seconds=1",
        handler: index,
        status_code: http::STATUS_OK,
        content_type: "application/octet-stream",
        content_disposition: "attachment; filename=\"goroutine-delta\"",
        resp: nil,
    }, struct { path: string, handler: http::HandlerFunc, status_code: integer, content_type: string, content_disposition: string, resp: [byte] } {
        path: "/debug/pprof/",
        handler: index,
        status_code: http::STATUS_OK,
        content_type: "text/html; charset=utf-8",
        content_disposition: "",
        resp: "Types of profiles available:" as [byte],
    }]
    for tc in test_cases {
        t.run(tc.path, function(mutable t: &testing::T) {
            let req = httptest::new_request("GET", "http://example.com" + tc.path, nil)
            let mutable w = httptest::new_recorder()
            tc.handler(w, req)
            let resp = w.result()
            {
                let got = resp.status_code
                let want = tc.status_code
                if got != want {
                    t.common.errorf("status code: got %d; want %d", got, want)
                }
            }
            let (body, err) = io::read_all(resp.body)
            if err != nil {
                t.common.errorf("when reading response body, expected non-nil err; got %v", err)
            }
            {
                let got = resp.header.get("X-Content-Type-Options")
                let want = "nosniff"
                if got != want {
                    t.common.errorf("X-Content-Type-Options: got %q; want %q", got, want)
                }
            }
            {
                let got = resp.header.get("Content-Type")
                let want = tc.content_type
                if got != want {
                    t.common.errorf("Content-Type: got %q; want %q", got, want)
                }
            }
            {
                let got = resp.header.get("Content-Disposition")
                let want = tc.content_disposition
                if got != want {
                    t.common.errorf("Content-Disposition: got %q; want %q", got, want)
                }
            }
            if resp.status_code == http::STATUS_OK {
                return
            }
            {
                let got = resp.header.get("X-Go-Pprof")
                let want = "1"
                if got != want {
                    t.common.errorf("X-Go-Pprof: got %q; want %q", got, want)
                }
            }
            if not bytes::equal(body, tc.resp) {
                t.common.errorf("response: got %q; want %q", body, tc.resp)
            }
        })
    }
}

export let mutable sink: uint32 = 0

function mutex_hog1(mutable mu1: &sync::Mutex, mutable mu2: &sync::Mutex, start: time::Time, dt: time::Duration) {
    atomic::add_uint32(&sink, 1)
    while time::since(start) < dt {
        let t1 = time::now()
        while time::since(start) < dt and time::since(t1) < 10 * time::MILLISECOND {
            mu1.lock()
            mu2.lock()
            mu1.unlock()
            mu2.unlock()
        }
        if runtime::COMPILER == "gccgo" {
            runtime::gosched()
        }
    }
}

// mutex_hog2 is almost identical to mutexHog but we keep them separate
// in order to distinguish them with function names in the stack trace.
// We make them slightly different, using Sink, because otherwise
// gccgo -c opt will merge them.
function mutex_hog2(mutable mu1: &sync::Mutex, mutable mu2: &sync::Mutex, start: time::Time, dt: time::Duration) {
    atomic::add_uint32(&sink, 2)
    while time::since(start) < dt {
        let t1 = time::now()
        while time::since(start) < dt and time::since(t1) < 10 * time::MILLISECOND {
            mu1.lock()
            mu2.lock()
            mu1.unlock()
            mu2.unlock()
        }
        if runtime::COMPILER == "gccgo" {
            runtime::gosched()
        }
    }
}

// mutex_hog starts multiple tasks that runs the given hogger function for the specified duration.
// The hogger function will be given two mutexes to lock & unlock.
function mutex_hog(duration: time::Duration, hogger: (&sync::Mutex, &sync::Mutex, time::Time, time::Duration) -> unit) {
    let start = time::now()
    let mu1 = &sync::Mutex {}
    let mu2 = &sync::Mutex {}
    let mutable wg = sync::WaitGroup {}
    wg.add(10)
    {
        let mutable i = 0
        while i < 10 {
            concurrently { function() {
                defer wg.done()
                hogger(mu1, mu2, start, duration)
            }() }
            i += 1
        }
    }
    wg.wait()
}

export function test_delta_profile(mutable t: &testing::T) {
    if strings::has_prefix(runtime::GOARCH, "arm") {
        testenv::skip_flaky(t, 50218)
    }
    let rate = runtime::set_mutex_profile_fraction(1)
    defer function() {
        runtime::set_mutex_profile_fraction(rate)
    }()
    mutex_hog(20 * time::MILLISECOND, mutex_hog1)
    let (mutable p, mutable err) = query("/debug/pprof/mutex")
    if err != nil {
        t.common.skipf("mutex profile is unsupported: %v", err)
    }
    if not seen(p, "mutexHog1") {
        t.common.skipf("mutex profile is not working: %v", p)
    }
    let done = Channel<boolean>::new()
    concurrently { function() {
        loop {
            mutex_hog(20 * time::MILLISECOND, mutex_hog2)
            wait race {
                done.receive() => {
                    done.send(true)
                    return
                }
                _ => {
                    time::sleep(10 * time::MILLISECOND)
                }
            }
        }
    }() }
    defer function() {
        done.send(true)
        done.receive()
    }()
    for d in [1, 4, 16, 32] {
        let endpoint = fmt::sprintf("/debug/pprof/mutex?seconds=%d", d)
        let (p, err) = query(endpoint)
        if err != nil {
            t.common.fatalf("failed to query %q: %v", endpoint, err)
        }
        if not seen(p, "mutexHog1") and seen(p, "mutexHog2") and p.duration_nanos > 0 {
            break
        }
        if d == 32 {
            t.common.errorf("want mutexHog2 but no mutexHog1 in the profile, and non-zero p.DurationNanos, got %v", p)
        }
    }
    (p, err) = query("/debug/pprof/mutex")
    if err != nil {
        t.common.fatalf("failed to query mutex profile: %v", err)
    }
    if not seen(p, "mutexHog1") or not seen(p, "mutexHog2") {
        t.common.errorf("want both mutexHog1 and mutexHog2 in the profile, got %v", p)
    }
}

let srv = httptest::new_server(nil)

function query(endpoint: string) -> (&profile::Profile, Error) {
    let url = srv.url + endpoint
    let (r, mutable err) = http::get(url)
    if err != nil {
        return (nil, fmt::errorf("failed to fetch %q: %v", url, err))
    }
    if r.status_code != http::STATUS_OK {
        return (nil, fmt::errorf("failed to fetch %q: %v", url, r.status))
    }
    let mutable b: [byte] = nil
    (b, err) = io::read_all(r.body)
    r.body.close()
    if err != nil {
        return (nil, fmt::errorf("failed to read and parse the result from %q: %v", url, err))
    }
    return profile::parse(bytes::new_buffer(b))
}

// seen returns true if the profile includes samples whose stacks include
// the specified function name (fname).
function seen(p: &profile::Profile, fname: string) -> boolean {
    let mutable loc_i_ds = ({&profile::Location: boolean})::new()
    for loc in p.location {
        for l in loc.line {
            if strings::contains(l.function.name, fname) {
                loc_i_ds[loc] = true
                break
            }
        }
    }
    for sample in p.sample {
        for loc in sample.location {
            if loc_i_ds[loc] {
                return true
            }
        }
    }
    return false
}

// test_delta_profile_empty_base validates that we still receive a valid delta
// profile even if the base contains no samples.
// Regression test for https://go.dev/issue/64566.
export function test_delta_profile_empty_base(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in -short mode")
    }
    testenv::must_have_go_run(t)
    let (gotool, mutable err) = testenv::go_tool()
    if err != nil {
        t.common.fatalf("error finding go tool: %v", err)
    }
    let mutable out: [byte] = nil
    (out, err) = testenv::command(t, gotool, "run", filepath::join("testdata", "delta_mutex.go")).combined_output()
    if err != nil {
        t.common.fatalf("error running profile collection: %v\noutput: %s", err, out)
    }
    let b64 = ([byte])::with_length(base64::std_encoding.encoded_len(out.length()))
    base64::std_encoding.encode(b64, out)
    t.common.logf("Output in base64.StdEncoding: %s", b64)
    let mutable p: &profile::Profile = nil
    (p, err) = profile::parse(bytes::new_reader(out))
    if err != nil {
        t.common.fatalf("Parse got err %v want nil", err)
    }
    t.common.logf("Output as parsed Profile: %s", p)
    if p.sample_type.length() != 2 {
        t.common.errorf("len(p.SampleType) got %d want 2", p.sample_type.length())
    }
    if p.sample_type[0].type != "contentions" {
        t.common.errorf("p.SampleType[0].Type got %q want \"contentions\"", p.sample_type[0].type)
    }
    if p.sample_type[0].unit != "count" {
        t.common.errorf("p.SampleType[0].Unit got %q want \"count\"", p.sample_type[0].unit)
    }
    if p.sample_type[1].type != "delay" {
        t.common.errorf("p.SampleType[1].Type got %q want \"delay\"", p.sample_type[1].type)
    }
    if p.sample_type[1].unit != "nanoseconds" {
        t.common.errorf("p.SampleType[1].Unit got %q want \"nanoseconds\"", p.sample_type[1].unit)
    }
    if p.period_type == nil {
        t.common.fatal("p.PeriodType got nil want not nil")
    }
    if p.period_type.type != "contentions" {
        t.common.errorf("p.PeriodType.Type got %q want \"contentions\"", p.period_type.type)
    }
    if p.period_type.unit != "count" {
        t.common.errorf("p.PeriodType.Unit got %q want \"count\"", p.period_type.unit)
    }
}
