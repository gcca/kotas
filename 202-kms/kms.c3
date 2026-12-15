module kms;

import std::io, std::io::file, std::math, std::math::random;

fn int main(String[] argv)
{
  if (argv.len == 2 && argv[1] == "--help")
  {
    io::printn("Usage: kms [--csv iris.csv] [--k 3] [--init_centroids random|kmeans++]");
    return 0;
  }
  if (catch err = run(argv))
  {
    io::eprintfn("kms: %s", err);
    return 1;
  }
  return 0;
}

fn void? run(String[] argv)
{
  Args args = parse_args(argv)!;
  Point[] points = load_csv(args.csv)!;
  if (args.k <= 0 || args.k > points.len) return INVALID_K~;
  Point[] centroids = mem::talloc_array(Point, args.k);
  switch (args.method)
  {
    case RANDOM: init_random(points, centroids);
    case PLUS_PLUS: init_pp(points, centroids)!;
  }

  sz[] labels = mem::talloc_array(sz, points.len);
  labels[..] = -1;
  Point[] sums = mem::talloc_array(Point, args.k);
  sz[] counts = mem::talloc_array(sz, args.k);
  (void)assign(points, centroids, labels);

  for (int i = 1; i <= 100; i++)
  {
    update(points, centroids, labels, sums, counts);
    Assignment result = assign(points, centroids, labels);
    if (!math::is_finite(result.inertia)) return INVALID_DISTANCE~;
    io::eprintfn("Iteration %d: %.4f", i, result.inertia);
    if (!result.changed)
    {
      io::eprintfn("Converged: %d", i);
      return write_json(points, centroids, labels);
    }
  }
  return ITERATION_LIMIT~;
}

excuse INVALID_ARGUMENT, MISSING_VALUE, INVALID_K, INVALID_METHOD, INVALID_CSV,
       INVALID_DISTANCE, NOT_ENOUGH_DISTINCT_POINTS, ITERATION_LIMIT;

enum Method { RANDOM, PLUS_PLUS }

struct Args
{
  String csv;
  int k;
  Method method;
}

fn Args? parse_args(String[] argv)
{
  Args args = { .csv = "iris.csv", .k = 3, .method = PLUS_PLUS };
  for (sz i = 1; i < argv.len; i += 2)
  {
    if (i + 1 >= argv.len) return MISSING_VALUE~;
    String value = argv[i + 1];
    switch (argv[i])
    {
      case "--csv": args.csv = value;
      case "--k":
        args.k = value.to_int() ?? 0;
        if (args.k <= 0) return INVALID_K~;
      case "--init_centroids":
        switch (value)
        {
          case "random": args.method = RANDOM;
          case "kmeans++": args.method = PLUS_PLUS;
          default: return INVALID_METHOD~;
        }
      default: return INVALID_ARGUMENT~;
    }
  }
  return args;
}

struct Point
{
  double x, y;
}

struct Match
{
  sz index;
  double distance;
}

fn double Point.sq_dist(self, Point other)
{
  double dx = self.x - other.x;
  double dy = self.y - other.y;
  return dx * dx + dy * dy;
}

fn Match Point.nearest(self, Point[] centroids)
{
  assert(centroids.len > 0);
  Match best = { 0, self.sq_dist(centroids[0]) };
  for (sz i = 1; i < centroids.len; i++)
  {
    double distance = self.sq_dist(centroids[i]);
    if (distance < best.distance) best = { i, distance };
  }
  return best;
}

fn Point[]? load_csv(String path)
{
  String data = (String)file::load_temp(path)!;
  String[] rows = data.tsplit("\n", 0, true);
  if (rows.len < 2 || rows.len - 1 > int::max) return INVALID_CSV~;

  Point[] points = mem::talloc_array(Point, rows.len - 1);
  foreach (i, row : rows[1..])
  {
    Splitter fields = row.tokenize_all(",");
    for (int j = 0; j < 3; j++) (void)fields.next()!;
    String x = fields.next()!;
    String y = fields.next()!;
    points[i] = { x.trim().to_double()!, y.trim().to_double()! };
    if (!math::is_finite(points[i].x) || !math::is_finite(points[i].y)) return INVALID_CSV~;
  }
  return points;
}

fn void init_random(Point[] points, Point[] centroids)
{
  centroids[..] = points[:centroids.len];
  for (sz i = centroids.len; i < points.len; i++)
  {
    int j = random::rand((int)(i + 1));
    if (j < centroids.len) centroids[j] = points[i];
  }
}

fn void? init_pp(Point[] points, Point[] centroids)
{
  centroids[0] = points[random::rand((int)points.len)];
  if (centroids.len == 1) return;

  double[] weights = mem::talloc_array(double, points.len);
  weights[..] = double::max;
  for (sz i = 1; i < centroids.len; i++)
  {
    double total = 0;
    foreach (j, p : points)
    {
      double d = p.sq_dist(centroids[i - 1]);
      if (d < weights[j]) weights[j] = d;
      total += weights[j];
    }
    if (!math::is_finite(total)) return INVALID_DISTANCE~;
    if (total == 0) return NOT_ENOUGH_DISTINCT_POINTS~;

    double target = random::rnd() * total;
    double cumulative = 0;
    foreach (j, weight : weights)
    {
      if (weight == 0) continue;
      centroids[i] = points[j];
      cumulative += weight;
      if (cumulative > target) break;
    }
  }
}

struct Assignment
{
  bool changed;
  double inertia;
}

fn Assignment assign(Point[] points, Point[] centroids, sz[] labels)
{
  assert(points.len == labels.len);
  Assignment result;
  foreach (i, p : points)
  {
    Match best = p.nearest(centroids);
    result.inertia += best.distance;
    if (labels[i] != best.index)
    {
      labels[i] = best.index;
      result.changed = true;
    }
  }
  return result;
}

fn void update(Point[] points, Point[] centroids, sz[] labels, Point[] sums, sz[] counts)
{
  assert(points.len == labels.len);
  assert(centroids.len == sums.len && sums.len == counts.len);
  sums[..] = (Point){};
  counts[..] = 0;
  foreach (i, p : points)
  {
    sz j = labels[i];
    sums[j].x += p.x;
    sums[j].y += p.y;
    counts[j]++;
  }
  foreach (i, n : counts)
  {
    if (!n) continue;
    centroids[i] = { sums[i].x / (double)n, sums[i].y / (double)n };
  }
}

fn void? write_json(Point[] points, Point[] centroids, sz[] labels)
{
  io::printf("{\"points\":[")!;
  write_points(points)!;
  io::printf("],\"centroids\":[")!;
  write_points(centroids)!;
  io::printf("],\"labels\":[")!;
  foreach (i, label : labels)
  {
    if (i) io::printf(",")!;
    io::printf("%d", label)!;
  }
  io::printfn("]}")!;
}

fn void? write_points(Point[] points)
{
  foreach (i, p : points)
  {
    if (i) io::printf(",")!;
    io::printf("{\"X\":%.17g,\"Y\":%.17g}", p.x, p.y)!;
  }
}

fn void test_nearest() @test
{
  Point p = { 1, 1 };
  Point[3] centroids = { { 10, 10 }, { 2, 2 }, { 0, 0 } };
  Match best = p.nearest(centroids[..]);
  assert(best.index == 1 && best.distance == 2);
}

fn void test_assign() @test
{
  Point[2] points = { { 1, 0 }, { 8, 0 } };
  Point[2] centroids = { { 0, 0 }, { 10, 0 } };
  sz[2] labels;
  Assignment result = assign(points[..], centroids[..], labels[..]);
  assert(result.changed && result.inertia == 5);
  assert(labels[0] == 0 && labels[1] == 1);
  result = assign(points[..], centroids[..], labels[..]);
  assert(!result.changed && result.inertia == 5);
}

fn void test_update() @test
{
  Point[2] points = { { 1, 2 }, { 2, 4 } };
  Point[2] centroids = { { 0, 0 }, { 9, 9 } };
  sz[2] labels, counts;
  Point[2] sums;
  for (int i = 0; i < 2; i++)
  {
    update(points[..], centroids[..], labels[..], sums[..], counts[..]);
    assert(counts[0] == 2 && counts[1] == 0);
    assert(centroids[0].x == 1.5 && centroids[0].y == 3);
    assert(centroids[1].x == 9 && centroids[1].y == 9);
  }
}

fn void test_duplicate_points() @test
{
  Point[2] points = { { 1, 2 }, { 1, 2 } };
  Point[2] centroids;
  fault err = @catch(init_pp(points[..], centroids[..]));
  assert(err == NOT_ENOUGH_DISTINCT_POINTS);
}
