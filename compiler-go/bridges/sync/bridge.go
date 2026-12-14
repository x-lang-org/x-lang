package sync

import (
	"math/rand/v2"
	gruntime "runtime"
	gsync "sync"
	gatomic "sync/atomic"
	"unsafe"
)

var (
	pinMu    gsync.Mutex
	semaMu   gsync.Mutex
	semaWait = map[uintptr][]chan struct{}{}

	nlMu     gsync.Mutex
	nlQueues = map[uintptr]*nlState{}
)

type nlState struct {
	mu      gsync.Mutex
	waiters []*nlWaiter
}

type nlWaiter struct {
	ticket uint32
	ch     chan struct{}
}

func GoRandn(n uint32) uint32 {
	if n == 0 {
		return 0
	}
	return rand.Uint32N(n)
}

func GoThrow(s string) { panic(s) }
func GoFatal(s string) { panic(s) }

func GoRegisterPoolCleanup(cleanup func()) {}

func GoProcPin() int {
	gruntime.LockOSThread()
	pinMu.Lock()
	return 0
}

func GoProcUnpin() {
	pinMu.Unlock()
	gruntime.UnlockOSThread()
}

func goSemacquire(s *uint32, lifo bool) {
	addr := uintptr(unsafe.Pointer(s))
	for {
		for {
			v := gatomic.LoadUint32(s)
			if v == 0 {
				break
			}
			if gatomic.CompareAndSwapUint32(s, v, v-1) {
				return
			}
		}
		ch := make(chan struct{}, 1)
		semaMu.Lock()
		if gatomic.LoadUint32(s) > 0 {
			semaMu.Unlock()
			continue
		}
		if lifo {
			semaWait[addr] = append([]chan struct{}{ch}, semaWait[addr]...)
		} else {
			semaWait[addr] = append(semaWait[addr], ch)
		}
		semaMu.Unlock()
		<-ch
	}
}

func GoSemacquire(s *uint32)                             { goSemacquire(s, false) }
func GoSemacquireWaitGroup(s *uint32, durable bool)      { goSemacquire(s, false) }
func GoSemacquireRWMutexR(s *uint32, lifo bool, sf int)  { goSemacquire(s, lifo) }
func GoSemacquireRWMutex(s *uint32, lifo bool, sf int)   { goSemacquire(s, lifo) }

func GoSemrelease(s *uint32, handoff bool, skipframes int) {
	gatomic.AddUint32(s, 1)
	addr := uintptr(unsafe.Pointer(s))
	semaMu.Lock()
	q := semaWait[addr]
	var ch chan struct{}
	if len(q) > 0 {
		ch = q[0]
		if len(q) == 1 {
			delete(semaWait, addr)
		} else {
			semaWait[addr] = q[1:]
		}
	}
	semaMu.Unlock()
	if ch != nil {
		close(ch)
	}
}

type rawNotifyList struct {
	wait   uint32
	notify uint32
}

func getNL(p unsafe.Pointer) *nlState {
	key := uintptr(p)
	nlMu.Lock()
	defer nlMu.Unlock()
	st := nlQueues[key]
	if st == nil {
		st = &nlState{}
		nlQueues[key] = st
	}
	return st
}

func GoNotifyListAdd(p unsafe.Pointer) uint32 {
	nl := (*rawNotifyList)(p)
	return gatomic.AddUint32(&nl.wait, 1) - 1
}

func GoNotifyListWait(p unsafe.Pointer, t uint32) {
	nl := (*rawNotifyList)(p)
	st := getNL(p)
	st.mu.Lock()
	if int32(t)-int32(gatomic.LoadUint32(&nl.notify)) < 0 {
		st.mu.Unlock()
		return
	}
	ch := make(chan struct{})
	st.waiters = append(st.waiters, &nlWaiter{ticket: t, ch: ch})
	st.mu.Unlock()
	<-ch
}

func GoNotifyListNotifyAll(p unsafe.Pointer) {
	nl := (*rawNotifyList)(p)
	gatomic.StoreUint32(&nl.notify, gatomic.LoadUint32(&nl.wait))
	st := getNL(p)
	st.mu.Lock()
	ws := st.waiters
	st.waiters = nil
	st.mu.Unlock()
	for _, w := range ws {
		close(w.ch)
	}
}

func GoNotifyListNotifyOne(p unsafe.Pointer) {
	nl := (*rawNotifyList)(p)
	st := getNL(p)
	st.mu.Lock()
	t := gatomic.LoadUint32(&nl.notify)
	if t == gatomic.LoadUint32(&nl.wait) {
		st.mu.Unlock()
		return
	}
	gatomic.AddUint32(&nl.notify, 1)
	var woken *nlWaiter
	for i, w := range st.waiters {
		if w.ticket == t {
			woken = w
			st.waiters = append(st.waiters[:i], st.waiters[i+1:]...)
			break
		}
	}
	st.mu.Unlock()
	if woken != nil {
		close(woken.ch)
	}
}

func GoNotifyListCheck(size uintptr) {}
