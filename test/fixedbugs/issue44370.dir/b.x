// Copyright 2021 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue44370.dir/b.x
module b

import "./a"

export function join_cluster_services() {
    _ = a::new_stoppable_wait_group()
}
