const std = @import("std");

const LogLevel = enum(c_int) { trace, debug, info, warn, err, fatal };

pub fn log(level: LogLevel, text: []const u8, comptime src: std.lang.SourceLocation) void {
    oreo_log(level, text.ptr, text.len, src.file.ptr, @intCast(src.line));
}

pub fn logPrint(level: LogLevel, comptime src: std.lang.SourceLocation, comptime fmt: []const u8, args: anytype) void {
    var buf: [1024]u8 = undefined;

    const text = std.mem.print(&buf, fmt, args) catch {
        log(level, "Log message exceeds buffer capacity", src);
        return;
    };

    log(level, text, src);
}

extern fn oreo_log(LogLevel, [*]const u8, usize, [*:0]const u8, c_int) void;

pub const Connection = opaque {
    pub fn send(self: *Connection, text: []const u8) void {
        oreo_conn_send(self, text.ptr, text.len);
    }

    pub fn shutdown(self: *Connection) void {
        oreo_conn_shutdown(self);
    }
};

extern fn oreo_conn_send(*Connection, [*]const u8, usize) void;
extern fn oreo_conn_shutdown(*Connection) void;

pub fn listen(port: u16, comptime handleOk: fn (*const Request, *Response) void, comptime handleErr: fn (*Connection) void) void {
    const Adapter = struct {
        fn callOk(conn: *Connection, s: *State) callconv(.c) void {
            defer conn.shutdown();

            const req = makeRequest(s);
            var res = Response{ .allocator = s.arena.allocator(), .body = "" };

            handleOk(&req, &res);

            conn.send(res.toString() catch {
                log(.err, "Error Send", @src());
                conn.send("HTTP/1.1 500 Internal Server Error\r\n" ++
                    "Connection: close\r\n" ++
                    "Content-Length: 0\r\n\r\n");
                return;
            });
        }

        fn callErr(conn: *Connection) callconv(.c) void {
            defer conn.shutdown();
            handleErr(conn);
        }
    };
    oreo_listen(port, &Adapter.callOk, &Adapter.callErr);
}

fn makeRequest(s: *State) Request {
    const url = s.url.items;
    const path = std.mem.sliceTo(url, '?');

    return Request{ .method = s.method, .url = url, .path = path, .headers = s.headers.items };
}

extern fn oreo_listen(u16, *const fn (*Connection, *State) callconv(.c) void, *const fn (*Connection) callconv(.c) void) void;

const State = struct {
    arena: std.heap.ArenaAllocator,
    method: []const u8 = "",
    url: std.ArrayList(u8) = .empty,
    headers: std.ArrayList(std.http.Header) = .empty,

    export fn oreoStateCreate() ?*State {
        const s = std.heap.c_allocator.create(State) catch return null;
        s.* = .{ .arena = std.heap.ArenaAllocator.init(std.heap.c_allocator) };
        return s;
    }

    export fn oreoStateDestroy(s: *State) void {
        s.arena.deinit();
        std.heap.c_allocator.destroy(s);
    }

    export fn oreoSMethodSet(s: *State, method: [*:0]const u8) void {
        s.method = std.mem.span(method);
    }

    export fn oreoSUrlAppend(s: *State, data: [*]const u8, len: usize) c_int {
        s.url.appendSlice(s.arena.allocator(), data[0..len]) catch return -1;
        return 0;
    }

    export fn oreoSHeaderAdd(s: *State, name: [*]const u8, name_len: usize, value: [*]const u8, value_len: usize) c_int {
        const allocator = s.arena.allocator();
        const buf = allocator.alloc(u8, name_len + value_len) catch return -1;

        @memcpy(buf[0..name_len], name[0..name_len]);
        @memcpy(buf[name_len..], value[0..value_len]);

        s.headers.append(allocator, .{
            .name = buf[0..name_len],
            .value = buf[name_len..],
        }) catch return -1;

        return 0;
    }
};

pub const Request = struct {
    method: []const u8,
    url: []const u8,
    path: []const u8,
    headers: []const std.http.Header,

    pub fn getHeader(self: *const Request, name: []const u8) ?[]const u8 {
        for (self.headers) |header| {
            if (std.ascii.eqlIgnoreCase(header.name, name)) return header.value;
        }
        return null;
    }

    pub fn printTo(self: *const Request, w: *std.Io.Writer) std.Io.Writer.Error!void {
        try w.print("\nmethod: {s}\nurl: {s}\npath: {s}\nheaders:", .{ self.method, self.url, self.path });
        for (self.headers) |header|
            try w.print("\n  {s}: {s}", .{ header.name, header.value });
        try w.writeAll("\n");
    }
};

pub const Response = struct {
    allocator: std.mem.Allocator,
    status: std.http.Status = .ok,
    body: []const u8,

    pub fn setBody(self: *Response, body: []const u8) void {
        self.body = body;
    }

    pub fn printBody(self: *Response, comptime fmt: []const u8, args: anytype) !void {
        self.setBody(try self.allocator.print(fmt, args));
    }

    pub fn toString(self: *const Response) ![]const u8 {
        return self.allocator.print("HTTP/1.1 200 OK\r\n" ++
            "Content-Type: text/plain; charset=utf-8\r\n" ++
            "Content-Length: {d}\r\n" ++
            "Connection: close\r\n" ++
            "\r\n" ++
            "{s}", .{ self.body.len, self.body });
    }
};

const HandlerFn = *const fn (*const Request, *Response) void;

pub fn add(comptime path: []const u8, comptime call: anytype) void {
    const Adapter = struct {
        fn handle(_: *const Request, res: *Response) void {
            call(res);
        }
    };

    const handler: HandlerFn = switch (@TypeOf(call)) {
        fn (*Response) void => &Adapter.handle,
        fn (*const Request, *Response) void => &call,
        else => @compileError("Unsupported handler signature"),
    };

    routes.append(std.heap.c_allocator, .{ .path = path, .handler = handler }) catch @panic("Failed to register handler");
}

pub fn run() void {
    defer {
        routes.deinit(std.heap.c_allocator);
        routes = .empty;
    }
    listen(8000, onSuccess, onError);
}

var routes: std.ArrayList(Route) = .empty;

const Route = struct {
    path: []const u8,
    handler: HandlerFn,
};

fn onSuccess(req: *const Request, res: *Response) void {
    for (routes.items) |r| {
        if (std.mem.eql(u8, r.path, req.path))
            return r.handler(req, res);
    }

    res.status = .not_found;
    res.setBody("Not Found");
}

fn onError(conn: *Connection) void {
    conn.send("HTTP/1.1 400 Bad Request\r\n" ++
        "Connection: close\r\n" ++
        "Content-Length: 0\r\n\r\n");
}
