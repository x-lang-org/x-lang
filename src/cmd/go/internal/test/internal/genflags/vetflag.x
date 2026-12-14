// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/test/internal/genflags/vetflag.go
module genflags

import bytes
import cmd.go.internal.base
import encoding.json
import fmt
import os.exec
import regexp
import sort

// vet_analyzers computes analyzers and their aliases supported by vet.
export function vet_analyzers() -> ([string], Error) {
    let tool = base::tool("vet")
    let mutable vetcmd = exec::command(tool, "-flags")
    let mutable out = &bytes::Buffer {}
    vetcmd.stdout = out
    {
        let err = vetcmd.run()
        if err != nil {
            return (nil, fmt::errorf("go vet: can't execute %s -flags: %v\n", tool, err))
        }
    }
    let mutable analysis_flags: [struct { export name: string, export bool: boolean, export usage: string }] = nil
    {
        let err = json::unmarshal(out.bytes(), &analysis_flags)
        if err != nil {
            return (nil, fmt::errorf("go vet: can't unmarshal JSON from %s -flags: %v", tool, err))
        }
    }
    let mutable analyzer_set = ({string: boolean})::new()
    let mutable r_enable = regexp::must_compile("^enable .+ analysis$")
    for flag in analysis_flags {
        if r_enable.match_string(flag.usage) {
            analyzer_set[flag.name] = true
        }
    }
    let mutable r_deprecated = regexp::must_compile("^deprecated alias for -(?P<analyzer>(.+))$")
    let original_value = function(value: string) -> string {
        let match = r_deprecated.find_string_submatch(value)
        if match.length() < 2 {
            return ""
        }
        return match[1]
    }
    for flag in analysis_flags {
        {
            let o = original_value(flag.usage)
            if analyzer_set[o] {
                analyzer_set[flag.name] = true
            }
        }
    }
    let mutable analyzers: [string] = nil
    for a in analyzer_set.keys() {
        analyzers = analyzers.appending(a)
    }
    sort::strings(analyzers)
    return (analyzers, nil)
}
