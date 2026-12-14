// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build gccgo

// X 0.0.1 — src/go/build/gccgo.x
module build

import runtime

// get_tool_dir returns the default value of ToolDir.
function get_tool_dir() -> string {
    return env_or("GCCGOTOOLDIR", runtime::gccgotooldir)
}
