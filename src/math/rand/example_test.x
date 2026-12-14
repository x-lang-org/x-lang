// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/rand/example_test.go
module rand_test

import fmt
import math.rand
import os
import strings
import text.tabwriter

export function example() {
    let answers = [
        "It is certain", "It is decidedly so", "Without a doubt", "Yes definitely",
        "You may rely on it", "As I see it yes", "Most likely", "Outlook good", "Yes",
        "Signs point to yes", "Reply hazy try again", "Ask again later", "Better not tell you now",
        "Cannot predict now", "Concentrate and ask again", "Don't count on it", "My reply is no",
        "My sources say no", "Outlook not so good", "Very doubtful"
    ]
    fmt::println("Magic 8-Ball says:", answers[rand::intn(answers.length())])
}

// This example shows the use of each of the methods on a *Rand.
// The use of the global functions is the same, without the receiver.
export function example_rand() {
    let mutable r = rand::new(rand::new_source(99))
    let mutable w = tabwriter::new_writer(os::stdout, 1, 1, 1, ' ', 0)
    defer w.flush()
    let show = function(name: string, v1: any, v2: any, v3: any) {
        fmt::fprintf(w, "%s\t%v\t%v\t%v\n", name, v1, v2, v3)
    }
    show("Float32", r.float32(), r.float32(), r.float32())
    show("Float64", r.float64(), r.float64(), r.float64())
    show("ExpFloat64", r.exp_float64(), r.exp_float64(), r.exp_float64())
    show("NormFloat64", r.norm_float64(), r.norm_float64(), r.norm_float64())
    show("Int31", r.int31(), r.int31(), r.int31())
    show("Int63", r.int63(), r.int63(), r.int63())
    show("Uint32", r.uint32(), r.uint32(), r.uint32())
    show("Intn(10)", r.intn(10), r.intn(10), r.intn(10))
    show("Int31n(10)", r.int31n(10), r.int31n(10), r.int31n(10))
    show("Int63n(10)", r.int63n(10), r.int63n(10), r.int63n(10))
    show("Perm", r.perm(5), r.perm(5), r.perm(5))
}

export function example_perm() {
    for value in rand::perm(3) {
        fmt::println(value)
    }
}

export function example_shuffle() {
    let mutable words = strings::fields("ink runs from the corners of my mouth")
    rand::shuffle(words.length(), function(i: integer, j: integer) {
        (words[i], words[j]) = (words[j], words[i])
    })
    fmt::println(words)
}

export function example_shuffle_slices_in_unison() {
    let mutable numbers = "12345" as [byte]
    let mutable letters = "ABCDE" as [byte]
    rand::shuffle(numbers.length(), function(i: integer, j: integer) {
        (numbers[i], numbers[j]) = (numbers[j], numbers[i])
        (letters[i], letters[j]) = (letters[j], letters[i])
    })
    for i in 0..<numbers.length() {
        fmt::printf("%c: %c\n", letters[i], numbers[i])
    }
}

export function example_intn() {
    fmt::println(rand::intn(100))
    fmt::println(rand::intn(100))
    fmt::println(rand::intn(100))
}
