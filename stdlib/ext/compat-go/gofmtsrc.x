// X standard library: go/format source formatting (module gofmtsrc)
//
// Formats Go source bytes by parsing them with module goparser and printing
// the resulting AST with module goprinter.

module gofmtsrc

import bytes
import errors
import goast
import goparser
import goprinter

function gofmtsrc_source(src: Bytes) -> Result<Bytes, Error> {
    when bytes.to_string(src) is {
        Result.ok(value: text) => {
            when goparser.parse_file(0, "", text, 0) is {
                Result.ok(value: file) => {
                    let node = GoAstNode.node_file(value: file)
                    let formatted = goprinter.print(node)
                    return Result.ok(value: bytes.from_string(formatted))
                }
                Result.error(problem: e) => {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "format: " + e.message))
                }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}
