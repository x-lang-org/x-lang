// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue69507.x
module main

function main() {
    let err = run()
    if err != nil {
        panic(err)
    }
}

function run() -> Error {
    let methods = "AB"
    struct Node {
        tag: string,
        choices: [string],
    }
    let mutable all: [Node] = [Node { tag: "000", choices: permutations(methods) }]
    let mutable next = 1
    while all.length() > 0 {
        let cur = all[0]
        let k = all.copy_from(all[1..])
        all = all[..<k]
        if cur.choices.length() == 1 {
            continue
        }
        let mutable best_m: {byte: [string]} = nil
        let mutable b_max = cur.choices.length() + 1
        let mutable b_min = -1
        for sel in selections(methods) {
            let mutable m = ({byte: [string]})::new()
            for order in cur.choices {
                let x = find_first_match(order, sel)
                m[x] = m[x].appending(order)
            }
            let mutable min = cur.choices.length() + 1
            let mutable max = -1
            for v in m.values() {
                if v.length() < min {
                    min = v.length()
                }
                if v.length() > max {
                    max = v.length()
                }
            }
            if max < b_max or (max == b_max and min > b_min) {
                best_m = m
                b_min = min
                b_max = max
            }
        }
        if b_max == cur.choices.length() {
            continue
        }
        let cc = keys(best_m)
        for c in cc {
            let choices = best_m[c]
            next += 1
            when c is {
                'A' => {
                }
                'B' => {
                }
                _ => {
                    panic("unexpected selector type " + (c as string))
                }
            }
            all = all.appending(Node { tag: "", choices: choices })
        }
    }
    return nil
}

function permutations(s: string) -> [string] {
    if s.length() <= 1 {
        return [s]
    }
    let mutable result: [string] = nil
    for (i, char) in s {
        let rest = s[..<i] + s[i + 1..]
        for perm in permutations(rest) {
            result = result.appending((char as string) + perm)
        }
    }
    return result
}

export type Seq<V> = ((V) -> boolean) -> unit

function selections(s: string) -> Seq<string> {
    return function(yield: (string) -> boolean) {
        {
            let mutable bits = 1
            while bits < 1 << s.length() {
                let mutable choice: string = ""
                for (j, char) in s {
                    if bits & (1 << j) != 0 {
                        choice += char as string
                    }
                }
                if not yield(choice) {
                    break
                }
                bits += 1
            }
        }
    }
}

function find_first_match(order: string, sel: string) -> byte {
    for c in order {
        return c as byte
    }
    return 0
}

export function keys<Map: {K: V}, K: Comparable, V>(m: Map) -> Seq<K> {
    return function(yield: (K) -> boolean) {
        for k in m.keys() {
            if not yield(k) {
                return
            }
        }
    }
}
