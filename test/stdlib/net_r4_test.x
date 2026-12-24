import bytes
import net
import testing

function writer_ok(piece: Bytes) -> Result<integer, Error> {
    return Result.ok(value: bytes.length(piece))
}

function writer_short(piece: Bytes) -> Result<integer, Error> {
    if bytes.length(piece) > 2 then {
        return Result.ok(value: 2)
    }
    return Result.ok(value: bytes.length(piece))
}

function main() {
    testing.equal(net.FLAG_RUNNING, 32, "flag running constant")
    testing.is_true(net.err_closed().message.length() > 0, "err closed text")
    testing.is_true(net.err_write_to_connected().message.length() > 0, "err write connected text")
    let mutable chunks: [Bytes] = []
    chunks.push(bytes.from_string("abc"))
    chunks.push(bytes.from_string("defg"))
    let mutable buffers = net.buffers_new(chunks)
    testing.equal(net.buffers_remaining(buffers), 7, "buffers remaining")
    let mutable out = bytes.new()
    when net.buffers_read(buffers, out) is {
        Result.ok(value: n) => { testing.equal(n, 7, "buffers read count") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when bytes.to_string(out) is {
        Result.ok(value: text) => { testing.equal(text, "abcdefg", "buffers read text") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(net.buffers_remaining(buffers), 0, "buffers drained")
    let mutable chunks2: [Bytes] = []
    chunks2.push(bytes.from_string("hello"))
    chunks2.push(bytes.from_string("world"))
    let mutable buffers2 = net.buffers_new(chunks2)
    when net.buffers_write_to(buffers2, writer_ok) is {
        Result.ok(value: n) => { testing.equal(n, 10, "buffers write_to total") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable chunks3: [Bytes] = []
    chunks3.push(bytes.from_string("abcd"))
    let mutable buffers3 = net.buffers_new(chunks3)
    when net.buffers_write_to(buffers3, writer_short) is {
        Result.ok(value: n) => { testing.equal(n, 2, "buffers short write") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(net.buffers_remaining(buffers3), 2, "buffers partial remaining")
    when net.resolve_tcp_addr("tcp4", "127.0.0.1:8080") is {
        Result.ok(value: tcp_addr) => {
            when net.tcp_addr_addr_port(tcp_addr) is {
                Result.ok(value: ap) => {
                    testing.equal(ap.ip.text, "127.0.0.1", "tcp addrport ip")
                    testing.equal(ap.port, 8080, "tcp addrport port")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when net.resolve_udp_addr("udp4", "127.0.0.1:9090") is {
        Result.ok(value: udp_addr) => {
            when net.udp_addr_addr_port(udp_addr) is {
                Result.ok(value: ap) => {
                    testing.equal(ap.ip.text, "127.0.0.1", "udp addrport ip")
                    testing.equal(ap.port, 9090, "udp addrport port")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when net.resolve_unix_addr("unix", "/tmp/test.sock") is {
        Result.ok(value: ua) => {
            testing.equal(ua.name, "/tmp/test.sock", "unix name")
            testing.equal(ua.net, "unix", "unix net")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when net.resolve_unix_addr("tcp", "x") is {
        Result.ok(value: _) => { testing.fail("unix resolver should reject tcp") }
        Result.error(problem: _) => { }
    }
    print("net r4 ok")
}
