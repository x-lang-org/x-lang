import bytes
import json
import jsonrpc
import net
import rpc
import testing
import threadx

function echo_handler(body: JsonValue) -> Result<JsonValue, string> {
    return Result.ok(value: body)
}

function fail_handler(body: JsonValue) -> Result<JsonValue, string> {
    return Result.error("boom")
}

function wait_done(mutable call: RpcCall) {
    let mutable spins = 0
    while not rpc.call_is_done(call) and spins < 50000000 {
        threadx.yield()
        spins += 1
    }
}

function read_one(stream: TcpStream) -> string {
    let mutable reader = rpc.reader_new(stream)
    let next = rpc.reader_next_message(reader)
    when next is {
        Result.ok(value: maybe_text) => {
            when maybe_text is {
                Option.some(value: text) => { return text }
                Option.none => { testing.fail("unexpected EOF reading message") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return ""
}

function main() {
    let mutable server = rpc.new_server()
    rpc.server_register_name(server, "Echo.Echo", echo_handler)
    rpc.server_register_name(server, "Echo.Fail", fail_handler)
    rpc.register("Default.Echo", echo_handler)
    testing.equal(rpc.default_rpc_path(), "/_goRPC_", "default rpc path")
    testing.equal(rpc.default_debug_path(), "/debug/rpc", "default debug path")
    testing.equal(rpc.server_error_error("x"), "x", "server error error")
    rpc.err_shutdown()

    // Direct request/response handling.
    let direct_req = rpc.encode_request_json("Echo.Echo", 7, JsonValue.json_string(value: "hello"))
    let direct_resp = rpc.serve_request(server, direct_req)
    let decoded = rpc.decode_response_json(direct_resp)
    when decoded is {
        Result.ok(value: triple) => {
            let (resp, reply, err_text) = triple
            testing.equal(resp.seq, 7, "direct response seq")
            testing.equal(err_text, "", "direct response no error")
            when reply is {
                JsonValue.json_string(value: text) => { testing.equal(text, "hello", "direct response value") }
                _ => { testing.fail("direct response not string") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let error_resp = rpc.serve_request(server, rpc.encode_request_json("Missing.Method", 8, JsonValue.json_null))
    when rpc.decode_response_json(error_resp) is {
        Result.ok(value: triple) => {
            let (_, _, err_text) = triple
            testing.is_true(err_text.length() > 0, "missing service error text")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let fail_resp = rpc.serve_request(server, rpc.encode_request_json("Echo.Fail", 9, JsonValue.json_null))
    when rpc.decode_response_json(fail_resp) is {
        Result.ok(value: triple) => {
            let (_, _, err_text) = triple
            testing.equal(err_text, "boom", "handler error text")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let fake_req = RpcRequest(service_method: "Echo.Echo", seq: 7)
    testing.equal(fake_req.seq, 7, "request seq field")
    let fake_resp = RpcResponse(service_method: "Echo.Echo", seq: 7, error: "")
    testing.equal(fake_resp.error, "", "response error field")
    let mutable fake_call = rpc.call_new("Echo.Echo", JsonValue.json_null)
    testing.is_false(rpc.call_is_done(fake_call), "new call not done")
    when rpc.call_result(fake_call) is {
        Result.ok(value: _) => { testing.fail("incomplete call result should error") }
        Result.error(problem: _) => { }
    }

    // HTTP handler dispatch.
    let handler = rpc.handle_http(server)
    when rpc.http_handler_serve_http(handler, "POST", "/_goRPC_", direct_req) is {
        Result.ok(value: pair) => {
            let (status, body_text) = pair
            testing.equal(status, 200, "http status")
            testing.is_true(body_text.length() > 0, "http body")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when rpc.http_handler_serve_http(handler, "GET", "/other", "") is {
        Result.ok(value: pair) => {
            let (status, _) = pair
            testing.equal(status, 404, "http not found")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Server loopback: pre-buffer a request on the client stream, half-close,
    // then serve it synchronously and decode the response.
    when net.listen("tcp4", "127.0.0.1:0") is {
        Result.error(problem: e) => { testing.fail("listen: " + e.message) }
        Result.ok(value: listener_value) => {
            let mutable listener = listener_value
            let addr = net.tcp_listener_addr(listener)
            let endpoint = "127.0.0.1:" + string(addr.port)
            when net.dial("tcp4", endpoint) is {
                Result.error(problem: e) => { testing.fail("dial: " + e.message) }
                Result.ok(value: client_conn) => {
                    when net.tcp_listener_accept(listener) is {
                        Result.error(problem: e) => { testing.fail("accept: " + e.message) }
                        Result.ok(value: server_conn) => {
                            let raw_req = rpc.encode_request_json("Echo.Echo", 11, JsonValue.json_string(value: "over-tcp"))
                            when net.tcp_conn_write(client_conn, bytes.from_string(raw_req + "\n")) is {
                                Result.error(problem: e) => { testing.fail("client write: " + e.message) }
                                Result.ok(value: _) => { }
                            }
                            when net.tcp_conn_close_write(client_conn) is {
                                Result.error(problem: _) => { }
                                Result.ok(value: _) => { }
                            }
                            when rpc.serve_conn(server, server_conn.stream) is {
                                Result.error(problem: e) => { testing.fail("serve_conn: " + e.message) }
                                Result.ok(value: _) => { }
                            }
                            let response_text = read_one(client_conn.stream)
                            when rpc.decode_response_json(response_text) is {
                                Result.ok(value: triple) => {
                                    let (resp, reply, err_text) = triple
                                    testing.equal(resp.seq, 11, "tcp response seq")
                                    testing.equal(err_text, "", "tcp response error empty")
                                    when reply is {
                                        JsonValue.json_string(value: text) => { testing.equal(text, "over-tcp", "tcp response value") }
                                        _ => { testing.fail("tcp response not string") }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            net.tcp_conn_close(server_conn)
                            net.tcp_conn_close(client_conn)
                        }
                    }
                }
            }

            // Client loopback: pre-buffer responses on the server stream, then
            // exercise synchronous Call, remote error, and asynchronous Go.
            when net.dial("tcp4", endpoint) is {
                Result.error(problem: e) => { testing.fail("dial2: " + e.message) }
                Result.ok(value: client_conn) => {
                    when net.tcp_listener_accept(listener) is {
                        Result.error(problem: e) => { testing.fail("accept2: " + e.message) }
                        Result.ok(value: server_conn) => {
                            let mutable client = rpc.new_client(client_conn.stream)
                            let response_one = rpc.encode_response_json(0, JsonValue.json_string(value: "pong"), "")
                            when net.tcp_conn_write(server_conn, bytes.from_string(response_one + "\n")) is {
                                Result.error(problem: e) => { testing.fail("preload response: " + e.message) }
                                Result.ok(value: _) => { }
                            }
                            when rpc.client_call(client, "Echo.Echo", JsonValue.json_string(value: "ping")) is {
                                Result.ok(value: reply) => {
                                    when reply is {
                                        JsonValue.json_string(value: text) => { testing.equal(text, "pong", "client call reply") }
                                        _ => { testing.fail("client call reply not string") }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail("client call: " + e.message) }
                            }
                            let error_response = rpc.encode_response_json(1, JsonValue.json_null, "remote boom")
                            when net.tcp_conn_write(server_conn, bytes.from_string(error_response + "\n")) is {
                                Result.error(problem: e) => { testing.fail("preload error response: " + e.message) }
                                Result.ok(value: _) => { }
                            }
                            when rpc.client_call(client, "Echo.Fail", JsonValue.json_null) is {
                                Result.ok(value: _) => { testing.fail("client remote error should fail") }
                                Result.error(problem: e) => { testing.equal(e.message, "remote boom", "client remote error text") }
                            }
                            let go_response = rpc.encode_response_json(2, JsonValue.json_number(value: JsonNumber(text: "42")), "")
                            when net.tcp_conn_write(server_conn, bytes.from_string(go_response + "\n")) is {
                                Result.error(problem: e) => { testing.fail("preload go response: " + e.message) }
                                Result.ok(value: _) => { }
                            }
                            let mutable call = rpc.call_new("Echo.Echo", JsonValue.json_number(value: JsonNumber(text: "42")))
                            rpc.client_go(client, "Echo.Echo", JsonValue.json_number(value: JsonNumber(text: "42")), call)
                            wait_done(call)
                            testing.is_true(rpc.call_is_done(call), "go call done")
                            when rpc.call_result(call) is {
                                Result.ok(value: reply2) => {
                                    when reply2 is {
                                        JsonValue.json_number(value: num) => { testing.equal(num.text, "42", "go reply number") }
                                        _ => { testing.fail("go reply not number") }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail("go result: " + e.message) }
                            }
                            when rpc.client_close(client) is {
                                Result.error(problem: _) => { }
                                Result.ok(value: _) => { }
                            }
                            testing.is_true(rpc.client_is_closed(client), "client closed")
                            when rpc.client_call(client, "Echo.Echo", JsonValue.json_null) is {
                                Result.ok(value: _) => { testing.fail("closed client should error") }
                                Result.error(problem: _) => { }
                            }
                            net.tcp_conn_close(server_conn)
                        }
                    }
                }
            }
            net.tcp_listener_close(listener)
        }
    }

    // Codec constructors compile and basic error/shutdown helpers.
    testing.equal(jsonrpc.error("x").message, "x", "jsonrpc error")
    print("rpc ok")
}
