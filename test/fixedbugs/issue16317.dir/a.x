// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue16317.dir/a.x
module a

import unsafe

export function const_unsafe_pointer() -> unsafe::Pointer {
    return 0 as uintptr as unsafe::Pointer
}
