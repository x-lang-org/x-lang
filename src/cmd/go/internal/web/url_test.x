// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/web/url_test.go
module web

import net.url
import testing

export function test_url_to_file_path(mutable t: &testing::T) {
    for tc in url_tests {
        if tc.url == "" {
            continue
        }
        let tc = tc
        t.run(tc.url, function(mutable t: &testing::T) {
            let (u, mutable err) = url::parse(tc.url)
            if err != nil {
                t.common.fatalf("url.Parse(%q): %v", tc.url, err)
            }
            let mutable path: string = ""
            (path, err) = url_to_file_path(u)
            if err != nil {
                if err.error() == tc.want_err {
                    return
                }
                if tc.want_err == "" {
                    t.common.fatalf("urlToFilePath(%v): %v; want <nil>", u, err)
                } else {
                    t.common.fatalf("urlToFilePath(%v): %v; want %s", u, err, tc.want_err)
                }
            }
            if path != tc.file_path or tc.want_err != "" {
                t.common.fatalf("urlToFilePath(%v) = %q, <nil>; want %q, %s", u, path, tc.file_path, tc.want_err)
            }
        })
    }
}

export function test_url_from_file_path(mutable t: &testing::T) {
    for tc in url_tests {
        if tc.file_path == "" {
            continue
        }
        let tc = tc
        t.run(tc.file_path, function(mutable t: &testing::T) {
            let (mutable u, err) = url_from_file_path(tc.file_path)
            if err != nil {
                if err.error() == tc.want_err {
                    return
                }
                if tc.want_err == "" {
                    t.common.fatalf("urlFromFilePath(%v): %v; want <nil>", tc.file_path, err)
                } else {
                    t.common.fatalf("urlFromFilePath(%v): %v; want %s", tc.file_path, err, tc.want_err)
                }
            }
            if tc.want_err != "" {
                t.common.fatalf("urlFromFilePath(%v) = <nil>; want error: %s", tc.file_path, tc.want_err)
            }
            let mutable want_url = tc.url
            if tc.canonical_url != "" {
                want_url = tc.canonical_url
            }
            if u.string() != want_url {
                t.common.errorf("urlFromFilePath(%v) = %v; want %s", tc.file_path, u, want_url)
            }
        })
    }
}
