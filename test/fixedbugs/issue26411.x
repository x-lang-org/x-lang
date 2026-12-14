// run
//x:build !nacl && !js && !wasip1
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ensure that label redefinition errors print out
// a column number that matches the start of the current label's
// definition instead of the label delimiting token ":"

// X 0.0.1 — test/fixedbugs/issue26411.x
module main

import bytes
import fmt
import io.ioutil
import log
import os
import os.exec
import path.filepath
import regexp

function main() {
    let (tmpdir, err) = ioutil::temp_dir("", "issue26411")
    if err != nil {
        log::fatalf("Failed to create temporary directory: %v", err)
    }
    defer os::remove_all(tmpdir)
    let tests: [struct { code: string, errors: [string] }] = [struct { code: string, errors: [string] } { code: "\npackage main\n\nfunc main() {\nfoo:\nfoo:\n}\n", errors: ["^.+:5:1: label foo defined and not used\n", ".+:6:1: label foo already defined at .+:5:1\n$"] }, struct { code: string, errors: [string] } { code: "\npackage main\n\nfunc main() {\n\n            bar:\n   bar:\nbar:\nbar            :\n}\n", errors: ["^.+:6:13: label bar defined and not used\n", ".+:7:4: label bar already defined at .+:6:13\n", ".+:8:1: label bar already defined at .+:6:13\n", ".+:9:1: label bar already defined at .+:6:13\n$"] }]
    for (i, test) in tests {
        let filename = filepath::join(tmpdir, fmt::sprintf("%d.go", i))
        {
            let err = ioutil::write_file(filename, test.code as [byte], 0o644)
            if err != nil {
                log::printf("#%d: failed to create file %s", i, filename)
                continue
            }
        }
        let (mutable output, _) = exec::command("go", "tool", "compile", "-p=p", filename).combined_output()
        for err in test.errors {
            let mutable rx = regexp::must_compile(err)
            let match = rx.find(output)
            output = bytes::replace(output, match, nil, 1)
        }
        if output.length() != 0 {
            log::printf("Test case %d has unmatched errors:\n%s", i, output)
        }
    }
}
