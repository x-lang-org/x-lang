import testing
import bytes
import zhttpalg

function main() {
    let data = bytes.from_string("hello")
    let r = zhttpalg.body_writer_chunked_send_file(data, 100)
    when r is {
        Result.ok(value: pair) => {
            let (encoded, sent) = pair
            testing.equal(sent, 5)
            testing.equal(bytes.length(encoded), 10)
        }
        Result.error(problem: e) => { testing.fail("chunked sendfile failed") }
    }
    let st = ZigHttpBodyWriterState(eliding: false, chunked: false, content_length: 10)
    let cl = zhttpalg.body_writer_content_length_send_file(st, data, 3)
    when cl is {
        Result.ok(value: triple) => {
            let (ns, chunk, sent) = triple
            testing.equal(sent, 3)
            testing.equal(ns.content_length, 7)
        }
        Result.error(problem: e) => { testing.fail("content length sendfile failed") }
    }
    let el = zhttpalg.body_writer_eliding_send_file(data, 100)
    when el is {
        Result.ok(value: n) => { testing.equal(n, 5) }
        Result.error(problem: e) => { testing.fail("eliding sendfile failed") }
    }
    let resp = zhttpalg.response_new(200)
    testing.is_none(zhttpalg.response_body_err(resp))
    let resp2 = zhttpalg.response_set_body_err(resp, Error(kind: ErrorKind.io_failure, message: "x", code: 0))
    testing.is_some(zhttpalg.response_body_err(resp2))
    print("zhttpalg ok")
}
