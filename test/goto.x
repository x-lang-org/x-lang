// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify goto semantics.
// Does not compile.
//
// Each test is in a separate function just so that if the
// compiler stops processing after one error, we don't
// lose other ones.

// X 0.0.1 — test/goto.x
module main

let mutable i: integer

let mutable n: integer

let mutable x: [integer]

let mutable c: Channel<integer>

let mutable m: {integer: integer}

let mutable s: string

// goto after declaration okay
function _() {
    let x = 1
    jump 'l
    label 'l:
    _ = x
}

// goto before declaration okay
function _() {
    jump 'l
    label 'l:
    let x = 1
    _ = x
}

// goto across declaration not okay
function _() {
    jump 'l
    let x = 1
    _ = x
    label 'l:
}

// goto across declaration in inner scope okay
function _() {
    jump 'l
    {
        let x = 1
        _ = x
    }
    label 'l:
}

// goto across declaration after inner scope not okay
function _() {
    jump 'l
    {
        let x = 1
        _ = x
    }
    let x = 1
    _ = x
    label 'l:
}

// goto across declaration in reverse okay
function _() {
    label 'l:
    let x = 1
    _ = x
    jump 'l
}

// error shows first offending variable
function _() {
    jump 'l
    let x = 1
    _ = x
    let y = 1
    _ = y
    label 'l:
}

// goto not okay even if code path is dead
function _() {
    jump 'l
    let x = 1
    _ = x
    let y = 1
    _ = y
    return
    label 'l:
}

// goto into outer block okay
function _() {
    {
        jump 'l
    }
    label 'l:
}

// goto backward into outer block okay
function _() {
    label 'l:
    {
        jump 'l
    }
}

// goto into inner block not okay
function _() {
    jump 'l
    {
        label 'l:
    }
}

// goto backward into inner block still not okay
function _() {
    {
        label 'l:
    }
    jump 'l
}

// error shows first (outermost) offending block
function _() {
    jump 'l
    {
        {
            {
                label 'l:
            }
        }
    }
}

// error prefers block diagnostic over declaration diagnostic
function _() {
    jump 'l
    let x = 1
    _ = x
    {
        label 'l:
    }
}

function _() {
    label 'l:
    if true {
        jump 'l
    }
}

function _() {
    label 'l:
    if true {
        jump 'l
    }
}

function _() {
    label 'l:
    if false {
    } else {
        jump 'l
    }
}

function _() {
    jump 'l
    if true {
        label 'l:
    }
}

function _() {
    jump 'l
    if true {
        label 'l:
    }
}

function _() {
    jump 'l
    if true {
    } else {
        label 'l:
    }
}

function _() {
    if false {
        label 'l:
    } else {
        jump 'l
    }
}

function _() {
    if true {
        jump 'l
    } else {
        label 'l:
    }
}

function _() {
    if true {
        jump 'l
    } else if false {
        label 'l:
    }
}

function _() {
    if true {
        jump 'l
    } else if false {
        label 'l:
    }
}

function _() {
    if true {
        jump 'l
    } else if false {
    } else {
        label 'l:
    }
}

function _() {
    loop {
        jump 'l
    }
    label 'l:
}

function _() {
    loop {
        jump 'l
        label 'l:
    }
}

function _() {
    loop {
        label 'l:
    }
    jump 'l
}

function _() {
    loop {
        jump 'l
        label 'l1:
    }
    label 'l:
    jump 'l1
}

function _() {
    while i < n {
        label 'l:
    }
    jump 'l
}

function _() {
    {
        i = 0
        while i < n {
            label 'l:
            i += 1
        }
    }
    jump 'l
}

function _() {
    for _range_k in 0..<x.length() {
        i = _range_k
        label 'l:
    }
    jump 'l
}

function _() {
    for _range_k in c {
        i = _range_k
        label 'l:
    }
    jump 'l
}

function _() {
    for _range_k in m.keys() {
        i = _range_k
        label 'l:
    }
    jump 'l
}

function _() {
    for (_range_k, _) in s {
        i = _range_k
        label 'l:
    }
    jump 'l
}

function _() {
    label 'l:
    when i is {
        0 => {
            jump 'l
        }
    }
}

function _() {
    label 'l:
    when i is {
        0 => {
        }
        _ => {
            jump 'l
        }
    }
}

function _() {
    when i is {
        0 => {
        }
        _ => {
            label 'l:
            jump 'l
        }
    }
}

function _() {
    when i is {
        0 => {
        }
        _ => {
            jump 'l
            label 'l:
        }
    }
}

function _() {
    when i is {
        0 => {
            jump 'l
            label 'l:
        }
        _ => {
        }
    }
}

function _() {
    jump 'l
    when i is {
        0 => {
            label 'l:
        }
    }
}

function _() {
    jump 'l
    when i is {
        0 => {
            label 'l:
        }
        _ => {
        }
    }
}

function _() {
    jump 'l
    when i is {
        0 => {
        }
        _ => {
            label 'l:
        }
    }
}

function _() {
    when i is {
        0 => {
            label 'l:
        }
        _ => {
            jump 'l
        }
    }
}

function _() {
    when i is {
        0 => {
            label 'l:
        }
        _ => {
            jump 'l
        }
    }
}

function _() {
    label 'l:
    wait race {
        c.receive() => {
            jump 'l
        }
    }
}

function _() {
    label 'l:
    wait race {
        c.send(1) => {
        }
        _ => {
            jump 'l
        }
    }
}

function _() {
    wait race {
        c.receive() => {
        }
        _ => {
            label 'l:
            jump 'l
        }
    }
}

function _() {
    wait race {
        c.send(1) => {
        }
        _ => {
            jump 'l
            label 'l:
        }
    }
}

function _() {
    wait race {
        c.receive() => {
            jump 'l
            label 'l:
        }
        _ => {
        }
    }
}

function _() {
    jump 'l
    wait race {
        c.send(1) => {
            label 'l:
        }
    }
}

function _() {
    jump 'l
    wait race {
        c.send(1) => {
            label 'l:
        }
        _ => {
        }
    }
}

function _() {
    jump 'l
    wait race {
        c.receive() => {
        }
        _ => {
            label 'l:
        }
    }
}

function _() {
    wait race {
        _ => {
            jump 'l
        }
        c.receive() => {
            label 'l:
        }
    }
}

function _() {
    wait race {
        c.receive() => {
            label 'l:
        }
        _ => {
            jump 'l
        }
    }
}
