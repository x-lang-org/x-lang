// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/auth/userauth_test.go
module auth

import net.http
import reflect
import testing

export function test_parse_user_auth(mutable t: &testing::T) {
    let data = "https://example.com\n\nAuthorization: Basic YWxhZGRpbjpvcGVuc2VzYW1l\nAuthorization: Basic jpvcGVuc2VzYW1lYWxhZGRpb\n\nhttps://hello.com\n\nAuthorization: Basic GVuc2VzYW1lYWxhZGRpbjpvc\nAuthorization: Basic 1lYWxhZGRplW1lYWxhZGRpbs\nData: Test567\n\n"
    let header1 = { "Authorization": ["Basic YWxhZGRpbjpvcGVuc2VzYW1l", "Basic jpvcGVuc2VzYW1lYWxhZGRpb"] }
    let header2 = { "Authorization": ["Basic GVuc2VzYW1lYWxhZGRpbjpvc", "Basic 1lYWxhZGRplW1lYWxhZGRpbs"], "Data": ["Test567"] }
    let (credentials, err) = parse_user_auth(data)
    if err != nil {
        t.common.errorf("parseUserAuth(%s): %v", data, err)
    }
    let (mutable got_header, mutable ok) = credentials["example.com"]
    if not ok or not reflect::deep_equal(got_header, header1) {
        t.common.errorf("parseUserAuth(%s):\nhave %q\nwant %q", data, got_header, header1)
    }
    (got_header, ok) = credentials["hello.com"]
    if not ok or not reflect::deep_equal(got_header, header2) {
        t.common.errorf("parseUserAuth(%s):\nhave %q\nwant %q", data, got_header, header2)
    }
}

export function test_parse_user_auth_invalid(mutable t: &testing::T) {
    let test_cases = [
        "https://example.com\nAuthorization: Basic AVuc2VzYW1lYWxhZGRpbjpvc\n\n",
        "Authorization: Basic AVuc2VzYW1lYWxhZGRpbjpvc\n\n",
        "https://example.com\n\nAuthorization: Basic YWxhZGRpbjpvcGVuc2VzYW1l\nAuthorization: Basic jpvcGVuc2VzYW1lYWxhZGRpb\n\nAuthorization: Basic GVuc2VzYW1lYWxhZGRpbjpvc\nAuthorization: Basic 1lYWxhZGRplW1lYWxhZGRpbs\nData: Test567\n\n",
        "Authorization: Basic AVuc2VzYW1lYWxhZGRpbjpvc\n\nhttps://example.com\n\n",
        "https://example.com\n", "https://example.com\n\n",
        "https://example.com\n\nAuthorization: Basic YWxhZGRpbjpvcGVuc2VzYW1l\nAuthorization: Basic jpvcGVuc2VzYW1lYWxhZGRpb\nhttps://hello.com\n\nAuthorization: Basic GVuc2VzYW1lYWxhZGRpbjpvc\nAuthorization: Basic 1lYWxhZGRplW1lYWxhZGRpbs\nData: Test567\n\n",
        "https://example.com/\n Authorization: Basic YWxhZGRpbjpvcGVuc2VzYW1l\n",
        "https://example.com\n\nAuthorization: Basic YWxhZGRpbjpvcGVuc2VzYW1l\n Authorization: Basic jpvcGVuc2VzYW1lYWxhZGRpb\n",
        "https://example.com\n\nAuthorization: Basic YWxhZGRpbjpvcGVuc2VzYW1l\n Authorization: Basic jpvcGVuc2VzYW1lYWxhZGRpb\n Authorization: Basic dGhpc2lzYWxvbmdzdHJpbmc=\n",
        "https://example.com\n\nAuthorization: Basic YWxhZGRpbjpvcGVuc2VzYW1l\n  Authorization: Basic jpvcGVuc2VzYW1lYWxhZGRpb\n",
        "https://example.com\n\nAuthorization: Basic YWxhZGRpbjpvcGVuc2VzYW1l\n        Authorization: Basic jpvcGVuc2VzYW1lYWxhZGRpb\n",
        " https://example.com\n\nAuthorization: Basic YWxhZGRpbjpvcGVuc2VzYW1l\n",
        "https://example.com\n\n\nAuthorization: Basic YWxhZGRpbjpvcGVuc2VzYW1l\n"
    ]
    for tc in test_cases {
        {
            let (credentials, err) = parse_user_auth(tc)
            if err == nil {
                t.common.errorf("parseUserAuth(%s) should have failed, but got: %v", tc, credentials)
            }
        }
    }
}

export function test_parse_user_auth_duplicated(mutable t: &testing::T) {
    let data = "https://example.com\n\nAuthorization: Basic YWxhZGRpbjpvcGVuc2VzYW1l\nAuthorization: Basic jpvcGVuc2VzYW1lYWxhZGRpb\n\nhttps://example.com\n\nAuthorization: Basic GVuc2VzYW1lYWxhZGRpbjpvc\nAuthorization: Basic 1lYWxhZGRplW1lYWxhZGRpbs\nData: Test567\n\n"
    let header = { "Authorization": ["Basic GVuc2VzYW1lYWxhZGRpbjpvc", "Basic 1lYWxhZGRplW1lYWxhZGRpbs"], "Data": ["Test567"] }
    let (credentials, err) = parse_user_auth(data)
    if err != nil {
        t.common.errorf("parseUserAuth(%s): %v", data, err)
    }
    let (got_header, ok) = credentials["example.com"]
    if not ok or not reflect::deep_equal(got_header, header) {
        t.common.errorf("parseUserAuth(%s):\nhave %q\nwant %q", data, got_header, header)
    }
}

export function test_parse_user_auth_empty_header(mutable t: &testing::T) {
    let data = "https://example.com\n\n\n"
    let header = http::Header::new()
    let (credentials, err) = parse_user_auth(data)
    if err != nil {
        t.common.errorf("parseUserAuth(%s): %v", data, err)
    }
    let (got_header, ok) = credentials["example.com"]
    if not ok or not reflect::deep_equal(got_header, header) {
        t.common.errorf("parseUserAuth(%s):\nhave %q\nwant %q", data, got_header, header)
    }
}

export function test_parse_user_auth_empty(mutable t: &testing::T) {
    let data = ""
    let (credentials, err) = parse_user_auth(data)
    if err != nil {
        t.common.errorf("parseUserAuth(%s) should have succeeded", data)
    }
    if credentials == nil {
        t.common.errorf("parseUserAuth(%s) should have returned a non-nil credential map, but got %v", data, credentials)
    }
}
