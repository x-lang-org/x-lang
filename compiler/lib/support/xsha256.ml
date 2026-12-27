(* Pure OCaml SHA-256 (FIPS 180-4), used by the stage0 content-addressed
   build cache for dependency digests, result keys, artifact seals and the
   compiler build_id.  No third-party dependency and no external process. *)

let k =
  [|
    0x428a2f98l; 0x71374491l; 0xb5c0fbcfl; 0xe9b5dba5l;
    0x3956c25bl; 0x59f111f1l; 0x923f82a4l; 0xab1c5ed5l;
    0xd807aa98l; 0x12835b01l; 0x243185bel; 0x550c7dc3l;
    0x72be5d74l; 0x80deb1fel; 0x9bdc06a7l; 0xc19bf174l;
    0xe49b69c1l; 0xefbe4786l; 0x0fc19dc6l; 0x240ca1ccl;
    0x2de92c6fl; 0x4a7484aal; 0x5cb0a9dcl; 0x76f988dal;
    0x983e5152l; 0xa831c66dl; 0xb00327c8l; 0xbf597fc7l;
    0xc6e00bf3l; 0xd5a79147l; 0x06ca6351l; 0x14292967l;
    0x27b70a85l; 0x2e1b2138l; 0x4d2c6dfcl; 0x53380d13l;
    0x650a7354l; 0x766a0abbl; 0x81c2c92el; 0x92722c85l;
    0xa2bfe8a1l; 0xa81a664bl; 0xc24b8b70l; 0xc76c51a3l;
    0xd192e819l; 0xd6990624l; 0xf40e3585l; 0x106aa070l;
    0x19a4c116l; 0x1e376c08l; 0x2748774cl; 0x34b0bcb5l;
    0x391c0cb3l; 0x4ed8aa4al; 0x5b9cca4fl; 0x682e6ff3l;
    0x748f82eel; 0x78a5636fl; 0x84c87814l; 0x8cc70208l;
    0x90befffal; 0xa4506cebl; 0xbef9a3f7l; 0xc67178f2l;
  |]

let rotr x n =
  Int32.logor (Int32.shift_right_logical x n) (Int32.shift_left x (32 - n))

let add a b = Int32.add a b
let add3 a b c = Int32.add (Int32.add a b) c
let add4 a b c d = Int32.add (Int32.add a b) (Int32.add c d)
let add5 a b c d e = Int32.add (add4 a b c d) e

let sha256_bytes (msg : bytes) : string =
  let len = Bytes.length msg in
  let bit_len = Int64.mul (Int64.of_int len) 8L in
  let rem = (len + 1 + 8) mod 64 in
  let pad = if rem = 0 then 0 else 64 - rem in
  let total = len + 1 + pad + 8 in
  let padded = Bytes.make total '\000' in
  Bytes.blit msg 0 padded 0 len;
  Bytes.set padded len '\x80';
  let put_byte off v = Bytes.set padded off (Char.chr (v land 0xff)) in
  for i = 0 to 7 do
    let sh = (7 - i) * 8 in
    let b = Int64.to_int (Int64.logand (Int64.shift_right_logical bit_len sh) 0xffL) in
    put_byte (total - 8 + i) b
  done;
  let h0 = ref 0x6a09e667l
  and h1 = ref 0xbb67ae85l
  and h2 = ref 0x3c6ef372l
  and h3 = ref 0xa54ff53al
  and h4 = ref 0x510e527fl
  and h5 = ref 0x9b05688cl
  and h6 = ref 0x1f83d9abl
  and h7 = ref 0x5be0cd19l in
  let w = Array.make 64 0l in
  let block off =
    for i = 0 to 15 do
      let j = off + i * 4 in
      let b0 = Char.code (Bytes.get padded j) in
      let b1 = Char.code (Bytes.get padded (j + 1)) in
      let b2 = Char.code (Bytes.get padded (j + 2)) in
      let b3 = Char.code (Bytes.get padded (j + 3)) in
      let v = Int32.logor (Int32.shift_left (Int32.of_int b0) 24)
          (Int32.logor (Int32.shift_left (Int32.of_int b1) 16)
             (Int32.logor (Int32.shift_left (Int32.of_int b2) 8)
                (Int32.of_int b3))) in
      w.(i) <- v
    done;
    for i = 16 to 63 do
      let x = w.(i - 15) in
      let s0 = Int32.logxor (rotr x 7) (Int32.logxor (rotr x 18) (Int32.shift_right_logical x 3)) in
      let y = w.(i - 2) in
      let s1 = Int32.logxor (rotr y 17) (Int32.logxor (rotr y 19) (Int32.shift_right_logical y 10)) in
      w.(i) <- add4 w.(i - 16) s0 w.(i - 7) s1
    done;
    let a = ref !h0 and b = ref !h1 and c = ref !h2 and d = ref !h3 in
    let e = ref !h4 and f = ref !h5 and g = ref !h6 and h = ref !h7 in
    for i = 0 to 63 do
      let s1 = Int32.logxor (rotr !e 6) (Int32.logxor (rotr !e 11) (rotr !e 25)) in
      let ch = Int32.logxor (Int32.logand !e !f) (Int32.logand (Int32.lognot !e) !g) in
      let temp1 = add5 !h s1 ch k.(i) w.(i) in
      let s0 = Int32.logxor (rotr !a 2) (Int32.logxor (rotr !a 13) (rotr !a 22)) in
      let maj = Int32.logxor (Int32.logand !a !b)
          (Int32.logxor (Int32.logand !a !c) (Int32.logand !b !c)) in
      let temp2 = add3 s0 maj 0l in
      h := !g;
      g := !f;
      f := !e;
      e := add !d temp1;
      d := !c;
      c := !b;
      b := !a;
      a := add temp1 temp2
    done;
    h0 := add !h0 !a;
    h1 := add !h1 !b;
    h2 := add !h2 !c;
    h3 := add !h3 !d;
    h4 := add !h4 !e;
    h5 := add !h5 !f;
    h6 := add !h6 !g;
    h7 := add !h7 !h
  in
  for off = 0 to total / 64 - 1 do
    block (off * 64)
  done;
  let b = Buffer.create 64 in
  List.iter
    (fun x -> Buffer.add_string b (Printf.sprintf "%08lx" x))
    [ !h0; !h1; !h2; !h3; !h4; !h5; !h6; !h7 ];
  Buffer.contents b

let sha256_string (s : string) : string = sha256_bytes (Bytes.of_string s)

let read_file path =
  let ic = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr ic)
    (fun () -> really_input_string ic (in_channel_length ic))

let sha256_file path = sha256_string (read_file path)
