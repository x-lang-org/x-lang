// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/testtrace/helpers.go
module testtrace

import bytes
import fmt
import internal.testenv
import internal.trace.raw
import internal.trace.version
import io
import os
import strings
import testing

// dump saves the trace to a file or the test log.
export function dump(mutable t: &testing::T, test_name: string, trace_bytes: [byte], force_to_file: boolean) {
    let on_builder = testenv::builder() != ""
    let on_old_builder = not strings::contains(testenv::builder(), "gotip") and not strings::contains(testenv::builder(), "go1")
    if on_builder and not force_to_file {
        let s = dump_trace_to_text(t, trace_bytes)
        if on_old_builder and s.length() > (1 << 20) + (512 << 10) {
            t.common.logf("text trace too large to dump (%d bytes)", s.length())
        } else {
            t.common.log(s)
            t.common.log("Convert this to a raw trace with `go test internal/trace/testtrace -convert in.tracetxt -out out.trace`")
        }
    } else {
        t.common.logf("wrote trace to file: %s", dump_trace_to_file(t, test_name, trace_bytes))
    }
}

function dump_trace_to_text(mutable t: &testing::T, b: [byte]) -> string {
    t.common.helper()
    let (mutable br, mutable err) = raw::new_reader(bytes::new_reader(b))
    if err != nil {
        t.common.fatalf("dumping trace: %v", err)
    }
    let mutable sb = strings::Builder {}
    let mutable tw: &raw::TextWriter = nil
    (tw, err) = raw::new_text_writer(&sb, version::CURRENT)
    if err != nil {
        t.common.fatalf("dumping trace: %v", err)
    }
    loop {
        let (ev, err) = br.read_event()
        if err == io::eof {
            break
        }
        if err != nil {
            t.common.fatalf("dumping trace: %v", err)
        }
        {
            let err = tw.write_event(ev)
            if err != nil {
                t.common.fatalf("dumping trace: %v", err)
            }
        }
    }
    return sb.string()
}

function dump_trace_to_file(mutable t: &testing::T, test_name: string, b: [byte]) -> string {
    t.common.helper()
    let name = fmt::sprintf("%s.trace.", test_name)
    let (mutable f, err) = os::create_temp(t.common.artifact_dir(), name)
    if err != nil {
        t.common.fatalf("creating temp file: %v", err)
    }
    defer f.close()
    {
        let (_, err) = io::copy(f, bytes::new_reader(b))
        if err != nil {
            t.common.fatalf("writing trace dump to %q: %v", f.name(), err)
        }
    }
    return f.name()
}
