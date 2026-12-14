// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/list/context.go
module list

import go.build

export struct Context {
    export goarch: string,
    export goos: string,
    export goroot: string,
    export gopath: string,
    export cgo_enabled: boolean,
    export use_all_files: boolean,
    export compiler: string,
    export build_tags: [string],
    export tool_tags: [string],
    export release_tags: [string],
    export install_suffix: string,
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
