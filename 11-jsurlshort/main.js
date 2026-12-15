import http from 'node:http';

function handler(req, res) {
    if (req.url.startsWith('/s/')) {
        return shorten(req.url.slice(3), res);
    }

    if (req.url.startsWith('/u/')) {
        return unshorten(req.url.slice(3), res);
    }
    
    res.writeHead(404);
    res.end('Not found');
}

function shorten(url, res) {
    if (codes.has(url)) {
        return res.end(codes.get(url));
    }
    
    const timestamp = Math.floor(Date.now() / 1000);
    const code = baseN(timestamp) + baseN(hash(url));

    if (urls.has(code)) {
        res.writeHead(409);
        return res.end('Coliision');
    }

    urls.set(code, url);
    codes.set(url, code);
    
    res.end(code);
}

function unshorten(code, res) {
    const url = urls.get(code);

    if (url === undefined) {
        res.writeHead(404);
        return res.end('Unknown code');
    }
    
    res.end(url);
}

const urls = new Map();
const codes = new Map();

const ALPHABET = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
const BASE = ALPHABET.length;

function hash(url) {
    let h = 0x84222325;
    
    for (const byte of Buffer.from(url)) {
        h = Math.imul(h ^ byte, 0x1b3);
    }

    return h >>> 0;
}

function baseN(n) {
    let result = '';

    do {
        result = ALPHABET[n % BASE] + result;
        n = Math.floor(n / BASE);
    } while (n);

    return result;
}

http.createServer(handler).listen(8000);
