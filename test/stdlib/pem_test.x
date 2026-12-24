import bytes
import pem
import testing
function main() {
    let data = bytes.from_string("hello pem")
    let block = PemBlock(block_type: "TEST DATA", headers: [], data: data)
    let encoded = pem.encode_to_memory(block)
    testing.is_true(encoded.length() > 0)
    let mut = pem.encode(block)
    testing.equal(mut, encoded)
    when pem.decode(encoded) is {
        Option.some(value: decoded) => {
            testing.equal(decoded.block_type, "TEST DATA")
            testing.equal(decoded.headers.length(), 0)
            testing.equal(bytes.length(decoded.data), 9)
            testing.equal(_runtime_bytes_get(decoded.data, 0), 104)
            let reencoded = pem.encode_to_memory(decoded)
            testing.equal(reencoded, encoded)
        }
        Option.none => { testing.fail("decode failed") }
    }
    let with_headers = PemBlock(block_type: "CERT", headers: [["Proc-Type", "4,ENCRYPTED"], ["DEK-Info", "DES-EDE3-CBC,1234"]], data: data)
    let enc2 = pem.encode_to_memory(with_headers)
    when pem.decode(enc2) is {
        Option.some(value: decoded) => {
            testing.equal(decoded.headers.length(), 2)
            testing.equal(decoded.headers[0][0], "Proc-Type")
            testing.equal(decoded.headers[1][1], "DES-EDE3-CBC,1234")
        }
        Option.none => { testing.fail("decode headers failed") }
    }
    testing.is_none(pem.decode("no pem here"))
    testing.is_none(pem.decode("-----BEGIN X-----\nAAAA"))
    print("pem ok")
}
