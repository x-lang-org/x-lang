function main() {
    let sender = Channel<send: integer>()
    let value = sender.receive()
    print(value)
}
