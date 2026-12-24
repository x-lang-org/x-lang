function double_worker(input: Channel<integer>, output: Channel<integer>) {
    let value = input.receive()
    output.send(value * 2)
}

function shared_counter() -> integer {
    let mutable total = 0
    let inner = Channel<integer>()
    let done = Channel<integer>()
    concurrently {
        concurrently {
            total = total + 1
            total = total + 2
            inner.send(0)
        }
        inner.receive()
        done.send(total)
    }
    let result = done.receive()
    return result
}

function task_error() -> string {
    try {
        task_failure()
    } catch problem: string {
        return "caught " + problem
    }
    return "unreachable"
}

function task_failure() -> integer {
    concurrently {
        throw "task failed"
    }
    return 1
}

function main() {
    let input = Channel<integer>()
    let output = Channel<integer>()
    concurrently {
        double_worker(input, output)
    }
    input.send(21)
    print(output.receive())

    let text_channel = Channel<string>()
    concurrently {
        text_channel.send("hello")
    }
    wait for any {
        let text = text_channel.receive() => { print(text) }
    }

    let handshake = Channel<integer>()
    concurrently {
        let value = handshake.receive()
        print(value + 1)
    }
    wait for any {
        handshake.send(41) => { print("sent") }
    }

    let left = Channel<integer>()
    let right = Channel<integer>()
    concurrently { left.send(3) }
    concurrently { right.send(4) }
    let mutable sum = 0
    let mutable picks = 0
    while picks < 2 {
        wait for any {
            let x = left.receive() => { sum += x; picks += 1 }
            let y = right.receive() => { sum += y; picks += 1 }
        }
    }
    print(sum)

    print(shared_counter())
    print(task_error())
}
