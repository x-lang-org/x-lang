// asmcheck
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/typeswitch.x
module codegen

export interface Ix {
    function x()
}

export interface Iy {
    function y()
}

export interface Iz {
    function z()
}

function sw_xyz(a: Ix) {
    when a is {
        Iy as t => {
            t.y()
        }
        Iz as t => {
            t.z()
        }
    }
}

export interface Ig<T> {
    function g() -> T
}

function sw_gyz<T>(a: Ig<T>) {
    when a is {
        Iy as t => {
            t.y()
        }
        Iz as t => {
            t.z()
        }
        interface { function g() -> T } as t => {
            t.g()
        }
    }
}

function sw_e2_g<T>(a: any) {
    when a is {
        Iy as t => {
            t.y()
        }
        Ig<T> as t => {
            t.g()
        }
    }
}

function sw_i2_g<T>(a: Ix) {
    when a is {
        Iy as t => {
            t.y()
        }
        Ig<T> as t => {
            t.g()
        }
    }
}

function sw_caller() {
    sw_gyz<integer>(nil as Ig<integer>)
    sw_e2_g<integer>(nil as Ig<integer>)
    sw_i2_g<integer>(nil as Ix)
}
