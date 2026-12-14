// asmcheck
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/reflect_type.x
module codegen

import reflect

function int_ptr_type_size() -> uintptr {
    return reflect::type_for<&integer>().size()
}

function int_ptr_type_kind() -> reflect::Kind {
    return reflect::type_for<&integer>().kind()
}
