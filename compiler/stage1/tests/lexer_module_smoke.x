// X stage1 self-hosting compiler: lexer module-mode smoke test
//
// Run from the repository root (module layout via X_STDLIB):
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/lexer_module_smoke.x
//
// This test exercises the modular stage1 sources (src/stage1_token.x,
// src/stage1_lexer.x) through the compiler's import loader, complementing the
// self-contained bundle tests/lexer_selftest.x.

module lexer_module_smoke

import errors
import filesystem
import stage1_lexer
import stage1_token
import strings
import testing

function smoke_tokenize(source: string) {
    when stage1_lexer.tokenize(source) is {
        Result.ok(value: tokens) => {
            testing.is_true(tokens.length() > 0, "tokens must not be empty")
        }
        Result.error(problem: e) => {
            testing.fail("tokenize failed: " + e.message)
        }
    }
}

function smoke_file(path: string) -> integer {
    when filesystem.read_text(path) is {
        Result.ok(value: text) => {
            when stage1_lexer.tokenize(text) is {
                Result.ok(value: tokens) => {
                    testing.is_true(tokens.length() > 0, path + ": token count must be positive")
                    testing.equal(stage1_token.kind_tag(tokens[tokens.length() - 1].kind), "eof",
                        path + ": last token must be EOF")
                    return tokens.length()
                }
                Result.error(problem: e) => {
                    testing.fail(path + ": tokenize failed at " + string(e.line) + ":" + string(e.column) + ": " + e.message)
                    return 0
                }
            }
        }
        Result.error(problem: e) => {
            testing.fail(path + ": read failed: " + e.message)
            return 0
        }
    }
    return 0
}

function main() {
    smoke_tokenize("module m\nfunction f(x: integer) -> integer {{ return x + 1 }}\n")
    // Qualified API checks through the module import.
    let tokens = stage1_lexer.tokenize("export record Point {{ x: integer, y: integer }}")
    when tokens is {
        Result.ok(value: toks) => {
            testing.equal(toks[0].line, 1)
            testing.equal(stage1_token.kind_tag(toks[0].kind), "keyword")
            testing.equal(stage1_token.describe_kind(toks[0].kind), "keyword `export`")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let c1 = smoke_file("compiler/stage1/src/stage1_lexer.x")
    let c2 = smoke_file("compiler/stage1/src/stage1_token.x")
    let c3 = smoke_file("compiler/stage1/tests/lexer_selftest.x")
    testing.is_true(c1 > 0 and c2 > 0 and c3 > 0, "stage1 source files tokenized")
    print("stage1 lexer module smoke: all checks passed")
}
