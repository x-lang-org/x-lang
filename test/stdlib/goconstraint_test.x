import goconstraint
import errors
import testing
function main() {
    testing.is_true(goconstraint.is_go_build("//go:build linux && amd64"))
    testing.is_false(goconstraint.is_go_build("//go:buildlinux"))
    testing.is_false(goconstraint.is_go_build("// +build linux"))
    testing.is_true(goconstraint.is_plus_build("// +build linux,amd64"))
    testing.is_true(goconstraint.is_plus_build("//+build linux"))
    testing.is_false(goconstraint.is_plus_build("// +buildx"))
    let r1 = goconstraint.parse("//go:build linux && amd64")
    when r1 is {
        Result.ok(value: e) => { testing.equal(goconstraint.expr_string(e), "linux && amd64") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let r2 = goconstraint.parse("//go:build !(linux || windows) && amd64")
    when r2 is {
        Result.ok(value: e) => { testing.equal(goconstraint.expr_string(e), "!(linux || windows) && amd64") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let r3 = goconstraint.parse("// +build linux,amd64 darwin")
    when r3 is {
        Result.ok(value: e) => {
            let s = goconstraint.expr_string(e)
            testing.is_true(s.length() > 0)
            let ok = function (tag: string) -> boolean { return tag == "linux" or tag == "amd64" }
            testing.is_true(goconstraint.eval(e, ok))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(goconstraint.parse("package main"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(goconstraint.parse("//go:build a &&"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(goconstraint.parse("//go:build !!a"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(goconstraint.parse("//go:build (a"), ErrorKind.invalid_input))
    let r4 = goconstraint.parse("//go:build linux && go1.22")
    when r4 is {
        Result.ok(value: e) => { testing.equal(goconstraint.go_version(e), "go1.22") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let r5 = goconstraint.parse("//go:build (linux && go1.22) || (windows && go1.20)")
    when r5 is {
        Result.ok(value: e) => { testing.equal(goconstraint.go_version(e), "go1.20") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let r6 = goconstraint.parse("//go:build !go1.22")
    when r6 is {
        Result.ok(value: e) => { testing.equal(goconstraint.go_version(e), "") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let r7 = goconstraint.parse("//go:build linux && amd64")
    when r7 is {
        Result.ok(value: e) => {
            when goconstraint.plus_build_lines(e) is {
                Result.ok(value: lines) => {
                    testing.equal(lines.length(), 1)
                    testing.equal(lines[0], "// +build linux,amd64")
                }
                Result.error(problem: e2) => { testing.fail(e2.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let r8 = goconstraint.parse("//go:build (linux && amd64) || darwin")
    when r8 is {
        Result.ok(value: e) => {
            when goconstraint.plus_build_lines(e) is {
                Result.ok(value: lines) => {
                    testing.equal(lines.length(), 1)
                    testing.equal(lines[0], "// +build linux,amd64 darwin")
                }
                Result.error(problem: e2) => { testing.fail(e2.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("goconstraint ok")
}
