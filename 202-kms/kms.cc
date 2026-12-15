#include <cstdlib>
#include <print>
#include <random>
#include <string>
#include <vector>

#include <CLI/CLI.hpp>
#include <csv.hpp>
#include <nlohmann/json.hpp>

using namespace std;

struct Point {
  double x;
  double y;

  [[nodiscard]] constexpr double SqDist(const Point &other) const noexcept {
    const auto dx = x - other.x;
    const auto dy = y - other.y;

    return dx * dx + dy * dy;
  }

  [[nodiscard]] constexpr pair<size_t, double>
  Nearest(span<const Point> centroids) const noexcept {
    assert(!centroids.empty());

    size_t nearest = 0;
    auto mindist = SqDist(centroids[0]);

    for (size_t i = 1; i < centroids.size(); ++i) {
      const auto dist = SqDist(centroids[i]);

      if (dist < mindist) {
        nearest = i;
        mindist = dist;
      }
    }

    return {nearest, mindist};
  }

  friend void to_json(nlohmann::json &j, const Point &p) {
    j = {{"X", p.x}, {"Y", p.y}};
  }
};

vector<Point> LoadCsv(const string &filename) {
  csv::CSVReader reader(filename);
  vector<Point> points;

  for (const auto &row : reader) {
    points.emplace_back(row["Petal.Length"].get<double>(),
                        row["Petal.Width"].get<double>());
  }

  return points;
}

expected<vector<Point>, const char *> InitCentroidsRnd(span<const Point> points,
                                                       size_t k) {
  if (k == 0 || k > points.size())
    return unexpected("invalid number of clusters");

  mt19937 rng{random_device{}()};

  vector<Point> centroids;
  centroids.reserve(k);

  ranges::sample(points, back_inserter(centroids), k, rng);

  return centroids;
}

expected<vector<Point>, const char *> InitCentroidsPP(span<const Point> points,
                                                      size_t k) {
  if (k == 0 || k > points.size())
    return unexpected("invalid number of clusters");

  mt19937 rng{random_device{}()};
  uniform_int_distribution<size_t> first(0, points.size() - 1);

  vector<Point> centroids;
  centroids.reserve(k);
  centroids.push_back(points[first(rng)]);

  vector<double> weights(points.size(), numeric_limits<double>::infinity());

  while (centroids.size() < k) {
    double total = 0;

    for (auto &&[p, w] : views::zip(points, weights)) {
      w = min(w, p.SqDist(centroids.back()));
      total += w;
    }

    if (!isfinite(total)) return unexpected("invalid distance");

    if (total == 0) return unexpected("not enough distinct points");

    const auto target = uniform_real_distribution<double>(0, total)(rng);

    double cumulative = 0;
    const Point *selected = nullptr;

    for (auto &&[p, w] : views::zip(points, weights)) {
      if (w == 0) continue;

      selected = &p;
      cumulative += w;

      if (cumulative > target) break;
    }

    centroids.push_back(*selected);
  }

  return centroids;
}

constexpr pair<bool, double> Assign(span<const Point> points,
                                    span<const Point> centroids,
                                    span<size_t> labels) noexcept {
  assert(labels.size() == points.size());

  bool changed = false;
  double inertia = 0;

  for (auto &&[point, label] : views::zip(points, labels)) {
    const auto [j, dist] = point.Nearest(centroids);

    inertia += dist;

    if (label != j) {
      label = j;
      changed = true;
    }
  }

  return {changed, inertia};
}

constexpr void Update(span<const Point> points, span<Point> centroids,
                      span<const size_t> labels, span<Point> sums,
                      span<size_t> counts) noexcept {
  assert(points.size() == labels.size());
  assert(sums.size() == centroids.size());
  assert(counts.size() == centroids.size());

  ranges::fill(sums, Point{});
  ranges::fill(counts, 0);

  for (auto &&[p, j] : views::zip(points, labels)) {
    assert(j < centroids.size());

    sums[j].x += p.x;
    sums[j].y += p.y;
    ++counts[j];
  }

  for (auto &&[c, sum, count] : views::zip(centroids, sums, counts)) {
    if (!count) continue;

    c = {sum.x / count, sum.y / count};
  }
}

struct Args {
  string filename = "iris.csv";
  size_t k = 3;
  string method = "kmeans++";

  void Register(CLI::App &app) {
    app.add_option("--csv", filename)
        ->check(CLI::ExistingFile)
        ->capture_default_str();

    app.add_option("--k", k)->check(CLI::PositiveNumber)->capture_default_str();

    app.add_option("--init_centroids", method)
        ->check(CLI::IsMember({"random", "kmeans++"}))
        ->capture_default_str();
  }
};

int main(int argc, char *argv[]) {
  CLI::App app{"K-means clustering"};

  Args args;
  args.Register(app);

  CLI11_PARSE(app, argc, argv);

  const auto points = LoadCsv(args.filename);

  auto InitCentroids =
      args.method == "random" ? InitCentroidsRnd : InitCentroidsPP;

  auto result = InitCentroids(points, args.k);

  if (!result) {
    println(stderr, "{}", result.error());
    return EXIT_FAILURE;
  }

  auto &centroids = *result;

  vector<size_t> labels(points.size());

  vector<Point> sums(centroids.size());
  vector<size_t> counts(centroids.size());

  Assign(points, centroids, labels);

  constexpr int maxiter = 100;

  for (int i = 1; i <= maxiter; ++i) {
    Update(points, centroids, labels, sums, counts);

    const auto [changed, inertia] = Assign(points, centroids, labels);

    println(stderr, "Iteration {}: {:.4f}", i, inertia);

    if (!changed) {
      println(stderr, "Converged: {}", i);
      break;
    }
  }

  const nlohmann::json output{
      {"points", points},
      {"centroids", centroids},
      {"labels", labels},
  };

  println("{}", output.dump());

  return EXIT_SUCCESS;
}

#ifdef KMS_TESTS

static_assert(Point{1, 2}.SqDist({4, 6}) == 25);
static_assert(Point{1, 2}.SqDist({1, 2}) == 0);

consteval bool TestNearest() {
  constexpr Point centers[] = {{10, 10}, {2, 2}, {0, 0}};

  const auto [index, dist] = Point{1, 1}.Nearest(centers);

  return index == 1 && dist == 2;
}

consteval bool TestAssign() {
  constexpr Point points[] = {{1, 0}, {8, 0}};
  constexpr Point centers[] = {{0, 0}, {10, 0}};

  size_t labels[2]{};

  const auto first = Assign(points, centers, labels);
  const auto second = Assign(points, centers, labels);

  return first == pair{true, 5.0} && second == pair{false, 5.0} &&
         labels[0] == 0 && labels[1] == 1;
}

consteval bool TestUpdate() {
  constexpr Point points[] = {{1, 2}, {2, 4}};
  Point centers[] = {{0, 0}, {9, 9}};
  Point sums[2]{};
  size_t labels[2]{}, counts[2]{};

  Update(points, centers, labels, sums, counts);

  if (centers[0].x != 1.5 || centers[0].y != 3 || centers[1].x != 9 ||
      centers[1].y != 9)
    return false;

  labels[1] = 1;

  Update(points, centers, labels, sums, counts);

  return counts[0] == 1 && counts[1] == 1 && centers[0].x == 1 &&
         centers[0].y == 2 && centers[1].x == 2 && centers[1].y == 4;
}

static_assert(TestNearest());
static_assert(TestAssign());
static_assert(TestUpdate());

static_assert([] {
  constexpr Point points[] = {{1, 0}, {8, 0}};
  constexpr Point centroids[] = {{0, 0}, {10, 0}};

  size_t labels[2]{};

  const auto [changed, inertia] = Assign(points, centroids, labels);
  return changed && inertia == 5.0 && labels[0] == 0 && labels[1] == 1;
}());

#endif
