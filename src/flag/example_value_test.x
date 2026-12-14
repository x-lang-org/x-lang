// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/flag/example_value_test.go
module flag_test

import flag
import fmt
import net.url

export struct URLValue {
    export url: &url::URL,
}

export function (mutable v: URLValue).string() -> string {
    if v.url != nil {
        return v.url.string()
    }
    return ""
}

export function (mutable v: URLValue).set(s: string) -> Error {
    {
        let (u, err) = url::parse(s)
        if err != nil {
            return err
        } else {
            *v.url = *u
        }
    }
    return nil
}

let u = &url::URL {}

export function example_value() {
    let mutable fs = flag::new_flag_set("ExampleValue", flag::EXIT_ON_ERROR)
    fs.var(&URLValue { url: u }, "url", "URL to parse")
    fs.parse(["-url", "https://golang.org/pkg/flag/"])
    fmt::printf("{scheme: %q, host: %q, path: %q}", u.scheme, u.host, u.path)
}
