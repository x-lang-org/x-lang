import bytes
import gobytesx
import godoc
import gotoken
import gostrings
import testing

function main() {
    // go/token FileSet.Write / Read round trip
    let mutable fs = gotoken.new_file_set()
    let _f = gotoken.fileset_add_file(fs, "a.go", 1, 10)
    let encoded = gotoken.fileset_write(fs)
    let decoded = gotoken.fileset_read(encoded)
    when decoded is {
        Result.ok(value: fs2) => {
            testing.equal(fs2.base, fs.base)
            testing.equal(fs2.files.length(), 1)
            testing.equal(fs2.files[0].name, "a.go")
            testing.equal(fs2.files[0].base, 1)
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    // strings.Builder.Cap / Grow
    let mutable sb = new_string_builder()
    sb.append("abc")
    testing.is_true(gostrings.builder_cap(sb) >= 3)
    gostrings.builder_grow(sb, 5)
    testing.is_true(gostrings.builder_cap(sb) >= 8)
    sb.append("de")
    testing.equal(gostrings.builder_len(sb), 5)
    // bytes.Buffer.AvailableBuffer
    let mutable buf = gobytesx.new_buffer_string("hi")
    gobytesx.buffer_grow(buf, 4)
    let avail = gobytesx.buffer_available_buffer(buf)
    testing.equal(bytes.length(avail), 0)
    testing.is_true(gobytesx.buffer_available(buf) >= 4)
    // go/doc.Filter function type alias
    let filter: GoDocFilter = function(name: string) -> boolean { return name == "Keep" }
    testing.is_true(filter("Keep"))
    testing.is_false(filter("Drop"))
    print("core3 misc ok")
}
