// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue18419.dir/other.x
module other

export struct Exported {
    export member: integer,
}

function (e: &Exported).member_inner() -> integer {
    return 1
}
