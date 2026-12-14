// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/expvar/expvar_test.go
module expvar

import bytes
import crypto.sha1
import encoding.json
import fmt
import net
import net.http.httptest
import reflect
import runtime
import strconv
import sync
import sync.atomic
import testing

// remove_all removes all exported variables.
// This is for tests only.
export function remove_all() {
    vars.keys_mu.lock()
    defer vars.keys_mu.unlock()
    for k in vars.keys {
        vars.m.delete(k)
    }
    vars.keys = nil
}

export function test_nil(mutable t: &testing::T) {
    remove_all()
    let val = get("missing")
    if val != nil {
        t.common.errorf("got %v, want nil", val)
    }
}

export function test_int(mutable t: &testing::T) {
    remove_all()
    let mutable reqs = new_int("requests")
    {
        let i = reqs.value()
        if i != 0 {
            t.common.errorf("reqs.Value() = %v, want 0", i)
        }
    }
    if reqs != assert_as<&Int>(get("requests")) {
        t.common.errorf("Get() failed.")
    }
    reqs.add(1)
    reqs.add(3)
    {
        let i = reqs.value()
        if i != 4 {
            t.common.errorf("reqs.Value() = %v, want 4", i)
        }
    }
    {
        let s = reqs.string()
        if s != "4" {
            t.common.errorf("reqs.String() = %q, want \"4\"", s)
        }
    }
    reqs.set(-2)
    {
        let i = reqs.value()
        if i != -2 {
            t.common.errorf("reqs.Value() = %v, want -2", i)
        }
    }
}

export function benchmark_int_add(mutable b: &testing::B) {
    let mutable v = Int {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            v.add(1)
        }
    })
}

export function benchmark_int_set(mutable b: &testing::B) {
    let mutable v = Int {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            v.set(1)
        }
    })
}

export function test_float(mutable t: &testing::T) {
    remove_all()
    let mutable reqs = new_float("requests-float")
    if reqs.f.load() != 0.0 {
        t.common.errorf("reqs.f = %v, want 0", reqs.f.load())
    }
    if reqs != assert_as<&FloatValue>(get("requests-float")) {
        t.common.errorf("Get() failed.")
    }
    reqs.add(1.5)
    reqs.add(1.25)
    {
        let v = reqs.value()
        if v != 2.75 {
            t.common.errorf("reqs.Value() = %v, want 2.75", v)
        }
    }
    {
        let s = reqs.string()
        if s != "2.75" {
            t.common.errorf("reqs.String() = %q, want \"4.64\"", s)
        }
    }
    reqs.add(-2)
    {
        let v = reqs.value()
        if v != 0.75 {
            t.common.errorf("reqs.Value() = %v, want 0.75", v)
        }
    }
}

export function benchmark_float_add(mutable b: &testing::B) {
    let mutable f = FloatValue {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            f.add(1.0)
        }
    })
}

export function benchmark_float_set(mutable b: &testing::B) {
    let mutable f = FloatValue {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            f.set(1.0)
        }
    })
}

export function test_string(mutable t: &testing::T) {
    remove_all()
    let mutable name = new_string("my-name")
    {
        let s = name.value()
        if s != "" {
            t.common.errorf("NewString(\"my-name\").Value() = %q, want \"\"", s)
        }
    }
    name.set("Mike")
    {
        let s = name.string()
        let want = "\"Mike\""
        if s != want {
            t.common.errorf("after name.Set(\"Mike\"), name.String() = %q, want %q", s, want)
        }
    }
    {
        let s = name.value()
        let want = "Mike"
        if s != want {
            t.common.errorf("after name.Set(\"Mike\"), name.Value() = %q, want %q", s, want)
        }
    }
    name.set("<")
    {
        let s = name.string()
        let want = "\"\\u003c\""
        if s != want {
            t.common.errorf("after name.Set(\"<\"), name.String() = %q, want %q", s, want)
        }
    }
}

export function benchmark_string_set(mutable b: &testing::B) {
    let mutable s = StringValue {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            s.set("red")
        }
    })
}

export function test_map_init(mutable t: &testing::T) {
    remove_all()
    let mutable colors = new_map("bike-shed-colors")
    colors.add("red", 1)
    colors.add("blue", 1)
    colors.add("chartreuse", 1)
    let mutable n = 0
    colors.do(function(_: KeyValue) {
        n += 1
    })
    if n != 3 {
        t.common.errorf("after three Add calls with distinct keys, Do should invoke f 3 times; got %v", n)
    }
    colors.init()
    n = 0
    colors.do(function(_: KeyValue) {
        n += 1
    })
    if n != 0 {
        t.common.errorf("after Init, Do should invoke f 0 times; got %v", n)
    }
}

export function test_map_delete(mutable t: &testing::T) {
    remove_all()
    let mutable colors = new_map("bike-shed-colors")
    colors.add("red", 1)
    colors.add("red", 2)
    colors.add("blue", 4)
    let mutable n = 0
    colors.do(function(_: KeyValue) {
        n += 1
    })
    if n != 2 {
        t.common.errorf("after two Add calls with distinct keys, Do should invoke f 2 times; got %v", n)
    }
    colors.delete("red")
    {
        let v = colors.get("red")
        if v != nil {
            t.common.errorf("removed red, Get should return nil; got %v", v)
        }
    }
    n = 0
    colors.do(function(_: KeyValue) {
        n += 1
    })
    if n != 1 {
        t.common.errorf("removed red, Do should invoke f 1 times; got %v", n)
    }
    colors.delete("notfound")
    n = 0
    colors.do(function(_: KeyValue) {
        n += 1
    })
    if n != 1 {
        t.common.errorf("attempted to remove notfound, Do should invoke f 1 times; got %v", n)
    }
    colors.delete("blue")
    colors.delete("blue")
    {
        let v = colors.get("blue")
        if v != nil {
            t.common.errorf("removed blue, Get should return nil; got %v", v)
        }
    }
    n = 0
    colors.do(function(_: KeyValue) {
        n += 1
    })
    if n != 0 {
        t.common.errorf("all keys removed, Do should invoke f 0 times; got %v", n)
    }
}

export function test_map_counter(mutable t: &testing::T) {
    remove_all()
    let mutable colors = new_map("bike-shed-colors")
    colors.add("red", 1)
    colors.add("red", 2)
    colors.add("blue", 4)
    colors.add_float("green \"midori\"", 4.125)
    {
        let x = (assert_as<&Int>(colors.get("red"))).value()
        if x != 3 {
            t.common.errorf("colors.m[\"red\"] = %v, want 3", x)
        }
    }
    {
        let x = (assert_as<&Int>(colors.get("blue"))).value()
        if x != 4 {
            t.common.errorf("colors.m[\"blue\"] = %v, want 4", x)
        }
    }
    {
        let x = (assert_as<&FloatValue>(colors.get("green \"midori\""))).value()
        if x != 4.125 {
            t.common.errorf("colors.m[`green \"midori\"] = %v, want 4.125", x)
        }
    }
    let s = colors.string()
    let mutable j: any = nil
    let err = json::unmarshal(s as [byte], &j)
    if err != nil {
        t.common.errorf("colors.String() isn't valid JSON: %v", err)
    }
    let (m, mutable ok) = try_as<{string: any}>(j)
    if not ok {
        t.common.error("colors.String() didn't produce a map.")
    }
    let red = m["red"]
    let mutable x: float = 0.0
    (x, ok) = try_as<float>(red)
    if not ok {
        t.common.error("red.Kind() is not a number.")
    }
    if x != 3 {
        t.common.errorf("red = %v, want 3", x)
    }
}

export function test_map_nil(mutable t: &testing::T) {
    remove_all()
    const KEY = "key"
    let mutable m = new_map("issue527719")
    m.set(KEY, nil)
    let s = m.string()
    let mutable j: any = nil
    {
        let err = json::unmarshal(s as [byte], &j)
        if err != nil {
            t.common.fatalf("m.String() == %q isn't valid JSON: %v", s, err)
        }
    }
    let (m2, mutable ok) = try_as<{string: any}>(j)
    if not ok {
        t.common.fatalf("m.String() produced %T, wanted a map", j)
    }
    let mutable v: any = nil
    (v, ok) = m2[KEY]
    if not ok {
        t.common.fatalf("missing %q in %v", KEY, m2)
    }
    if v != nil {
        t.common.fatalf("m[%q] = %v, want nil", KEY, v)
    }
}

export function benchmark_map_set(mutable b: &testing::B) {
    let mutable m = (&Map {}).init()
    let v = &Int {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            m.set("red", v)
        }
    })
}

export function benchmark_map_set_different(mutable b: &testing::B) {
    let mutable proc_keys = ([[string]])::with_length(runtime::gomaxprocs(0))
    for i in 0..<proc_keys.length() {
        let mutable keys = ([string])::with_length(4)
        for j in 0..<keys.length() {
            keys[j] = fmt::sprint(i, j)
        }
        proc_keys[i] = keys
    }
    let mutable m = (&Map {}).init()
    let v = &Int {}
    b.reset_timer()
    let mutable n: int32 = 0
    b.run_parallel(function(mutable pb: &testing::PB) {
        let i = ((atomic::add_int32(&n, 1) - 1) as integer) % proc_keys.length()
        let keys = proc_keys[i]
        while pb.next() {
            for k in keys {
                m.set(k, v)
            }
        }
    })
}

// benchmark_map_set_different_random simulates such a case where the concerned
// keys of Map.Set are generated dynamically and as a result insertion is
// out of order and the number of the keys may be large.
export function benchmark_map_set_different_random(mutable b: &testing::B) {
    let mutable keys = ([string])::with_length(100)
    for i in 0..<keys.length() {
        keys[i] = fmt::sprintf("%x", sha1::sum(fmt::sprint(i) as [byte]))
    }
    let v = &Int {}
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable m = (&Map {}).init()
            for k in keys {
                m.set(k, v)
            }
            i += 1
        }
    }
}

export function benchmark_map_set_string(mutable b: &testing::B) {
    let mutable m = (&Map {}).init()
    let mutable v = &StringValue {}
    v.set("Hello, !")
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            m.set("red", v)
        }
    })
}

export function benchmark_map_add_same(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            let mutable m = (&Map {}).init()
            m.add("red", 1)
            m.add("red", 1)
            m.add("red", 1)
            m.add("red", 1)
        }
    })
}

export function benchmark_map_add_different(mutable b: &testing::B) {
    let mutable proc_keys = ([[string]])::with_length(runtime::gomaxprocs(0))
    for i in 0..<proc_keys.length() {
        let mutable keys = ([string])::with_length(4)
        for j in 0..<keys.length() {
            keys[j] = fmt::sprint(i, j)
        }
        proc_keys[i] = keys
    }
    b.reset_timer()
    let mutable n: int32 = 0
    b.run_parallel(function(mutable pb: &testing::PB) {
        let i = ((atomic::add_int32(&n, 1) - 1) as integer) % proc_keys.length()
        let keys = proc_keys[i]
        while pb.next() {
            let mutable m = (&Map {}).init()
            for k in keys {
                m.add(k, 1)
            }
        }
    })
}

// benchmark_map_add_different_random simulates such a case where that the concerned
// keys of Map.Add are generated dynamically and as a result insertion is out of
// order and the number of the keys may be large.
export function benchmark_map_add_different_random(mutable b: &testing::B) {
    let mutable keys = ([string])::with_length(100)
    for i in 0..<keys.length() {
        keys[i] = fmt::sprintf("%x", sha1::sum(fmt::sprint(i) as [byte]))
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable m = (&Map {}).init()
            for k in keys {
                m.add(k, 1)
            }
            i += 1
        }
    }
}

export function benchmark_map_add_same_steady_state(mutable b: &testing::B) {
    let mutable m = (&Map {}).init()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            m.add("red", 1)
        }
    })
}

export function benchmark_map_add_different_steady_state(mutable b: &testing::B) {
    let mutable proc_keys = ([[string]])::with_length(runtime::gomaxprocs(0))
    for i in 0..<proc_keys.length() {
        let mutable keys = ([string])::with_length(4)
        for j in 0..<keys.length() {
            keys[j] = fmt::sprint(i, j)
        }
        proc_keys[i] = keys
    }
    let mutable m = (&Map {}).init()
    b.reset_timer()
    let mutable n: int32 = 0
    b.run_parallel(function(mutable pb: &testing::PB) {
        let i = ((atomic::add_int32(&n, 1) - 1) as integer) % proc_keys.length()
        let keys = proc_keys[i]
        while pb.next() {
            for k in keys {
                m.add(k, 1)
            }
        }
    })
}

export function test_func(mutable t: &testing::T) {
    remove_all()
    let mutable x: any = ["a", "b"]
    let f = function() -> any {
        return x
    } as Func
    {
        let s = f.string()
        let exp = "[\"a\",\"b\"]"
        if s != exp {
            t.common.errorf("f.String() = %q, want %q", s, exp)
        }
    }
    {
        let v = f.value()
        if not reflect::deep_equal(v, x) {
            t.common.errorf("f.Value() = %q, want %q", v, x)
        }
    }
    x = 17
    {
        let s = f.string()
        let exp = "17"
        if s != exp {
            t.common.errorf("f.String() = %q, want %q", s, exp)
        }
    }
}

export function test_handler(mutable t: &testing::T) {
    remove_all()
    let mutable m = new_map("map1")
    m.add("a", 1)
    m.add("z", 2)
    let mutable m2 = new_map("map2")
    {
        let mutable i = 0
        while i < 9 {
            m2.add(strconv::itoa(i), i as int64)
            i += 1
        }
    }
    let mutable rr = httptest::new_recorder()
    rr.body = &bytes::Buffer {}
    expvar_handler(rr, nil)
    let want = "{\n\"map1\": {\"a\": 1, \"z\": 2},\n\"map2\": {\"0\": 0, \"1\": 1, \"2\": 2, \"3\": 3, \"4\": 4, \"5\": 5, \"6\": 6, \"7\": 7, \"8\": 8}\n}\n"
    {
        let got = rr.body.string()
        if got != want {
            t.common.errorf("HTTP handler wrote:\n%s\nWant:\n%s", got, want)
        }
    }
}

export function benchmark_map_string(mutable b: &testing::B) {
    let mutable m = Map {}
    let mutable m1 = Map {}
    let mutable m2 = Map {}
    m.set("map1", &m1)
    m1.add("a", 1)
    m1.add("z", 2)
    m.set("map2", &m2)
    {
        let mutable i = 0
        while i < 9 {
            m2.add(strconv::itoa(i), i as int64)
            i += 1
        }
    }
    let mutable s1 = StringValue {}
    let mutable s2 = StringValue {}
    m.set("str1", &s1)
    s1.set("hello, world!")
    m.set("str2", &s2)
    s2.set("fizz buzz")
    b.reset_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            _ = m.string()
            i += 1
        }
    }
}

export function benchmark_realworld_expvar_usage(mutable b: &testing::B) {
    let mutable bytes_sent = Int {}
    let mutable bytes_read = Int {}
    b.stop_timer()
    let p_1 = runtime::gomaxprocs(0)
    let n_1 = b.n / p_1
    let w_1 = 1000
    let mutable clients = ([net::Conn])::with_length(p_1)
    let mutable servers = ([net::Conn])::with_length(p_1)
    let (ln, err) = net::listen("tcp", "127.0.0.1:0")
    if err != nil {
        b.common.fatalf("Listen failed: %v", err)
    }
    defer ln.close()
    let done = Channel<boolean>::new(1)
    concurrently { function() {
        {
            let mutable p = 0
            while p < p_1 {
                let (s, err) = ln.accept()
                if err != nil {
                    b.common.errorf("Accept failed: %v", err)
                    done.send(false)
                    return
                }
                servers[p] = s
                p += 1
            }
        }
        done.send(true)
    }() }
    {
        let mutable p = 0
        while p < p_1 {
            let (c, err) = net::dial("tcp", ln.addr().string())
            if err != nil {
                done.receive()
                b.common.fatalf("Dial failed: %v", err)
            }
            clients[p] = c
            p += 1
        }
    }
    if not (done.receive()) {
        b.common.fail_now()
    }
    b.start_timer()
    let mutable wg = sync::WaitGroup {}
    wg.add(4 * p_1)
    {
        let mutable p = 0
        while p < p_1 {
            concurrently { function(c: net::Conn) {
                defer wg.done()
                let mutable buf: [byte; 1] = ([byte; 1])::zero()
                {
                    let mutable i = 0
                    while i < n_1 {
                        let mutable v = i as byte
                        {
                            let mutable w = 0
                            while w < w_1 {
                                v *= v
                                w += 1
                            }
                        }
                        buf[0] = v
                        let (n, err) = c.write(buf[..])
                        if err != nil {
                            b.common.errorf("Write failed: %v", err)
                            return
                        }
                        bytes_sent.add(n as int64)
                        i += 1
                    }
                }
            }(clients[p]) }
            let pipe = Channel<byte>::new(128)
            concurrently { function(s: net::Conn) {
                defer wg.done()
                let buf: [byte; 1] = ([byte; 1])::zero()
                {
                    let mutable i = 0
                    while i < n_1 {
                        let (n, err) = s.read(buf[..])
                        if err != nil {
                            b.common.errorf("Read failed: %v", err)
                            return
                        }
                        bytes_read.add(n as int64)
                        pipe.send(buf[0])
                        i += 1
                    }
                }
            }(servers[p]) }
            concurrently { function(s: net::Conn) {
                defer wg.done()
                let mutable buf: [byte; 1] = ([byte; 1])::zero()
                {
                    let mutable i = 0
                    while i < n_1 {
                        let mutable v = pipe.receive()
                        {
                            let mutable w = 0
                            while w < w_1 {
                                v *= v
                                w += 1
                            }
                        }
                        buf[0] = v
                        let (n, err) = s.write(buf[..])
                        if err != nil {
                            b.common.errorf("Write failed: %v", err)
                            return
                        }
                        bytes_sent.add(n as int64)
                        i += 1
                    }
                }
                s.close()
            }(servers[p]) }
            concurrently { function(c: net::Conn) {
                defer wg.done()
                let buf: [byte; 1] = ([byte; 1])::zero()
                {
                    let mutable i = 0
                    while i < n_1 {
                        let (n, err) = c.read(buf[..])
                        if err != nil {
                            b.common.errorf("Read failed: %v", err)
                            return
                        }
                        bytes_read.add(n as int64)
                        i += 1
                    }
                }
                c.close()
            }(clients[p]) }
            p += 1
        }
    }
    wg.wait()
}

export function test_append_json_quote(mutable t: &testing::T) {
    let mutable b: [byte] = nil
    {
        let mutable i = 0
        while i < 128 {
            b = b.appending(i as byte)
            i += 1
        }
    }
    b = b.extend("\u2028\u2029")
    let got = append_json_quote(nil, b[..] as string) as string
    let want = "\"" + "\\u0000\\u0001\\u0002\\u0003\\u0004\\u0005\\u0006\\u0007\\u0008\\t\\n\\u000b\\u000c\\r\\u000e\\u000f" + "\\u0010\\u0011\\u0012\\u0013\\u0014\\u0015\\u0016\\u0017\\u0018\\u0019\\u001a\\u001b\\u001c\\u001d\\u001e\\u001f" + " !\\\"#$%\\u0026'()*+,-./0123456789:;\\u003c=\\u003e?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\\\]^_" + "`" + "abcdefghijklmnopqrstuvwxyz{|}~" + "\x7f" + "\\u2028\\u2029\""
    if got != want {
        t.common.errorf("appendJSONQuote mismatch:\ngot  %v\nwant %v", got, want)
    }
}
