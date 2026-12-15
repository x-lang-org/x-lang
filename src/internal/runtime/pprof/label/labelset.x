// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package label provides common declarations used by both the [runtime] and [runtime/pprof] packages.
// The [Set] type is used for goroutine labels, and is duplicated as
// [runtime/pprof.LabelSet]. The type is duplicated due to go.dev/issue/65437
// preventing the use of a type-alias in an existing public interface.

// X 0.0.3 — src/internal/runtime/pprof/label/labelset.x
module label

import unsafe as _

// Label is a key/value pair of strings.
export struct Label {
    export key: string,
    export value: string,
}

// Set is a set of labels.
export struct Set {
    export list: [Label],
}

//x:linkname new_set internal/runtime/pprof/label.NewSet
// new_set constructs a LabelSet that wraps the provided labels.
export function new_set(list: [Label]) -> Set {
    return Set { list: list }
}
