// X standard library: Go-compatible net/rpc/jsonrpc codec (JSON-RPC 1.0)
//
// Provides the net/rpc/jsonrpc package surface: Dial, NewClient, ServeConn and
// the client/server stream codecs that read and write Go's JSON-RPC 1.0 wire
// format (request {"method","params","id"}; response {"id","result","error"}).

module jsonrpc

import bytes
import errors
import json
import network
import rpc

record JsonrpcClientCodec {
    stream: TcpStream,
    reader: RpcStreamReader,
    pending_params: JsonValue,
}

record JsonrpcServerCodec {
    stream: TcpStream,
    reader: RpcStreamReader,
    current_request: RpcRequest,
    pending_params: JsonValue,
}

function jsonrpc_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.io_failure, message: message)
}

function jsonrpc_dial(network_name: string, address: string) -> Result<RpcClient, Error> {
    return rpc.dial(network_name, address)
}

function jsonrpc_new_client(stream: TcpStream) -> RpcClient {
    return rpc.new_client(stream)
}

function jsonrpc_new_client_codec(stream: TcpStream) -> JsonrpcClientCodec {
    return JsonrpcClientCodec(stream: stream, reader: rpc.reader_new(stream), pending_params: JsonValue.json_null)
}

function jsonrpc_new_server_codec(stream: TcpStream) -> JsonrpcServerCodec {
    return JsonrpcServerCodec(
        stream: stream,
        reader: rpc.reader_new(stream),
        current_request: RpcRequest(service_method: "", seq: 0),
        pending_params: JsonValue.json_null)
}

function jsonrpc_client_codec_write_request(mutable codec: JsonrpcClientCodec, request: RpcRequest, body: JsonValue) -> Result<unit, Error> {
    let text = rpc.encode_request_json(request.service_method, request.seq, body)
    return rpc.write_text(codec.stream, text)
}

function jsonrpc_client_codec_read_response_header(mutable codec: JsonrpcClientCodec, response: RpcResponse) -> Result<RpcResponse, Error> {
    let next = rpc.reader_next_message(codec.reader)
    when next is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: maybe_text) => {
            when maybe_text is {
                Option.none => { return Result.error(problem: rpc.err_shutdown()) }
                Option.some(value: text) => {
                    let decoded = rpc.decode_response_json(text)
                    when decoded is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: triple) => {
                            let (resp_value, reply_value, err_text) = triple
                            codec.pending_params = reply_value
                            if err_text.length() > 0 then {
                                return Result.ok(value: RpcResponse(service_method: resp_value.service_method, seq: resp_value.seq, error: err_text))
                            }
                            return Result.ok(value: resp_value)
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: jsonrpc_error("jsonrpc: read response failed"))
}

function jsonrpc_client_codec_read_response_body(codec: JsonrpcClientCodec) -> Result<JsonValue, Error> {
    return Result.ok(value: codec.pending_params)
}

function jsonrpc_client_codec_close(codec: JsonrpcClientCodec) -> Result<unit, Error> {
    return network.stream_close(codec.stream)
}

function jsonrpc_server_codec_read_request_header(mutable codec: JsonrpcServerCodec) -> Result<Option<RpcRequest>, Error> {
    let next = rpc.reader_next_message(codec.reader)
    when next is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: maybe_text) => {
            when maybe_text is {
                Option.none => { return Result.ok(value: Option.none) }
                Option.some(value: text) => {
                    let decoded = rpc.decode_request_json(text)
                    when decoded is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: pair) => {
                            let (request_value, body_value) = pair
                            codec.current_request = request_value
                            codec.pending_params = body_value
                            return Result.ok(value: Option.some(value: request_value))
                        }
                    }
                }
            }
        }
    }
    return Result.ok(value: Option.none)
}

function jsonrpc_server_codec_read_request_body(mutable codec: JsonrpcServerCodec) -> Result<JsonValue, Error> {
    return Result.ok(value: codec.pending_params)
}

function jsonrpc_server_codec_write_response(codec: JsonrpcServerCodec, response: RpcResponse, reply: JsonValue) -> Result<unit, Error> {
    let text = rpc.encode_response_json(response.seq, reply, response.error)
    return rpc.write_text(codec.stream, text)
}

function jsonrpc_server_codec_close(codec: JsonrpcServerCodec) -> Result<unit, Error> {
    return network.stream_close(codec.stream)
}

function jsonrpc_serve_conn(server: RpcServer, stream: TcpStream) -> Result<unit, Error> {
    return rpc.serve_conn(server, stream)
}
