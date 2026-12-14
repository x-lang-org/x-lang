// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test compiler diagnosis of function missing return statements.
// See issue 65 and golang.org/s/go11return.

// X 0.0.1 — test/return.x
module p

export type T = integer

let mutable x: any

let mutable c: Channel<integer>

extern function external() -> integer

function _() -> integer {
}

function _() -> integer {
    print(1)
}

// return is okay
function _() -> integer {
    print(1)
    return 2
}

// goto is okay
function _() -> integer {
    label 'l:
    print(1)
    jump 'l
}

// panic is okay
function _() -> integer {
    print(1)
    panic(2)
}

// but only builtin panic
function _() -> integer {
    let panic = function(_: integer) {
    }
    print(1)
    panic(2)
}

// block ending in terminating statement is okay
function _() -> integer {
    {
        print(1)
        return 2
    }
}

// block ending in terminating statement is okay
function _() -> integer {
    label 'l:
    {
        print(1)
        jump 'l
    }
}

// block ending in terminating statement is okay
function _() -> integer {
    print(1)
    {
        panic(2)
    }
}

function _() -> integer {
    print(1)
    return 2
    print(3)
}

function _() -> integer {
    label 'l:
    print(1)
    jump 'l
    print(3)
}

function _() -> integer {
    print(1)
    panic(2)
    print(3)
}

function _() -> integer {
    {
        print(1)
        return 2
        print(3)
    }
}

function _() -> integer {
    label 'l:
    {
        print(1)
        jump 'l
        print(3)
    }
}

function _() -> integer {
    print(1)
    {
        panic(2)
        print(3)
    }
}

function _() -> integer {
    {
        print(1)
        return 2
    }
    print(3)
}

function _() -> integer {
    label 'l:
    {
        print(1)
        jump 'l
    }
    print(3)
}

function _() -> integer {
    print(1)
    {
        panic(2)
    }
    print(3)
}

function _() -> integer {
    print(1)
    return 2
    {
    }
}

function _() -> integer {
    label 'l:
    print(1)
    jump 'l
    {
    }
}

function _() -> integer {
    print(1)
    panic(2)
    {
    }
}

function _() -> integer {
    {
        print(1)
        return 2
        {
        }
    }
}

function _() -> integer {
    label 'l:
    {
        print(1)
        jump 'l
        {
        }
    }
}

function _() -> integer {
    print(1)
    {
        panic(2)
        {
        }
    }
}

function _() -> integer {
    {
        print(1)
        return 2
    }
    {
    }
}

function _() -> integer {
    label 'l:
    {
        print(1)
        jump 'l
    }
    {
    }
}

function _() -> integer {
    print(1)
    {
        panic(2)
    }
    {
    }
}

function _() -> integer {
    print(1)
    if x == nil {
        panic(2)
    } else {
        panic(3)
    }
}

function _() -> integer {
    label 'l:
    print(1)
    if x == nil {
        panic(2)
    } else {
        jump 'l
    }
}

function _() -> integer {
    label 'l:
    print(1)
    if x == nil {
        panic(2)
    } else if x == 1 {
        return 0
    } else if x != 2 {
        panic(3)
    } else {
        jump 'l
    }
}

function _() -> integer {
    print(1)
    if x == nil {
        panic(2)
    } else if x != nil {
        panic(3)
    }
}

function _() -> integer {
    print(1)
    if x == nil {
        panic(2)
    }
}

function _() -> integer {
    print(1)
    if x == nil {
        panic(2)
    } else if x == 1 {
        return 0
    } else if x != 1 {
        panic(3)
    }
}

function _() -> integer {
    print(1)
    loop {
    }
}

function _() -> integer {
    loop {
        loop {
            break
        }
    }
}

function _() -> integer {
    loop {
        label 'l:
        loop {
            break 'l
        }
    }
}

function _() -> integer {
    print(1)
    loop {
        break
    }
}

function _() -> integer {
    loop {
        loop {
        }
        break
    }
}

function _() -> integer {
    label 'l:
    loop {
        loop {
            break 'l
        }
    }
}

function _() -> integer {
    print(1)
    while x == nil {
    }
}

function _() -> integer {
    while x == nil {
        loop {
            break
        }
    }
}

function _() -> integer {
    while x == nil {
        label 'l:
        loop {
            break 'l
        }
    }
}

function _() -> integer {
    print(1)
    loop {
    }
}

function _() -> integer {
    loop {
        loop {
            break
        }
    }
}

function _() -> integer {
    loop {
        label 'l:
        loop {
            break 'l
        }
    }
}

function _() -> integer {
    print(1)
    wait race {
    }
}

function _() -> integer {
    print(1)
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
        }
    }
}

function _() -> integer {
    print(1)
    wait race {
        c.receive() => {
            print(2)
            loop {
            }
        }
    }
}

function _() -> integer {
    label 'l:
    print(1)
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
        }
        c.send(1) => {
            print(2)
            jump 'l
        }
    }
}

function _() -> integer {
    print(1)
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
        }
        _ => {
            wait race {
            }
        }
    }
}

function _() -> integer {
    print(1)
    wait race {
        c.receive() => {
            print(2)
        }
    }
}

function _() -> integer {
    label 'l:
    print(1)
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
            jump 'l
        }
        c.send(1) => {
            print(2)
        }
    }
}

function _() -> integer {
    print(1)
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
        }
        _ => {
            print(2)
        }
    }
}

function _() -> integer {
    print(1)
    wait race {
        _ => {
            break
        }
    }
}

function _() -> integer {
    print(1)
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
            break
        }
    }
}

function _() -> integer {
    print(1)
    label 'l:
    wait race {
        c.receive() => {
            print(2)
            loop {
                break 'l
            }
        }
    }
}

function _() -> integer {
    print(1)
    label 'l:
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
        }
        c.send(1) => {
            print(2)
            break 'l
        }
    }
}

function _() -> integer {
    print(1)
    wait race {
        c.receive() => {
            print(1)
            panic("abc")
        }
        _ => {
            wait race {
            }
            break
        }
    }
}

function _() -> integer {
    print(1)
    when x is {
        1 => {
            print(2)
            panic(3)
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    print(1)
    when x is {
        1 => {
            print(2)
            panic(3)
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    print(1)
    when x is {
        1 => {
            print(2)
            {
                return 4
            }
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    print(1)
    when {
    }
}

function _() -> integer {
    print(1)
    when x is {
        1 => {
            print(2)
            panic(3)
        }
        2 => {
            return 4
        }
    }
}

function _() -> integer {
    print(1)
    when x is {
        2 => {
            return 4
        }
        1 => {
            print(2)
            panic(3)
        }
    }
}

function _() -> integer {
    print(1)
    when x is {
        1 => {
            print(2)
            {
                return 4
            }
        }
        2 => {
            return 4
        }
    }
}

function _() -> integer {
    print(1)
    when x is {
        1 => {
            print(2)
            panic(3)
        }
    }
}

function _() -> integer {
    print(1)
    label 'l:
    when x is {
        1 => {
            print(2)
            panic(3)
            break 'l
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    print(1)
    when x is {
        1 => {
            print(2)
            panic(3)
        }
        _ => {
            return 4
            break
        }
    }
}

function _() -> integer {
    print(1)
    label 'l:
    when x is {
        1 => {
            print(2)
            loop {
                break 'l
            }
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    print(1)
    when x is {
        integer => {
            print(2)
            panic(3)
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    print(1)
    when x is {
        _ => {
            return 4
        }
        integer => {
            print(2)
            panic(3)
        }
    }
}

function _() -> integer {
    print(1)
    when {
    }
}

function _() -> integer {
    print(1)
    when x is {
        integer => {
            print(2)
            panic(3)
        }
        float => {
            return 4
        }
    }
}

function _() -> integer {
    print(1)
    when x is {
        float => {
            return 4
        }
        integer => {
            print(2)
            panic(3)
        }
    }
}

function _() -> integer {
    print(1)
    when x is {
        integer => {
            print(2)
            panic(3)
        }
    }
}

function _() -> integer {
    print(1)
    label 'l:
    when x is {
        integer => {
            print(2)
            panic(3)
            break 'l
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    print(1)
    when x is {
        _ => {
            return 4
            break
        }
        integer => {
            print(2)
            panic(3)
        }
    }
}

function _() -> integer {
    print(1)
    label 'l:
    when x is {
        integer => {
            print(2)
            loop {
                break 'l
            }
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
}

// return is okay
function _() -> integer {
    return 2
}

// goto is okay
function _() -> integer {
    label 'l:
    jump 'l
}

// panic is okay
function _() -> integer {
    panic(2)
}

// but only builtin panic
function _() -> integer {
    let panic = function(_: integer) {
    }
    panic(2)
}

// block ending in terminating statement is okay
function _() -> integer {
    {
        return 2
    }
}

// block ending in terminating statement is okay
function _() -> integer {
    label 'l:
    {
        jump 'l
    }
}

// block ending in terminating statement is okay
function _() -> integer {
    {
        panic(2)
    }
}

function _() -> integer {
    return 2
    print(3)
}

function _() -> integer {
    label 'l:
    jump 'l
    print(3)
}

function _() -> integer {
    panic(2)
    print(3)
}

function _() -> integer {
    {
        return 2
        print(3)
    }
}

function _() -> integer {
    label 'l:
    {
        jump 'l
        print(3)
    }
}

function _() -> integer {
    {
        panic(2)
        print(3)
    }
}

function _() -> integer {
    {
        return 2
    }
    print(3)
}

function _() -> integer {
    label 'l:
    {
        jump 'l
    }
    print(3)
}

function _() -> integer {
    {
        panic(2)
    }
    print(3)
}

function _() -> integer {
    return 2
    {
    }
}

function _() -> integer {
    label 'l:
    jump 'l
    {
    }
}

function _() -> integer {
    panic(2)
    {
    }
}

function _() -> integer {
    {
        return 2
        {
        }
    }
}

function _() -> integer {
    label 'l:
    {
        jump 'l
        {
        }
    }
}

function _() -> integer {
    {
        panic(2)
        {
        }
    }
}

function _() -> integer {
    {
        return 2
    }
    {
    }
}

function _() -> integer {
    label 'l:
    {
        jump 'l
    }
    {
    }
}

function _() -> integer {
    {
        panic(2)
    }
    {
    }
}

function _() -> integer {
    if x == nil {
        panic(2)
    } else {
        panic(3)
    }
}

function _() -> integer {
    label 'l:
    if x == nil {
        panic(2)
    } else {
        jump 'l
    }
}

function _() -> integer {
    label 'l:
    if x == nil {
        panic(2)
    } else if x == 1 {
        return 0
    } else if x != 2 {
        panic(3)
    } else {
        jump 'l
    }
}

function _() -> integer {
    if x == nil {
        panic(2)
    } else if x != nil {
        panic(3)
    }
}

function _() -> integer {
    if x == nil {
        panic(2)
    }
}

function _() -> integer {
    if x == nil {
        panic(2)
    } else if x == 1 {
        return 0
    } else if x != 1 {
        panic(3)
    }
}

function _() -> integer {
    loop {
    }
}

function _() -> integer {
    loop {
        loop {
            break
        }
    }
}

function _() -> integer {
    loop {
        label 'l:
        loop {
            break 'l
        }
    }
}

function _() -> integer {
    loop {
        break
    }
}

function _() -> integer {
    loop {
        loop {
        }
        break
    }
}

function _() -> integer {
    label 'l:
    loop {
        loop {
            break 'l
        }
    }
}

function _() -> integer {
    while x == nil {
    }
}

function _() -> integer {
    while x == nil {
        loop {
            break
        }
    }
}

function _() -> integer {
    while x == nil {
        label 'l:
        loop {
            break 'l
        }
    }
}

function _() -> integer {
    loop {
    }
}

function _() -> integer {
    loop {
        loop {
            break
        }
    }
}

function _() -> integer {
    loop {
        label 'l:
        loop {
            break 'l
        }
    }
}

function _() -> integer {
    wait race {
    }
}

function _() -> integer {
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
        }
    }
}

function _() -> integer {
    wait race {
        c.receive() => {
            print(2)
            loop {
            }
        }
    }
}

function _() -> integer {
    label 'l:
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
        }
        c.send(1) => {
            print(2)
            jump 'l
        }
    }
}

function _() -> integer {
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
        }
        _ => {
            wait race {
            }
        }
    }
}

function _() -> integer {
    wait race {
        c.receive() => {
            print(2)
        }
    }
}

function _() -> integer {
    label 'l:
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
            jump 'l
        }
        c.send(1) => {
            print(2)
        }
    }
}

function _() -> integer {
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
        }
        _ => {
            print(2)
        }
    }
}

function _() -> integer {
    wait race {
        _ => {
            break
        }
    }
}

function _() -> integer {
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
            break
        }
    }
}

function _() -> integer {
    label 'l:
    wait race {
        c.receive() => {
            print(2)
            loop {
                break 'l
            }
        }
    }
}

function _() -> integer {
    label 'l:
    wait race {
        c.receive() => {
            print(2)
            panic("abc")
        }
        c.send(1) => {
            print(2)
            break 'l
        }
    }
}

function _() -> integer {
    wait race {
        c.receive() => {
            panic("abc")
        }
        _ => {
            wait race {
            }
            break
        }
    }
}

function _() -> integer {
    when x is {
        1 => {
            print(2)
            panic(3)
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    when x is {
        1 => {
            print(2)
            panic(3)
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    when x is {
        1 => {
            print(2)
            {
                return 4
            }
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    when {
    }
}

function _() -> integer {
    when x is {
        1 => {
            print(2)
            panic(3)
        }
        2 => {
            return 4
        }
    }
}

function _() -> integer {
    when x is {
        2 => {
            return 4
        }
        1 => {
            print(2)
            panic(3)
        }
    }
}

function _() -> integer {
    when x is {
        1 => {
            print(2)
            {
                return 4
            }
        }
        2 => {
            return 4
        }
    }
}

function _() -> integer {
    when x is {
        1 => {
            print(2)
            panic(3)
        }
    }
}

function _() -> integer {
    label 'l:
    when x is {
        1 => {
            print(2)
            panic(3)
            break 'l
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    when x is {
        1 => {
            print(2)
            panic(3)
        }
        _ => {
            return 4
            break
        }
    }
}

function _() -> integer {
    label 'l:
    when x is {
        1 => {
            print(2)
            loop {
                break 'l
            }
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    when x is {
        integer => {
            print(2)
            panic(3)
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    when x is {
        _ => {
            return 4
        }
        integer => {
            print(2)
            panic(3)
        }
    }
}

function _() -> integer {
    when {
    }
}

function _() -> integer {
    when x is {
        integer => {
            print(2)
            panic(3)
        }
        float => {
            return 4
        }
    }
}

function _() -> integer {
    when x is {
        float => {
            return 4
        }
        integer => {
            print(2)
            panic(3)
        }
    }
}

function _() -> integer {
    when x is {
        integer => {
            print(2)
            panic(3)
        }
    }
}

function _() -> integer {
    label 'l:
    when x is {
        integer => {
            print(2)
            panic(3)
            break 'l
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    when x is {
        _ => {
            return 4
            break
        }
        integer => {
            print(2)
            panic(3)
        }
    }
}

function _() -> integer {
    label 'l:
    when x is {
        integer => {
            print(2)
            loop {
                break 'l
            }
        }
        _ => {
            return 4
        }
    }
}

function _() -> integer {
    when x is {
        _ => {
            return 4
        }
        integer | float => {
            print(2)
            panic(3)
        }
    }
}
