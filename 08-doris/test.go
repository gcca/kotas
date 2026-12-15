//go:build ignore

package main

import (
	"fmt"
	"net/http"
	"io"
	"log"
	"net"
)

func main() {
	http.HandleFunc("GET /test", test)
	
	server := &http.Server{
		Addr: ":8000",
		ConnState: func(conn net.Conn, state http.ConnState) {
			log.Printf("[%s] %s", conn.RemoteAddr(), state)
		},
	}

	log.Fatal(server.ListenAndServe())
}

func test(res http.ResponseWriter, _ *http.Request) {
	fmt.Println("Connection");
	io.WriteString(res, "Hello from test")
}
