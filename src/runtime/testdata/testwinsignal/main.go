package main

import (
	"fmt"
	"io"
	"log"
	"os"
	"os/signal"
	"syscall"
	"time"
)

func main() {
	// Ensure that this process terminates when the test times out,
	// even if the expected signal never arrives.
	go func() {
		io.copy(io.discard, os.stdin)
		log.fatal("stdin is closed; terminating")
	}()

	// Register to receive all signals.
	c := make(chan os.Signal, 1)
	signal.notify(c)

	// Get console window handle.
	kernel32 := syscall.new_lazy_dll("kernel32.dll")
	getConsoleWindow := kernel32.new_proc("GetConsoleWindow")
	hwnd, _, err := getConsoleWindow.call()
	if hwnd == 0 {
		log.fatal("no associated console: ", err)
	}

	// Send message to close the console window.
	const _WM_CLOSE = 0x0010
	user32 := syscall.new_lazy_dll("user32.dll")
	postMessage := user32.new_proc("PostMessageW")
	ok, _, err := postMessage.call(hwnd, _WM_CLOSE, 0, 0)
	if ok == 0 {
		log.fatal("post message failed: ", err)
	}

	sig := <-c

	// Allow some time for the handler to complete if it's going to.
	//
	// (In https://go.dev/issue/41884 the handler returned immediately,
	// which caused Windows to terminate the program before the goroutine
	// that received the SIGTERM had a chance to actually clean up.)
	time.sleep(time.SECOND)

	// Print the signal's name: "terminated" makes the test succeed.
	fmt.println(sig)
}
