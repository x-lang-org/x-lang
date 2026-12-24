// X standard library: HTTP body-writer send-file framing and response body
// error accessors (module zhttpalg).

module zhttpalg

import bytes
import errors
import format

record ZigHttpBodyWriterState {
    eliding: boolean,
    chunked: boolean,
    content_length: integer,
}

record ZigHttpResponse {
    status_code: integer,
    body_err: Option<Error>,
}

function zhttpalg_slice_limit(data: Bytes, limit: integer) -> Bytes {
    let len = bytes.length(data)
    let take = if_limit(len, limit)
    return bytes.slice(data, 0, take)
}
function if_limit(len: integer, limit: integer) -> integer {
    if limit < 0 then { return len }
    if limit < len then { return limit }
    return len
}

function zhttpalg_body_writer_eliding_send_file(data: Bytes, limit: integer) -> Result<integer, Error> {
    let take = if_limit(bytes.length(data), limit)
    if take == 0 then { return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "EndOfStream")) }
    return Result.ok(value: take)
}

function zhttpalg_body_writer_none_send_file(data: Bytes, limit: integer) -> Result<(Bytes, integer), Error> {
    let take = if_limit(bytes.length(data), limit)
    if take == 0 then { return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "EndOfStream")) }
    return Result.ok(value: (bytes.slice(data, 0, take), take))
}

function zhttpalg_body_writer_content_length_send_file(state: ZigHttpBodyWriterState, data: Bytes, limit: integer) -> Result<(ZigHttpBodyWriterState, Bytes, integer), Error> {
    let take = if_limit(bytes.length(data), limit)
    if take == 0 then { return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "EndOfStream")) }
    let mutable mut_remaining = state.content_length - take
    if mut_remaining < 0 then { mut_remaining = 0 }
    let ns = ZigHttpBodyWriterState(eliding: state.eliding, chunked: state.chunked, content_length: mut_remaining)
    return Result.ok(value: (ns, bytes.slice(data, 0, take), take))
}

function zhttpalg_body_writer_chunked_send_file(data: Bytes, limit: integer) -> Result<(Bytes, integer), Error> {
    let chunk = zhttpalg_slice_limit(data, limit)
    let take = bytes.length(chunk)
    if take == 0 then { return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "EndOfStream")) }
    let out = bytes.new()
    bytes.append_string(out, format.integer(take, 16))
    bytes.append_string(out, "\r\n")
    bytes.append_bytes(out, chunk)
    bytes.append_string(out, "\r\n")
    return Result.ok(value: (out, take))
}

function zhttpalg_response_new(status_code: integer) -> ZigHttpResponse {
    return ZigHttpResponse(status_code: status_code, body_err: Option.none)
}
function zhttpalg_response_set_body_err(response: ZigHttpResponse, problem: Error) -> ZigHttpResponse {
    return ZigHttpResponse(status_code: response.status_code, body_err: Option.some(value: problem))
}
function zhttpalg_response_body_err(response: ZigHttpResponse) -> Option<Error> {
    return response.body_err
}
