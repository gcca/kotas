package ptth

import "bytes"

type Status uint8

const (
	Ok Status = iota
	Invalid
	Stop
)

type On struct {
	Run func([]byte) Status
	End func() Status
}

type Step func(*Parser, []byte) ([]byte, Status)

type Parser struct {
	step     Step
	Remaining int

	OnMethod      On
	OnUrl         On
	OnVersion     On
	OnHeaderName  On
	OnHeaderValue On
	OnBody        On
}

func NewParser() *Parser {
	return &Parser {
		step: (*Parser).parserStart,
		Remaining: 4096 * 10,
	}
}

func (p *Parser) Run(buf []byte) Status {
	for len(buf) > 0 {
		var s Status

		buf, s = p.step(p, buf)
		if s != Ok {
			return s
		}
	}

	return Ok
}

func (p *Parser) parserStart(buf []byte) ([]byte, Status) {
	buf = bytes.TrimLeft(buf, " \n")

	if len(buf) > 0 {
		p.step = (*Parser).parseMethod
	}
	
	return buf, Ok
}

func (p *Parser) parseMethod(buf []byte) ([]byte, Status) {
	return p.parse1(buf, ' ', p.OnMethod, (*Parser).parseUrl)
}

func (p *Parser) parseUrl(buf []byte) ([]byte, Status) {
	return p.parse1(buf, ' ', p.OnUrl, (*Parser).parseVersion)
}

func (p *Parser) parseVersion(buf []byte) ([]byte, Status) {
	return p.parse1(buf, '\r', p.OnVersion, (*Parser).parseHeaderCrlf)
}

func (p *Parser) parseHeaderCrlf(buf []byte) ([]byte, Status) {
	if buf[0] != '\n' {
		return buf, Invalid
	}

	p.step = (*Parser).startHeader

	return buf[1:], Ok
}

func (p *Parser) startHeader(buf []byte) ([]byte, Status) {
	if buf[0] == '\r' {
		p.step = (*Parser).parseHeadersEnd
		return buf[1:], Ok
	}

	p.step = (*Parser).parseHeaderName

	return buf, Ok
}

func (p *Parser) parseHeaderName(buf []byte) ([]byte, Status) {
	return p.parse1(buf, ':', p.OnHeaderName, (*Parser).startHeaderValue)
}

func (p *Parser) startHeaderValue(buf []byte) ([]byte, Status) {
	buf = bytes.TrimLeft(buf, " ")

	if len(buf) > 0 {
		p.step = (*Parser).parseHeaderValue
	}

	return buf, Ok
}

func (p *Parser) parseHeaderValue(buf []byte) ([]byte, Status) {
	return p.parse1(buf, '\r', p.OnHeaderValue, (*Parser).parseHeaderCrlf)
}

func (p *Parser) parseHeadersEnd(buf []byte) ([]byte, Status) {
	if buf[0] != '\n' {
		return buf, Invalid
	}

	p.step = (*Parser).parseBody
	return p.parseBody(buf[1:])
}

func (p *Parser) parseBody(buf []byte) ([]byte, Status) {
	if p.Remaining < 0 {
		return buf, Invalid
	}

	n := min(len(buf), p.Remaining)

	if n > 0 && p.OnBody.Run != nil {
		if s := p.OnBody.Run(buf[:n:n]); s != Ok {
			return buf, s
		}
	}

	p.Remaining -= n
	buf = buf[n:]

	if p.Remaining > 0 {
		return buf, Ok
	}

	p.step = (*Parser).done

	if p.OnBody.End != nil {
		if s := p.OnBody.End(); s != Ok {
			return buf, s
		}
	}

	return buf, Ok
}

func (p *Parser) done(buf []byte) ([]byte, Status) {
	return buf, Stop
}

func (p *Parser) parse1(buf []byte, c byte, on On, step Step) ([]byte, Status) {
	pos := bytes.IndexByte(buf, c)

	ln := pos
	if pos < 0 {
		ln = len(buf)
	}

	if ln > 0 && on.Run != nil {
		if s := on.Run(buf[:ln]); s != Ok {
			return buf, s
		}
	}

	if pos < 0 {
		return nil, Ok
	}

	if on.End != nil {
		if s := on.End(); s != Ok {
			return buf[pos:], s
		}
	}

	p.step = step

	return buf[pos+1:], Ok
}
