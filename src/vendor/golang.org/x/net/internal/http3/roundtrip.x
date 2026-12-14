// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/roundtrip.go
module http3

import errors
import io
import net.http
import net.http.httptrace
import net.textproto
import strconv
import sync
import "golang.org/x/net/http/httpguts"
import "golang.org/x/net/internal/httpcommon"

struct RoundTripState {
    cc: &ClientConn,
    st: &Stream,
    once_close_req_body: sync::Once,
    req_body: io::ReadCloser,
    req_body_writer: BodyWriter,
    resp_body: io::ReadCloser,
    trace: &httptrace::ClientTrace,
    err_once: sync::Once,
    err: Error,
}

// RoundTripState.abort terminates the RoundTrip.
// It returns the first fatal error encountered by the RoundTrip call.
function (mutable rt: &RoundTripState).abort(err: Error) -> Error {
    rt.err_once.do(function() {
        rt.err = err
        when err is {
            &ConnectionError as e => {
                rt.cc.abort(e)
            }
            &StreamError as e => {
                rt.st.stream.close_read()
                rt.st.stream.reset(e.code as uint64)
            }
            _ => {
                rt.st.stream.close_read()
                rt.st.stream.reset(ERR_H3_NO_ERROR as uint64)
            }
        }
    })
    return rt.err
}

// RoundTripState.close_req_body closes the Request.Body, at most once.
function (mutable rt: &RoundTripState).close_req_body() {
    if rt.req_body != nil {
        rt.once_close_req_body.do(function() {
            rt.req_body.close()
        })
    }
}

// TODO: Set up the rest of the hooks that might be in rt.trace.
function (rt: &RoundTripState).maybe_call_got1xx_response(status: integer, h: http::Header) -> Error {
    if rt.trace == nil or rt.trace.got1xx_response == nil {
        return nil
    }
    return rt.trace.got1xx_response(status, h as textproto::MIMEHeader)
}

function (rt: &RoundTripState).maybe_call_got100_continue() {
    if rt.trace == nil or rt.trace.got100_continue == nil {
        return
    }
    rt.trace.got100_continue()
}

function (rt: &RoundTripState).maybe_call_wait100_continue() {
    if rt.trace == nil or rt.trace.wait100_continue == nil {
        return
    }
    rt.trace.wait100_continue()
}

// ClientConn.round_trip sends a request on the connection.
export function (mutable cc: &ClientConn).round_trip(mutable req: &http::Request) -> (&http::Response, Error) {
    let mutable err: Error = nil
    let mutable st: &Stream = nil
    (st, err) = new_conn_stream(req.context(), cc.qconn, STREAM_TYPE_REQUEST)
    if err != nil {
        return (nil, err)
    }
    let mutable rt = &RoundTripState { cc: cc, st: st, trace: httptrace::context_client_trace(req.context()), req_body: req.body }
    if rt.req_body == nil {
        rt.req_body = http::no_body
    }
    defer function() {
        if err != nil {
            err = rt.abort(err)
        }
    }()
    st.stream.set_read_context(req.context())
    st.stream.set_write_context(req.context())
    let headers = cc.enc.encode(function(yield: (IndexType, string, string) -> unit) {
        (_, err) = httpcommon::encode_headers(req.context(), httpcommon::EncodeHeadersParam {
            request: httpcommon::Request {
                url: req.url,
                method: req.method,
                host: req.host,
                header: req.header,
                trailer: req.trailer,
                actual_content_length: actual_content_length(req),
            },
            add_gzip_header: false,
            peer_max_header_list_size: 0,
            default_user_agent: "Go-http-client/3",
        }, function(name: string, value: string) {
            yield(MAY_INDEX, name, value)
        })
    })
    if err != nil {
        return (nil, err)
    }
    st.write_varint(FRAME_TYPE_HEADERS as int64)
    st.write_varint(headers.length() as int64)
    st.write(headers)
    {
        let err = st.flush()
        if err != nil {
            return (nil, err)
        }
    }
    let mutable body_and_trailer_written: boolean = false
    let is100_continue_req = httpguts::header_values_contains_token(req.header["Expect"], "100-continue")
    if is100_continue_req {
        rt.maybe_call_wait100_continue()
    } else {
        body_and_trailer_written = true
        concurrently { cc.write_body_and_trailer(rt, req) }
    }
    loop {
        let (ftype, err) = st.read_frame_header()
        if err != nil {
            return (nil, err)
        }
        when ftype is {
            FRAME_TYPE_HEADERS => {
                let (status_code, h, mutable err) = cc.handle_headers(st)
                if err != nil {
                    return (nil, err)
                }
                if is_info_status(status_code) {
                    {
                        let err = rt.maybe_call_got1xx_response(status_code, h)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    when status_code is {
                        100 => {
                            rt.maybe_call_got100_continue()
                            if is100_continue_req and not body_and_trailer_written {
                                body_and_trailer_written = true
                                concurrently { cc.write_body_and_trailer(rt, req) }
                                continue
                            }
                        }
                        _ => {
                            continue
                        }
                    }
                }
                let mutable content_length: int64 = 0
                (content_length, err) = parse_response_content_length(req.method, status_code, h)
                if err != nil {
                    return (nil, err)
                }
                let trailer = http::Header::new()
                extract_trailer_from_header(h, trailer)
                h.remove("Trailer")
                if (content_length != 0 and req.method != http::METHOD_HEAD) or trailer.length() > 0 {
                    rt.resp_body = &BodyReader { st: st, remain: content_length, trailer: trailer }
                } else {
                    rt.resp_body = http::no_body
                }
                let resp = &http::Response {
                    proto: "HTTP/3.0",
                    proto_major: 3,
                    header: h,
                    status_code: status_code,
                    status: strconv::itoa(status_code) + " " + http::status_text(status_code),
                    content_length: content_length,
                    trailer: trailer,
                    body: rt as &TransportResponseBody,
                }
                return (resp, nil)
            }
            FRAME_TYPE_PUSH_PROMISE => {
                {
                    let err = cc.handle_push_promise(st)
                    if err != nil {
                        return (nil, err)
                    }
                }
            }
            _ => {
                {
                    let err = st.discard_unknown_frame(ftype)
                    if err != nil {
                        return (nil, err)
                    }
                }
            }
        }
    }
}

// actual_content_length returns a sanitized version of req.ContentLength,
// where 0 actually means zero (not unknown) and -1 means unknown.
function actual_content_length(req: &http::Request) -> int64 {
    if req.body == nil or req.body == http::no_body {
        return 0
    }
    if req.content_length != 0 {
        return req.content_length
    }
    return -1
}

// ClientConn.write_body_and_trailer handles writing the body and trailer for a given
// request, if any. This function will close the write direction of the stream.
function (mutable cc: &ClientConn).write_body_and_trailer(mutable rt: &RoundTripState, req: &http::Request) {
    defer rt.close_req_body()
    let declared_trailer = req.trailer.clone()
    rt.req_body_writer.st = rt.st
    rt.req_body_writer.remain = actual_content_length(req)
    rt.req_body_writer.flush = true
    rt.req_body_writer.name = "request"
    rt.req_body_writer.trailer = req.trailer
    rt.req_body_writer.enc = &cc.enc
    {
        let (_, err) = io::copy(&rt.req_body_writer, rt.req_body)
        if err != nil {
            rt.abort(err)
        }
    }
    for name in req.trailer.keys() {
        {
            let (_, ok) = declared_trailer[name]
            if not ok {
                req.trailer.remove(name)
            }
        }
    }
    {
        let err = rt.req_body_writer.close()
        if err != nil {
            rt.abort(err)
        }
    }
}

// TransportResponseBody is the Response.Body returned by RoundTrip.
type TransportResponseBody = RoundTripState

// TransportResponseBody.read is Response.Body.Read.
export function (b: &TransportResponseBody).read(p: [byte]) -> (integer, Error) {
    return b.resp_body.read(p)
}

let err_resp_body_closed = errors::new("response body closed")

// TransportResponseBody.close is Response.Body.Close.
// Closing the response body is how the caller signals that they're done with a request.
export function (b: &TransportResponseBody).close() -> Error {
    let mutable rt = b as &RoundTripState
    rt.close_req_body()
    rt.st.stream.reset(ERR_H3_NO_ERROR as uint64)
    let mutable err = rt.resp_body.close()
    if err == nil {
        err = err_resp_body_closed
    }
    err = rt.abort(err)
    if err == err_resp_body_closed {
        return nil
    }
    return err
}

function parse_response_content_length(method: string, status_code: integer, h: http::Header) -> (int64, Error) {
    let clens = h["Content-Length"]
    if clens.length() == 0 {
        return (-1, nil)
    }
    for v in clens[1..] {
        if clens[0] != v {
            return (-1, &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "mismatching Content-Length headers" })
        }
    }
    if (status_code >= 100 and status_code < 200) or status_code == 204 or (method == "CONNECT" and status_code >= 200 and status_code < 300) {
        return (-1, nil)
    }
    let (content_len, err) = strconv::parse_uint(clens[0], 10, 63)
    if err != nil {
        return (-1, &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "invalid Content-Length header" })
    }
    return (content_len as int64, nil)
}

function (mutable cc: &ClientConn).handle_headers(mutable st: &Stream) -> (integer, http::Header, Error) {
    let mutable status_code: integer = 0
    let mutable h: http::Header = nil
    let mutable err: Error = nil
    let mutable have_status = false
    let mutable cookie = ""
    err = cc.dec.decode(st, function(_: IndexType, name: string, value: string) -> Error {
        if not httpguts::valid_header_field_value(value) {
            return &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "invalid field value" }
        }
        when {
            name == ":status" => {
                if have_status {
                    return &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "duplicate :status" }
                }
                have_status = true
                (status_code, err) = strconv::atoi(value)
                if err != nil {
                    return &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "invalid :status" }
                }
            }
            name[0] == ':' => {
                return &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "undefined pseudo-header" }
            }
            name == "cookie" => {
                if cookie == "" {
                    cookie = value
                } else {
                    cookie += "; " + value
                }
            }
            _ => {
                if not valid_wire_header_field_name(name) {
                    return &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "invalid field name" }
                }
                if h == nil {
                    h = http::Header::new()
                }
                let cname = httpcommon::canonical_header(name)
                h[cname] = h[cname].appending(value)
            }
        }
        return nil
    })
    if not have_status {
        err = ERR_H3_MESSAGE_ERROR
    }
    if cookie != "" {
        if h == nil {
            h = http::Header::new()
        }
        h["Cookie"] = [cookie]
    }
    {
        let err = st.end_frame()
        if err != nil {
            return (0, nil, err)
        }
    }
    return (status_code, h, err)
}

function (cc: &ClientConn).handle_push_promise(st: &Stream) -> Error {
    return &ConnectionError { code: ERR_H3_ID_ERROR, message: "PUSH_PROMISE received when no MAX_PUSH_ID has been sent" }
}
