// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/bufio/example_test.go
module bufio_test

import bufio
import bytes
import fmt
import os
import strconv
import strings

export function example_writer() {
    let mutable w = bufio::new_writer(os::stdout)
    fmt::fprint(w, "Hello, ")
    fmt::fprint(w, "world!")
    w.flush()
}

export function example_writer_available_buffer() {
    let mutable w = bufio::new_writer(os::stdout)
    for i in [1, 2, 3, 4] {
        let mutable b = w.available_buffer()
        b = strconv::append_int(b, i, 10)
        b = b.appending(' ')
        w.write(b)
    }
    w.flush()
}

// example_writer_read_from demonstrates how to use the ReadFrom method of Writer.
export function example_writer_read_from() {
    let mutable buf = bytes::Buffer {}
    let mutable writer = bufio::new_writer(&buf)
    let data = "Hello, world!\nThis is a ReadFrom example."
    let reader = strings::new_reader(data)
    let (n, mutable err) = writer.read_from(reader)
    if err != nil {
        fmt::println("ReadFrom Error:", err)
        return
    }
    {
        err = writer.flush()
        if err != nil {
            fmt::println("Flush Error:", err)
            return
        }
    }
    fmt::println("Bytes written:", n)
    fmt::println("Buffer contents:", buf.string())
}

// The simplest use of a Scanner, to read standard input as a set of lines.
export function example_scanner_lines() {
    let mutable scanner = bufio::new_scanner(os::stdin)
    while scanner.scan() {
        fmt::println(scanner.text())
    }
    {
        let err = scanner.err()
        if err != nil {
            fmt::fprintln(os::stderr, "reading standard input:", err)
        }
    }
}

// Return the most recent call to Scan as a [byte].
export function example_scanner_bytes() {
    let mutable scanner = bufio::new_scanner(strings::new_reader("gopher"))
    while scanner.scan() {
        fmt::println(scanner.bytes().length() == 6)
    }
    {
        let err = scanner.err()
        if err != nil {
            fmt::fprintln(os::stderr, "shouldn't see an error scanning a string")
        }
    }
}

// Use a Scanner to implement a simple word-count utility by scanning the
// input as a sequence of space-delimited tokens.
export function example_scanner_words() {
    // An artificial input source.
    const INPUT = "Now is the winter of our discontent,\nMade glorious summer by this sun of York.\n"
    let mutable scanner = bufio::new_scanner(strings::new_reader(INPUT))
    scanner.split(bufio::scan_words)
    let mutable count = 0
    while scanner.scan() {
        count += 1
    }
    {
        let err = scanner.err()
        if err != nil {
            fmt::fprintln(os::stderr, "reading input:", err)
        }
    }
    fmt::printf("%d\n", count)
}

// Use a Scanner with a custom split function (built by wrapping ScanWords) to validate
// 32-bit decimal input.
export function example_scanner_custom() {
    // An artificial input source.
    const INPUT = "1234 5678 1234567901234567890"
    let mutable scanner = bufio::new_scanner(strings::new_reader(INPUT))
    let split = function(data: [byte], at_eof: boolean) -> (integer, [byte], Error) {
        let mutable advance: integer = 0
        let mutable token: [byte] = nil
        let mutable err: Error = nil
        (advance, token, err) = bufio::scan_words(data, at_eof)
        if err == nil and token != nil {
            (_, err) = strconv::parse_int(token as string, 10, 32)
        }
        return (advance, token, err)
    }
    scanner.split(split)
    while scanner.scan() {
        fmt::printf("%s\n", scanner.text())
    }
    {
        let err = scanner.err()
        if err != nil {
            fmt::printf("Invalid input: %s", err)
        }
    }
}

// Use a Scanner with a custom split function to parse a comma-separated
// list with an empty final value.
export function example_scanner_empty_final_token() {
    // Comma-separated list; last entry is empty.
    const INPUT = "1,2,3,4,"
    let mutable scanner = bufio::new_scanner(strings::new_reader(INPUT))
    let on_comma = function(data: [byte], at_eof: boolean) -> (integer, [byte], Error) {
        {
            let mutable i = 0
            while i < data.length() {
                if data[i] == ',' {
                    return (i + 1, data[..<i], nil)
                }
                i += 1
            }
        }
        if not at_eof {
            return (0, nil, nil)
        }
        return (0, data, bufio::err_final_token)
    }
    scanner.split(on_comma)
    while scanner.scan() {
        fmt::printf("%q ", scanner.text())
    }
    {
        let err = scanner.err()
        if err != nil {
            fmt::fprintln(os::stderr, "reading input:", err)
        }
    }
}

// Use a Scanner with a custom split function to parse a comma-separated
// list with an empty final value but stops at the token "STOP".
export function example_scanner_early_stop() {
    let on_comma = function(data: [byte], at_eof: boolean) -> (integer, [byte], Error) {
        let i = bytes::index_byte(data, ',')
        if i == -1 {
            if not at_eof {
                return (0, nil, nil)
            }
            return (0, data, bufio::err_final_token)
        }
        if data[..<i] as string == "STOP" {
            return (i + 1, nil, bufio::err_final_token)
        }
        return (i + 1, data[..<i], nil)
    }
    const INPUT = "1,2,STOP,4,"
    let mutable scanner = bufio::new_scanner(strings::new_reader(INPUT))
    scanner.split(on_comma)
    while scanner.scan() {
        fmt::printf("Got a token %q\n", scanner.text())
    }
    {
        let err = scanner.err()
        if err != nil {
            fmt::fprintln(os::stderr, "reading input:", err)
        }
    }
}
