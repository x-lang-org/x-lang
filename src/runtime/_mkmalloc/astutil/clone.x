// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file is a copy of golang.org/x/tools/internal/astutil/clone.go

// Translated from go1.27.5 src/runtime/_mkmalloc/astutil/clone.go
module astutil

import go.ast
import reflect
import unsafe as _

// clone_node returns a deep copy of a Node.
// It omits pointers to ast.{Scope,Object} variables.
export function clone_node<T: ast::Node>(n: T) -> T {
    return assert_as<T>(clone_node_inner(n))
}

//go:linkname clone_node_inner runtime/_mkmalloc/astutil.cloneNode
function clone_node_inner(n: ast::Node) -> ast::Node {
    let mutable clone: (reflect::Value) -> reflect::Value = nil
    let set = function(dst: reflect::Value, mutable src: reflect::Value) {
        src = clone(src)
        if src.is_valid() {
            dst.set(src)
        }
    }
    clone = function(x: reflect::Value) -> reflect::Value {
        when x.kind() is {
            reflect::POINTER => {
                if x.is_nil() {
                    return x
                }
                when x.interface() is {
                    &ast::Object | &ast::Scope => {
                        return reflect::zero(x.type())
                    }
                }
                let y = reflect::new(x.type().elem())
                set(y.elem(), x.elem())
                return y
            }
            reflect::STRUCT => {
                let y = reflect::new(x.type()).elem()
                {
                    let mutable i = 0
                    while i < x.type().num_field() {
                        set(y.field(i), x.field(i))
                        i += 1
                    }
                }
                return y
            }
            reflect::SLICE => {
                if x.is_nil() {
                    return x
                }
                let y = reflect::make_slice(x.type(), x.len(), x.cap())
                {
                    let mutable i = 0
                    while i < x.len() {
                        set(y.index(i), x.index(i))
                        i += 1
                    }
                }
                return y
            }
            reflect::INTERFACE => {
                let y = reflect::new(x.type()).elem()
                set(y, x.elem())
                return y
            }
            reflect::ARRAY | reflect::CHAN | reflect::FUNC | reflect::MAP | reflect::UNSAFE_POINTER => {
                panic(x)
            }
            _ => {
                return x
            }
        }
    }
    return assert_as<ast::Node>(clone(reflect::value_of(n)).interface())
}
