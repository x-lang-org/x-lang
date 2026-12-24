function main() {
    let receiver = Channel<receive: integer>()
    receiver.send(1)
}
