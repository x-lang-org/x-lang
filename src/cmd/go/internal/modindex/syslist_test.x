// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file is a lightly modified copy go/build/syslist_test.go.

// Translated from go1.27.5 src/cmd/go/internal/modindex/syslist_test.go
module modindex

import go.build
import runtime
import testing

let this_os = runtime::GOOS

let this_arch = runtime::GOARCH

let other_os = another_os()

let other_arch = another_arch()

function another_os() -> string {
    if this_os != "darwin" and this_os != "ios" {
        return "darwin"
    }
    return "linux"
}

function another_arch() -> string {
    if this_arch != "amd64" {
        return "amd64"
    }
    return "386"
}

export struct GoodFileTest {
    name: string,
    result: boolean,
}

let tests: [GoodFileTest] = [
    GoodFileTest { name: "file.go", result: true },
    GoodFileTest { name: "file.c", result: true },
    GoodFileTest { name: "file_foo.go", result: true },
    GoodFileTest { name: "file_" + this_arch + ".go", result: true },
    GoodFileTest { name: "file_" + other_arch + ".go", result: false },
    GoodFileTest { name: "file_" + this_os + ".go", result: true },
    GoodFileTest { name: "file_" + other_os + ".go", result: false },
    GoodFileTest { name: "file_" + this_os + "_" + this_arch + ".go", result: true },
    GoodFileTest { name: "file_" + other_os + "_" + this_arch + ".go", result: false },
    GoodFileTest { name: "file_" + this_os + "_" + other_arch + ".go", result: false },
    GoodFileTest { name: "file_" + other_os + "_" + other_arch + ".go", result: false },
    GoodFileTest { name: "file_foo_" + this_arch + ".go", result: true },
    GoodFileTest { name: "file_foo_" + other_arch + ".go", result: false },
    GoodFileTest { name: "file_" + this_os + ".c", result: true },
    GoodFileTest { name: "file_" + other_os + ".c", result: false }
]

export function test_good_os_arch(mutable t: &testing::T) {
    for test in tests {
        if ((&build::default) as &Context).good_os_arch_file(test.name, ({string: boolean})::new()) != test.result {
            t.common.fatalf("goodOSArchFile(%q) != %v", test.name, test.result)
        }
    }
}
