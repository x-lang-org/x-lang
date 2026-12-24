import regsyntax
import rsyn
import testing

function main() {
    let parsed = rsyn.parse("(ab|c)+d?")
    let mutable ast = RegSyntaxRegexp(op: 0, flags: 0, sub: [], rune: [], min: 0, max: 0, cap: 0, name: "")
    when parsed is {
        Result.ok(value: node) => { ast = node }
        Result.error(problem: e) => { testing.fail("parse failed") }
    }
    testing.equal(ast.op, REGSYNTAX_OP_CONCAT)
    testing.equal(regsyntax.regexp_max_cap(ast), 1)
    testing.equal(regsyntax.regexp_cap_names(ast).length(), 2)
    when rsyn.compile(ast) is {
        Result.ok(value: prog) => {
            testing.is_true(prog.inst.length() > 4)
            testing.is_true(prog.start >= 0 and prog.start < prog.inst.length())
            let cond = rsyn.prog_start_cond(prog)
            testing.equal(cond, 0)
            let (prefix_text, prefix_complete) = rsyn.prog_prefix(prog)
            testing.equal(prefix_text, "")
            let text = rsyn.prog_string(prog)
            testing.is_true(text.length() > 0)
            let inst_text = rsyn.inst_string(prog.inst[prog.start])
            testing.is_true(inst_text.length() > 0)
        }
        Result.error(problem: e) => { testing.fail("compile failed") }
    }
    when rsyn.parse("^abc") is {
        Result.ok(value: anchored) => {
            testing.equal(anchored.op, REGSYNTAX_OP_CONCAT)
            when rsyn.compile(anchored) is {
                Result.ok(value: p2) => {
                    testing.is_true((rsyn.prog_start_cond(p2) & REGSYNTAX_EMPTY_BEGIN_TEXT) != 0)
                    let (pref2_text, pref2_complete) = rsyn.prog_prefix(p2)
                    testing.equal(pref2_text, "")
                    testing.is_false(pref2_complete)
                }
                Result.error(problem: e) => { testing.fail("compile anchored failed") }
            }
        }
        Result.error(problem: e) => { testing.fail("parse anchored failed") }
    }
    when rsyn.parse("abc") is {
        Result.ok(value: plain) => {
            when rsyn.compile(plain) is {
                Result.ok(value: p3) => {
                    let (pref3_text, pref3_complete) = rsyn.prog_prefix(p3)
                    testing.equal(pref3_text, "abc")
                    testing.is_true(pref3_complete)
                }
                Result.error(problem: e) => { testing.fail("compile plain failed") }
            }
        }
        Result.error(problem: e) => { testing.fail("parse plain failed") }
    }
    when rsyn.parse("(") is {
        Result.ok(value: _) => { testing.fail("expected parse error") }
        Result.error(problem: err) => {
            testing.equal(err.code, REGSYNTAX_ERR_MISSING_PAREN)
        }
    }
    // regression: quote_runes renders non-printable runes with hex, not decimal
    testing.equal(rsyn.quote_runes([233]), "\"\\u{{e9}}\"")
    testing.equal(rsyn.quote_runes([127]), "\"\\u{{7f}}\"")
    testing.equal(rsyn.quote_runes([11]), "\"\\u{{b}}\"")
    print("rsyn ok")
}
