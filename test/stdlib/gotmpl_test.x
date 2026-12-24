import gotmpl
import testing
function main() {
    let data = gotmpl.fields([TemplateField(key: "Name", value: gotmpl.string("World")), TemplateField(key: "Items", value: gotmpl.list([gotmpl.int(1), gotmpl.int(2)]))])
    let r = gotmpl.execute_string("Hello {{{{.Name}}}}!", data, [])
    when r is {
        Result.ok(value: s) => { testing.equal(s, "Hello World!") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let r2 = gotmpl.execute_string("{{{{if .Name}}}}yes{{{{else}}}}no{{{{end}}}}", data, [])
    when r2 is {
        Result.ok(value: s) => { testing.equal(s, "yes") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let r3 = gotmpl.execute_string("{{{{range .Items}}}}[{{{{.}}}}]{{{{else}}}}empty{{{{end}}}}", data, [])
    when r3 is {
        Result.ok(value: s) => { testing.equal(s, "[1][2]") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let r4 = gotmpl.execute_string("{{{{len .Name}}}} {{{{printf \"%s!\" .Name}}}}", data, [])
    when r4 is {
        Result.ok(value: s) => { testing.equal(s, "5 World!") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(gotmpl.escape_html("<a>&"), "&lt;a&gt;&amp;")
    testing.equal(gotmpl.escape_url_query("a b"), "a+b")
    print("gotmpl ok")
}
