// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/format.go
module image

import bufio
import errors
import io
import sync
import sync.atomic

// err_format indicates that decoding encountered an unknown format.
export let err_format = errors::new("image: unknown format")

// A format holds an image format's name, magic header and how to decode it.
struct Format {
    name: string,
    magic: string,
    decode: (io::Reader) -> (Image, Error),
    decode_config: (io::Reader) -> (Config, Error),
}

let mutable formats_mu = sync::Mutex {}

let mutable atomic_formats = atomic::Value {}

// register_format registers an image format for use by `decode`.
// Name is the name of the format, like "jpeg" or "png".
// Magic is the magic prefix that identifies the format's encoding. The magic
// string can contain "?" wildcards that each match any one byte.
// `decode` is the function that decodes the encoded image.
// `decode_config` is the function that decodes just its configuration.
export function register_format(name: string, magic: string, decode: (io::Reader) -> (Image, Error), decode_config: (io::Reader) -> (Config, Error)) {
    formats_mu.lock()
    let (formats, _) = try_as<[Format]>(atomic_formats.load())
    atomic_formats.store(formats.appending(Format { name: name, magic: magic, decode: decode, decode_config: decode_config }))
    formats_mu.unlock()
}

// A reader is an io.Reader that can also peek ahead.
interface Reader extends io::Reader {
    function peek(_: integer) -> ([byte], Error)
}

// as_reader converts an io.Reader to a reader.
function as_reader(r: io::Reader) -> Reader {
    {
        let (rr, ok) = try_as<Reader>(r)
        if ok {
            return rr
        }
    }
    return bufio::new_reader(r)
}

// match reports whether magic matches b. Magic may contain "?" wildcards.
function match(magic: string, b: [byte]) -> boolean {
    if magic.length() != b.length() {
        return false
    }
    for (i, c) in b {
        if magic[i] != c and magic[i] != '?' {
            return false
        }
    }
    return true
}

// sniff determines the format of r's data.
function sniff(r: Reader) -> Format {
    let (formats, _) = try_as<[Format]>(atomic_formats.load())
    for f in formats {
        let (b, err) = r.peek(f.magic.length())
        if err == nil and match(f.magic, b) {
            return f
        }
    }
    return Format {}
}

// decode decodes an image that has been encoded in a registered format.
// The string returned is the format name used during format registration.
// Format registration is typically done by an init function in the codec-
// specific package.
// Decoding may allocate memory proportional to the width and height in the
// image header before all pixel data is consumed or validated. When
// decoding untrusted input, call `decode_config` first to inspect dimensions
// and reject images that would exceed resource limits; see the "Security
// Considerations" section in the [image] package documentation.
export function decode(r: io::Reader) -> (Image, string, Error) {
    let rr = as_reader(r)
    let f = sniff(rr)
    if f.decode == nil {
        return (nil, "", err_format)
    }
    let (m, err) = f.decode(rr)
    return (m, f.name, err)
}

// decode_config decodes the color model and dimensions of an image that has
// been encoded in a registered format. The string returned is the format name
// used during format registration. Format registration is typically done by
// an init function in the codec-specific package.
// DecodeConfig reads only format headers and does not allocate a full-size
// pixel buffer, so it can be used to check dimensions before calling `decode`.
export function decode_config(r: io::Reader) -> (Config, string, Error) {
    let rr = as_reader(r)
    let f = sniff(rr)
    if f.decode_config == nil {
        return (Config {}, "", err_format)
    }
    let (c, err) = f.decode_config(rr)
    return (c, f.name, err)
}
