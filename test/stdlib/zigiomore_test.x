import bytes
import testing
import zigiomore

function main() {
    let data = bytes.from_string("hello,42")
    let mutable reader = zigiomore.buf_reader_init(data)
    testing.equal(zigiomore.buf_reader_buffered_len(reader), 8)
    let p = zigiomore.buf_reader_peek_byte(reader)
    when p is {
        Option.some(value: b) => { testing.equal(b, 104) }
        Option.none => { testing.fail("no byte") }
    }
    when zigiomore.buf_reader_take(reader, 5) is {
        Option.some(value: v) => { testing.is_true(bytes.equal(v, bytes.from_string("hello"))) }
        Option.none => { testing.fail("take failed") }
    }
    testing.equal(zigiomore.buf_reader_toss(reader, 1), 1)
    let mutable writer = zigiomore.buf_writer_init()
    zig_write(writer)
    testing.equal(zigiomore.buf_writer_buffered(writer), 7)
    testing.is_true(bytes.equal(zigiomore.buf_writer_consume_all(writer), bytes.from_string("abc:0x7")))
    let map = ZigIoMemoryMap(data: bytes.new(0))
    let mutable mm = map
    zigiomore.memory_map_set_length(mm, 4)
    testing.equal(bytes.length(zigiomore.memory_map_read(mm)), 4)
    print("zigiomore ok")
}

function zig_write(mutable w: ZigIoBufWriter) {
    zigiomore.buf_writer_write_slice(w, "abc:")
    zigiomore.buf_writer_print_address(w, 7)
}
