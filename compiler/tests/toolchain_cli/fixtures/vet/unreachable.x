function main() {
    loop {
        break
        print("after break")
    }
    try {
        throw "boom"
        print("after throw")
    } catch {
        print("caught")
    }
    loop {
        continue
        print("after continue")
    }
}
