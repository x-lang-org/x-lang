// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test basic operations on bool.

// X 0.0.1 — test/ken/simpbool.x
module main

struct S {
    a: boolean,
    b: boolean,
}

function main() {
    let mutable a: boolean = false
    let mutable b: boolean = false
    a = true
    b = false
    if not a {
        panic(1)
    }
    if b {
        panic(2)
    }
    if not (not (not a)) {
        panic(3)
    }
    if not (not b) {
        panic(4)
    }
    a = not b
    if not a {
        panic(5)
    }
    if not (not (not a)) {
        panic(6)
    }
    let mutable x: &S = nil
    x = &S {}
    x.a = true
    x.b = false
    if not x.a {
        panic(7)
    }
    if x.b {
        panic(8)
    }
    if not (not (not x.a)) {
        panic(9)
    }
    if not (not x.b) {
        panic(10)
    }
    x.a = not x.b
    if not x.a {
        panic(11)
    }
    if not (not (not x.a)) {
        panic(12)
    }
    a = true
    b = true
    if not (a and b) {
        panic(21)
    }
    if a and not b {
        panic(22)
    }
    if not a and b {
        panic(23)
    }
    if not a and not b {
        panic(24)
    }
    a = false
    b = true
    if not (not a and b) {
        panic(31)
    }
    if not a and not b {
        panic(32)
    }
    if a and b {
        panic(33)
    }
    if a and not b {
        panic(34)
    }
    a = true
    b = false
    if not (a and not b) {
        panic(41)
    }
    if a and b {
        panic(41)
    }
    if not a and not b {
        panic(41)
    }
    if not a and b {
        panic(44)
    }
    a = false
    b = false
    if not (not a and not b) {
        panic(51)
    }
    if not a and b {
        panic(52)
    }
    if a and not b {
        panic(53)
    }
    if a and b {
        panic(54)
    }
    a = true
    b = true
    if not (a or b) {
        panic(61)
    }
    if not (a or not b) {
        panic(62)
    }
    if not (not a or b) {
        panic(63)
    }
    if not a or not b {
        panic(64)
    }
    a = false
    b = true
    if not (not a or b) {
        panic(71)
    }
    if not (not a or not b) {
        panic(72)
    }
    if not (a or b) {
        panic(73)
    }
    if a or not b {
        panic(74)
    }
    a = true
    b = false
    if not (a or not b) {
        panic(81)
    }
    if not (a or b) {
        panic(82)
    }
    if not (not a or not b) {
        panic(83)
    }
    if not a or b {
        panic(84)
    }
    a = false
    b = false
    if not (not a or not b) {
        panic(91)
    }
    if not (not a or b) {
        panic(92)
    }
    if not (a or not b) {
        panic(93)
    }
    if a or b {
        panic(94)
    }
}
