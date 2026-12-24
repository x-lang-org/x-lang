import goast
import goparser
import goprinter
import testing

function main() {
    let src = "package demo\n\nimport (\n\t\"fmt\"\n\talias \"strings\"\n)\n\n// F adds.\nfunc F(a int, b string) int {{\n\tx := a + 1\n\tfmt.Println(b, x)\n\treturn x\n}}\n\ntype T struct {{\n\tName string\n}}\n\nvar Count = 1\n"
    let res = goparser.parse_file(0, "demo.go", src, goparser.PARSECOMMENTS)
    when res is {
        Result.ok(value: file) => {
            testing.equal(file.Name.Name, "demo")
            testing.equal(file.Imports.length(), 2)
            testing.equal(file.Comments.length(), 1)
            let printed = goprinter.print(GoAstNode.node_file(value: file))
            testing.is_true(printed.length() > 0)
            testing.equal(file.Decls.length(), 4)
            print("parse_file ok")
        }
        Result.error(problem: e) => { print("ERR " + e.message); testing.is_true(false) }
    }
    let e = goparser.parse_expr("a + b*2 - f(1, x.y)")
    when e is {
        Result.ok(value: node) => {
            let text = goast.stringify(node)
            testing.equal(text, "a + b * 2 - f(1, x.y)")
        }
        Result.error(problem: err) => { print("EERR " + err.message); testing.is_true(false) }
    }
    let e2 = goparser.parse_expr("xs[1:3]")
    when e2 is {
        Result.ok(value: node2) => {
            let text2 = goast.stringify(node2)
            testing.is_true(text2.length() > 0)
        }
        Result.error(problem: err) => { testing.is_true(false) }
    }
    let only = goparser.parse_file(0, "x.go", "package x\nimport \"fmt\"\n", goparser.PACKAGECLAUSEONLY)
    when only is {
        Result.ok(value: f2) => { testing.equal(f2.Decls.length(), 0) }
        Result.error(problem: err) => { testing.is_true(false) }
    }
    let bad = goparser.parse_expr("1 +")
    when bad is {
        Result.ok(value: n) => { testing.is_true(false) }
        Result.error(problem: err) => { testing.is_true(err.message.length() > 0) }
    }
    print("goparser ok")
}
