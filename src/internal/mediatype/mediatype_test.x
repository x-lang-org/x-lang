// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/mediatype/mediatype_test.go
module mediatype_test

import internal.asan
import internal.mediatype
import internal.msan
import internal.race
import internal.testenv
import slices
import testing

struct Param {
    k: string,
    v: string,
}

export function test_parse_and_next_param(mutable t: &testing::T) {
    let tests: [struct { in: string, want_mt: string, want_p: [Param], want_err: Error }] = [struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "text/plain", want_mt: "text/plain" }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "  TEXT/PLAIN ; charset=utf-8 ", want_mt: "text/plain", want_p: [Param { k: "charset", v: "utf-8" }] }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "text/plain;", want_mt: "text/plain" }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "text/plain; charset=utf-8; ", want_mt: "text/plain", want_p: [Param { k: "charset", v: "utf-8" }] }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "form-data; name=\"foo\"; filename=\"bar.txt\"", want_mt: "form-data", want_p: [Param { k: "name", v: "foo" }, Param { k: "filename", v: "bar.txt" }] }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "form-data; name=\"a\\\"b\\\\c\"; filename=\"\"", want_mt: "form-data", want_p: [Param { k: "name", v: "a\"b\\c" }, Param { k: "filename", v: "" }] }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "form-data; name=\"file\"; filename=\"C:\\dev\\go\\robots.txt\"", want_mt: "form-data", want_p: [Param { k: "name", v: "file" }, Param { k: "filename", v: "C:\\dev\\go\\robots.txt" }] }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "form-data; name=\"foo\"; filename*=UTF-8''bar%20baz.txt; a*0=\"x\"; a*1=\"y\"", want_mt: "form-data", want_p: [Param { k: "name", v: "foo" }, Param { k: "filename*", v: "UTF-8''bar%20baz.txt" }, Param { k: "a*0", v: "x" }, Param { k: "a*1", v: "y" }] }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "", want_err: mediatype::err_no_media_type }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "\"attachment\"", want_err: mediatype::err_no_media_type }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "bogus bogus", want_err: mediatype::err_no_slash_after_first_token }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "bogus/<script>alert</script>", want_err: mediatype::err_no_token_after_slash }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "bogus/bogus<script>alert</script>", want_err: mediatype::err_unexpected_content_after_media_subtype }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "text/plain; boundary=", want_mt: "text/plain", want_err: mediatype::err_invalid_media_parameter }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "text/plain; ;a=1", want_mt: "text/plain", want_err: mediatype::err_invalid_media_parameter }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } {
        in: "text/plain; a=\"1\" b=\"2\"",
        want_mt: "text/plain",
        want_p: [Param { k: "a", v: "1" }],
        want_err: mediatype::err_invalid_media_parameter,
    }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "text/plain; a=\"unclosed", want_mt: "text/plain", want_err: mediatype::err_invalid_media_parameter }, struct { in: string, want_mt: string, want_p: [Param], want_err: Error } { in: "text/plain; a=\"line1\nline2\"", want_mt: "text/plain", want_err: mediatype::err_invalid_media_parameter }]
    for tc in tests {
        let (mt, mutable params, mutable err) = mediatype::parse(tc.in)
        if mt != tc.want_mt {
            t.common.errorf("Parse(%q) mediatype = %q, want %q", tc.in, mt, tc.want_mt)
        }
        if err != nil {
            if err != tc.want_err {
                t.common.errorf("Parse(%q) err = %v, want %v", tc.in, err, tc.want_err)
            }
            continue
        }
        let mutable got_p: [Param] = nil
        while params != "" {
            let mutable k: string = ""
            let mutable v: string = ""
            (k, v, params, err) = mediatype::next_param(params)
            if err != nil {
                break
            }
            if k == "" {
                break
            }
            got_p = got_p.appending(Param { k: k, v: v })
        }
        if err != tc.want_err {
            t.common.errorf("NextParam(%q) err = %v, want %v", tc.in, err, tc.want_err)
        }
        if not slices::equal(got_p, tc.want_p) {
            t.common.errorf("Parse(%q) params = %v, want %v", tc.in, got_p, tc.want_p)
        }
    }
}

export function test_decode_ext_value(mutable t: &testing::T) {
    let tests: [struct { in: string, want: string, want_ok: boolean }] = [
        struct { in: string, want: string, want_ok: boolean } { in: "UTF-8''foo-%c3%a4-%e2%82%ac.html", want: "foo-ä-€.html", want_ok: true },
        struct { in: string, want: string, want_ok: boolean } { in: "us-ascii'en'hello%20world.txt", want: "hello world.txt", want_ok: true },
        struct { in: string, want: string, want_ok: boolean } { in: "utf-8''plain.txt", want: "plain.txt", want_ok: true },
        struct { in: string, want: string, want_ok: boolean } { in: "''foo.html", want: "", want_ok: false },
        struct { in: string, want: string, want_ok: boolean } { in: "ISO-8859-1''foo.html", want: "", want_ok: false },
        struct { in: string, want: string, want_ok: boolean } { in: "UTF-8'missing-second-quote", want: "", want_ok: false },
        struct { in: string, want: string, want_ok: boolean } { in: "UTF-8''bad%2", want: "", want_ok: false },
        struct { in: string, want: string, want_ok: boolean } { in: "UTF-8''bad%zz", want: "", want_ok: false }
    ]
    for tc in tests {
        let (got, ok) = mediatype::decode_ext_value(tc.in)
        if got != tc.want or ok != tc.want_ok {
            t.common.errorf("DecodeExtValue(%q) = (%q, %v), want (%q, %v)", tc.in, got, ok, tc.want, tc.want_ok)
        }
    }
}

export function test_parse_params(mutable t: &testing::T) {
    let tests: [struct { in: string, want_name: string, want_name_set: boolean, want_file: string, want_file_set: boolean, want_err: Error }] = [struct { in: string, want_name: string, want_name_set: boolean, want_file: string, want_file_set: boolean, want_err: Error } {
        in: "; name=\"foo\"; filename=\"bar.txt\"",
        want_name: "foo",
        want_name_set: true,
        want_file: "bar.txt",
        want_file_set: true,
    }, struct { in: string, want_name: string, want_name_set: boolean, want_file: string, want_file_set: boolean, want_err: Error } {
        in: "; name=\"foo\"; filename=\"fallback.txt\"; filename*=UTF-8''bar-%c3%a4.txt",
        want_name: "foo",
        want_name_set: true,
        want_file: "bar-ä.txt",
        want_file_set: true,
    }, struct { in: string, want_name: string, want_name_set: boolean, want_file: string, want_file_set: boolean, want_err: Error } { in: "; filename*=UTF-8''bar-%c3%a4.txt; filename=\"fallback.txt\"", want_file: "bar-ä.txt", want_file_set: true }, struct { in: string, want_name: string, want_name_set: boolean, want_file: string, want_file_set: boolean, want_err: Error } { in: "; filename=\"fallback.txt\"; filename*=ISO-8859-1''bar.txt", want_file: "fallback.txt", want_file_set: true }, struct { in: string, want_name: string, want_name_set: boolean, want_file: string, want_file_set: boolean, want_err: Error } { in: "; filename*=UTF-8''a%20b.txt; filename*=UTF-8''a%20b.txt", want_file: "a b.txt", want_file_set: true }, struct { in: string, want_name: string, want_name_set: boolean, want_file: string, want_file_set: boolean, want_err: Error } { in: "; filename*=UTF-8''a.txt; filename*=UTF-8''b.txt", want_err: mediatype::err_invalid_media_parameter }, struct { in: string, want_name: string, want_name_set: boolean, want_file: string, want_file_set: boolean, want_err: Error } { in: "; name=\"a\"; name=\"b\"", want_err: mediatype::err_invalid_media_parameter }, struct { in: string, want_name: string, want_name_set: boolean, want_file: string, want_file_set: boolean, want_err: Error } { in: "; name=\"a\"; name=\"a\"; name*=UTF-8''ignored", want_name: "a", want_name_set: true }, struct { in: string, want_name: string, want_name_set: boolean, want_file: string, want_file_set: boolean, want_err: Error } { in: "; filename=\"foo.txt\"; bogus", want_err: mediatype::err_invalid_media_parameter }]
    for tc in tests {
        let params: [mediatype::Param] = [mediatype::Param { name: "name" }, mediatype::Param { name: "filename", allow_ext: true }]
        let err = mediatype::parse_params(tc.in, params)
        if err != tc.want_err {
            t.common.errorf("ParseParams(%q) err = %v, want %v", tc.in, err, tc.want_err)
            continue
        }
        if tc.want_err != nil {
            continue
        }
        if params[0].value != tc.want_name or params[0].is_set != tc.want_name_set {
            t.common.errorf("ParseParams(%q) name = (%q, %v), want (%q, %v)", tc.in, params[0].value, params[0].is_set, tc.want_name, tc.want_name_set)
        }
        if params[1].value != tc.want_file or params[1].is_set != tc.want_file_set {
            t.common.errorf("ParseParams(%q) filename = (%q, %v), want (%q, %v)", tc.in, params[1].value, params[1].is_set, tc.want_file, tc.want_file_set)
        }
    }
}

export function test_allocs(mutable t: &testing::T) {
    if race::ENABLED or asan::ENABLED or msan::ENABLED {
        t.common.skip("skipping test in race, asan, and msan modes")
    }
    testenv::skip_if_optimization_off(t)
    let inputs = ["text/event-stream; charset=utf-8", "multipart/form-data; boundary=\"abc123\"", "form-data; name=\"field\"; filename=\"file.txt\""]
    for in in inputs {
        let allocs = testing::allocs_per_run(100, function() {
            let (_, params, err) = mediatype::parse(in)
            if err != nil {
                t.common.fatal(err)
            }
            let paramset: [mediatype::Param] = [mediatype::Param { name: "name" }, mediatype::Param { name: "filename", allow_ext: true }]
            {
                let err = mediatype::parse_params(params, paramset)
                if err != nil {
                    t.common.fatal(err)
                }
            }
        })
        if allocs != 0 {
            t.common.errorf("Parse+ParseParams(%q) allocs = %v, want 0", in, allocs)
        }
    }
}
