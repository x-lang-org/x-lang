import testing
import bytes
import zigbitcode

function main() {
    let mutable w = zigbitcode.writer_init()
    w = zigbitcode.writer_write_bits(w, 0x2b, 8)
    w = zigbitcode.writer_align_to_32(w)
    testing.equal(zigbitcode.writer_length(w), 4)
    testing.equal(zigbitcode.writer_bits_vbr(2, 1), 2)
    testing.equal(zigbitcode.writer_get_type_width(255), 8)
    let magic = bytes.new()
    bytes.append(magic, 0x42)
    bytes.append(magic, 0x43)
    bytes.append(magic, 0xc0)
    bytes.append(magic, 0xde)
    testing.is_true(zigbitcode.reader_check_magic(magic))
    let r = zigbitcode.reader_init(magic, 4)
    when r is {
        Result.ok(value: reader) => {
            let (item, _next) = zigbitcode.reader_next(reader)
            testing.is_true(zigbitcode.reader_check_magic(magic))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("zigbitcode ok")
}
