// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/pods/pods_test.go
module pods_test

import fmt
import hash.fnv
import internal.coverage
import internal.coverage.pods
import os
import path.filepath
import runtime
import testing

export function test_pod_collection(mutable t: &testing::T) {
    let mkdir = function(d: string, perm: os::FileMode) -> string {
        let dp = filepath::join(t.common.temp_dir(), d)
        {
            let err = os::mkdir(dp, perm)
            if err != nil {
                t.common.fatal(err)
            }
        }
        return dp
    }
    let mkfile = function(d: string, fn: string) -> string {
        let fp = filepath::join(d, fn)
        {
            let err = os::write_file(fp, "foo" as [byte], 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
        return fp
    }
    let mkmeta = function(dir: string, tag: string) -> string {
        let h = fnv::new128a()
        h.write(tag as [byte])
        let hash = h.sum(nil)
        let fn = fmt::sprintf("%s.%x", coverage::META_FILE_PREF, hash)
        return mkfile(dir, fn)
    }
    let mkcounter = function(dir: string, tag: string, nt: integer, pid: integer) -> string {
        let h = fnv::new128a()
        h.write(tag as [byte])
        let hash = h.sum(nil)
        let fn = fmt::sprintf(coverage::COUNTER_FILE_TEMPL, coverage::COUNTER_FILE_PREF, hash, pid, nt)
        return mkfile(dir, fn)
    }
    let trim = function(path: string) -> string {
        let b = filepath::base(path)
        let d = filepath::dir(path)
        let db = filepath::base(d)
        return db + "/" + b
    }
    let pod_to_string = function(p: pods::Pod) -> string {
        let mutable rv = trim(p.meta_file) + " [\n"
        for (k, df) in p.counter_data_files {
            rv += trim(df)
            if p.origins != nil {
                rv += fmt::sprintf(" o:%d", p.origins[k])
            }
            rv += "\n"
        }
        return rv + "]"
    }
    let o1 = mkdir("o1", 0o777)
    let o2 = mkdir("o2", 0o777)
    mkfile(o1, "blah.txt")
    mkfile(o1, "something.exe")
    mkmeta(o1, "m1")
    mkcounter(o1, "m1", 1, 42)
    mkcounter(o1, "m1", 2, 41)
    mkcounter(o1, "m1", 2, 40)
    mkcounter(o1, "orphan", 9, 39)
    mkmeta(o2, "m2")
    mkcounter(o2, "m2", 1, 38)
    mkcounter(o2, "m2", 2, 37)
    mkcounter(o2, "m2", 3, 36)
    mkmeta(o2, "m1")
    mkcounter(o2, "m1", 11, 35)
    let (podlist, mutable err) = pods::collect_pods([o1, o2], true)
    if err != nil {
        t.common.fatal(err)
    }
    if podlist.length() != 2 {
        t.common.fatalf("expected 2 pods got %d pods", podlist.length())
    }
    for (k, p) in podlist {
        t.common.logf("%d: mf=%s\n", k, p.meta_file)
    }
    let expected = ["o1/covmeta.0880952782ab1be95aa0733055a4d06b [\no1/covcounters.0880952782ab1be95aa0733055a4d06b.40.2 o:0\no1/covcounters.0880952782ab1be95aa0733055a4d06b.41.2 o:0\no1/covcounters.0880952782ab1be95aa0733055a4d06b.42.1 o:0\no2/covcounters.0880952782ab1be95aa0733055a4d06b.35.11 o:1\n]", "o2/covmeta.0880952783ab1be95aa0733055a4d1a6 [\no2/covcounters.0880952783ab1be95aa0733055a4d1a6.36.3 o:1\no2/covcounters.0880952783ab1be95aa0733055a4d1a6.37.2 o:1\no2/covcounters.0880952783ab1be95aa0733055a4d1a6.38.1 o:1\n]"]
    for (k, exp) in expected {
        let got = pod_to_string(podlist[k])
        if exp != got {
            t.common.errorf("pod %d: expected:\n%s\ngot:\n%s", k, exp, got)
        }
    }
    if runtime::GOOS == "linux" {
        let dbad = "/dev/null"
        (_, err) = pods::collect_pods([dbad], true)
        if err == nil {
            t.common.errorf("executed error due to unreadable dir")
        }
    }
}
