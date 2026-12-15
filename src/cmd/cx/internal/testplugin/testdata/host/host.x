// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import log
import path.filepath
import plugin
import strings
import testplugin.common

function init() {
    common::X *= 5
}

// testUnnamed tests that two plugins built with .go files passed on
// the command line do not have overlapping symbols. That is,
// unnamed1.so/FuncInt and unnamed2.so/FuncInt should be distinct functions.
function test_unnamed() {
    let (mutable p, mutable err) = plugin::open("unnamed1.so")
    if err != nil {
        log::fatalf("plugin.Open(\"unnamed1.so\"): %v", err)
    }
    let (mutable fn, _tmp) = p.lookup("FuncInt")
    err = _tmp
    if err != nil {
        log::fatalf("unnamed1.so: Lookup(\"FuncInt\") failed: %v", err)
    }
    {
        let (mutable got, mutable want) = (assert_as<() -> integer>(fn)(), 1)
        if got != want {
            log::fatalf("unnamed1.so: FuncInt()=%d, want %d", got, want)
        }
    }
    (p, err) = plugin::open("unnamed2.so")
    if err != nil {
        log::fatalf("plugin.Open(\"unnamed2.so\"): %v", err)
    }
    (fn, err) = p.lookup("FuncInt")
    if err != nil {
        log::fatalf("unnamed2.so: Lookup(\"FuncInt\") failed: %v", err)
    }
    {
        let (mutable got_1, mutable want_1) = (assert_as<() -> integer>(fn)(), 2)
        if got_1 != want_1 {
            log::fatalf("unnamed2.so: FuncInt()=%d, want %d", got_1, want_1)
        }
    }
}

function main() {
    {
        let (mutable got, mutable want) = (common::X, 3 * 5)
        if got != want {
            log::fatalf("before plugin load common.X=%d, want %d", got, want)
        }
    }
    let (mutable p, mutable err) = plugin::open("plugin1.so")
    if err != nil {
        log::fatalf("plugin.Open failed: %v", err)
    }
    const WANTX = (3 * 5) * 7
    {
        let mutable got_1 = common::X
        if got_1 != WANTX {
            log::fatalf("after plugin load common.X=%d, want %d", got_1, WANTX)
        }
    }
    let (mutable seven, _tmp) = p.lookup("Seven")
    err = _tmp
    if err != nil {
        log::fatalf("Lookup(\"Seven\") failed: %v", err)
    }
    {
        let (mutable got_2, mutable want_1) = (*assert_as<&integer>(seven), 7)
        if got_2 != want_1 {
            log::fatalf("plugin1.Seven=%d, want %d", got_2, want_1)
        }
    }
    let (mutable read_func, _tmp_1) = p.lookup("ReadCommonX")
    err = _tmp_1
    if err != nil {
        log::fatalf("plugin1.Lookup(\"ReadCommonX\") failed: %v", err)
    }
    {
        let mutable got_3 = assert_as<() -> integer>(read_func)()
        if got_3 != WANTX {
            log::fatalf("plugin1.ReadCommonX()=%d, want %d", got_3, WANTX)
        }
    }
    let (mutable subp_path, _tmp_2) = filepath::abs("sub/plugin1.so")
    err = _tmp_2
    if err != nil {
        log::fatalf("filepath.Abs(%q) failed: %v", subp_path, err)
    }
    let (mutable subp, _tmp_3) = plugin::open(subp_path)
    err = _tmp_3
    if err != nil {
        log::fatalf("plugin.Open(%q) failed: %v", subp_path, err)
    }
    let (mutable func_var, _tmp_4) = subp.lookup("FuncVar")
    err = _tmp_4
    if err != nil {
        log::fatalf("sub/plugin1.Lookup(\"FuncVar\") failed: %v", err)
    }
    let mutable called = false
    *assert_as<&(() -> unit)>(func_var) = function() {
        called = true
    }
    (read_func, err) = subp.lookup("ReadCommonX")
    if err != nil {
        log::fatalf("sub/plugin1.Lookup(\"ReadCommonX\") failed: %v", err)
    }
    {
        let mutable got_4 = assert_as<() -> integer>(read_func)()
        if got_4 != WANTX {
            log::fatalf("sub/plugin1.ReadCommonX()=%d, want %d", got_4, WANTX)
        }
    }
    if not called {
        log::fatal("calling ReadCommonX did not call FuncVar")
    }
    let (mutable subf, _tmp_5) = subp.lookup("F")
    err = _tmp_5
    if err != nil {
        log::fatalf("sub/plugin1.Lookup(\"F\") failed: %v", err)
    }
    {
        let mutable gotf = assert_as<() -> integer>(subf)()
        if gotf != 17 {
            log::fatalf("sub/plugin1.F()=%d, want 17", gotf)
        }
    }
    let (mutable f, _tmp_6) = p.lookup("F")
    err = _tmp_6
    if err != nil {
        log::fatalf("plugin1.Lookup(\"F\") failed: %v", err)
    }
    {
        let mutable gotf_1 = assert_as<() -> integer>(f)()
        if gotf_1 != 3 {
            log::fatalf("plugin1.F()=%d, want 17", gotf_1)
        }
    }
    let (mutable p2, _tmp_7) = plugin::open("plugin2.so")
    err = _tmp_7
    if err != nil {
        log::fatalf("plugin.Open failed: %v", err)
    }
    {
        let (mutable got_5, mutable want_2) = (common::X, 2)
        if got_5 != want_2 {
            log::fatalf("after loading plugin2, common.X=%d, want %d", got_5, want_2)
        }
    }
    (_, err) = plugin::open("plugin2-dup.so")
    if err == nil {
        log::fatal("plugin.Open(\"plugin2-dup.so\"): duplicate open should have failed")
    }
    {
        let mutable s = err.error()
        if not strings::contains(s, "already loaded") {
            log::fatal("plugin.Open(\"plugin2.so\"): error does not mention \"already loaded\"")
        }
    }
    (_, err) = plugin::open("plugin-mismatch.so")
    if err == nil {
        log::fatal("plugin.Open(\"plugin-mismatch.so\"): should have failed")
    }
    {
        let mutable s_1 = err.error()
        if not strings::contains(s_1, "different version") {
            log::fatalf("plugin.Open(\"plugin-mismatch.so\"): error does not mention \"different version\": %v", s_1)
        }
    }
    (_, err) = plugin::open("plugin2-dup.so")
    if err == nil {
        log::fatal("plugin.Open(\"plugin2-dup.so\"): duplicate open after bad plugin should have failed")
    }
    (_, err) = plugin::open("plugin2.so")
    if err != nil {
        log::fatalf("plugin.Open(\"plugin2.so\"): second open with same name failed: %v", err)
    }
    let (mutable unexported_name_reuse, _) = p.lookup("UnexportedNameReuse")
    assert_as<() -> unit>(unexported_name_reuse)()
    (unexported_name_reuse, _) = p2.lookup("UnexportedNameReuse")
    assert_as<() -> unit>(unexported_name_reuse)()
    test_unnamed()
    fmt::println("PASS")
}
