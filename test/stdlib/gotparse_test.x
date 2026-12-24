import gotmpl
import gotparse
import testing
function main() {
    let res = gotmpl.parse("Hello {{{{if .X}}}}yes{{{{else}}}}no{{{{end}}}} {{{{.A.B}}}}")
    when res is {
        Result.ok(value: t) => {
            let nodes = t.tree.root.list
            testing.equal(nodes.length(), 4)
            testing.equal(gotparse.node_type_of(nodes[0]), gotparse.NODETEXT)
            testing.equal(gotparse.node_type_of(nodes[1]), gotparse.NODEIF)
            testing.equal(gotparse.branch_node_type(nodes[1]), gotparse.NODEIF)
            testing.equal(nodes[1].else_list.length(), 1)
            let field = gotmpl.new_identifier("printf")
            testing.equal(gotparse.identifier_ident(field), "printf")
            testing.equal(gotparse.node_type_of(field), gotparse.NODEIDENTIFIER)
            let f2 = gotparse.identifier_set_pos(field, 42)
            testing.equal(f2.pos, 42)
            let chain = TemplateNode(kind: gotparse.NODECHAIN, text: "", line: 0, pos: 0, pipeline: ".A.B", list: [], else_list: [], name: "")
            let fields = gotparse.chain_field(chain)
            testing.equal(fields.length(), 2)
            testing.equal(fields[0], "A")
            let chain2 = gotparse.chain_add(chain, "C")
            testing.equal(gotparse.chain_field(chain2).length(), 3)
            let num = TemplateNode(kind: gotparse.NODENUMBER, text: "0x10", line: 0, pos: 0, pipeline: "", list: [], else_list: [], name: "")
            testing.is_true(gotparse.number_is_int(num))
            testing.is_true(gotparse.number_is_uint(num))
            testing.equal(gotparse.number_int64(num), 16)
            testing.is_true(gotparse.number_is_float(num))
            let flt = TemplateNode(kind: gotparse.NODENUMBER, text: "3.5", line: 0, pos: 0, pipeline: "", list: [], else_list: [], name: "")
            testing.equal(gotparse.number_float64(flt), 3.5)
            let cplx = TemplateNode(kind: gotparse.NODENUMBER, text: "1+2i", line: 0, pos: 0, pipeline: "", list: [], else_list: [], name: "")
            testing.is_true(gotparse.number_is_complex(cplx))
            let c = gotparse.number_complex128(cplx)
            testing.equal(c.real_part, 1.0)
            testing.equal(c.imag_part, 2.0)
            let pipe = TemplateNode(kind: gotparse.NODEPIPE, text: "", line: 0, pos: 0, pipeline: "$x := .Name | printf", list: [], else_list: [], name: "")
            let decl = gotparse.pipe_decl(pipe)
            testing.equal(decl.length(), 1)
            testing.equal(decl[0], "$x")
            testing.is_false(gotparse.pipe_is_assign(pipe))
            let cmds = gotparse.pipe_cmds(pipe)
            testing.equal(cmds.length(), 2)
            testing.equal(cmds[1], "printf")
            let bool_node = TemplateNode(kind: gotparse.NODEBOOL, text: "", line: 0, pos: 0, pipeline: "true", list: [], else_list: [], name: "")
            testing.is_true(gotparse.bool_node_true(bool_node))
            let vnode = TemplateNode(kind: gotparse.NODEVARIABLE, text: "", line: 0, pos: 0, pipeline: "$x.Field", list: [], else_list: [], name: "")
            let vident = gotparse.variable_ident(vnode)
            testing.equal(vident.length(), 2)
            testing.equal(vident[0], "$x")
            testing.equal(gotparse.pos_position(7), 7)
            testing.equal(gotparse.node_type_type(12), 12)
            print("gotparse ok")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}
