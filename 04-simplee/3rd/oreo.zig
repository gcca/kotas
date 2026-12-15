const std = @import("std");

const LogLevel = enum(c_int) { trace, debug, info, warn, err, fatal };

pub fn log(comptime src: std.lang.SourceLocation, level: LogLevel, comptime fmt: []const u8, args: anytype) void {
    var buf: [1024]u8 = undefined;

    const text = std.mem.print(&buf, fmt, args) catch {
        const t = "Log message exceeds buffer capacity";
        oreo_log(level, t.ptr, t.len, src.file.ptr, @intCast(src.line));
        return;
    };

    oreo_log(level, text.ptr, text.len, src.file.ptr, @intCast(src.line));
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

            const req = Request.make(s);
            var res = Response{ .allocator = s.arena.allocator(), .body = "" };

            handleOk(&req, &res);

            conn.send(res.out() catch {
                log(@src(), .err, "Error Send", .{});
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
    query: []const u8,
    headers: []const std.http.Header,

    pub fn getOptionalParameter(self: *const Request, name: []const u8) ?[]const u8 {
        var params = std.mem.tokenizeScalar(u8, self.query, '&');
        while (params.next()) |param| {
            if (std.mem.cutScalar(u8, param, '=')) |pair| {
                if (std.mem.eql(u8, pair[0], name))
                    return pair[1];
            } else if (std.mem.eql(u8, param, name)) {
                return "";
            }
        }
        return null;
    }

    pub fn getOptionalParameterAs(self: *const Request, comptime T: type, name: []const u8) !?T {
        const value = self.getOptionalParameter(name) orelse return null;

        if (T == []const u8) return value;

        return switch (@typeInfo(T)) {
            .int => try std.fmt.parseInt(T, value, 10),
            .float => try std.fmt.parseFloat(T, value),
            .bool => {
                if (std.ascii.eqlIgnoreCase(value, "true") or std.mem.eql(u8, value, "1")) return true;
                if (std.ascii.eqlIgnoreCase(value, "false") or std.mem.eql(u8, value, "0")) return false;
                return error.InvalidBoolean;
            },
            else => @compileError("Unsupported parameter type: " ++ @typeName(T)),
        };
    }

    pub fn getHeader(self: *const Request, name: []const u8) ?[]const u8 {
        for (self.headers) |header| {
            if (std.ascii.eqlIgnoreCase(header.name, name)) return header.value;
        }
        return null;
    }

    pub fn printTo(self: *const Request, allocator: std.mem.Allocator) []const u8 {
        var aw = std.Io.Writer.Allocating.init(allocator);
        aw.writer.print("\nmethod: {s}\nurl: {s}\npath: {s}\nheaders:", .{ self.method, self.url, self.path }) catch return "";
        for (self.headers) |header|
            aw.writer.print("\n  {s}: {s}", .{ header.name, header.value }) catch return "";
        aw.writer.writeAll("\n") catch return "";
        return aw.writer.buffered();
    }

    fn make(s: *State) Request {
        const url = s.url.items;
        const path = Request.pathFrom(url);
        const query = Request.queryFrom(url, path.len);

        return Request{ .method = s.method, .url = url, .path = path, .query = query, .headers = s.headers.items };
    }

    inline fn pathFrom(url: []const u8) []const u8 {
        return std.mem.sliceTo(url, '?');
    }

    inline fn queryFrom(url: []const u8, path_len: usize) []const u8 {
        return if (path_len < url.len) url[path_len + 1 ..] else "";
    }
};

pub const Response = struct {
    allocator: std.mem.Allocator,
    status: std.http.Status = .ok,
    body: []const u8,
    headers: std.ArrayList(std.http.Header) = .empty,

    pub fn printBody(self: *Response, comptime fmt: []const u8, args: anytype) !void {
        var w = std.Io.Writer.Allocating.init(self.allocator);
        try w.writer.print(fmt, args);
        self.body = w.writer.buffered();
    }

    pub fn addHeader(self: *Response, comptime name: []const u8, value: []const u8) void {
        self.headers.append(self.allocator, .{ .name = name, .value = value }) catch {
            log(@src(), .err, "Error adding header", .{});
        };
    }

    pub fn out(self: *const Response) ![]const u8 {
        var wa = std.Io.Writer.Allocating.init(self.allocator);
        const w = &wa.writer;

        try w.print("HTTP/1.1 {d} {s}\r\n", .{ @backingInt(self.status), self.status.phrase() orelse "UNK" });

        for (self.headers.items) |h|
            try w.print("{s}: {s}\r\n", .{ h.name, h.value });

        try w.print("Content-Length: {d}\r\nConnection: close\r\n\r\n", .{self.body.len});
        try w.writeAll(self.body);

        return wa.written();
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

pub fn run(port: u16) void {
    defer {
        routes.deinit(std.heap.c_allocator);
        routes = .empty;
    }
    listen(port, onSuccess, onError);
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
    res.body = "Not Found";
}

fn onError(conn: *Connection) void {
    conn.send("HTTP/1.1 400 Bad Request\r\n" ++
        "Connection: close\r\n" ++
        "Content-Length: 0\r\n\r\n");
}

// tests

// test: Request.pathFrom

test "Request.pathFrom" {
    try std.testing.expectEqualStrings("/test", Request.pathFrom("/test"));
    try std.testing.expectEqualStrings("/test", Request.pathFrom("/test?id=1"));
    try std.testing.expectEqualStrings("/test", Request.pathFrom("/test?id=1&slug=a"));
    try std.testing.expectEqualStrings("/test/api/b1", Request.pathFrom("/test/api/b1?t=2"));
    try std.testing.expectEqualStrings("/", Request.pathFrom("/"));
    try std.testing.expectEqualStrings("/", Request.pathFrom("/?id=1"));
}

test "Request.pathFrom edge cases" {
    try std.testing.expectEqualStrings("", Request.pathFrom(""));
    try std.testing.expectEqualStrings("", Request.pathFrom("?"));
    try std.testing.expectEqualStrings("", Request.pathFrom("?id=1"));
    try std.testing.expectEqualStrings("/test", Request.pathFrom("/test?"));
    try std.testing.expectEqualStrings("/test", Request.pathFrom("/test??id=1"));
    try std.testing.expectEqualStrings("/test/", Request.pathFrom("/test/?id=1"));
    try std.testing.expectEqualStrings("/a%3Fb", Request.pathFrom("/a%3Fb?id=1"));
}

test "Request.pathFrom zero-copy" {
    const url = "/test?id=1";
    const path = Request.pathFrom(url);

    try std.testing.expect(path.ptr == url.ptr);
    try std.testing.expectEqual(5, path.len);
}

// test: Request.queryFrom

test "Request.queryFrom" {
    try std.testing.expectEqualStrings("", Request.queryFrom("/test", 5));
    try std.testing.expectEqualStrings("id=1", Request.queryFrom("/test?id=1", 5));
    try std.testing.expectEqualStrings("id=1&slug=a", Request.queryFrom("/test?id=1&slug=a", 5));
    try std.testing.expectEqualStrings("t=2", Request.queryFrom("/test/api/b1?t=2", 12));
    try std.testing.expectEqualStrings("", Request.queryFrom("/", 1));
    try std.testing.expectEqualStrings("id=1", Request.queryFrom("/?id=1", 1));
}

test "Request.queryFrom edge cases" {
    try std.testing.expectEqualStrings("", Request.queryFrom("", 0));
    try std.testing.expectEqualStrings("", Request.queryFrom("?", 0));
    try std.testing.expectEqualStrings("id=1", Request.queryFrom("?id=1", 0));
    try std.testing.expectEqualStrings("", Request.queryFrom("/test?", 5));
    try std.testing.expectEqualStrings("?id=1", Request.queryFrom("/test??id=1", 5));
    try std.testing.expectEqualStrings("id=1", Request.queryFrom("/test/?id=1", 6));
    try std.testing.expectEqualStrings("id=1", Request.queryFrom("/a%3Fb?id=1", 6));
    try std.testing.expectEqualStrings("id=", Request.queryFrom("/test?id=", 5));
    try std.testing.expectEqualStrings("debug", Request.queryFrom("/test?debug", 5));
    try std.testing.expectEqualStrings("token=abc==", Request.queryFrom("/test?token=abc==", 5));
    try std.testing.expectEqualStrings("q=a?b", Request.queryFrom("/test?q=a?b", 5));
}

test "Request.queryFrom zero-copy" {
    const url = "/test?id=1";
    const path = Request.pathFrom(url);
    const query = Request.queryFrom(url, path.len);

    try std.testing.expect(query.ptr == url.ptr + path.len + 1);
    try std.testing.expectEqual(4, query.len);
    try std.testing.expectEqualStrings("id=1", query);
}

// test: Request.getOptionalParameter

test "Request.getOptionalParameter" {
    const req = Request{
        .method = "GET",
        .url = "/test?id=1&slug=a",
        .path = "/test",
        .query = "id=1&slug=a",
        .headers = &.{},
    };

    try std.testing.expectEqualStrings("1", req.getOptionalParameter("id").?);
    try std.testing.expectEqualStrings("a", req.getOptionalParameter("slug").?);

    try std.testing.expect(null == req.getOptionalParameter("missing"));
    try std.testing.expect(null == req.getOptionalParameter("ID"));
}

test "Request.getOptionalParameter edge cases" {
    var req = Request{
        .method = "GET",
        .url = "/test",
        .path = "/test",
        .query = "",
        .headers = &.{},
    };

    try std.testing.expect(req.getOptionalParameter("id") == null); // Empty query

    req.query = "id=";
    try std.testing.expectEqualStrings("", req.getOptionalParameter("id").?); // Empty value

    req.query = "id=1&id=2";
    try std.testing.expectEqualStrings("1", req.getOptionalParameter("id").?); // Duplicate parameter

    req.query = "token=abc==";
    try std.testing.expectEqualStrings("abc==", req.getOptionalParameter("token").?); // Value containing equals

    req.query = "debug&limit=10";
    try std.testing.expectEqualStrings("", req.getOptionalParameter("debug").?); // Parameter without equals
}
