//go:build ignore

package main

import (
	"crypto/tls"
	"flag"
	"fmt"
	"net"
	"os"
	"strconv"
	"sync/atomic"
	"time"
)

func main() {
	launch(parseArgs())
}

var counterDial atomic.Int64

type Args struct {
	Host     string
	Port     int
	Path     string
	TLS      bool
	Rampup   int
	Interval int
	Workers  int
	Mode     string
}

func parseArgs() Args {
	var args Args

	flag.BoolVar(&args.TLS, "tls", false, "")
	flag.IntVar(&args.Rampup, "rampup", 1, "")
	flag.IntVar(&args.Interval, "interval", 1, "")
	flag.IntVar(&args.Workers, "workers", 10, "")
	flag.StringVar(&args.Mode, "mode", "post", "")

	fail := func(msg string) {
		fmt.Fprintln(os.Stderr, msg)
		flag.Usage()
		os.Exit(2)
	}

	if args.Mode != "get" && args.Mode != "post" {
		fail("Invalid mode")
	}

	var pos []string
	flag.Parse()

	for flag.NArg() > 0 {
		pos = append(pos, flag.Arg(0))
		flag.CommandLine.Parse(flag.Args()[1:])
	}

	if len(pos) != 3 {
		fail("Expected host, port and path")
	}

	port, err := strconv.Atoi(pos[1])
	if err != nil {
		fail("Invalid port")
	}

	args.Port = port
	args.Host = pos[0]
	args.Path = pos[2]

	return args
}

func launch(args Args) {
	for {
		for range args.Workers {
			go work(args)
		}
		time.Sleep(time.Duration(args.Rampup / args.Workers) * time.Second)
	}
}

func work(args Args) {
	for {
		time.Sleep(time.Duration(args.Rampup) * time.Second)

		conn, err := dial(args)
		if err == nil {
			count := counterDial.Add(1)
			go doris(conn, args)
			fmt.Printf("Connection %d\n", count)
		}
	}
}

func dial(args Args) (net.Conn, error) {
	addr := net.JoinHostPort(args.Host, strconv.Itoa(args.Port))

	conn, err := net.Dial("tcp", addr)
	if err != nil {
		fmt.Println("No created")
		return nil, err
	}

	tcp := conn.(*net.TCPConn)

	if err := tcp.SetReadBuffer(128); err != nil {
		tcp.Close()
		return nil, err
	}

	if err := tcp.SetWriteBuffer(128); err != nil {
		tcp.Close()
		return nil, err
	}

	if err := tcp.SetLinger(0); err != nil {
		tcp.Close()
		return nil, err
	}

	if args.TLS {
		ssl := tls.Client(tcp, &tls.Config{
			ServerName: args.Host,
		})

		if err := ssl.Handshake(); err != nil {
			ssl.Close()
			return nil, err
		}

		return ssl, nil
	}

	return tcp, nil
}

func doris(conn net.Conn, args Args) {
	if _, err := conn.Write([]byte(makeHead(args))); err != nil {
		return
	}

	for _, buf := range makeBufs(args) {
		if _, err := conn.Write([]byte(buf)); err != nil {
			count := counterDial.Add(-1)
			fmt.Printf("Closed\nConnection %d\n", count)
			return
		}
		time.Sleep(time.Duration(args.Interval) * time.Second)
	}
}

func makeHead(args Args) string {
	if args.Mode == "get" {
		return fmt.Sprintf(
			"GET %s HTTP/1.1\r\nHost: %s\r\n",
			args.Path, args.Host,
		)
	}

	return fmt.Sprintf(
		"POST %s HTTP/1.1\r\n"+
			"Host: %s\r\n"+
			"Content-Type: application/x-www-form-urlencoded\r\n"+
			"Content-Length: 100000\r\n",
		args.Path, args.Host,
	)
}

func makeBufs(args Args) []string {
	if args.Mode == "get" {
		return []string{
			fmt.Sprintf("Host: %s\r\n", args.Host),
			"Accept: */*\r\n",
			"Accept-Encoding: gzip, deflate, zstd\r\n",
			"Connection: keep-alive\r\n",
		}
	}

	bufs := make([]string, 4096)
	for i := range bufs {
		bufs[i] = "A"
	}
	return bufs
}
