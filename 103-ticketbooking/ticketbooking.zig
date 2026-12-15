const drogon = @import("drogon");

pub fn main() void {
    drogon.registerHandler("/readyz", readyz);
    drogon.registerHandler("/event/{id}", eventId);
    drogon.log(.info, "Running...", @src());
    drogon.run();
}

fn readyz(res: *drogon.Response) void {
    res.setContentTypeCode(.text_plain);
    res.setBody("🍻");
}

fn eventId(req: *const drogon.Request, res: *drogon.Response) void {
    const creq = drogon.Request.init() catch {
        drogon.log(.err, "Client request failed", @src());
        res.setBody("Error");
        return;
    };
    defer creq.deinit();

    const client = drogon.HttpClient.init("http://example.com") catch {
        drogon.log(.err, "Connection failed", @src());
        res.setBody("Error");
        return;
    };
    defer client.deinit();

    creq.setMethod(.Get);
    creq.setPath("/db/query");

    const id = req.getRoutingParameter(0) orelse return;
    res.setBody(id);
}
