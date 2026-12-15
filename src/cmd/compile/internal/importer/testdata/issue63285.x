// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module issue63285

export struct A<_: B<any>> {
}

export interface B<_> {
    private function f() -> A<B<any>>
}
