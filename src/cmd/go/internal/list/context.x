// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/list/context.x
module list

import go.build

export struct Context {
    export goarch: string `json:",omitempty"`,
    export goos: string `json:",omitempty"`,
    export goroot: string `json:",omitempty"`,
    export gopath: string `json:",omitempty"`,
    export cgo_enabled: boolean `json:",omitempty"`,
    export use_all_files: boolean `json:",omitempty"`,
    export compiler: string `json:",omitempty"`,
    export build_tags: [string] `json:",omitempty"`,
    export tool_tags: [string] `json:",omitempty"`,
    export release_tags: [string] `json:",omitempty"`,
    export install_suffix: string `json:",omitempty"`,
}

function new_context(c: &build::Context) -> &Context {
    return &Context {
        goarch: c.goarch,
        goos: c.goos,
        goroot: c.goroot,
        gopath: c.gopath,
        cgo_enabled: c.cgo_enabled,
        use_all_files: c.use_all_files,
        compiler: c.compiler,
        build_tags: c.build_tags,
        tool_tags: c.tool_tags,
        release_tags: c.release_tags,
        install_suffix: c.install_suffix,
    }
}
