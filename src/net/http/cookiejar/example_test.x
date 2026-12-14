// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/cookiejar/example_test.go
module cookiejar_test

import fmt
import log
import net.http
import net.http.cookiejar
import net.http.httptest
import net.url

export function example_new() {
    let mutable ts = httptest::new_server(function(w: http::ResponseWriter, mutable r: &http::Request) {
        {
            let (mutable cookie, err) = r.cookie("Flavor")
            if err != nil {
                http::set_cookie(w, &http::Cookie { name: "Flavor", value: "Chocolate Chip" })
            } else {
                cookie.value = "Oatmeal Raisin"
                http::set_cookie(w, cookie)
            }
        }
    } as http::HandlerFunc)
    defer ts.close()
    let (mutable u, mutable err) = url::parse(ts.url)
    if err != nil {
        log::fatal(err)
    }
    let mutable jar: &cookiejar::Jar = nil
    (jar, err) = cookiejar::new(&cookiejar::Options { public_suffix_list: publicsuffix.list })
    if err != nil {
        log::fatal(err)
    }
    let mutable client = &http::Client { jar: jar }
    {
        (_, err) = client.get(u.string())
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::println("After 1st request:")
    for cookie in jar.cookies(u) {
        fmt::printf("  %s: %s\n", cookie.name, cookie.value)
    }
    {
        (_, err) = client.get(u.string())
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::println("After 2nd request:")
    for cookie in jar.cookies(u) {
        fmt::printf("  %s: %s\n", cookie.name, cookie.value)
    }
}
