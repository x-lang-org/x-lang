import testing
import zigprocessapi
function main() {
    let empty = zigprocessapi.args()
    let got = zigprocessapi.args_at(empty, 0)
    testing.is_none(got)
    let sample = ["prog", "a", "b"]
    let second = zigprocessapi.args_at(sample, 1)
    when second is {
        Option.some(value: s) => { testing.equal(s, "a") }
        Option.none => { testing.is_true(false) }
    }
    testing.equal(zigprocessapi.args_skip(sample, 0, 2), 2)
    testing.equal(zigprocessapi.args_skip(sample, 2, 5), 3)
    let mutable env: {string: string} = {}
    let added = zigprocessapi.environ_put_all(env, ["A=1", "B=two=2"])
    when added is {
        Result.ok(value: u) => {
            let found = zigprocessapi.environ_get(env, "A")
            when found is {
                Option.some(value: v) => { testing.equal(v, "1") }
                Option.none => { testing.is_true(false) }
            }
            testing.is_none(zigprocessapi.environ_get(env, "C"))
            testing.equal(zigprocessapi.environ_format(env).length(), 2)
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    print("zigprocessapi probe ok")
}
