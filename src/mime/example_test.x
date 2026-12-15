// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/mime/example_test.x
module mime_test

import bytes
import fmt
import io
import mime

export function example_word_encoder_encode() {
    fmt::println(mime::Q_ENCODING.encode("utf-8", "¡Hola, señor!"))
    fmt::println(mime::Q_ENCODING.encode("utf-8", "Hello!"))
    fmt::println(mime::B_ENCODING.encode("UTF-8", "¡Hola, señor!"))
    fmt::println(mime::Q_ENCODING.encode("ISO-8859-1", "Caf\xE9"))
}

export function example_word_decoder_decode() {
    let mutable dec = &mime::WordDecoder {}
    let (mutable header, mutable err) = dec.decode("=?utf-8?q?=C2=A1Hola,_se=C3=B1or!?=")
    if err != nil {
        panic(err)
    }
    fmt::println(header)
    dec.charset_reader = function(charset: string, input: io::Reader) -> (io::Reader, Error) {
        when charset is {
            "x-case" => {
                let (content, err) = io::read_all(input)
                if err != nil {
                    return (nil, err)
                }
                return (bytes::new_reader(bytes::to_upper(content)), nil)
            }
            _ => {
                return (nil, fmt::errorf("unhandled charset %q", charset))
            }
        }
    }
    (header, err) = dec.decode("=?x-case?q?hello!?=")
    if err != nil {
        panic(err)
    }
    fmt::println(header)
}

export function example_word_decoder_decode_header() {
    let mutable dec = &mime::WordDecoder {}
    let (mutable header, mutable err) = dec.decode_header("=?utf-8?q?=C3=89ric?= <eric@example.org>, =?utf-8?q?Ana=C3=AFs?= <anais@example.org>")
    if err != nil {
        panic(err)
    }
    fmt::println(header)
    (header, err) = dec.decode_header("=?utf-8?q?=C2=A1Hola,?= =?utf-8?q?_se=C3=B1or!?=")
    if err != nil {
        panic(err)
    }
    fmt::println(header)
    dec.charset_reader = function(charset: string, input: io::Reader) -> (io::Reader, Error) {
        when charset is {
            "x-case" => {
                let (content, err) = io::read_all(input)
                if err != nil {
                    return (nil, err)
                }
                return (bytes::new_reader(bytes::to_upper(content)), nil)
            }
            _ => {
                return (nil, fmt::errorf("unhandled charset %q", charset))
            }
        }
    }
    (header, err) = dec.decode_header("=?x-case?q?hello_?= =?x-case?q?world!?=")
    if err != nil {
        panic(err)
    }
    fmt::println(header)
}

export function example_format_media_type() {
    let mediatype = "text/html"
    let params: {string: string} = { "charset": "utf-8" }
    let result = mime::format_media_type(mediatype, params)
    fmt::println("result:", result)
}

export function example_parse_media_type() {
    let (mediatype, params, err) = mime::parse_media_type("text/html; charset=utf-8")
    if err != nil {
        panic(err)
    }
    fmt::println("type:", mediatype)
    fmt::println("charset:", params["charset"])
}
