// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/filetransport_test.go
module http

import io
import os
import path.filepath
import testing
import testing.fstest

function checker(mutable t: &testing::T) -> (string, Error) -> unit {
    return function(call: string, err: Error) {
        if err == nil {
            return
        }
        t.common.fatalf("%s: %v", call, err)
    }
}

export function test_file_transport(mutable t: &testing::T) {
    let check = checker(t)
    let dname = t.common.temp_dir()
    let fname = filepath::join(dname, "foo.txt")
    let mutable err = os::write_file(fname, "Bar" as [byte], 0o644)
    check("WriteFile", err)
    defer os::remove(fname)
    let mutable tr = &Transport {}
    tr.register_protocol("file", new_file_transport(dname as Dir))
    let mutable c = &Client { transport: tr }
    let foo_ur_ls = ["file:///foo.txt", "file://../foo.txt"]
    for urlstr in foo_ur_ls {
        let (mutable res, mutable err) = c.get(urlstr)
        check("Get " + urlstr, err)
        if res.status_code != 200 {
            t.common.errorf("for %s, StatusCode = %d, want 200", urlstr, res.status_code)
        }
        if res.content_length != -1 {
            t.common.errorf("for %s, ContentLength = %d, want -1", urlstr, res.content_length)
        }
        if res.body == nil {
            t.common.fatalf("for %s, nil Body", urlstr)
        }
        let mutable slurp: [byte] = nil
        (slurp, err) = io::read_all(res.body)
        res.body.close()
        check("ReadAll " + urlstr, err)
        if slurp as string != "Bar" {
            t.common.errorf("for %s, got content %q, want %q", urlstr, slurp as string, "Bar")
        }
        {
            let got = res.request.url.string()
            if got != urlstr {
                t.common.errorf("for %s, Response.Request.URL = %s, want = %s", urlstr, got, urlstr)
            }
        }
    }
    const BAD_URL = "file://../no-exist.txt"
    let mutable res: &Response = nil
    (res, err) = c.get(BAD_URL)
    check("Get " + BAD_URL, err)
    if res.status_code != 404 {
        t.common.errorf("for %s, StatusCode = %d, want 404", BAD_URL, res.status_code)
    }
    res.body.close()
}

export function test_file_transport_fs(mutable t: &testing::T) {
    let check = checker(t)
    let fsys = { "index.html": &fstest::MapFile { "index.html says hello" as [byte] } }
    let mutable tr = &Transport {}
    tr.register_protocol("file", new_file_transport_fs(fsys))
    let mutable c = &Client { transport: tr }
    for (fname, mfile) in fsys {
        let urlstr = "file:///" + fname
        let (res, mutable err) = c.get(urlstr)
        check("Get " + urlstr, err)
        if res.status_code != 200 {
            t.common.errorf("for %s, StatusCode = %d, want 200", urlstr, res.status_code)
        }
        if res.content_length != -1 {
            t.common.errorf("for %s, ContentLength = %d, want -1", urlstr, res.content_length)
        }
        if res.body == nil {
            t.common.fatalf("for %s, nil Body", urlstr)
        }
        let mutable slurp: [byte] = nil
        (slurp, err) = io::read_all(res.body)
        res.body.close()
        check("ReadAll " + urlstr, err)
        if slurp as string != mfile.data as string {
            t.common.errorf("for %s, got content %q, want %q", urlstr, slurp as string, "Bar")
        }
    }
    const BAD_URL = "file://../no-exist.txt"
    let (res, err) = c.get(BAD_URL)
    check("Get " + BAD_URL, err)
    if res.status_code != 404 {
        t.common.errorf("for %s, StatusCode = %d, want 404", BAD_URL, res.status_code)
    }
    res.body.close()
}
