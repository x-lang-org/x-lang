// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/fmt/example_test.x
module fmt_test

import fmt
import io
import math
import os
import strings
import time

// The Errorf function lets us use formatting features
// to create descriptive error messages.
export function example_errorf() {
    const NAME = "bueller"
    const ID = 17
    let err = fmt::errorf("user %q (id %d) not found", NAME, ID)
    fmt::println(err.error())
}

export function example_fscanf() {
    let mutable i: integer = 0
    let mutable b: boolean = false
    let mutable s: string = ""
    let r = strings::new_reader("5 true gophers")
    let (n, err) = fmt::fscanf(r, "%d %t %s", &i, &b, &s)
    if err != nil {
        fmt::fprintf(os::stderr, "Fscanf: %v\n", err)
    }
    fmt::println(i, b, s)
    fmt::println(n)
}

export function example_fscanln() {
    let s = "dmr 1771 1.61803398875\n\tken 271828 3.14159"
    let r = strings::new_reader(s)
    let mutable a: string = ""
    let mutable b: integer = 0
    let mutable c: float = 0.0
    loop {
        let (n, err) = fmt::fscanln(r, &a, &b, &c)
        if err == io::eof {
            break
        }
        if err != nil {
            panic(err)
        }
        fmt::printf("%d: %s, %d, %f\n", n, a, b, c)
    }
}

export function example_sscanf() {
    let mutable name: string = ""
    let mutable age: integer = 0
    let (n, err) = fmt::sscanf("Kim is 22 years old", "%s is %d years old", &name, &age)
    if err != nil {
        panic(err)
    }
    fmt::printf("%d: %s, %d\n", n, name, age)
}

export function example_print() {
    const NAME = "Kim"
    const AGE = 22
    fmt::print(NAME, " is ", AGE, " years old.\n")
}

export function example_println() {
    const NAME = "Kim"
    const AGE = 22
    fmt::println(NAME, "is", AGE, "years old.")
}

export function example_printf() {
    const NAME = "Kim"
    const AGE = 22
    fmt::printf("%s is %d years old.\n", NAME, AGE)
}

export function example_sprint() {
    const NAME = "Kim"
    const AGE = 22
    let s = fmt::sprint(NAME, " is ", AGE, " years old.\n")
    io::write_string(os::stdout, s)
}

export function example_sprintln() {
    const NAME = "Kim"
    const AGE = 22
    let s = fmt::sprintln(NAME, "is", AGE, "years old.")
    io::write_string(os::stdout, s)
}

export function example_sprintf() {
    const NAME = "Kim"
    const AGE = 22
    let s = fmt::sprintf("%s is %d years old.\n", NAME, AGE)
    io::write_string(os::stdout, s)
}

export function example_fprint() {
    const NAME = "Kim"
    const AGE = 22
    let (n, err) = fmt::fprint(os::stdout, NAME, " is ", AGE, " years old.\n")
    if err != nil {
        fmt::fprintf(os::stderr, "Fprint: %v\n", err)
    }
    fmt::print(n, " bytes written.\n")
}

export function example_fprintln() {
    const NAME = "Kim"
    const AGE = 22
    let (n, err) = fmt::fprintln(os::stdout, NAME, "is", AGE, "years old.")
    if err != nil {
        fmt::fprintf(os::stderr, "Fprintln: %v\n", err)
    }
    fmt::println(n, "bytes written.")
}

export function example_fprintf() {
    const NAME = "Kim"
    const AGE = 22
    let (n, err) = fmt::fprintf(os::stdout, "%s is %d years old.\n", NAME, AGE)
    if err != nil {
        fmt::fprintf(os::stderr, "Fprintf: %v\n", err)
    }
    fmt::printf("%d bytes written.\n", n)
}

// Print, Println, and Printf lay out their arguments differently. In this example
// we can compare their behaviors. Println always adds blanks between the items it
// prints, while Print adds blanks only between non-string arguments and Printf
// does exactly what it is told.
// Sprint, Sprintln, Sprintf, Fprint, Fprintln, and Fprintf behave the same as
// their corresponding Print, Println, and Printf functions shown here.
export function example_printers() {
    let a = 3.0
    let b = 4.0
    let h = math::hypot(a, b)
    fmt::print("The vector (", a, b, ") has length ", h, ".\n")
    fmt::println("The vector (", a, b, ") has length", h, ".")
    fmt::printf("The vector (%g %g) has length %g.\n", a, b, h)
}

// These examples demonstrate the basics of printing using a format string. Printf,
// Sprintf, and Fprintf all take a format string that specifies how to format the
// subsequent arguments. For example, %d (we call that a 'verb') says to print the
// corresponding argument, which must be an integer (or something containing an
// integer, such as a slice of ints) in decimal. The verb %v ('v' for 'value')
// always formats the argument in its default form, just how Print or Println would
// show it. The special verb %T ('T' for 'Type') prints the type of the argument
// rather than its value. The examples are not exhaustive; see the package comment
// for all the details.
export function example_formats() {
    let mutable integer_val = 23
    fmt::println(integer_val)
    fmt::printf("%v\n", integer_val)
    fmt::printf("%d\n", integer_val)
    fmt::printf("%T %T\n", integer_val, &integer_val)
    let truth = true
    fmt::printf("%v %t\n", truth, truth)
    let answer = 42
    fmt::printf("%v %d %x %o %b\n", answer, answer, answer, answer, answer)
    let pi = math::PI
    fmt::printf("%v %g %.2f (%6.2f) %e\n", pi, pi, pi, pi, pi)
    let point = 110.7 + 22.5i
    fmt::printf("%v %g %.2f %.2e\n", point, point, point, point)
    let smile = '😀'
    fmt::printf("%v %d %c %q %U %#U\n", smile, smile, smile, smile, smile, smile)
    let placeholders = "foo \"bar\""
    fmt::printf("%v %s %q %#q\n", placeholders, placeholders, placeholders, placeholders)
    let is_legume: {string: boolean} = { "peanut": true, "dachshund": false }
    fmt::printf("%v %#v\n", is_legume, is_legume)
    let mutable person = struct { export name: string, export age: integer } { name: "Kim", age: 22 }
    fmt::printf("%v %+v %#v\n", person, person, person)
    let pointer = &person
    fmt::printf("%v %p\n", pointer, nil as &integer)
    let greats = ([string; 5]) { "Kitano", "Kobayashi", "Kurosawa", "Miyazaki", "Ozu" }
    fmt::printf("%v %q\n", greats, greats)
    let k_greats = greats[..<3]
    fmt::printf("%v %q %#v\n", k_greats, k_greats, k_greats)
    let cmd = "a⌘" as [byte]
    fmt::printf("%v %d %s %q %x % x\n", cmd, cmd, cmd, cmd, cmd, cmd)
    let now = time::unix(123456789, 0).utc()
    fmt::printf("%v %q\n", now, now)
}
