import bytes
import ed25519
import testing

function main() {
    when ed25519.generate_key() is {
        Result.ok(value: pair) => {
            let (public_key, private_key) = pair
            testing.equal(bytes.length(public_key), 32, "ed25519 generated public length")
            testing.equal(bytes.length(private_key), 32, "ed25519 generated seed length")
            when ed25519.private_key_public(private_key) is {
                Result.ok(value: derived) => {
                    testing.is_true(ed25519.public_key_equal(derived, public_key), "ed25519 private public matches")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when ed25519.private_key_sign(private_key, bytes.from_string("message")) is {
                Result.ok(value: signature) => {
                    testing.is_true(ed25519.verify(public_key, bytes.from_string("message"), signature), "ed25519 private sign verify")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.is_true(ed25519.private_key_equal(private_key, ed25519.private_key_seed(private_key)), "ed25519 private equal")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("ed25519 extras ok")
}
