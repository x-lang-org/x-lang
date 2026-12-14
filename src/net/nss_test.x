// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/net/nss_test.go
module net

import reflect
import testing
import time

const UBUNTU_TRUSTY_AVAHI = "# /etc/nsswitch.conf\n#\n# Example configuration of GNU Name Service Switch functionality.\n# If you have the libc-doc-reference' and nfo' packages installed, try:\n# nfo libc \"Name Service Switch\"' for information about this file.\n\npasswd:         compat\ngroup:          compat\nshadow:         compat\n\nhosts:          files mdns4_minimal [NOTFOUND=return] dns mdns4\nnetworks:       files\n\nprotocols:      db files\nservices:       db files\nethers:         db files\nrpc:            db files\n\nnetgroup:       nis\n"

export function test_parse_nss_conf(mutable t: &testing::T) {
    t.parallel()
    let tests: [struct { name: string, in: string, want: &NssConf }] = [struct { name: string, in: string, want: &NssConf } { name: "no_newline", in: "foo: a b", want: &NssConf { sources: { "foo": [NssSource { source: "a" }, NssSource { source: "b" }] } } }, struct { name: string, in: string, want: &NssConf } { name: "newline", in: "foo: a b\n", want: &NssConf { sources: { "foo": [NssSource { source: "a" }, NssSource { source: "b" }] } } }, struct { name: string, in: string, want: &NssConf } { name: "whitespace", in: "   foo:a    b    \n", want: &NssConf { sources: { "foo": [NssSource { source: "a" }, NssSource { source: "b" }] } } }, struct { name: string, in: string, want: &NssConf } { name: "comment1", in: "   foo:a    b#c\n", want: &NssConf { sources: { "foo": [NssSource { source: "a" }, NssSource { source: "b" }] } } }, struct { name: string, in: string, want: &NssConf } { name: "comment2", in: "   foo:a    b #c \n", want: &NssConf { sources: { "foo": [NssSource { source: "a" }, NssSource { source: "b" }] } } }, struct { name: string, in: string, want: &NssConf } { name: "crit", in: "   foo:a    b [!a=b    X=Y ] c#d \n", want: &NssConf { sources: { "foo": [NssSource { source: "a" }, NssSource { source: "b", criteria: [NssCriterion { negate: true, status: "a", action: "b" }, NssCriterion { status: "x", action: "y" }] }, NssSource { source: "c" }] } } }, struct { name: string, in: string, want: &NssConf } { name: "ubuntu_trusty_avahi", in: UBUNTU_TRUSTY_AVAHI, want: &NssConf { sources: {
        "passwd": [NssSource { source: "compat" }],
        "group": [NssSource { source: "compat" }],
        "shadow": [NssSource { source: "compat" }],
        "hosts": [NssSource { source: "files" }, NssSource { source: "mdns4_minimal", criteria: [NssCriterion { negate: false, status: "notfound", action: "return" }] }, NssSource { source: "dns" }, NssSource { source: "mdns4" }],
        "networks": [NssSource { source: "files" }],
        "protocols": [NssSource { source: "db" }, NssSource { source: "files" }],
        "services": [NssSource { source: "db" }, NssSource { source: "files" }],
        "ethers": [NssSource { source: "db" }, NssSource { source: "files" }],
        "rpc": [NssSource { source: "db" }, NssSource { source: "files" }],
        "netgroup": [NssSource { source: "nis" }],
    } } }]
    for tt in tests {
        let mutable got_conf = nss_str(t, tt.in)
        got_conf.mtime = time::Time {}
        if not reflect::deep_equal(got_conf, tt.want) {
            t.common.errorf("%s: mismatch\n got %#v\nwant %#v", tt.name, got_conf, tt.want)
        }
    }
}
