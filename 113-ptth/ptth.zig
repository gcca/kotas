const std = @import("std");

pub const Status = enum(c_int) {
    ok,
    invalid,
    exhaust,
    need_more,
    stop,
};

const OnRun = *const fn (?*anyopaque, [*]const u8, usize) callconv(.c) Status;
const OnEnd = *const fn (?*anyopaque) callconv(.c) Status;
const Step = *const fn (*Parser, *[]const u8) callconv(.c) Status;

pub const On = extern struct {
    run: ?OnRun = null,
    end: ?OnEnd = null,
};

pub const Parser = extern struct {
    data: ?*anyopaque = null,
    step: Step = parseStart,
    remaining: usize = 4096 * 10,

    on_method: On = .{},
    on_url: On = .{},
    on_version: On = .{},
    on_header_name: On = .{},
    on_header_value: On = .{},
    on_body: On = .{},

    pub fn run(self: *Parser, input: []const u8) Status {
        if (input.len == 0) return .need_more;

        var buf = input;

        while (buf.len > 0) {
            const s = self.step(self, &buf);
            if (s != .need_more) return s;
        }

        return .ok;
    }

    fn parseStart(self: *Parser, buf: *[]const u8) callconv(.c) Status {
        buf.* = std.mem.trimStart(u8, buf.*, " \n");
        if (buf.len > 0) self.step = parseMethod;
        return .need_more;
    }

    fn parseMethod(self: *Parser, buf: *[]const u8) callconv(.c) Status {
        return self.parse1(buf, ' ', "on_method", startUrl);
    }

    fn startUrl(self: *Parser, buf: *[]const u8) callconv(.c) Status {
        buf.* = std.mem.trimStart(u8, buf.*, " ");
        if (buf.len > 0) self.step = parseUrl;
        return .need_more;
    }

    fn parseUrl(self: *Parser, buf: *[]const u8) callconv(.c) Status {
        return self.parse1(buf, ' ', "on_url", parseVersion);
    }

    fn parseVersion(self: *Parser, buf: *[]const u8) callconv(.c) Status {
        return self.parse1(buf, '\r', "on_version", parseHeaderCrlf);
    }

    fn parseHeaderName(self: *Parser, buf: *[]const u8) callconv(.c) Status {
        buf.* = std.mem.trimStart(u8, buf.*, "\n");
        return self.parse1(buf, ':', "on_header_name", parseHeaderValue);
    }

    fn parseHeaderValue(self: *Parser, buf: *[]const u8) callconv(.c) Status {
        buf.* = std.mem.trimStart(u8, buf.*, " ");
        return self.parse1(buf, '\r', "on_header_value", parseHeaderCrlf);
    }

    fn parseHeaderCrlf(self: *Parser, buf: *[]const u8) callconv(.c) Status {
        buf.* = std.mem.trimStart(u8, buf.*, "\n");

        if (buf.len == 0) return .ok;

        if (buf.*[0] != '\r') {
            self.step = parseHeaderName;
            return .need_more;
        }

        self.step = parseHeadersEnd;
        buf.* = buf.*[1..];
        return .need_more;
    }

    fn parseHeadersEnd(self: *Parser, buf: *[]const u8) callconv(.c) Status {
        if (buf.*[0] != '\n') return .invalid;
        self.step = parseBody;
        buf.* = buf.*[1..];
        return .need_more;
    }

    fn parseBody(self: *Parser, buf: *[]const u8) callconv(.c) Status {
        const n = @min(buf.len, self.remaining);

        if (n > 0) {
            if (self.on_body.run) |cb| {
                const s = cb(self.data, buf.ptr, n);
                if (s != .ok) return s;
            }

            self.remaining -= n;
            buf.* = buf.*[n..];
        }

        if (self.remaining > 0) return .ok;

        self.step = done;

        if (self.on_body.end) |cb| return cb(self.data);

        return .ok;
    }

    fn done(_: *Parser, _: *[]const u8) callconv(.c) Status {
        return .stop;
    }

    inline fn parse1(self: *Parser, buf: *[]const u8, comptime c: u8, comptime field: []const u8, comptime step: Step) Status {
        const on = @field(self.*, field);

        const pos = std.mem.findScalar(u8, buf.*, c);
        const len = pos orelse buf.len;

        if (on.run) |cb| {
            if (len > 0) {
                const s = cb(self.data, buf.ptr, len);
                if (s != .ok) return s;
            }
        }

        if (pos == null) return .ok;

        buf.* = buf.*[len..];

        if (on.end) |cb| {
            const s = cb(self.data);
            if (s != .ok) return s;
        }

        buf.* = buf.*[1..];
        self.step = step;

        return .need_more;
    }
};

test "initialize parser" {
    var p: Parser = .{};

    try std.testing.expect(p.data == null);
    try std.testing.expect(p.run("") == .need_more);
}

test "parsing" {
    const Data = struct {
        method: std.ArrayList(u8) = .empty,
        url: std.ArrayList(u8) = .empty,
        version: std.ArrayList(u8) = .empty,
        header_name: std.ArrayList(u8) = .empty,
        header_value: std.ArrayList(u8) = .empty,

        fn deinit(self: *@This()) void {
            inline for (@typeInfo(@This()).@"struct".field_names) |name| {
                @field(self, name).deinit(std.testing.allocator);
            }
        }

        inline fn on(comptime field: []const u8) On {
            const Self = @This();

            const Handler = struct {
                fn run(d: ?*anyopaque, buf: [*]const u8, len: usize) callconv(.c) Status {
                    const data: *Self = @ptrCast(@alignCast(d.?));
                    @field(data.*, field).appendSlice(std.testing.allocator, buf[0..len]) catch return .exhaust;
                    return .ok;
                }

                fn end(d: ?*anyopaque) callconv(.c) Status {
                    return run(d, ".", 1);
                }
            };

            return .{ .run = Handler.run, .end = Handler.end };
        }
    };

    var data: Data = .{};
    defer data.deinit();

    var p: Parser = .{
        .data = &data,

        .on_method = comptime Data.on("method"),
        .on_url = comptime Data.on("url"),
        .on_version = comptime Data.on("version"),
        .on_header_name = comptime Data.on("header_name"),
        .on_header_value = comptime Data.on("header_value"),
    };

    try std.testing.expectEqual(p.run("GE"), Status.ok);
    try std.testing.expectEqual(p.run("T /test?s=1%32 HTTP/1.1\r\n"), Status.ok);
    try std.testing.expectEqual(p.run("Content-Typ"), Status.ok);
    try std.testing.expectEqual(p.run("e: text/plain\r\nAccept:"), Status.ok);
    try std.testing.expectEqual(p.run(" */*\r\n"), Status.ok);

    try std.testing.expectEqualStrings("GET.", data.method.items);
    try std.testing.expectEqualStrings("/test?s=1%32.", data.url.items);
    try std.testing.expectEqualStrings("HTTP/1.1.", data.version.items);
    try std.testing.expectEqualStrings("Content-Type.Accept.", data.header_name.items);
    try std.testing.expectEqualStrings("text/plain.*/*.", data.header_value.items);
}

test "split method" {
    var p: Parser = .{};

    try std.testing.expect(p.run("  GE") == .ok);
    try std.testing.expect(p.step == Parser.parseMethod);

    try std.testing.expect(p.run("T /") == .ok);
    try std.testing.expect(p.step == Parser.parseUrl);
}

test "split URL" {
    var p: Parser = .{};

    try std.testing.expect(p.run("GET   /te") == .ok);
    try std.testing.expect(p.run("st") == .ok);
    try std.testing.expect(p.step == Parser.parseUrl);

    try std.testing.expect(p.run(" ") == .ok);
    try std.testing.expect(p.step == Parser.parseVersion);
}
