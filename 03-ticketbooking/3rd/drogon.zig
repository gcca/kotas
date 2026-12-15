pub const Request = opaque {
    pub fn init() !*Request {
        return drogon_req_init() orelse error.RequestInitFailed;
    }

    pub fn deinit(self: *Request) void {
        drogon_req_deinit(self);
    }

    pub fn setMethod(self: *Request, m: HttpMethod) void {
        drogon_req_setMethod(self, m);
    }

    pub fn setPath(self: *Request, p: []const u8) void {
        drogon_req_setPath(self, p.ptr);
    }

    pub fn getRoutingParameter(self: *const Request, i: usize) ?[]const u8 {
        var len: usize = undefined;
        const data = drogon_req_getRoutingParameter(self, i, &len) orelse return null;
        return data[0..len];
    }
};

const HttpMethod = enum(c_int) { Get = 0, Post, Head, Put, Delete, Options, Patch, Propfind, Mkcol, Copy, Move, Invalid };

pub const Response = opaque {
    pub fn setContentTypeCode(self: *Response, ct: ContentType) void {
        drogon_res_setContentTypeCode(self, ct);
    }

    pub fn setBody(self: *Response, body: []const u8) void {
        drogon_res_setBody(self, body.ptr, body.len);
    }
};

const ContentType = enum(c_int) {
    none = 0,
    application_json,
    text_plain,
    text_html,
    application_x_form,
};

pub fn registerHandler(path: [*:0]const u8, comptime handler: anytype) void {
    const Adapter = struct {
        fn call(req: *const Request, res: *Response) callconv(.c) void {
            switch (@TypeOf(handler)) {
                fn (*Response) void => handler(res),
                fn (*const Request, *Response) void => handler(req, res),
                else => @compileError("Unsupported handler signature"),
            }
        }
    };
    drogon_registerHandler(path, &Adapter.call);
}

const drogon_registerHandler = @extern(*const fn ([*:0]const u8, *const fn (*const Request, *Response) callconv(.c) void) callconv(.c) void, .{ .name = "drogon_registerHandler" });
const drogon_req_init = @extern(*const fn () callconv(.c) ?*Request, .{ .name = "drogon_req_init" });
const drogon_req_deinit = @extern(*const fn (*Request) callconv(.c) void, .{ .name = "drogon_req_deinit" });
const drogon_req_setMethod = @extern(*const fn (*Request, HttpMethod) callconv(.c) void, .{ .name = "drogon_req_setMethod" });
const drogon_req_setPath = @extern(*const fn (*Request, [*]const u8) callconv(.c) void, .{ .name = "drogon_req_setPath" });
const drogon_req_getRoutingParameter = @extern(*const fn (*const Request, usize, *usize) callconv(.c) ?[*]const u8, .{ .name = "drogon_req_getRoutingParameter" });
const drogon_res_setContentTypeCode = @extern(*const fn (*Response, ContentType) callconv(.c) void, .{ .name = "drogon_res_setContentTypeCode" });
const drogon_res_setBody = @extern(*const fn (*Response, [*]const u8, usize) callconv(.c) void, .{ .name = "drogon_res_setBody" });

pub const run = @extern(*const fn () callconv(.c) void, .{ .name = "drogon_run" });

const LogLevel = enum(c_int) { trace = 0, debug, info, want, err, fatal };

pub fn log(level: LogLevel, text: []const u8, comptime src: @import("std").lang.SourceLocation) void {
    drogon_log(level, text.ptr, text.len, src.file.ptr, @intCast(src.line));
}

const drogon_log = @extern(*const fn (LogLevel, [*]const u8, usize, [*:0]const u8, c_int) callconv(.c) void, .{ .name = "drogon_log" });

pub const HttpClient = opaque {
    pub fn init(origin: [*:0]const u8) !*HttpClient {
        return drogon_client_init(origin) orelse error.ClientInitFailed;
    }

    pub fn deinit(self: *HttpClient) void {
        return drogon_client_deinit(self);
    }
};

const drogon_client_init = @extern(*const fn ([*:0]const u8) callconv(.c) ?*HttpClient, .{ .name = "drogon_client_init" });
const drogon_client_deinit = @extern(*const fn (*HttpClient) callconv(.c) void, .{ .name = "drogon_client_deinit" });
