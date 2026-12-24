import errors
import goimporter
import gotoken
import gotypes
import strings
import testing

function lookup(path: string) -> Result<string, Error> {
    if path == "foo" then {
        return Result.ok(value: "package foo\nfunc Add(a int) int {{ return a }}\ntype T struct {{ X int }}\nvar V = 1\nconst C = 2\n")
    }
    if path == "bar" then {
        return Result.ok(value: "package bar\ntype (\n A int\n B string\n)\nvar (\n X = 1\n Y = 2\n)\nconst (\n C = 1\n D = 2\n)\nvar Z = 3\n")
    }
    return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "missing " + path))
}

function main() {
    testing.equal(goimporter.compiler_string(goimporter.default()), "gc")
    let imp = goimporter.for("gc", function(p: string) -> Result<string, Error> { return lookup(p) })
    let r = goimporter.import(imp, "foo")
    when r is {
        Result.ok(value: pkg) => {
            testing.equal(gotypes.package_name(pkg), "foo")
            let names = gotypes.scope_names(gotypes.package_scope(pkg))
            testing.equal(names.length(), 4)
            let mutable has_add = false
            let mutable has_c = false
            let mutable i = 0
            while i < names.length() {
                if names[i] == "Add" then { has_add = true }
                if names[i] == "C" then { has_c = true }
                i += 1
            }
            testing.is_true(has_add)
            testing.is_true(has_c)
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let rg = goimporter.import(imp, "bar")
    when rg is {
        Result.ok(value: pkg) => {
            let names = gotypes.scope_names(gotypes.package_scope(pkg))
            testing.equal(names.length(), 7)
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let bad = goimporter.import(imp, "nope")
    when bad is {
        Result.ok(value: _) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.is_true(strings.contains(e.message, "missing nope")) }
    }
    let fset = gotoken.new_file_set()
    let imp2 = goimporter.for_compiler(fset, "gc", function(p: string) -> Result<string, Error> { return lookup(p) })
    testing.equal(goimporter.compiler_string(imp2), "gc")
    let r2 = goimporter.import(imp2, "foo")
    when r2 is {
        Result.ok(value: pkg) => { testing.equal(gotypes.package_name(pkg), "foo") }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    print("goimporter ok")
}
