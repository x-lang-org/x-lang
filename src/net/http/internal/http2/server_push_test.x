// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/net/http/internal/http2/server_push_test.x
module http2_test

import errors
import fmt
import io
import net.http
import reflect
import strconv
import testing
import testing.synctest
import time
import net.http.internal.http2 as .

export function test_server_push_success(t: &testing::T) {
    synctest::test(t, test_server_push_success_inner)
}

function test_server_push_success_inner(mutable t: &testing::T) {
    const MAIN_BODY = "<html>index page</html>"
    const PUSHED_BODY = "<html>pushed page</html>"
    const USER_AGENT = "testagent"
    const COOKIE = "testcookie"
    let mutable st_url: string = ""
    let check_promised_req = function(r: &http::Request, want_method: string, want_h: http::Header) -> Error {
        {
            let got = r.method
            let want = want_method
            if got != want {
                return fmt::errorf("promised Req.Method=%q, want %q", got, want)
            }
        }
        {
            let got = r.header
            let want = want_h
            if not reflect::deep_equal(got, want) {
                return fmt::errorf("promised Req.Header=%q, want %q", got, want)
            }
        }
        {
            let got = "https://" + r.host
            let want = st_url
            if got != want {
                return fmt::errorf("promised Req.Host=%q, want %q", got, want)
            }
        }
        if r.body == nil {
            return fmt::errorf("nil Body")
        }
        {
            let (buf, err) = io::read_all(r.body)
            if err != nil or buf.length() != 0 {
                return fmt::errorf("ReadAll(Body)=%q,%v, want '',nil", buf, err)
            }
        }
        return nil
    }
    let errc = Channel<Error>::new(3)
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, mutable r: &http::Request) {
        when r.url.request_uri() is {
            "/" => {
                let mutable opt = &http::PushOptions { header: { "User-Agent": [USER_AGENT] } }
                {
                    let err = (assert_as<http::Pusher>(w)).push(st_url + "/pushed?get", opt)
                    if err != nil {
                        errc.send(fmt::errorf("error pushing /pushed?get: %v", err))
                        return
                    }
                }
                opt = &http::PushOptions { method: "HEAD", header: { "User-Agent": [USER_AGENT], "Cookie": [COOKIE] } }
                {
                    let err = (assert_as<http::Pusher>(w)).push("/pushed?head", opt)
                    if err != nil {
                        errc.send(fmt::errorf("error pushing /pushed?head: %v", err))
                        return
                    }
                }
                w.header().set("Content-Type", "text/html")
                w.header().set("Content-Length", strconv::itoa(MAIN_BODY.length()))
                w.write_header(200)
                io::write_string(w, MAIN_BODY)
                errc.send(nil)
            }
            "/pushed?get" => {
                let want_h = http::Header::new()
                want_h.set("User-Agent", USER_AGENT)
                {
                    let err = check_promised_req(r, "GET", want_h)
                    if err != nil {
                        errc.send(fmt::errorf("/pushed?get: %v", err))
                        return
                    }
                }
                w.header().set("Content-Type", "text/html")
                w.header().set("Content-Length", strconv::itoa(PUSHED_BODY.length()))
                w.write_header(200)
                io::write_string(w, PUSHED_BODY)
                errc.send(nil)
            }
            "/pushed?head" => {
                let want_h = http::Header::new()
                want_h.set("User-Agent", USER_AGENT)
                want_h.set("Cookie", COOKIE)
                {
                    let err = check_promised_req(r, "HEAD", want_h)
                    if err != nil {
                        errc.send(fmt::errorf("/pushed?head: %v", err))
                        return
                    }
                }
                w.write_header(204)
                errc.send(nil)
            }
            _ => {
                errc.send(fmt::errorf("unknown RequestURL %q", r.url.request_uri()))
            }
        }
    })
    st_url = "https://" + st.authority()
    st.greet()
    get_slash(st)
    for k in 0..<3 {
        wait race {
            time::after(2 * time::SECOND).receive() => {
                t.errorf("timeout waiting for handler %d to finish", k)
            }
            let err = errc.receive() => {
                if err != nil {
                    t.fatal(err)
                }
            }
        }
    }
    let check_push_promise = function(f: Frame, promise_id: uint32, want_h: [[string; 2]]) -> Error {
        let (mutable pp, ok) = try_as<&PushPromiseFrame>(f)
        if not ok {
            return fmt::errorf("got a %T; want *PushPromiseFrame", f)
        }
        if not pp.headers_ended() {
            return fmt::errorf("want END_HEADERS flag in PushPromiseFrame")
        }
        {
            let got = pp.promise_id
            let want = promise_id
            if got != want {
                return fmt::errorf("got PromiseID %v; want %v", got, want)
            }
        }
        let got_h = st.test_conn_framer.decode_header(pp.header_block_fragment())
        if not reflect::deep_equal(got_h, want_h) {
            return fmt::errorf("got promised headers %v; want %v", got_h, want_h)
        }
        return nil
    }
    let check_headers = function(f: Frame, want_h: [[string; 2]]) -> Error {
        let (mutable hf, ok) = try_as<&HeadersFrame>(f)
        if not ok {
            return fmt::errorf("got a %T; want *HeadersFrame", f)
        }
        let got_h = st.test_conn_framer.decode_header(hf.header_block_fragment())
        if not reflect::deep_equal(got_h, want_h) {
            return fmt::errorf("got response headers %v; want %v", got_h, want_h)
        }
        return nil
    }
    let check_data = function(f: Frame, want_data: string) -> Error {
        let (mutable df, ok) = try_as<&DataFrame>(f)
        if not ok {
            return fmt::errorf("got a %T; want *DataFrame", f)
        }
        {
            let got_data = df.data() as string
            if got_data != want_data {
                return fmt::errorf("got response data %q; want %q", got_data, want_data)
            }
        }
        return nil
    }
    let mutable expected: {uint32: [(Frame) -> Error]} = {
        1: [function(f: Frame) -> Error {
            return check_push_promise(f, 2, [
                ([string; 2]) { ":method", "GET" }, ([string; 2]) { ":scheme", "https" },
                ([string; 2]) { ":authority", st.authority() }, ([string; 2]) { ":path", "/pushed?get" },
                ([string; 2]) { "user-agent", USER_AGENT }
            ])
        }, function(f: Frame) -> Error {
            return check_push_promise(f, 4, [
                ([string; 2]) { ":method", "HEAD" }, ([string; 2]) { ":scheme", "https" },
                ([string; 2]) { ":authority", st.authority() }, ([string; 2]) { ":path", "/pushed?head" },
                ([string; 2]) { "cookie", COOKIE }, ([string; 2]) { "user-agent", USER_AGENT }
            ])
        }, function(f: Frame) -> Error {
            return check_headers(f, [([string; 2]) { ":status", "200" }, ([string; 2]) { "content-type", "text/html" }, ([string; 2]) { "content-length", strconv::itoa(MAIN_BODY.length()) }])
        }, function(f: Frame) -> Error {
            return check_data(f, MAIN_BODY)
        }],
        2: [function(f: Frame) -> Error {
            return check_headers(f, [([string; 2]) { ":status", "200" }, ([string; 2]) { "content-type", "text/html" }, ([string; 2]) { "content-length", strconv::itoa(PUSHED_BODY.length()) }])
        }, function(f: Frame) -> Error {
            return check_data(f, PUSHED_BODY)
        }],
        4: [function(f: Frame) -> Error {
            return check_headers(f, [([string; 2]) { ":status", "204" }])
        }],
    }
    let mutable consumed = ({uint32: integer})::new()
    {
        let mutable k = 0
        while expected.length() > 0 {
            let f = st.test_conn_framer.read_frame()
            if f == nil {
                for (id, left) in expected {
                    t.errorf("stream %d: missing %d frames", id, left.length())
                }
                break
            }
            let id = f.header().stream_id
            let label = fmt::sprintf("stream %d, frame %d", id, consumed[id])
            if expected[id].length() == 0 {
                t.fatalf("%s: unexpected frame %#+v", label, f)
            }
            let check = expected[id][0]
            expected[id] = expected[id][1..]
            if expected[id].length() == 0 {
                expected.remove(id)
            }
            {
                let err = check(f)
                if err != nil {
                    t.fatalf("%s: %v", label, err)
                }
            }
            consumed[id] += 1
            k += 1
        }
    }
}

export function test_server_push_success_no_race(t: &testing::T) {
    synctest::test(t, test_server_push_success_no_race_inner)
}

function test_server_push_success_no_race_inner(mutable t: &testing::T) {
    let errc = Channel<Error>::new(2)
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, mutable r: &http::Request) {
        when r.url.request_uri() is {
            "/" => {
                let opt = &http::PushOptions { header: { "User-Agent": ["testagent"] } }
                {
                    let err = (assert_as<http::Pusher>(w)).push("/pushed", opt)
                    if err != nil {
                        errc.send(fmt::errorf("error pushing: %v", err))
                        return
                    }
                }
                w.write_header(200)
                errc.send(nil)
            }
            "/pushed" => {
                r.header.set("User-Agent", "newagent")
                r.header.set("Cookie", "cookie")
                w.write_header(200)
                errc.send(nil)
            }
            _ => {
                errc.send(fmt::errorf("unknown RequestURL %q", r.url.request_uri()))
            }
        }
    })
    st.greet()
    get_slash(st)
    for k in 0..<2 {
        wait race {
            time::after(2 * time::SECOND).receive() => {
                t.errorf("timeout waiting for handler %d to finish", k)
            }
            let err = errc.receive() => {
                if err != nil {
                    t.fatal(err)
                }
            }
        }
    }
}

export function test_server_push_reject_recursive_push(t: &testing::T) {
    synctest::test(t, test_server_push_reject_recursive_push_inner)
}

function test_server_push_reject_recursive_push_inner(mutable t: &testing::T) {
    let errc = Channel<Error>::new(3)
    let handler = function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let base_url = "https://" + r.host
        when r.url.path is {
            "/" => {
                {
                    let err = (assert_as<http::Pusher>(w)).push(base_url + "/push1", nil)
                    if err != nil {
                        return fmt::errorf("first Push()=%v, want nil", err)
                    }
                }
                return nil
            }
            "/push1" => {
                {
                    let got = (assert_as<http::Pusher>(w)).push(base_url + "/push2", nil)
                    let want = err_recursive_push
                    if got != want {
                        return fmt::errorf("Push()=%v, want %v", got, want)
                    }
                }
                return nil
            }
            _ => {
                return fmt::errorf("unexpected path: %q", r.url.path)
            }
        }
    }
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        errc.send(handler(w, r))
    })
    defer st.close()
    st.greet()
    get_slash(st)
    {
        let err = errc.receive()
        if err != nil {
            t.errorf("First request failed: %v", err)
        }
    }
    {
        let err = errc.receive()
        if err != nil {
            t.errorf("Second request failed: %v", err)
        }
    }
}

function test_server_push_reject_single_request(t: &testing::T, do_push: (http::Pusher, &http::Request) -> Error, settings: [Setting]...) {
    synctest::test(t, function(t: &testing::T) {
        test_server_push_reject_single_request_bubble(t, do_push, settings...)
    })
}

function test_server_push_reject_single_request_bubble(mutable t: &testing::T, do_push: (http::Pusher, &http::Request) -> Error, settings: [Setting]...) {
    let errc = Channel<Error>::new(2)
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        errc.send(do_push(assert_as<http::Pusher>(w), r))
    })
    defer st.close()
    st.greet()
    {
        let err = st.test_conn_framer.fr.write_settings(settings...)
        if err != nil {
            st.t.fatalf("WriteSettings: %v", err)
        }
    }
    st.test_conn_framer.want_settings_ack()
    get_slash(st)
    {
        let err = errc.receive()
        if err != nil {
            t.error(err)
        }
    }
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
}

export function test_server_push_reject_if_disabled(t: &testing::T) {
    test_server_push_reject_single_request(t, function(p: http::Pusher, r: &http::Request) -> Error {
        {
            let got = p.push("https://" + r.host + "/pushed", nil)
            let want = http::err_not_supported
            if got != want {
                return fmt::errorf("Push()=%v, want %v", got, want)
            }
        }
        return nil
    }, Setting { id: SETTING_ENABLE_PUSH, val: 0 })
}

export function test_server_push_reject_when_no_concurrent_streams(t: &testing::T) {
    test_server_push_reject_single_request(t, function(p: http::Pusher, r: &http::Request) -> Error {
        {
            let got = p.push("https://" + r.host + "/pushed", nil)
            let want = err_push_limit_reached
            if got != want {
                return fmt::errorf("Push()=%v, want %v", got, want)
            }
        }
        return nil
    }, Setting { id: SETTING_MAX_CONCURRENT_STREAMS, val: 0 })
}

export function test_server_push_reject_wrong_scheme(t: &testing::T) {
    test_server_push_reject_single_request(t, function(p: http::Pusher, r: &http::Request) -> Error {
        {
            let err = p.push("http://" + r.host + "/pushed", nil)
            if err == nil {
                return errors::new("Push() should have failed (push target URL is http)")
            }
        }
        return nil
    })
}

export function test_server_push_reject_missing_host(t: &testing::T) {
    test_server_push_reject_single_request(t, function(p: http::Pusher, r: &http::Request) -> Error {
        {
            let err = p.push("https:pushed", nil)
            if err == nil {
                return errors::new("Push() should have failed (push target URL missing host)")
            }
        }
        return nil
    })
}

export function test_server_push_reject_relative_path(t: &testing::T) {
    test_server_push_reject_single_request(t, function(p: http::Pusher, r: &http::Request) -> Error {
        {
            let err = p.push("../test", nil)
            if err == nil {
                return errors::new("Push() should have failed (push target is a relative path)")
            }
        }
        return nil
    })
}

export function test_server_push_reject_forbidden_method(t: &testing::T) {
    test_server_push_reject_single_request(t, function(p: http::Pusher, r: &http::Request) -> Error {
        {
            let err = p.push("https://" + r.host + "/pushed", &http::PushOptions { method: "POST" })
            if err == nil {
                return errors::new("Push() should have failed (cannot promise a POST)")
            }
        }
        return nil
    })
}

export function test_server_push_reject_forbidden_header(t: &testing::T) {
    test_server_push_reject_single_request(t, function(p: http::Pusher, r: &http::Request) -> Error {
        let header: http::Header = {
            "Content-Length": ["10"],
            "Content-Encoding": ["gzip"],
            "Trailer": ["Foo"],
            "Te": ["trailers"],
            "Host": ["test.com"],
            ":authority": ["test.com"],
        }
        {
            let err = p.push("https://" + r.host + "/pushed", &http::PushOptions { header: header })
            if err == nil {
                return errors::new("Push() should have failed (forbidden headers)")
            }
        }
        return nil
    })
}

export function test_server_push_state_transitions(t: &testing::T) {
    synctest::test(t, test_server_push_state_transitions_inner)
}

function test_server_push_state_transitions_inner(mutable t: &testing::T) {
    const BODY = "foo"
    let got_promise = Channel<boolean>::new()
    let finished_push = Channel<boolean>::new()
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, mutable r: &http::Request) {
        when r.url.request_uri() is {
            "/" => {
                {
                    let err = (assert_as<http::Pusher>(w)).push("/pushed", nil)
                    if err != nil {
                        t.errorf("Push error: %v", err)
                    }
                }
                finished_push.receive()
            }
            "/pushed" => {
                got_promise.receive()
            }
        }
        w.header().set("Content-Type", "text/html")
        w.header().set("Content-Length", strconv::itoa(BODY.length()))
        w.write_header(200)
        io::write_string(w, BODY)
    })
    defer st.close()
    st.greet()
    if st.stream_exists(2) {
        t.fatal("stream 2 should be empty")
    }
    {
        let got = st.stream_state(2)
        let want = STATE_IDLE
        if got != want {
            t.fatalf("streamState(2)=%v, want %v", got, want)
        }
    }
    get_slash(st)
    _ = read_frame<&PushPromiseFrame>(t, st)
    {
        let got = st.stream_state(2)
        let want = STATE_HALF_CLOSED_REMOTE
        if got != want {
            t.fatalf("streamState(2)=%v, want %v", got, want)
        }
    }
    got_promise.close()
    st.test_conn_framer.want_headers(WantHeader { stream_id: 2, end_stream: false })
    {
        let got = st.stream_state(2)
        let want = STATE_CLOSED
        if got != want {
            t.fatalf("streamState(2)=%v, want %v", got, want)
        }
    }
    finished_push.close()
}

export function test_server_push_reject_after_go_away(t: &testing::T) {
    synctest::test(t, test_server_push_reject_after_go_away_inner)
}

function test_server_push_reject_after_go_away_inner(mutable t: &testing::T) {
    let ready = Channel<struct {}>::new()
    let errc = Channel<Error>::new(2)
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        ready.receive()
        {
            let got = (assert_as<http::Pusher>(w)).push("https://" + r.host + "/pushed", nil)
            let want = http::err_not_supported
            if got != want {
                errc.send(fmt::errorf("Push()=%v, want %v", got, want))
            }
        }
        errc.send(nil)
    })
    defer st.close()
    st.greet()
    get_slash(st)
    st.test_conn_framer.fr.write_go_away(1, ERR_CODE_NO, nil)
    synctest::wait()
    ready.close()
    {
        let err = errc.receive()
        if err != nil {
            t.error(err)
        }
    }
}

export function test_server_push_underflow(t: &testing::T) {
    synctest::test(t, test_server_push_underflow_inner)
}

function test_server_push_underflow_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, mutable r: &http::Request) {
        when r.url.request_uri() is {
            "/" => {
                let opt = &http::PushOptions { header: { "User-Agent": ["testagent"] } }
                {
                    let err = (assert_as<http::Pusher>(w)).push("/pushed", opt)
                    if err != nil {
                        t.errorf("error pushing: %v", err)
                    }
                }
                w.write_header(200)
            }
            "/pushed" => {
                r.header.set("User-Agent", "newagent")
                r.header.set("Cookie", "cookie")
                w.write_header(200)
            }
            _ => {
                t.errorf("unknown RequestURL %q", r.url.request_uri())
            }
        }
    })
    st.greet()
    const NUM_REQUESTS = 4
    for i in 0..<NUM_REQUESTS {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: (1 + i * 2) as uint32,
            block_fragment: st.encode_header(),
            end_stream: true,
            end_headers: true,
        })
    }
    let mutable num_push_promises = 0
    let mutable num_headers = 0
    while num_headers < NUM_REQUESTS * 2 or num_push_promises < NUM_REQUESTS {
        let f = st.test_conn_framer.read_frame()
        if f == nil {
            st.t.fatal("conn is idle, want frame")
        }
        when f is {
            &HeadersFrame as f => {
                if not f.frame_header.flags.has(FLAG_HEADERS_END_STREAM) {
                    t.fatalf("got HEADERS frame with no END_STREAM, expected END_STREAM: %v", f)
                }
                num_headers += 1
            }
            &PushPromiseFrame => {
                num_push_promises += 1
            }
        }
    }
}
