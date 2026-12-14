// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test general operation using s-list.
// First Go program ever run (although not in this exact form).

// X 0.0.1 — test/ken/rob2.x
module main

import fmt

const NILCHAR = 0

export struct Atom {
    str: string,
    integer_val: integer,
    next: &Slist,
}

export struct List {
    car: &Slist,
    cdr: &Slist,
}

export struct Slist {
    isatom: boolean,
    isstring: boolean,
    atom: Atom,
    list: List,
}

export function (this: &Slist).car() -> &Slist {
    return this.list.car
}

export function (this: &Slist).cdr() -> &Slist {
    return this.list.cdr
}

export function (this: &Slist).string() -> string {
    return this.atom.str
}

export function (this: &Slist).integer_val() -> integer {
    return this.atom.integer_val
}

export function (mutable slist: &Slist).free() {
    if slist == nil {
        return
    }
    if slist.isatom {
    } else {
        slist.car().free()
        slist.cdr().free()
    }
}

let mutable token: integer

let peekc: integer = -1

let lineno: int32 = 1

let mutable input: string

let inputindex: integer = 0

let mutable tokenbuf: [byte; 100]

let tokenlen: integer = 0

export const EOF: integer = -1

function main() {
    let mutable list: &Slist = nil
    open_file()
    loop {
        list = parse()
        if list == nil {
            break
        }
        let r = list.print()
        list.free()
        if r != "(defn foo (add 12 34))" {
            panic(r)
        }
        break
    }
}

export function (mutable slist: &Slist).print_one(doparen: boolean) -> string {
    if slist == nil {
        return ""
    }
    let mutable r: string = ""
    if slist.isatom {
        if slist.isstring {
            r = slist.string()
        } else {
            r = fmt::sprintf("%v", slist.integer_val())
        }
    } else {
        if doparen {
            r += "("
        }
        r += slist.car().print_one(true)
        if slist.cdr() != nil {
            r += " "
            r += slist.cdr().print_one(false)
        }
        if doparen {
            r += ")"
        }
    }
    return r
}

export function (mutable slist: &Slist).print() -> string {
    return slist.print_one(true)
}

export function get() -> integer {
    let mutable c: integer = 0
    if peekc >= 0 {
        c = peekc
        peekc = -1
    } else {
        c = input[inputindex] as integer
        inputindex += 1
        if c == '\n' {
            lineno = lineno + 1
        }
        if c == NILCHAR {
            inputindex = inputindex - 1
            c = EOF
        }
    }
    return c
}

export function white_space(c: integer) -> boolean {
    return c == ' ' or c == '\t' or c == '\r' or c == '\n'
}

export function next_token() {
    let mutable i: integer = 0
    let mutable c: integer = 0
    tokenbuf[0] = NILCHAR
    c = get()
    while white_space(c) {
        c = get()
    }
    when c is {
        EOF => {
            token = EOF
        }
        '(' | ')' => {
            token = c
            break
        }
        _ => {
            {
                i = 0
                while i < 100 - 1 {
                    tokenbuf[i] = c as byte
                    i = i + 1
                    c = get()
                    if c == EOF {
                        break
                    }
                    if white_space(c) or c == ')' {
                        peekc = c
                        break
                    }
                }
            }
            if i >= 100 - 1 {
                panic("atom too long\n")
            }
            tokenlen = i
            tokenbuf[i] = NILCHAR
            if '0' <= tokenbuf[0] and tokenbuf[0] <= '9' {
                token = '0'
            } else {
                token = 'A'
            }
        }
    }
}

export function expect(c: integer) {
    if token != c {
        print("parse error: expected ", c, "\n")
        panic("parse")
    }
    next_token()
}

// Parse a non-parenthesized list up to a closing paren or EOF
export function parse_list() -> &Slist {
    let mutable slist: &Slist = nil
    let mutable retval: &Slist = nil
    slist = &Slist {}
    slist.list.car = nil
    slist.list.cdr = nil
    slist.isatom = false
    slist.isstring = false
    retval = slist
    loop {
        slist.list.car = parse()
        if token == ')' or token == EOF {
            break
        }
        slist.list.cdr = &Slist {}
        slist = slist.list.cdr
    }
    return retval
}

function atom(i: integer) -> &Slist {
    let mutable slist: &Slist = nil
    slist = &Slist {}
    if token == '0' {
        slist.atom.integer_val = i
        slist.isstring = false
    } else {
        slist.atom.str = tokenbuf[0..<tokenlen] as string
        slist.isstring = true
    }
    slist.isatom = true
    return slist
}

function atoi() -> integer {
    let mutable v: integer = 0
    {
        let mutable i = 0
        while i < tokenlen and '0' <= tokenbuf[i] and tokenbuf[i] <= '9' {
            v = 10 * v + ((tokenbuf[i] - '0') as integer)
            i = i + 1
        }
    }
    return v
}

export function parse() -> &Slist {
    let mutable slist: &Slist = nil
    if token == EOF or token == ')' {
        return nil
    }
    if token == '(' {
        next_token()
        slist = parse_list()
        expect(')')
        return slist
    } else {
        when token is {
            EOF => {
                return nil
            }
            '0' => {
                slist = atom(atoi())
            }
            '"' | 'A' => {
                slist = atom(0)
            }
            _ => {
                slist = nil
                print("unknown token: ", token, "\n")
            }
        }
        next_token()
        return slist
    }
    return nil
}

export function open_file() {
    input = "(defn foo (add 12 34))\n\x00"
    inputindex = 0
    peekc = -1
    next_token()
}
