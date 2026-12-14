// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/example_test.go
module jsontext_test

import bytes
import fmt
import io
import log
import strings
import encoding.json.jsontext
import encoding.json.v2 as json

// This example demonstrates the use of the [Encoder] and [Decoder] to
// parse and modify JSON without unmarshaling it into a concrete Go type.
export function example_string_replace() {
    // Example input with non-idiomatic use of "Golang" instead of "Go".
    const INPUT = "{\n\t\t\"title\": \"Golang version 1 is released\",\n\t\t\"author\": \"Andrew Gerrand\",\n\t\t\"date\": \"2012-03-28\",\n\t\t\"text\": \"Today marks a major milestone in the development of the Golang programming language.\",\n\t\t\"otherArticles\": [\n\t\t\t\"Twelve Years of Golang\",\n\t\t\t\"The Laws of Reflection\",\n\t\t\t\"Learn Golang from your browser\"\n\t\t]\n\t}"
    let mutable replacements: [jsontext::Pointer] = nil
    let in = strings::new_reader(INPUT)
    let mutable dec = jsontext::new_decoder(in)
    let mutable out = &bytes::Buffer {}
    let mutable enc = jsontext::new_encoder(out, jsontext::multiline(true))
    loop {
        let (mutable tok, err) = dec.read_token()
        if err != nil {
            if err == io::eof {
                break
            }
            log::fatal(err)
        }
        if tok.kind() == '"' and strings::contains(tok.string(), "Golang") {
            replacements = replacements.appending(dec.stack_pointer())
            tok = jsontext::string_val(strings::replace_all(tok.string(), "Golang", "Go"))
        }
        {
            let err = enc.write_token(tok)
            if err != nil {
                log::fatal(err)
            }
        }
    }
    if replacements.length() > 0 {
        fmt::println("Replaced \"Golang\" with \"Go\" in:")
        for where in replacements {
            fmt::println("\t" + where)
        }
        fmt::println()
    }
    fmt::println("Result:", out.string())
}

// Directly embedding JSON within HTML requires special handling for safety.
// Escape certain characters to prevent JSON directly treated as HTML
// from being able to perform <script> injection.
// This example shows how to obtain equivalent behavior provided by the
// v1 [encoding/json] package that is no longer directly supported by this package.
// Newly written code that intermix JSON and HTML should instead be using the
// [github.com/google/safehtml] module for safety purposes.
export function example_escape_for_html() {
    let mutable page = struct { export title: string, export body: string } { title: "Example Embedded Javascript", body: "<script> console.log(\"Hello, world!\"); </script>" }
    let (b, err) = json::marshal(&page, jsontext::escape_for_html(true), jsontext::escape_for_js(true), jsontext::multiline(true))
    if err != nil {
        log::fatal(err)
    }
    fmt::println(b as string)
}

export function example_multiline() {
    struct Pet {
        export name: string,
        export species: string,
        export breed: string,
    }
    let p = Pet { name: "Oliver", species: "Dog", breed: "Goldendoodle" }
    let (b, err) = json::marshal(p, jsontext::multiline(true))
    if err != nil {
        log::fatal(err)
    }
    fmt::println(b as string)
}
