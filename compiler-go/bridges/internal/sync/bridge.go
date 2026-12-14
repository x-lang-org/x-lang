package sync

import (
	"math/rand/v2"
	gruntime "runtime"
	gsync "sync"
	gatomic "sync/atomic"
	"time"
	"unsafe"
)

var (
	semMu   gsync.Mutex
	semWait = map[uintptr][]chan struct{}{}
)

func GoRand() uint64     { return rand.Uint64() }
func GoNanotime() int64  { return time.Now().UnixNano() }
func GoThrow(s string)   { panic(s) }
func GoFatal(s string)   { panic(s) }
func GoCanSpin(i int) bool {
	return i < 4 && gruntime.NumCPU() > 1
}
func GoDoSpin() {
	gruntime.Gosched()
}

func GoSemacquireMutex(s *uint32, lifo bool, skipframes int) {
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
		semMu.Lock()
		// Re-check under semMu to avoid lost wakeup between Load and enqueue.
		if gatomic.LoadUint32(s) > 0 {
			semMu.Unlock()
			continue
		}
		if lifo {
			semWait[addr] = append([]chan struct{}{ch}, semWait[addr]...)
		} else {
			semWait[addr] = append(semWait[addr], ch)
		}
		semMu.Unlock()
		<-ch
	}
}

func GoSemrelease(s *uint32, handoff bool, skipframes int) {
	gatomic.AddUint32(s, 1)
	addr := uintptr(unsafe.Pointer(s))
	semMu.Lock()
	q := semWait[addr]
	var ch chan struct{}
	if len(q) > 0 {
		ch = q[0]
		if len(q) == 1 {
			delete(semWait, addr)
		} else {
			semWait[addr] = q[1:]
		}
	}
	semMu.Unlock()
	if ch != nil {
		close(ch)
	}
}
