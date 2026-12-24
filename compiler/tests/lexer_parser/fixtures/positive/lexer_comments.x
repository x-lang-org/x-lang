// line comment with Unicode 中文
function main() {
    /* block comment
       spanning lines, with // inside and "quotes" */
    let a = 1 /* inline comment */ + 2
    let text = "not // a comment /* still string */"
    print(a) // trailing comment
    print(text)
    print("interpolated={ /* comment */ 1 + 2 }")
}
// end of file comment
