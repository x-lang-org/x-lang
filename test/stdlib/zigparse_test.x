import testing
import zigparse

function main() {
    let m = zigparse.parseAdditionExpr("1 + 2")
    testing.is_true(m.matched)
    let n = zigparse.parseIfExpr("if (x) 1 else 2")
    testing.is_true(n.matched)
    let bad = zigparse.parseIfExpr("while (x) 1")
    testing.is_false(bad.matched)
    let root = zigparse.parseRoot("const x = 1;")
    testing.is_true(root.matched)
    print("zigparse ok")
}
