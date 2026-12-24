function main() {
    let text = "line\n\ttab\x41\u03B1\U0001F600\"\\"
    print(text)
    let 数量 = 3
    let interpolated = "count={数量 + 1} and {{literal}}"
    print(interpolated)
    print("nested={"inner {数量}"}")
    print("\r".length() + "\0".length() + "\a\b\f\v".length())
}
