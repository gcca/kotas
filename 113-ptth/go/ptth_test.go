package ptth

import (
	"strings"
	"testing"
)

func TestParsing(t *testing.T) {
	var method, url, version, names, values strings.Builder
	capture := func(out *strings.Builder) On {
		return On{
			Run: func(part []byte) Status {
				out.Write(part)
				return Ok
			},
			End: func() Status {
				out.WriteByte('.')
				return Ok
			},
		}
	}

	p := NewParser()
	p.OnMethod = capture(&method)
	p.OnUrl = capture(&url)
	p.OnVersion = capture(&version)
	p.OnHeaderName = capture(&names)
	p.OnHeaderValue = capture(&values)

	for _, chunk := range []string{
		"GE",
		"T /test?s=1%32 HTTP/1.1\r\n",
		"Content-Typ",
		"e: text/plain\r\nAccept:",
		" */*\r\n",
	} {
		if status := p.Run([]byte(chunk)); status != Ok {
			t.Fatalf("Run(%q) = %v, want Ok", chunk, status)
		}
	}

	check := func(field, got, want string) {
		t.Helper()
		if got != want {
			t.Errorf("%s = %q, want %q", field, got, want)
		}
	}
	check("method", method.String(), "GET.")
	check("url", url.String(), "/test?s=1%32.")
	check("version", version.String(), "HTTP/1.1.")
	check("header names", names.String(), "Content-Type.Accept.")
	check("header values", values.String(), "text/plain.*/*.")
}
