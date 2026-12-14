// errorcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue6977.x
module p

import io

export interface I {
    private function f()
    function string() -> string
}

export interface J {
    private function g()
    function string() -> string
}

export alias IJ1 = interface { I; J }

export alias IJ2 = interface { private function f(); private function g(); function string() -> string }

export interface ReadWriteCloser extends io::ReadCloser, io::WriteCloser {}

export interface M {
    private function m()
}

export interface M32 {
    private function m() -> int32
}

export interface M64 {
    private function m() -> int64
}

export interface U1 {
    private function m()
}

export interface U2 extends M {
    private function m()
}

export interface U3 extends M {
    private function m()
}

export interface U4 extends M, M, M {}

export interface U5 extends U1, U2, U3, U4 {}

export interface U6 {
    private function m()
    private function m()
}

export interface U7 extends M32 {
    private function m()
}

export interface U8 extends M32 {
    private function m()
}

export interface U9 extends M32, M64 {}
