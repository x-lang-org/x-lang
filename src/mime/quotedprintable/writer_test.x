// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/quotedprintable/writer_test.go
module quotedprintable

import bytes
import io
import strings
import testing

export function test_writer(t: &testing::T) {
    test_writer_inner(t, false)
}

export function test_writer_binary(t: &testing::T) {
    test_writer_inner(t, true)
}

function test_writer_inner(mutable t: &testing::T, binary: boolean) {
    let tests: [struct { in: string, want: string, want_b: string }] = [
        struct { in: string, want: string, want_b: string } { in: "", want: "" },
        struct { in: string, want: string, want_b: string } { in: "foo bar", want: "foo bar" },
        struct { in: string, want: string, want_b: string } { in: "foo bar=", want: "foo bar=3D" },
        struct { in: string, want: string, want_b: string } { in: "foo bar\r", want: "foo bar\r\n", want_b: "foo bar=0D" },
        struct { in: string, want: string, want_b: string } { in: "foo bar\r\r", want: "foo bar\r\n\r\n", want_b: "foo bar=0D=0D" },
        struct { in: string, want: string, want_b: string } { in: "foo bar\n", want: "foo bar\r\n", want_b: "foo bar=0A" },
        struct { in: string, want: string, want_b: string } { in: "foo bar\r\n", want: "foo bar\r\n", want_b: "foo bar=0D=0A" },
        struct { in: string, want: string, want_b: string } { in: "foo bar\r\r\n", want: "foo bar\r\n\r\n", want_b: "foo bar=0D=0D=0A" },
        struct { in: string, want: string, want_b: string } { in: "foo bar ", want: "foo bar=20" },
        struct { in: string, want: string, want_b: string } { in: "foo bar\t", want: "foo bar=09" },
        struct { in: string, want: string, want_b: string } { in: "foo bar  ", want: "foo bar =20" },
        struct { in: string, want: string, want_b: string } { in: "foo bar \n", want: "foo bar=20\r\n", want_b: "foo bar =0A" },
        struct { in: string, want: string, want_b: string } { in: "foo bar \r", want: "foo bar=20\r\n", want_b: "foo bar =0D" },
        struct { in: string, want: string, want_b: string } { in: "foo bar \r\n", want: "foo bar=20\r\n", want_b: "foo bar =0D=0A" },
        struct { in: string, want: string, want_b: string } { in: "foo bar  \n", want: "foo bar =20\r\n", want_b: "foo bar  =0A" },
        struct { in: string, want: string, want_b: string } { in: "foo bar  \n ", want: "foo bar =20\r\n=20", want_b: "foo bar  =0A=20" },
        struct { in: string, want: string, want_b: string } { in: "¡Hola Señor!", want: "=C2=A1Hola Se=C3=B1or!" },
        struct { in: string, want: string, want_b: string } { in: "\t !\"#$%&'()*+,-./ :;<>?@[\\]^_`{|}~", want: "\t !\"#$%&'()*+,-./ :;<>?@[\\]^_`{|}~" },
        struct { in: string, want: string, want_b: string } { in: strings::repeat("a", 75), want: strings::repeat("a", 75) },
        struct { in: string, want: string, want_b: string } { in: strings::repeat("a", 76), want: strings::repeat("a", 75) + "=\r\na" },
        struct { in: string, want: string, want_b: string } { in: strings::repeat("a", 72) + "=", want: strings::repeat("a", 72) + "=3D" },
        struct { in: string, want: string, want_b: string } { in: strings::repeat("a", 73) + "=", want: strings::repeat("a", 73) + "=\r\n=3D" },
        struct { in: string, want: string, want_b: string } { in: strings::repeat("a", 74) + "=", want: strings::repeat("a", 74) + "=\r\n=3D" },
        struct { in: string, want: string, want_b: string } { in: strings::repeat("a", 75) + "=", want: strings::repeat("a", 75) + "=\r\n=3D" },
        struct { in: string, want: string, want_b: string } { in: strings::repeat(" ", 73), want: strings::repeat(" ", 72) + "=20" },
        struct { in: string, want: string, want_b: string } { in: strings::repeat(" ", 74), want: strings::repeat(" ", 73) + "=\r\n=20" },
        struct { in: string, want: string, want_b: string } { in: strings::repeat(" ", 75), want: strings::repeat(" ", 74) + "=\r\n=20" },
        struct { in: string, want: string, want_b: string } { in: strings::repeat(" ", 76), want: strings::repeat(" ", 75) + "=\r\n=20" },
        struct { in: string, want: string, want_b: string } { in: strings::repeat(" ", 77), want: strings::repeat(" ", 75) + "=\r\n =20" }
    ]
    for tt in tests {
        let mutable buf = &strings::Builder {}
        let mutable w = new_writer(buf)
        let mutable want = tt.want
        if binary {
            w.binary = true
            if tt.want_b != "" {
                want = tt.want_b
            }
        }
        {
            let (_, err) = w.write(tt.in as [byte])
            if err != nil {
                t.common.errorf("Write(%q): %v", tt.in, err)
                continue
            }
        }
        {
            let err = w.close()
            if err != nil {
                t.common.errorf("Close(): %v", err)
                continue
            }
        }
        let got = buf.string()
        if got != want {
            t.common.errorf("Write(%q), got:\n%q\nwant:\n%q", tt.in, got, want)
        }
    }
}

export function test_round_trip(mutable t: &testing::T) {
    let buf = &bytes::Buffer {}
    let mutable w = new_writer(buf)
    {
        let (_, err) = w.write(test_msg)
        if err != nil {
            t.common.fatalf("Write: %v", err)
        }
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatalf("Close: %v", err)
        }
    }
    let r = new_reader(buf)
    let (got_bytes, err) = io::read_all(r)
    if err != nil {
        t.common.fatalf("Error while reading from Reader: %v", err)
    }
    let got = got_bytes as string
    if got != test_msg as string {
        t.common.errorf("Encoding and decoding changed the message, got:\n%s", got)
    }
}

// From https://fr.wikipedia.org/wiki/Quoted-Printable
let test_msg = ("Quoted-Printable (QP) est un format d'encodage de données codées sur 8 bits, qui utilise exclusivement les caractères alphanumériques imprimables du code ASCII (7 bits).\r\n" + "\r\n" + "En effet, les différents codages comprennent de nombreux caractères qui ne sont pas représentables en ASCII (par exemple les caractères accentués), ainsi que des caractères dits « non-imprimables ».\r\n" + "\r\n" + "L'encodage Quoted-Printable permet de remédier à ce problème, en procédant de la manière suivante :\r\n" + "\r\n" + "Un octet correspondant à un caractère imprimable de l'ASCII sauf le signe égal (donc un caractère de code ASCII entre 33 et 60 ou entre 62 et 126) ou aux caractères de saut de ligne (codes ASCII 13 et 10) ou une suite de tabulations et espaces non situées en fin de ligne (de codes ASCII respectifs 9 et 32) est représenté tel quel.\r\n" + "Un octet qui ne correspond pas à la définition ci-dessus (caractère non imprimable de l'ASCII, tabulation ou espaces non suivies d'un caractère imprimable avant la fin de la ligne ou signe égal) est représenté par un signe égal, suivi de son numéro, exprimé en hexadécimal.\r\n" + "Enfin, un signe égal suivi par un saut de ligne (donc la suite des trois caractères de codes ASCII 61, 13 et 10) peut être inséré n'importe où, afin de limiter la taille des lignes produites si nécessaire. Une limite de 76 caractères par ligne est généralement respectée.\r\n") as [byte]

export function benchmark_writer(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            let mutable w = new_writer(io::discard)
            w.write(test_msg)
            w.close()
            i += 1
        }
    }
}
