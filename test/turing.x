// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simulating a Turing machine, sort of.

// X 0.0.1 — test/turing.x
module main

let mutable p: integer

let mutable pc: integer

let mutable a: [byte; 30000]

const PROG = "++++++++++[>+++++++>++++++++++>+++>+<<<<-]>++.>+.+++++++..+++.>++.<<+++++++++++++++.>.+++.------.--------.>+.>.!"

function scan(dir: integer) {
    {
        let mutable nest = dir
        while dir * nest > 0 {
            when PROG[pc + dir] is {
                ']' => {
                    nest -= 1
                }
                '[' => {
                    nest += 1
                }
            }
            pc += dir
        }
    }
}

function main() {
    let mutable r = ""
    loop {
        when PROG[pc] is {
            '>' => {
                p += 1
            }
            '<' => {
                p -= 1
            }
            '+' => {
                a[p] += 1
            }
            '-' => {
                a[p] -= 1
            }
            '.' => {
                r += a[p] as string
            }
            '[' => {
                if a[p] == 0 {
                    scan(1)
                }
            }
            ']' => {
                if a[p] != 0 {
                    scan(-1)
                }
            }
            _ => {
                if r != "Hello World!\n" {
                    panic(r)
                }
                return
            }
        }
        pc += 1
    }
}
