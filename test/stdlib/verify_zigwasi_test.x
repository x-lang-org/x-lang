import testing
import zigwasi

function main() {
    testing.equal(zigwasi.DIRCOOKIE_START, 0)
    testing.equal(zigwasi.EVENT_FD_READWRITE_HANGUP, 1)
    testing.equal(zigwasi.SOCK_RECV_DATA_TRUNCATED, 1)
    testing.equal(zigwasi.SOCK_RECV_PEEK, 1)
    testing.equal(zigwasi.SOCK_RECV_WAITALL, 2)
    testing.equal(zigwasi.SUBSCRIPTION_CLOCK_ABSTIME, 1)
    print("verify_zigwasi ok")
}
