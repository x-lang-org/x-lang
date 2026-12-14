// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/auth/gitauth_test.go
module auth

import strings
import testing

export function test_parse_git_auth(mutable t: &testing::T) {
    let test_cases: [struct { gitauth: string, want_prefix: string, want_username: string, want_password: string }] = [struct { gitauth: string, want_prefix: string, want_username: string, want_password: string } {
        gitauth: "\nprotocol=https\nhost=example.com\nusername=bob\npassword=secr3t\n",
        want_prefix: "https://example.com",
        want_username: "bob",
        want_password: "secr3t",
    }, struct { gitauth: string, want_prefix: string, want_username: string, want_password: string } {
        gitauth: "\nprotocol=https\nhost=example.com\nusername=bob\npassword=secr3t\nurl=invalid\n",
        want_prefix: "https://example.com",
        want_username: "bob",
        want_password: "secr3t",
    }, struct { gitauth: string, want_prefix: string, want_username: string, want_password: string } {
        gitauth: "\nprotocol=https\nhost=example.com\nusername=bob\npassword=secr3t\nurl=https://go.dev\n",
        want_prefix: "https://go.dev",
        want_username: "bob",
        want_password: "secr3t",
    }, struct { gitauth: string, want_prefix: string, want_username: string, want_password: string } {
        gitauth: "\n",
        want_prefix: "",
        want_username: "",
        want_password: "",
    }, struct { gitauth: string, want_prefix: string, want_username: string, want_password: string } {
        gitauth: "\nprotocol:https\nhost:example.com\nusername:bob\npassword:secr3t\n",
        want_prefix: "",
        want_username: "",
        want_password: "",
    }]
    for tc in test_cases {
        let (parsed_prefix, username, password) = parse_git_auth(tc.gitauth as [byte])
        if parsed_prefix != tc.want_prefix {
            t.common.errorf("parseGitAuth(%s):\nhave %q\nwant %q", tc.gitauth, parsed_prefix, tc.want_prefix)
        }
        if username != tc.want_username {
            t.common.errorf("parseGitAuth(%s):\nhave %q\nwant %q", tc.gitauth, username, tc.want_username)
        }
        if password != tc.want_password {
            t.common.errorf("parseGitAuth(%s):\nhave %q\nwant %q", tc.gitauth, password, tc.want_password)
        }
    }
}

export function benchmark_parse_git_auth(mutable b: &testing::B) {
    let test_cases: [struct { name: string, data: [byte] }] = [struct { name: string, data: [byte] } { name: "standard", data: "\nprotocol=https\nhost=example.com\nusername=bob\npassword=secr3t\n" as [byte] }, struct { name: string, data: [byte] } { name: "with_url", data: "\nprotocol=https\nhost=example.com\nusername=bob\npassword=secr3t\nurl=https://example.com/repo\n" as [byte] }, struct { name: string, data: [byte] } { name: "minimal", data: "\nprotocol=https\nhost=example.com\n" as [byte] }, struct { name: string, data: [byte] } { name: "complex", data: function() -> [byte] {
        let mutable builder = strings::Builder {}
        builder.write_string("protocol=https\n")
        builder.write_string("host=example.com\n")
        builder.write_string("username=longusernamenamename\n")
        builder.write_string("password=longpasswordwithmanycharacters123456789\n")
        builder.write_string("url=https://example.com/very/long/path/to/repository\n")
        builder.write_string("extra1=value1\n")
        builder.write_string("extra2=value2\n")
        return builder.string() as [byte]
    }() }, struct { name: string, data: [byte] } { name: "empty", data: "" as [byte] }, struct { name: string, data: [byte] } { name: "malformed", data: "\nprotocol:https\nhost:example.com\nusername:bob\npassword:secr3t\n" as [byte] }]
    for tc in test_cases {
        b.run(tc.name, function(mutable b: &testing::B) {
            b.reset_timer()
            while b.loop() {
                let (prefix, username, password) = parse_git_auth(tc.data)
                _ = prefix
                _ = username
                _ = password
            }
        })
    }
}
