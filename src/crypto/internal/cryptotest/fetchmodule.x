// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/cryptotest/fetchmodule.go
module cryptotest

import bytes
import encoding.json
import internal.testenv
import os
import os.exec
import testing

// fetch_module fetches the module at the given version and returns the directory
// containing its source tree. It skips the test if fetching modules is not
// possible in this environment.
export function fetch_module(mutable t: &testing::T, module_val: string, version: string) -> string {
    testenv::must_have_external_network(t)
    let (out, mutable err) = testenv::clean_cmd_env(testenv::command(t, testenv::go_tool_path(t), "env", "GOMODCACHE")).output()
    if err != nil {
        t.common.errorf("%s env GOMODCACHE: %v\n%s", testenv::go_tool_path(t), err, out)
        {
            let (ee, ok) = try_as<&exec::ExitError>(err)
            if ok {
                t.common.logf("%s", ee.stderr)
            }
        }
        t.common.fail_now()
    }
    let mutable modcache_ok = false
    {
        let gomodcache = bytes::trim_space(out) as string
        if gomodcache != "" {
            {
                let (_, err) = os::stat(gomodcache)
                if err == nil {
                    modcache_ok = true
                }
            }
        }
    }
    if not modcache_ok {
        t.setenv("GOMODCACHE", t.common.temp_dir())
        t.setenv("GOFLAGS", os::getenv("GOFLAGS") + " -modcacherw")
    }
    t.common.logf("fetching %s@%s\n", module_val, version)
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "mod", "download", "-json", module_val + "@" + version)
    let mutable stderr = bytes::Buffer {}
    cmd.stderr = &stderr
    let mutable output: [byte] = nil
    (output, err) = cmd.output()
    if err != nil {
        t.common.fatalf("failed to download %s@%s: %s\nstdout:\n%s\nstderr:\n%s\n", module_val, version, err, output, stderr.bytes())
    }
    if stderr.len() > 0 {
        t.common.logf("go mod download stderr:\n%s", stderr.bytes())
    }
    let mutable j = struct { export dir: string } {}
    {
        let err = json::unmarshal(output, &j)
        if err != nil {
            t.common.fatalf("failed to parse 'go mod download': %s\nstdout:\n%s\nstderr:\n%s\n", err, output, stderr.bytes())
        }
    }
    return j.dir
}
