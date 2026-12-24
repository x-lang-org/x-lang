function handle(message: string) {
    print(message)
}
function classify(kind: integer) -> string {
    try {
        if kind == 0 then {
            throw "zero"
        }
        if kind == 1 then {
            throw 1
        }
        return "ok"
    } catch problem: string {
        return "string:" + problem
    } catch value: integer {
        return "int:" + string(value)
    } catch {
        return "unknown"
    } finally {
        print("done")
    }
}
function channels() {
    let inbox = Channel<string>()
    let outbox = Channel<send: string>()
    concurrently {
        let msg = inbox.receive()
        print(msg)
    }
    outbox.send("hello")
    wait for any {
        let message = inbox.receive() => {
            handle(message)
        }
        outbox.send("note") => {
            print("sent")
        }
    }
}
function main() {
    print(classify(0))
    print(classify(1))
    print(classify(2))
}
