// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19359.x
module main

import fmt

function set(mutable m: {any: any}, key: any) -> Error {
    let mutable err: Error = nil
    _ = err
    defer function() {
        {
            let r = recover()
            if r != nil {
                err = fmt::errorf("set failed: %v", r)
            }
        }
    }()
    m[key] = nil
    return nil
}

function del(m: {any: any}, key: any) -> Error {
    let mutable err: Error = nil
    _ = err
    defer function() {
        {
            let r = recover()
            if r != nil {
                err = fmt::errorf("del failed: %v", r)
            }
        }
    }()
    m.remove(key)
    return nil
}

function add_int(mutable m: {any: integer}, key: any) -> Error {
    let mutable err: Error = nil
    _ = err
    defer function() {
        {
            let r = recover()
            if r != nil {
                err = fmt::errorf("addInt failed: %v", r)
            }
        }
    }()
    m[key] += 2018
    return nil
}

function add_str(mutable m: {any: string}, key: any) -> Error {
    let mutable err: Error = nil
    _ = err
    defer function() {
        {
            let r = recover()
            if r != nil {
                err = fmt::errorf("addStr failed: %v", r)
            }
        }
    }()
    m[key] += "hello, go"
    return nil
}

function append_int(mutable m: {any: [integer]}, key: any) -> Error {
    let mutable err: Error = nil
    _ = err
    defer function() {
        {
            let r = recover()
            if r != nil {
                err = fmt::errorf("appendInt failed: %v", r)
            }
        }
    }()
    m[key] = m[key].appending(2018)
    return nil
}

function append_str(mutable m: {any: [string]}, key: any) -> Error {
    let mutable err: Error = nil
    _ = err
    defer function() {
        {
            let r = recover()
            if r != nil {
                err = fmt::errorf("addStr failed: %v", r)
            }
        }
    }()
    m[key] = m[key].appending("hello, go")
    return nil
}

function main() {
    let m = ({any: any})::new()
    set(m, ([integer]) { 1, 2, 3 })
    set(m, "abc")
    del(m, ([integer]) { 1, 2, 3 })
    del(m, "abc")
    let mi = ({any: integer})::new()
    add_int(mi, ([integer]) { 1, 2, 3 })
    add_int(mi, "abc")
    let ms = ({any: string})::new()
    add_str(ms, ([integer]) { 1, 2, 3 })
    add_str(ms, "abc")
    let mia = ({any: [integer]})::new()
    append_int(mia, ([integer]) { 1, 2, 3 })
    let msa = ({any: [string]})::new()
    append_str(msa, "abc")
}
