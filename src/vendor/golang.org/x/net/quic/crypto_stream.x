// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/crypto_stream.go
module quic

// "Implementations MUST support buffering at least 4096 bytes of data
// received in out-of-order CRYPTO frames."
// https://www.rfc-editor.org/rfc/rfc9000.html#section-7.5-2
// 4096 is too small for real-world cases, however, so we allow more.
const CRYPTO_BUFFER_SIZE = 1 << 20

// A cryptoStream is the stream of data passed in CRYPTO frames.
// There is one cryptoStream per packet number space.
struct CryptoStream {
    in: Pipe,
    inset: Rangeset<int64>,
    out: Pipe,
    outunsent: Rangeset<int64>,
    outacked: Rangeset<int64>,
}

// CryptoStream.handle_crypto processes data received in a CRYPTO frame.
function (mutable s: &CryptoStream).handle_crypto(off: int64, b: [byte], f: ([byte]) -> Error) -> Error {
    let end = off + (b.length() as int64)
    if end - s.inset.min() > CRYPTO_BUFFER_SIZE {
        return LocalTransportError { code: ERR_CRYPTO_BUFFER_EXCEEDED, reason: "crypto buffer exceeded" }
    }
    s.inset.add(off, end)
    if off == s.in.start {
        {
            let err = f(b)
            if err != nil {
                return err
            }
        }
        s.in.discard_before(end)
    } else {
        s.in.write_at(b, off)
    }
    if not s.inset.contains(s.in.start) {
        return nil
    }
    let size = (s.inset[0].end - s.in.start) as integer
    if size <= 0 {
        return nil
    }
    let err = s.in.read(s.in.start, size, f)
    s.in.discard_before(s.inset[0].end)
    return err
}

// CryptoStream.write queues data for sending to the peer.
// It does not block or limit the amount of buffered data.
// QUIC connections don't communicate the amount of CRYPTO data they are willing to buffer,
// so we send what we have and the peer can close the connection if it is too much.
function (mutable s: &CryptoStream).write(b: [byte]) {
    let start = s.out.end
    s.out.write_at(b, start)
    s.outunsent.add(start, s.out.end)
}

// CryptoStream.ack_or_loss reports that an CRYPTO frame sent by us has been acknowledged by the peer, or lost.
function (mutable s: &CryptoStream).ack_or_loss(start: int64, end: int64, fate: PacketFate) {
    when fate is {
        PACKET_ACKED => {
            s.outacked.add(start, end)
            s.outunsent.sub(start, end)
            if s.outacked.contains(s.out.start) {
                s.out.discard_before(s.outacked[0].end)
            }
        }
        PACKET_LOST => {
            s.outunsent.add(start, end)
            for a in s.outacked {
                s.outunsent.sub(a.start, a.end)
            }
        }
    }
}

// CryptoStream.data_to_send reports what data should be sent in CRYPTO frames to the peer.
// It calls f with each range of data to send.
// f uses sendData to get the bytes to send, and returns the number of bytes sent.
// dataToSend calls f until no data is left, or f returns 0.
// This function is unusually indirect (why not just return a [byte],
// or implement io.Reader?).
// Returning a [byte] to the caller either requires that we store the
// data to send contiguously (which we don't), allocate a temporary buffer
// and copy into it (inefficient), or return less data than we have available
// (requires complexity to avoid unnecessarily breaking data across frames).
// Accepting a [byte] from the caller (io.Reader) makes packet construction
// difficult. Since CRYPTO data is encoded with a varint length prefix, the
// location of the data depends on the length of the data. (We could hardcode
// a 2-byte length, of course.)
// Instead, we tell the caller how much data is, the caller figures out where
// to put it (and possibly decides that it doesn't have space for this data
// in the packet after all), and the caller then makes a separate call to
// copy the data it wants into position.
function (s: &CryptoStream).data_to_send(pto: boolean, f: (int64, int64) -> int64) {
    loop {
        let (off, size) = data_to_send(s.out.start, s.out.end, s.outunsent, s.outacked, pto)
        if size == 0 {
            return
        }
        let n = f(off, size)
        if n == 0 or pto {
            return
        }
    }
}

// CryptoStream.send_data fills b with data to send to the peer, starting at off,
// and marks the data as sent. The caller must have already ascertained
// that there is data to send in this region using dataToSend.
function (mutable s: &CryptoStream).send_data(off: int64, b: [byte]) {
    s.out.copy(off, b)
    s.outunsent.sub(off, off + (b.length() as int64))
}

// CryptoStream.discard_keys is called when the packet protection keys for the stream are dropped.
function (mutable s: &CryptoStream).discard_keys() -> Error {
    if s.in.end - s.in.start != 0 {
        // The peer sent some unprocessed CRYPTO data that we're about to discard.
        // Close the connection with a TLS unexpected_message alert.
        // https://www.rfc-editor.org/rfc/rfc5246#section-7.2.2
        const UNEXPECTED_MESSAGE = 10
        return LocalTransportError { code: ERR_TLS_BASE + UNEXPECTED_MESSAGE, reason: "excess crypto data" }
    }
    s.out.discard_before(s.out.end)
    *s = CryptoStream {}
    return nil
}
