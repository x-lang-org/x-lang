import bytes
import gofmtsrc
import testing

function main() {
    let src = bytes.from_string("package p\n\nfunc f() {{\n}}\n")
    when gofmtsrc.source(src) is {
        Result.ok(value: out) => {
            when bytes.to_string(out) is {
                Result.ok(value: text) => {
                    testing.is_true(text.length() > 0)
                    testing.is_true(text[from 0 until 7] == "package")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("source: " + e.message) }
    }
    print("gofmtsrc ok")
}
