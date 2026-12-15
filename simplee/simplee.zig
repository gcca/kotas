const std = @import("std");

const oreo = @import("oreo");

pub fn main() void {
    oreo.add("/", index);
    oreo.add("/readyz", readyz);

    oreo.log(.info, "Starting...", @src());
    oreo.run();
}

fn index(req: *const oreo.Request, res: *oreo.Response) void {
    const userAgent = req.getHeader("user-agent") orelse "Unknown";
    oreo.logPrint(.info, @src(), "User-Agent = {s}", .{ userAgent });

    var writer = std.Io.Writer.Allocating.init(res.allocator);
    req.printTo(&writer.writer) catch return;
    oreo.log(.info, writer.writer.buffered(), @src());

    res.setBody("Index");
}

fn readyz(res: *oreo.Response) void {
    res.setBody("🍻");
}
