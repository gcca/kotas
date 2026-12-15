const std = @import("std");

pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    const args = try Args.parse(init.minimal.args);
    const points = try loadCsv(init.io, allocator, args.csv);

    var seed: u64 = undefined;
    init.io.random(std.mem.asBytes(&seed));

    var prng = std.Random.DefaultPrng.init(seed);

    const centroids = switch (args.method) {
        .rnd => try initCentroidsRnd(allocator, prng.random(), points, args.k),
        .pp => try initCentroidsPP(allocator, prng.random(), points, args.k),
    };
    const labels = try allocator.alloc(usize, points.len);
    @memset(labels, centroids.len);

    const sums = try allocator.alloc(Point, centroids.len);
    const counts = try allocator.alloc(usize, centroids.len);

    _ = assign(points, centroids, labels);

    const maxiter = 100;

    for (0..maxiter) |i| {
        update(points, centroids, labels, sums, counts);

        const changed, const inertia = assign(points, centroids, labels);

        std.debug.print("Iteration {d}: {d:.4}\n", .{ i + 1, inertia });

        if (!changed) {
            std.debug.print("Converged: {d}\n", .{i + 1});
            break;
        }
    } else {
        return error.IterationLimitExceeded;
    }

    var buffer: [4096]u8 = undefined;
    var stdout = std.Io.File.stdout().writer(init.io, &buffer);
    const out = &stdout.interface;

    try std.json.Stringify.value(.{ .points = points, .centroids = centroids, .labels = labels }, .{}, out);

    try out.writeByte('\n');
    try out.flush();
}

const Args = struct {
    csv: []const u8 = "iris.csv",
    k: usize = 3,
    method: enum { rnd, pp } = .pp,

    fn parse(argv: std.process.Args) !Args {
        var it = argv.iterate();
        _ = it.skip();

        var args: Args = .{};

        while (it.next()) |arg| {
            if (std.mem.eql(u8, arg, "--csv")) {
                args.csv = it.next() orelse return error.MissingValue;
            } else if (std.mem.eql(u8, arg, "--k")) {
                const value = it.next() orelse return error.MissingValue;

                args.k = std.fmt.parseInt(usize, value, 10) catch return error.InvalidK;

                if (args.k == 0) return error.InvalidK;
            } else if (std.mem.eql(u8, arg, "--init_centroids")) {
                const value = it.next() orelse return error.MissingValue;

                args.method = if (std.mem.eql(u8, value, "random")) .rnd else if (std.mem.eql(u8, value, "kmeans++")) .pp else return error.InvalidMethod;
            } else return error.UnknownArgument;
        }

        return args;
    }
};

const Point = struct {
    x: f64,
    y: f64,

    fn sqDist(self: Point, other: Point) f64 {
        const dx = self.x - other.x;
        const dy = self.y - other.y;

        return dx * dx + dy * dy;
    }

    fn nearest(self: Point, centroids: []const Point) struct { usize, f64 } {
        std.debug.assert(centroids.len > 0);

        var index: usize = 0;
        var mindist = self.sqDist(centroids[0]);

        for (centroids[1..], 1..) |c, i| {
            const dist = self.sqDist(c);

            if (dist < mindist) {
                index = i;
                mindist = dist;
            }
        }

        return .{ index, mindist };
    }

    pub fn jsonStringify(self: Point, jw: *std.json.Stringify) !void {
        try jw.write(.{ .X = self.x, .Y = self.y });
    }
};

fn loadCsv(io: std.Io, allocator: std.mem.Allocator, path: []const u8) ![]Point {
    const data = try std.Io.Dir.cwd().readFileAlloc(io, path, allocator, .limited(1024 * 1024));
    defer allocator.free(data);

    var points: std.ArrayList(Point) = .empty;
    errdefer points.deinit(allocator);

    var rows = std.mem.tokenizeAny(u8, data, "\r\n");
    _ = rows.next() orelse return error.EmptyCsv;

    while (rows.next()) |row| {
        var fields = std.mem.splitScalar(u8, row, ',');

        for (0..3) |_|
            _ = fields.next() orelse return error.InvalidRow;

        try points.append(allocator, .{
            .x = try std.fmt.parseFloat(f64, fields.next() orelse return error.InvalidRow),
            .y = try std.fmt.parseFloat(f64, fields.next() orelse return error.InvalidRow),
        });
    }

    return points.toOwnedSlice(allocator);
}

fn initCentroidsRnd(allocator: std.mem.Allocator, random: std.Random, points: []const Point, k: usize) ![]Point {
    if (k == 0 or k > points.len) return error.InvalidK;

    const centroids = try allocator.dupe(Point, points[0..k]);

    for (points[k..], k..) |point, i| {
        const j = random.uintLessThan(usize, i + 1);

        if (j < k) centroids[j] = point;
    }

    return centroids;
}

fn initCentroidsPP(allocator: std.mem.Allocator, random: std.Random, points: []const Point, k: usize) ![]Point {
    if (k == 0 or k > points.len) return error.InvalidK;

    const centroids = try allocator.alloc(Point, k);
    errdefer allocator.free(centroids);

    centroids[0] = points[random.uintLessThan(usize, points.len)];
    if (k == 1) return centroids;

    const weights = try allocator.alloc(f64, points.len);
    defer allocator.free(weights);

    @memset(weights, std.math.inf(f64));

    for (centroids[1..], 1..) |*next, i| {
        var total: f64 = 0;

        for (points, weights) |p, *w| {
            w.* = @min(w.*, p.sqDist(centroids[i - 1]));
            total += w.*;
        }

        if (!std.math.isFinite(total)) return error.InvalidDistance;
        if (total == 0) return error.NotEnoughDistinctPoints;

        const target = random.float(f64) * total;
        var cumulative: f64 = 0;

        for (points, weights) |p, w| {
            if (w == 0) continue;

            next.* = p;
            cumulative += w;

            if (cumulative > target) break;
        }
    }

    return centroids;
}

fn assign(points: []const Point, centroids: []const Point, labels: []usize) struct { bool, f64 } {
    var changed = false;
    var inertia: f64 = 0;

    for (points, labels) |p, *label| {
        const j, const dist = p.nearest(centroids);

        inertia += dist;

        if (label.* != j) {
            label.* = j;
            changed = true;
        }
    }

    return .{ changed, inertia };
}

fn update(points: []const Point, centroids: []Point, labels: []const usize, sums: []Point, counts: []usize) void {
    @memset(sums, .{ .x = 0, .y = 0 });
    @memset(counts, 0);

    for (points, labels) |p, j| {
        sums[j].x += p.x;
        sums[j].y += p.y;
        counts[j] += 1;
    }

    for (centroids, sums, counts) |*c, sum, count| {
        if (count == 0) continue;

        const n: f64 = @floatFromInt(count);

        c.* = .{ .x = sum.x / n, .y = sum.y / n };
    }
}

test "Point.sqDist" {
    const a = Point{ .x = 0, .y = 0 };
    const b = Point{ .x = 3, .y = 4 };

    try std.testing.expectEqual(@as(f64, 25), a.sqDist(b));
    try std.testing.expectEqual(a.sqDist(b), b.sqDist(a));
    try std.testing.expectEqual(@as(f64, 0), a.sqDist(a));
}

test "Point.nearest" {
    const p = Point{ .x = 1, .y = 1 };

    const index, const dist = p.nearest(&.{
        .{ .x = 10, .y = 10 },
        .{ .x = 2, .y = 2 },
        .{ .x = 0, .y = 0 },
    });

    try std.testing.expectEqual(1, index);
    try std.testing.expectEqual(2.0, dist);
}

test "assign" {
    const points = [_]Point{
        .{ .x = 1, .y = 0 },
        .{ .x = 8, .y = 0 },
    };

    const centroids = [_]Point{
        .{ .x = 0, .y = 0 },
        .{ .x = 10, .y = 0 },
    };

    var labels = [_]usize{ 0, 0 };

    const changed, const inertia = assign(&points, &centroids, &labels);

    try std.testing.expect(changed);
    try std.testing.expectEqualSlices(usize, &.{ 0, 1 }, &labels);
    try std.testing.expectEqual(5.0, inertia);

    const again, _ = assign(&points, &centroids, &labels);

    try std.testing.expect(!again);
}

test "update reuses buffers and preserves empty clusters" {
    const points = [_]Point{
        .{ .x = 1, .y = 2 },
        .{ .x = 2, .y = 4 },
    };

    var centroids = [_]Point{ points[0], .{ .x = 9, .y = 9 } };
    var sums: [2]Point = undefined;
    var counts: [2]usize = undefined;

    for (0..2) |_| {
        update(&points, &centroids, &.{ 0, 0 }, &sums, &counts);

        try std.testing.expectEqualSlices(usize, &.{ 2, 0 }, &counts);
        try std.testing.expectEqual(Point{ .x = 1.5, .y = 3 }, centroids[0]);
        try std.testing.expectEqual(Point{ .x = 9, .y = 9 }, centroids[1]);
    }
}

test "duplicate points" {
    var prng = std.Random.DefaultPrng.init(42);

    const p = Point{ .x = 1, .y = 2 };

    try std.testing.expectError(
        error.NotEnoughDistinctPoints,
        initCentroidsPP(std.testing.allocator, prng.random(), &.{ p, p }, 2),
    );
}
