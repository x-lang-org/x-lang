// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/body.go
module http3

import errors
import fmt
import io
import net
import net.http
import net.textproto
import strings
import sync
import "golang.org/x/net/http/httpguts"

// extract_trailer_from_header extracts the "Trailer" header values from a header
// map, and populates a trailer map with those values as keys. The extracted
// header values will be canonicalized.
function extract_trailer_from_header(header: http::Header, mutable trailer: http::Header) {
    for names in header["Trailer"] {
        names = textproto::trim_string(names)
        for name in strings::split_seq(names, ",") {
            name = textproto::canonical_mime_header_key(textproto::trim_string(name))
            if not httpguts::valid_trailer_header(name) {
                continue
            }
            trailer[name] = nil
        }
    }
}

// A bodyWriter writes a request or response body to a stream
// as a series of DATA frames.
struct BodyWriter {
    st: &Stream,
    remain: int64,
    flush: boolean,
    name: string,
    trailer: http::Header,
    enc: &QpackEncoder,
}

function (mutable w: &BodyWriter).write_inner(ps: [[byte]]...) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable size: int64 = 0
    for p in ps {
        size += p.length() as int64
    }
    if size == 0 {
        return (0, nil)
    }
    if w.remain >= 0 and size > w.remain {
        return (0, &StreamError { code: ERR_H3_INTERNAL_ERROR, message: w.name + " body longer than specified content length" })
    }
    w.st.write_varint(FRAME_TYPE_DATA as int64)
    w.st.write_varint(size)
    for p in ps {
        let mutable n2: integer = 0
        (n2, err) = w.st.write(p)
        n += n2
        if w.remain >= 0 {
            w.remain -= n as int64
        }
        if err != nil {
            break
        }
    }
    if w.flush and err == nil {
        err = w.st.flush()
    }
    if err != nil {
        err = fmt::errorf("writing %v body: %w", w.name, err)
    }
    return (n, err)
}

export function (mutable w: &BodyWriter).write(p: [byte]) -> (integer, Error) {
    return w.write_inner(p)
}

export function (mutable w: &BodyWriter).close() -> Error {
    if w.remain > 0 {
        return errors::new(w.name + " body shorter than specified content length")
    }
    if w.trailer.length() > 0 {
        let enc_trailer = w.enc.encode(function(f: (IndexType, string, string) -> unit) {
            for (name, values) in w.trailer {
                if not httpguts::valid_header_field_name(name) {
                    continue
                }
                for val in values {
                    if not httpguts::valid_header_field_value(val) {
                        continue
                    }
                    f(MAY_INDEX, name, val)
                }
            }
        })
        w.st.write_varint(FRAME_TYPE_HEADERS as int64)
        w.st.write_varint(enc_trailer.length() as int64)
        w.st.write(enc_trailer)
    }
    if w.st != nil and w.st.stream != nil {
        w.st.stream.close_write()
    }
    return nil
}

// A bodyReader reads a request or response body from a stream.
struct BodyReader {
    st: &Stream,
    mu: sync::Mutex,
    remain: int64,
    err: Error,
    send100_continue: () -> unit,
    trailer: http::Header,
}

export function (mutable r: &BodyReader).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    r.mu.lock()
    defer r.mu.unlock()
    if r.send100_continue != nil {
        r.send100_continue()
        r.send100_continue = nil
    }
    if r.err != nil {
        return (0, r.err)
    }
    defer function() {
        if err != nil {
            r.err = err
        }
    }()
    if r.st.lim == 0 {
        {
            let err = r.st.end_frame()
            if err != nil {
                return (0, err)
            }
        }
    }
    while r.st.lim < 0 {
        let (ftype, err) = r.st.read_frame_header()
        if err == io::eof and r.remain > 0 {
            return (0, &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "body shorter than content-length" })
        }
        if err != nil {
            return (0, err)
        }
        when ftype is {
            FRAME_TYPE_DATA => {
                if r.remain >= 0 and r.st.lim > r.remain {
                    return (0, &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "body longer than content-length" })
                }
            }
            FRAME_TYPE_HEADERS => {
                if r.remain > 0 {
                    return (0, &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "body shorter than content-length" })
                }
                let mutable dec = QpackDecoder {}
                {
                    let err = dec.decode(r.st, function(_: IndexType, mutable name: string, value: string) -> Error {
                        name = textproto::canonical_mime_header_key(textproto::trim_string(name))
                        {
                            let (_, ok) = r.trailer[name]
                            if ok {
                                r.trailer.add(name, value)
                            }
                        }
                        return nil
                    })
                    if err != nil {
                        return (0, err)
                    }
                }
                {
                    let err = r.st.discard_frame()
                    if err != nil {
                        return (0, err)
                    }
                }
                return (0, io::eof)
            }
            _ => {
                {
                    let err = r.st.discard_unknown_frame(ftype)
                    if err != nil {
                        return (0, err)
                    }
                }
            }
        }
    }
    if p.length() as int64 > r.st.lim {
        p = p[..<r.st.lim]
    }
    (n, err) = r.st.read(p)
    if r.remain > 0 {
        r.remain -= n as int64
    }
    return (n, err)
}

export function (mutable r: &BodyReader).close() -> Error {
    r.st.stream.close_read()
    r.err = net::err_closed
    r.remain = 0
    return nil
}
