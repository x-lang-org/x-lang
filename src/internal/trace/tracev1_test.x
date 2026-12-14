// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/tracev1_test.go
module trace_test

import internal.trace
import internal.trace.testtrace
import internal.trace.version
import io
import os
import path.filepath
import testing

export function test_trace_v1(mutable t: &testing::T) {
    let (traces, err) = filepath::glob("./internal/tracev1/testdata/*_good")
    if err != nil {
        t.common.fatalf("failed to glob for tests: %s", err)
    }
    let mutable tested_user_regions: boolean = false
    for p in traces {
        let (test_name, err) = filepath::rel("./internal/tracev1/testdata", p)
        if err != nil {
            t.common.fatalf("failed to relativize testdata path: %s", err)
        }
        t.run(test_name, function(mutable t: &testing::T) {
            let (mutable f, mutable err) = os::open(p)
            if err != nil {
                t.common.fatalf("failed to open test %q: %s", p, err)
            }
            defer f.close()
            let mutable tr: &trace::Reader = nil
            (tr, err) = trace::new_reader(f)
            if err != nil {
                t.common.fatalf("failed to create reader: %s", err)
            }
            let mutable v = testtrace::new_validator()
            v.go_version = version::GO121
            loop {
                let (ev, err) = tr.read_event()
                if err != nil {
                    if err == io::eof {
                        break
                    }
                    t.common.fatalf("couldn't read converted event: %s", err)
                }
                {
                    let err = v.event(ev)
                    if err != nil {
                        t.common.fatalf("converted event did not validate; event: \n%s\nerror: %s", ev, err)
                    }
                }
                if test_name == "user_task_region_1_21_good" {
                    tested_user_regions = true
                    let valid_regions = { "post-existing region": struct {}, "region0": struct {}, "region1": struct {} }
                    when ev.kind() is {
                        trace::EVENT_REGION_BEGIN | trace::EVENT_REGION_END => {
                            {
                                let (_, ok) = valid_regions[ev.region().type]
                                if not ok {
                                    t.common.fatalf("converted event has unexpected region type:\n%s", ev)
                                }
                            }
                        }
                        trace::EVENT_TASK_BEGIN | trace::EVENT_TASK_END => {
                            if ev.task().type != "task0" {
                                t.common.fatalf("converted event has unexpected task type name:\n%s", ev)
                            }
                        }
                        trace::EVENT_LOG => {
                            let l = ev.log()
                            if l.task != 1 or l.category != "key0" or l.message != "0123456789abcdef" {
                                t.common.fatalf("converted event has unexpected user log:\n%s", ev)
                            }
                        }
                    }
                }
            }
        })
    }
    if not tested_user_regions {
        t.common.fatal("didn't see expected test case user_task_region_1_21_good")
    }
}
