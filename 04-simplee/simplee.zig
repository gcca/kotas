const std = @import("std");
const oreo = @import("oreo");

pub fn main() void {
    oreo.add("/", index);
    oreo.add("/readyz", readyz);
    oreo.add("/custom", custom);
    oreo.add("/optional", optional);
    oreo.add("/status", status);

    oreo.log(@src(), .info, "Starting...", .{});
    oreo.run(8000);
}

fn index(req: *const oreo.Request, res: *oreo.Response) void {
    const userAgent = req.getHeader("user-agent") orelse "Unknown";
    oreo.log(@src(), .info, "User-Agent = {s}", .{userAgent});

    oreo.log(@src(), .info, "{s}", .{req.printTo(res.allocator)});

    res.body = "Index";
}

fn readyz(res: *oreo.Response) void {
    res.body = "🍻";
}

fn custom(res: *oreo.Response) void {
    res.addHeader("Content-Type", "application/json");
    res.body = "{\"name\":\"custom\",\"print\":12345}";
}

fn optional(req: *const oreo.Request, res: *oreo.Response) void {
    const len = req.getOptionalParameterAs(u64, "len") catch {
        res.status = .bad_request;
        res.body = "Invalid parameter (len: int)";
        return;
    } orelse 99;

    res.printBody("Response: len={d}", .{len}) catch {
        res.body = "Internal Error";
        return;
    };
}

fn status(req: *const oreo.Request, res: *oreo.Response) void {
    const s = req.getOptionalParameter("s") orelse "200";

    res.status = std.StaticStringMap(std.http.Status).initComptime(.{
        .{ "200", .ok },
        .{ "201", .created },
        .{ "400", .bad_request },
        .{ "404", .not_found },
        .{ "500", .internal_server_error },
    }).get(s) orelse .bad_request;

    res.body = "Finish";
}
