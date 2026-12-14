// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build gccgo

// Translated from go1.27.5 src/go/build/gccgo.go
module build

import runtime

// get_tool_dir returns the default value of ToolDir.
function get_tool_dir() -> string {
    return env_or("GCCGOTOOLDIR", runtime::gccgotooldir)
}
