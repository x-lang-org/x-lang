import binary
import bytes
import errors
import binmax
import testing

function main() {
    let encoded = binmax.encode(ByteOrder.little, 258, 2)
    testing.equal(_runtime_bytes_get(encoded, 0), 2)
    testing.equal(_runtime_bytes_get(encoded, 1), 1)
    let decoded = binmax.decode(ByteOrder.little, encoded, 0, 2)
    when decoded is {
        Result.ok(value: v) => { testing.equal(v, 258) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let big = binmax.encode(ByteOrder.big, 258, 2)
    testing.equal(_runtime_bytes_get(big, 0), 1)
    testing.equal(_runtime_bytes_get(big, 1), 2)
    testing.equal(binmax.order_string(ByteOrder.little), "LittleEndian")
    testing.equal(binmax.size(4), 4)
    let fields = binmax.encode_fields(ByteOrder.little, [(1, 7), (2, 258)])
    let back = binmax.decode_fields(ByteOrder.little, fields, [1, 2])
    when back is {
        Result.ok(value: list) => { testing.equal(list[0], 7); testing.equal(list[1], 258) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable writer = binmax.new_writer(ByteOrder.little)
    let wr = binmax.writer_write_int(writer, 513, 2)
    testing.is_true(errors.is_ok(wr))
    let mutable reader = binmax.new_reader(ByteOrder.little, binmax.writer_bytes(writer))
    let rd = binmax.reader_read_int(reader, 2)
    when rd is {
        Result.ok(value: v) => { testing.equal(v, 513) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("binmax ok")
}
