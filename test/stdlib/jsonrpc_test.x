import bytes
import json
import jsonrpc
import net
import rpc
import testing

function echo_handler(body: JsonValue) -> Result<JsonValue, string> {
    return Result.ok(value: body)
}

function main() {
    let mutable server = rpc.new_server()
    rpc.server_register_name(server, "Echo.Echo", echo_handler)
    when net.listen("tcp4", "127.0.0.1:0") is {
        Result.error(problem: e) => { testing.fail("listen: " + e.message) }
        Result.ok(value: listener_value) => {
            let mutable listener = listener_value
            let addr = net.tcp_listener_addr(listener)
            let endpoint = "127.0.0.1:" + string(addr.port)

            // Server codec over loopback.
            when net.dial("tcp4", endpoint) is {
                Result.error(problem: e) => { testing.fail("dial: " + e.message) }
                Result.ok(value: client_conn) => {
                    when net.tcp_listener_accept(listener) is {
                        Result.error(problem: e) => { testing.fail("accept: " + e.message) }
                        Result.ok(value: server_conn) => {
                            let req_text = rpc.encode_request_json("Echo.Echo", 5, JsonValue.json_string(value: "codec"))
                            when net.tcp_conn_write(client_conn, bytes.from_string(req_text + "\n")) is {
                                Result.error(problem: e) => { testing.fail(e.write_message) }
                                Result.ok(value: _) => { }
                            }
                            let mutable server_codec = jsonrpc.new_server_codec(server_conn.stream)
                            when jsonrpc.server_codec_read_request_header(server_codec) is {
                                Result.error(problem: e) => { testing.fail("server header: " + e.message) }
                                Result.ok(value: maybe_req) => {
                                    when maybe_req is {
                                        Option.some(value: request) => {
                                            testing.equal(request.service_method, "Echo.Echo", "server codec method")
                                            testing.equal(request.seq, 5, "server codec seq")
                                        }
                                        Option.none => { testing.fail("server codec unexpected eof") }
                                    }
                                }
                            }
                            when jsonrpc.server_codec_read_request_body(server_codec) is {
                                Result.ok(value: body) => {
                                    when body is {
                                        JsonValue.json_string(value: text) => { testing.equal(text, "codec", "server codec body") }
                                        _ => { testing.fail("server codec body not string") }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail("server body: " + e.message) }
                            }
                            let response = RpcResponse(service_method: "Echo.Echo", seq: 5, error: "")
                            when jsonrpc.server_codec_write_response(server_codec, response, JsonValue.json_string(value: "back")) is {
                                Result.error(problem: e) => { testing.fail("server write: " + e.message) }
                                Result.ok(value: _) => { }
                            }
                            let mutable client_reader = rpc.reader_new(client_conn.stream)
                            when rpc.reader_next_message(client_reader) is {
                                Result.ok(value: maybe_text) => {
                                    when maybe_text is {
                                        Option.some(value: text) => {
                                            when rpc.decode_response_json(text) is {
                                                Result.ok(value: triple) => {
                                                    let (resp, reply, _) = triple
                                                    testing.equal(resp.seq, 5, "server codec response seq")
                                                    when reply is {
                                                        JsonValue.json_string(value: reply_text) => { testing.equal(reply_text, "back", "server codec response reply") }
                                                        _ => { testing.fail("server codec reply not string") }
                                                    }
                                                }
                                                Result.error(problem: e) => { testing.fail("decode response: " + e.message) }
                                            }
                                        }
                                        Option.none => { testing.fail("no response from server codec") }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail("read response: " + e.message) }
                            }
                            net.tcp_conn_close(server_conn)
                            net.tcp_conn_close(client_conn)
                        }
                    }
                }
            }

            // Client codec over loopback with preloaded response.
            when net.dial("tcp4", endpoint) is {
                Result.error(problem: e) => { testing.fail("dial2: " + e.message) }
                Result.ok(value: client_conn) => {
                    when net.tcp_listener_accept(listener) is {
                        Result.error(problem: e) => { testing.fail("accept2: " + e.message) }
                        Result.ok(value: server_conn) => {
                            let response_text = rpc.encode_response_json(6, JsonValue.json_string(value: "reply"), "")
                            when net.tcp_conn_write(server_conn, bytes.from_string(response_text + "\n")) is {
                                Result.error(problem: e) => { testing.fail("preload: " + e.message) }
                                Result.ok(value: _) => { }
                            }
                            let mutable client_codec = jsonrpc.new_client_codec(client_conn.stream)
                            let request = RpcRequest(service_method: "Echo.Echo", seq: 6)
                            when jsonrpc.client_codec_write_request(client_codec, request, JsonValue.json_string(value: "arg")) is {
                                Result.error(problem: e) => { testing.fail("client write: " + e.message) }
                                Result.ok(value: _) => { }
                            }
                            let dummy = RpcResponse(service_method: "", seq: 0, error: "")
                            when jsonrpc.client_codec_read_response_header(client_codec, dummy) is {
                                Result.error(problem: e) => { testing.fail("client header: " + e.message) }
                                Result.ok(value: resp) => {
                                    testing.equal(resp.seq, 6, "client codec response seq")
                                    testing.equal(resp.error, "", "client codec response error")
                                }
                            }
                            when jsonrpc.client_codec_read_response_body(client_codec) is {
                                Result.ok(value: body) => {
                                    when body is {
                                        JsonValue.json_string(value: text) => { testing.equal(text, "reply", "client codec body") }
                                        _ => { testing.fail("client codec body not string") }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail("client body: " + e.message) }
                            }
                            net.tcp_conn_close(server_conn)
                            net.tcp_conn_close(client_conn)
                        }
                    }
                }
            }
            net.tcp_listener_close(listener)
        }
    }
    print("jsonrpc ok")
}
