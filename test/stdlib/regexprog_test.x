import regsyntax
import regexprog
import strings
import testing

function main() {
    let parsed = regexprog.parse("abc", regsyntax.FLAG_PERL)
    when parsed is {
        Result.ok(value: re) => {
            testing.equal(regsyntax.regexp_string(re), "abc")
            let compiled = regexprog.compile(re)
            when compiled is {
                Result.ok(value: prog) => {
                    let (prefix, complete) = regexprog.prefix(prog)
                    testing.equal(prefix, "abc")
                    testing.is_true(complete)
                    testing.is_true(regexprog.prog_string(prog).length() > 0)
                }
                Result.error(problem: e) => { testing.is_true(false) }
            }
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let anchored = regexprog.parse("^ab", regsyntax.FLAG_PERL)
    when anchored is {
        Result.ok(value: re) => {
            let compiled = regexprog.compile(re)
            when compiled is {
                Result.ok(value: prog) => {
                    testing.equal(regexprog.start_cond(prog), regsyntax.EMPTY_BEGIN_TEXT)
                    let (prefix, complete) = regexprog.prefix(prog)
                    testing.equal(prefix, "")
                    testing.is_false(complete)
                }
                Result.error(problem: e) => { testing.is_true(false) }
            }
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let capre = regexprog.parse("a(b|c)+d", regsyntax.FLAG_PERL)
    when capre is {
        Result.ok(value: re) => {
            let compiled = regexprog.compile(re)
            when compiled is {
                Result.ok(value: prog) => {
                    let text = regexprog.prog_string(prog)
                    testing.is_true(strings.contains(text, "cap 2"))
                    testing.is_true(strings.contains(text, "match"))
                    let inst_text = regexprog.inst_string(prog.insts[1])
                    testing.is_true(strings.starts_with(inst_text, "rune1 \"a\""))
                }
                Result.error(problem: e) => { testing.is_true(false) }
            }
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let bad = regexprog.parse("a(b", regsyntax.FLAG_PERL)
    when bad is {
        Result.ok(value: _) => { testing.is_true(false) }
        Result.error(problem: e) => {
            testing.is_true(strings.contains(regsyntax.error_string(e), "missing closing )"))
        }
    }
    let lit = regexprog.parse("a.b", regsyntax.FLAG_LITERAL)
    when lit is {
        Result.ok(value: re) => {
            testing.equal(re.op, regsyntax.OP_LITERAL)
            testing.equal(re.rune.length(), 3)
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    // regression: quote_runes emits two lowercase hex digits after \x
    testing.equal(regexprog.quote_runes([0]), "\"\\x00\"")
    testing.equal(regexprog.quote_runes([11]), "\"\\x0b\"")
    testing.equal(regexprog.quote_runes([31]), "\"\\x1f\"")
    print("regexprog ok")
}
