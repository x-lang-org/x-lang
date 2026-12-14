// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/base/hashdebug_test.go
module base

import bytes
import internal.bisect
import strings
import testing

export function test_hash_debug_gossahash_y(mutable t: &testing::T) {
    let mutable hd = new_hash_debug("GOSSAHASH", "y", &bytes::Buffer {})
    if hd == nil {
        t.common.errorf("NewHashDebug should not return nil for GOSSASHASH=y")
    }
    if not hd.match_pkg_func("anything", "anyfunc", nil) {
        t.common.errorf("NewHashDebug should return yes for everything for GOSSASHASH=y")
    }
}

export function test_hash_debug_gossahash_n(mutable t: &testing::T) {
    let mutable hd = new_hash_debug("GOSSAHASH", "n", &bytes::Buffer {})
    if hd == nil {
        t.common.errorf("NewHashDebug should not return nil for GOSSASHASH=n")
    }
    if hd.match_pkg_func("anything", "anyfunc", nil) {
        t.common.errorf("NewHashDebug should return no for everything for GOSSASHASH=n")
    }
}

export function test_hash_debug_gossahash_empty(mutable t: &testing::T) {
    let hd = new_hash_debug("GOSSAHASH", "", nil)
    if hd != nil {
        t.common.errorf("NewHashDebug should return nil for GOSSASHASH=\"\"")
    }
}

export function test_hash_debug_magic(mutable t: &testing::T) {
    let hd = new_hash_debug("FOOXYZZY", "y", nil)
    let hd0 = new_hash_debug("FOOXYZZY0", "n", nil)
    if hd == nil {
        t.common.errorf("NewHashDebug should have succeeded for FOOXYZZY")
    }
    if hd0 == nil {
        t.common.errorf("NewHashDebug should have succeeded for FOOXYZZY0")
    }
}

export function test_hash(mutable t: &testing::T) {
    let h0 = bisect::hash("bar", "0")
    let h1 = bisect::hash("bar", "1")
    t.common.logf("These values are used in other tests: Hash(\"bar\", \"0\")=%#64b, Hash(\"bar\", \"1\")=%#64b", h0, h1)
    if h0 == h1 {
        t.common.errorf("Hashes 0x%x and 0x%x should differ", h0, h1)
    }
}

export function test_hash_match(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    let mutable hd = new_hash_debug("GOSSAHASH", "v1110", b)
    let check = hd.match_pkg_func("bar", "0", function() -> string {
        return "note"
    })
    let msg = b.string()
    t.common.logf("message was '%s'", msg)
    if not check {
        t.common.errorf("GOSSAHASH=1110 should have matched for 'bar', '0'")
    }
    want_prefix(t, msg, "bar.0: note [bisect-match ")
    want_contains(t, msg, "\nGOSSAHASH triggered bar.0: note ")
}

export function test_y_match(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    let mutable hd = new_hash_debug("GOSSAHASH", "vy", b)
    let check = hd.match_pkg_func("bar", "0", nil)
    let msg = b.string()
    t.common.logf("message was '%s'", msg)
    if not check {
        t.common.errorf("GOSSAHASH=y should have matched for 'bar', '0'")
    }
    want_prefix(t, msg, "bar.0 [bisect-match ")
    want_contains(t, msg, "\nGOSSAHASH triggered bar.0 010100100011100101011110")
}

export function test_n_match(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    let mutable hd = new_hash_debug("GOSSAHASH", "vn", b)
    let check = hd.match_pkg_func("bar", "0", nil)
    let msg = b.string()
    t.common.logf("message was '%s'", msg)
    if check {
        t.common.errorf("GOSSAHASH=n should NOT have matched for 'bar', '0'")
    }
    want_prefix(t, msg, "bar.0 [DISABLED] [bisect-match ")
    want_contains(t, msg, "\nGOSSAHASH triggered bar.0 [DISABLED] 010100100011100101011110")
}

export function test_hash_no_match(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    let mutable hd = new_hash_debug("GOSSAHASH", "01110", b)
    let check = hd.match_pkg_func("bar", "0", nil)
    let msg = b.string()
    t.common.logf("message was '%s'", msg)
    if check {
        t.common.errorf("GOSSAHASH=001100 should NOT have matched for 'bar', '0'")
    }
    if msg != "" {
        t.common.errorf("Message should have been empty, instead %s", msg)
    }
}

export function test_hash_second_match(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    let mutable hd = new_hash_debug("GOSSAHASH", "01110/11110", b)
    let check = hd.match_pkg_func("bar", "0", nil)
    let msg = b.string()
    t.common.logf("message was '%s'", msg)
    if not check {
        t.common.errorf("GOSSAHASH=001100, GOSSAHASH0=0011 should have matched for 'bar', '0'")
    }
    want_contains(t, msg, "\nGOSSAHASH0 triggered bar")
}

function want_prefix(mutable t: &testing::T, got: string, want: string) {
    t.common.helper()
    if not strings::has_prefix(got, want) {
        t.common.errorf("want prefix %q, got:\n%s", want, got)
    }
}

function want_contains(mutable t: &testing::T, got: string, want: string) {
    t.common.helper()
    if not strings::contains(got, want) {
        t.common.errorf("want contains %q, got:\n%s", want, got)
    }
}
