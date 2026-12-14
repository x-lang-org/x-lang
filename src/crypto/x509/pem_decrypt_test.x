// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/pem_decrypt_test.go
module x509

import bytes
import crypto.rand
import encoding.base64
import encoding.pem
import strings
import testing

export function test_decrypt(mutable t: &testing::T) {
    for (i, data) in test_data {
        t.common.logf("test %v. %v", i, data.kind)
        let (block, rest) = pem::decode(data.pem_data)
        if rest.length() > 0 {
            t.common.error("extra data")
        }
        let (der, mutable err) = decrypt_pem_block(block, data.password)
        if err != nil {
            t.common.error("decrypt failed: ", err)
            continue
        }
        {
            let (_, err) = parse_pkcs1_private_key(der)
            if err != nil {
                t.common.error("invalid private key: ", err)
            }
        }
        let mutable plain_der: [byte] = nil
        (plain_der, err) = base64::std_encoding.decode_string(data.plain_der)
        if err != nil {
            t.common.fatal("cannot decode test DER data: ", err)
        }
        if not bytes::equal(der, plain_der) {
            t.common.error("data mismatch")
        }
    }
}

export function test_encrypt(mutable t: &testing::T) {
    for (i, data) in test_data {
        t.common.logf("test %v. %v", i, data.kind)
        let (plain_der, mutable err) = base64::std_encoding.decode_string(data.plain_der)
        if err != nil {
            t.common.fatal("cannot decode test DER data: ", err)
        }
        let password = "kremvax1" as [byte]
        let mutable block: &pem::Block = nil
        (block, err) = encrypt_pem_block(rand::reader, "RSA PRIVATE KEY", plain_der, password, data.kind)
        if err != nil {
            t.common.error("encrypt: ", err)
            continue
        }
        if not is_encrypted_pem_block(block) {
            t.common.error("PEM block does not appear to be encrypted")
        }
        if block.type != "RSA PRIVATE KEY" {
            t.common.errorf("unexpected block type; got %q want %q", block.type, "RSA PRIVATE KEY")
        }
        if block.headers["Proc-Type"] != "4,ENCRYPTED" {
            t.common.errorf("block does not have correct Proc-Type header")
        }
        let mutable der: [byte] = nil
        (der, err) = decrypt_pem_block(block, password)
        if err != nil {
            t.common.error("decrypt: ", err)
            continue
        }
        if not bytes::equal(der, plain_der) {
            t.common.errorf("data mismatch")
        }
    }
}

let test_data: [struct { kind: PEMCipher, password: [byte], pem_data: [byte], plain_der: string }] = [struct { kind: PEMCipher, password: [byte], pem_data: [byte], plain_der: string } {
    kind: PEM_CIPHER_DES,
    password: "asdf" as [byte],
    pem_data: testing_key("\n-----BEGIN RSA TESTING KEY-----\nProc-Type: 4,ENCRYPTED\nDEK-Info: DES-CBC,34F09A4FC8DE22B5\n\nWXxy8kbZdiZvANtKvhmPBLV7eVFj2A5z6oAxvI9KGyhG0ZK0skfnt00C24vfU7m5\nICXeoqP67lzJ18xCzQfHjDaBNs53DSDT+Iz4e8QUep1xQ30+8QKX2NA2coee3nwc\n6oM1cuvhNUDemBH2i3dKgMVkfaga0zQiiOq6HJyGSncCMSruQ7F9iWEfRbFcxFCx\nqtHb1kirfGKEtgWTF+ynyco6+2gMXNu70L7nJcnxnV/RLFkHt7AUU1yrclxz7eZz\nXOH9VfTjb52q/I8Suozq9coVQwg4tXfIoYUdT//O+mB7zJb9HI9Ps77b9TxDE6Gm\n4C9brwZ3zg2vqXcwwV6QRZMtyll9rOpxkbw6NPlpfBqkc3xS51bbxivbO/Nve4KD\nr12ymjFNF4stXCfJnNqKoZ50BHmEEUDu5Wb0fpVn82XrGw7CYc4iug==\n-----END RSA TESTING KEY-----") as [byte],
    plain_der: "\nMIIBPAIBAAJBAPASZe+tCPU6p80AjHhDkVsLYa51D35e/YGa8QcZyooeZM8EHozo\nKD0fNiKI+53bHdy07N+81VQ8/ejPcRoXPlsCAwEAAQJBAMTxIuSq27VpR+zZ7WJf\nc6fvv1OBvpMZ0/d1pxL/KnOAgq2rD5hDtk9b0LGhTPgQAmrrMTKuSeGoIuYE+gKQ\nQvkCIQD+GC1m+/do+QRurr0uo46Kx1LzLeSCrjBk34wiOp2+dwIhAPHfTLRXS2fv\n7rljm0bYa4+eDZpz+E8RcXEgzhhvcQQ9AiAI5eHZJGOyml3MXnQjiPi55WcDOw0w\nglcRgT6QCEtz2wIhANSyqaFtosIkHKqrDUGfz/bb5tqMYTAnBruVPaf/WEOBAiEA\n9xORWeRG1tRpso4+dYy4KdDkuLPIO01KY6neYGm3BCM=",
}, struct { kind: PEMCipher, password: [byte], pem_data: [byte], plain_der: string } {
    kind: PEM_CIPHER3_DES,
    password: "asdf" as [byte],
    pem_data: testing_key("\n-----BEGIN RSA TESTING KEY-----\nProc-Type: 4,ENCRYPTED\nDEK-Info: DES-EDE3-CBC,C1F4A6A03682C2C7\n\n0JqVdBEH6iqM7drTkj+e2W/bE3LqakaiWhb9WUVonFkhyu8ca/QzebY3b5gCvAZQ\nYwBvDcT/GHospKqPx+cxDHJNsUASDZws6bz8ZXWJGwZGExKzr0+Qx5fgXn44Ms3x\n8g1ENFuTXtxo+KoNK0zuAMAqp66Llcds3Fjl4XR18QaD0CrVNAfOdgATWZm5GJxk\nFgx5f84nT+/ovvreG+xeOzWgvtKo0UUZVrhGOgfKLpa57adumcJ6SkUuBtEFpZFB\nldw5w7WC7d13x2LsRkwo8ZrDKgIV+Y9GNvhuCCkTzNP0V3gNeJpd201HZHR+9n3w\n3z0VjR/MGqsfcy1ziEWMNOO53At3zlG6zP05aHMnMcZoVXadEK6L1gz++inSSDCq\ngI0UJP4e3JVB7AkgYymYAwiYALAkoEIuanxoc50njJk=\n-----END RSA TESTING KEY-----") as [byte],
    plain_der: "\nMIIBOwIBAAJBANOCXKdoNS/iP/MAbl9cf1/SF3P+Ns7ZeNL27CfmDh0O6Zduaax5\nNBiumd2PmjkaCu7lQ5JOibHfWn+xJsc3kw0CAwEAAQJANX/W8d1Q/sCqzkuAn4xl\nB5a7qfJWaLHndu1QRLNTRJPn0Ee7OKJ4H0QKOhQM6vpjRrz+P2u9thn6wUxoPsef\nQQIhAP/jCkfejFcy4v15beqKzwz08/tslVjF+Yq41eJGejmxAiEA05pMoqfkyjcx\nfyvGhpoOyoCp71vSGUfR2I9CR65oKh0CIC1Msjs66LlfJtQctRq6bCEtFCxEcsP+\neEjYo/Sk6WphAiEAxpgWPMJeU/shFT28gS+tmhjPZLpEoT1qkVlC14u0b3ECIQDX\ntZZZxCtPAm7shftEib0VU77Lk8MsXJcx2C4voRsjEw==",
}, struct { kind: PEMCipher, password: [byte], pem_data: [byte], plain_der: string } {
    kind: PEM_CIPHER_AES128,
    password: "asdf" as [byte],
    pem_data: testing_key("\n-----BEGIN RSA TESTING KEY-----\nProc-Type: 4,ENCRYPTED\nDEK-Info: AES-128-CBC,D4492E793FC835CC038A728ED174F78A\n\nEyfQSzXSjv6BaNH+NHdXRlkHdimpF9izWlugVJAPApgXrq5YldPe2aGIOFXyJ+QE\nZIG20DYqaPzJRjTEbPNZ6Es0S2JJ5yCpKxwJuDkgJZKtF39Q2i36JeGbSZQIuWJE\nGZbBpf1jDH/pr0iGonuAdl2PCCZUiy+8eLsD2tyviHUkFLOB+ykYoJ5t8ngZ/B6D\n33U43LLb7+9zD4y3Q9OVHqBFGyHcxCY9+9Qh4ZnFp7DTf6RY5TNEvE3s4g6aDpBs\n3NbvRVvYTgs8K9EPk4K+5R+P2kD8J8KvEIGxVa1vz8QoCJ/jr7Ka2rvNgPCex5/E\n080LzLHPCrXKdlr/f50yhNWq08ZxMWQFkui+FDHPDUaEELKAXV8/5PDxw80Rtybo\nAVYoCVIbZXZCuCO81op8UcOgEpTtyU5Lgh3Mw5scQL0=\n-----END RSA TESTING KEY-----") as [byte],
    plain_der: "\nMIIBOgIBAAJBAMBlj5FxYtqbcy8wY89d/S7n0+r5MzD9F63BA/Lpl78vQKtdJ5dT\ncDGh/rBt1ufRrNp0WihcmZi7Mpl/3jHjiWECAwEAAQJABNOHYnKhtDIqFYj1OAJ3\nk3GlU0OlERmIOoeY/cL2V4lgwllPBEs7r134AY4wMmZSBUj8UR/O4SNO668ElKPE\ncQIhAOuqY7/115x5KCdGDMWi+jNaMxIvI4ETGwV40ykGzqlzAiEA0P9oEC3m9tHB\nkbpjSTxaNkrXxDgdEOZz8X0uOUUwHNsCIAwzcSCiGLyYJTULUmP1ESERfW1mlV78\nXzzESaJpIM/zAiBQkSTcl9VhcJreQqvjn5BnPZLP4ZHS4gPwJAGdsj5J4QIhAOVR\nB3WlRNTXR2WsJ5JdByezg9xzdXzULqmga0OE339a",
}, struct { kind: PEMCipher, password: [byte], pem_data: [byte], plain_der: string } {
    kind: PEM_CIPHER_AES192,
    password: "asdf" as [byte],
    pem_data: testing_key("\n-----BEGIN RSA TESTING KEY-----\nProc-Type: 4,ENCRYPTED\nDEK-Info: AES-192-CBC,E2C9FB02BCA23ADE1829F8D8BC5F5369\n\ncqVslvHqDDM6qwU6YjezCRifXmKsrgEev7ng6Qs7UmDJOpHDgJQZI9fwMFUhIyn5\nFbCu1SHkLMW52Ld3CuEqMnzWMlhPrW8tFvUOrMWPYSisv7nNq88HobZEJcUNL2MM\nY15XmHW6IJwPqhKyLHpWXyOCVEh4ODND2nV15PCoi18oTa475baxSk7+1qH7GuIs\nRb7tshNTMqHbCpyo9Rn3UxeFIf9efdl8YLiMoIqc7J8E5e9VlbeQSdLMQOgDAQJG\nReUtTw8exmKsY4gsSjhkg5uiw7/ZB1Ihto0qnfQJgjGc680qGkT1d6JfvOfeYAk6\nxn5RqS/h8rYAYm64KnepfC9vIujo4NqpaREDmaLdX5MJPQ+SlytITQvgUsUq3q/t\nSs85xjQEZH3hzwjQqdJvmA4hYP6SUjxYpBM+02xZ1Xw=\n-----END RSA TESTING KEY-----") as [byte],
    plain_der: "\nMIIBOwIBAAJBAMGcRrZiNNmtF20zyS6MQ7pdGx17aFDl+lTl+qnLuJRUCMUG05xs\nOmxmL/O1Qlf+bnqR8Bgg65SfKg21SYuLhiMCAwEAAQJBAL94uuHyO4wux2VC+qpj\nIzPykjdU7XRcDHbbvksf4xokSeUFjjD3PB0Qa83M94y89ZfdILIqS9x5EgSB4/lX\nqNkCIQD6cCIqLfzq/lYbZbQgAAjpBXeQVYsbvVtJrPrXJAlVVQIhAMXpDKMeFPMn\nJ0g2rbx1gngx0qOa5r5iMU5w/noN4W2XAiBjf+WzCG5yFvazD+dOx3TC0A8+4x3P\nuZ3pWbaXf5PNuQIgAcdXarvhelH2w2piY1g3BPeFqhzBSCK/yLGxR82KIh8CIQDD\n+qGKsd09NhQ/G27y/DARzOYtml1NvdmCQAgsDIIOLA==",
}, struct { kind: PEMCipher, password: [byte], pem_data: [byte], plain_der: string } {
    kind: PEM_CIPHER_AES256,
    password: "asdf" as [byte],
    pem_data: testing_key("\n-----BEGIN RSA TESTING KEY-----\nProc-Type: 4,ENCRYPTED\nDEK-Info: AES-256-CBC,8E7ED5CD731902CE938957A886A5FFBD\n\n4Mxr+KIzRVwoOP0wwq6caSkvW0iS+GE2h2Ov/u+n9ZTMwL83PRnmjfjzBgfRZLVf\nJFPXxUK26kMNpIdssNnqGOds+DhB+oSrsNKoxgxSl5OBoYv9eJTVYm7qOyAFIsjr\nDRKAcjYCmzfesr7PVTowwy0RtHmYwyXMGDlAzzZrEvaiySFFmMyKKvtoavwaFoc7\nPz3RZScwIuubzTGJ1x8EzdffYOsdCa9Mtgpp3L136+23dOd6L/qK2EG2fzrJSHs/\n2XugkleBFSMKzEp9mxXKRfa++uidQvMZTFLDK9w5YjrRvMBo/l2BoZIsq0jAIE1N\nsv5Z/KwlX+3MDEpPQpUwGPlGGdLnjI3UZ+cjgqBcoMiNc6HfgbBgYJSU6aDSHuCk\nclCwByxWkBNgJ2GrkwNrF26v+bGJJJNR4SKouY1jQf0=\n-----END RSA TESTING KEY-----") as [byte],
    plain_der: "\nMIIBOgIBAAJBAKy3GFkstoCHIEeUU/qO8207m8WSrjksR+p9B4tf1w5k+2O1V/GY\nAQ5WFCApItcOkQe/I0yZZJk/PmCqMzSxrc8CAwEAAQJAOCAz0F7AW9oNelVQSP8F\nSfzx7O1yom+qWyAQQJF/gFR11gpf9xpVnnyu1WxIRnDUh1LZwUsjwlDYb7MB74id\noQIhANPcOiLwOPT4sIUpRM5HG6BF1BI7L77VpyGVk8xNP7X/AiEA0LMHZtk4I+lJ\nnClgYp4Yh2JZ1Znbu7IoQMCEJCjwKDECIGd8Dzm5tViTkUW6Hs3Tlf73nNs65duF\naRnSglss8I3pAiEAonEnKruawgD8RavDFR+fUgmQiPz4FnGGeVgfwpGG1JECIBYq\nPXHYtPqxQIbD2pScR5qum7iGUh11lEUPkmt+2uqS",
}, struct { kind: PEMCipher, password: [byte], pem_data: [byte], plain_der: string } {
    kind: PEM_CIPHER_AES128,
    password: "asdf" as [byte],
    pem_data: testing_key("\n-----BEGIN RSA TESTING KEY-----\nProc-Type: 4,ENCRYPTED\nDEK-Info: AES-128-CBC,74611ABC2571AF11B1BF9B69E62C89E7\n\n6ei/MlytjE0FFgZOGQ+jrwomKfpl8kdefeE0NSt/DMRrw8OacHAzBNi3pPEa0eX3\neND9l7C9meCirWovjj9QWVHrXyugFuDIqgdhQ8iHTgCfF3lrmcttVrbIfMDw+smD\nhTP8O1mS/MHl92NE0nhv0w==\n-----END RSA TESTING KEY-----") as [byte],
    plain_der: "\nMGMCAQACEQC6ssxmYuauuHGOCDAI54RdAgMBAAECEQCWIn6Yv2O+kBcDF7STctKB\nAgkA8SEfu/2i3g0CCQDGNlXbBHX7kQIIK3Ww5o0cYbECCQDCimPb0dYGsQIIeQ7A\njryIst8=",
}]

let incomplete_block_pem = testing_key("\n-----BEGIN RSA TESTING KEY-----\nProc-Type: 4,ENCRYPTED\nDEK-Info: AES-128-CBC,74611ABC2571AF11B1BF9B69E62C89E7\n\n6L8yXK2MTQUWBk4ZD6OvCiYp+mXyR1594TQ1K38MxGvDw5pwcDME2Lek8RrR5fd40P2XsL2Z4KKt\nai+OP1BZUetfK6AW4MiqB2FDyIdOAJ8XeWuZy21Wtsh8wPD6yYOFM/w7WZL8weX3Y0TSeG/T\n-----END RSA TESTING KEY-----")

export function test_incomplete_block(mutable t: &testing::T) {
    let (block, _) = pem::decode(incomplete_block_pem as [byte])
    let (_, err) = decrypt_pem_block(block, "foo" as [byte])
    if err == nil {
        t.common.fatal("Bad PEM data decrypted successfully")
    }
    const EXPECTED_SUBSTR = "block size"
    {
        let e = err.error()
        if not strings::contains(e, EXPECTED_SUBSTR) {
            t.common.fatalf("Expected error containing %q but got: %q", EXPECTED_SUBSTR, e)
        }
    }
}

function testing_key(s: string) -> string {
    return strings::replace_all(s, "TESTING KEY", "PRIVATE KEY")
}
