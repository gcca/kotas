use clap::{Parser, ValueEnum};
use rand::RngExt;
use rand::seq::index;
use serde::Serialize;
use std::error::Error;
use std::io;

fn main() -> Result<(), Box<dyn Error>> {
    let args = Args::parse();

    let points = load_csv(&args.csv)?;
    let k = args.k;

    if k == 0 || k > points.len() {
        return Err("invalid number of clusters".into());
    }

    let mut centroids = match args.init_centroids {
        InitCentroids::Rnd => init_centroids_rnd(&points, k),
        InitCentroids::PP => init_centroids_pp(&points, k)?,
    };
    let mut labels = vec![0; points.len()];

    let mut sums = vec![Point::default(); k];
    let mut counts = vec![0; k];

    assign(&points, &centroids, &mut labels);

    const MAX_ITER: usize = 100;

    for i in 1..=MAX_ITER {
        update(&points, &mut centroids, &labels, &mut sums, &mut counts);

        let (changed, inertia) = assign(&points, &centroids, &mut labels);

        eprintln!("Iteration {i}: {inertia:.4}");

        if !changed {
            break;
        }
    }

    let output = Output {
        points: &points,
        centroids: &centroids,
        labels: &labels,
    };

    serde_json::to_writer(io::stdout().lock(), &output)?;

    Ok(())
}

#[derive(Parser)]
struct Args {
    #[arg(long, default_value = "iris.csv")]
    csv: String,

    #[arg(long, default_value_t = 3)]
    k: usize,

    #[arg(long = "init_centroids", value_enum, default_value = "kmeans++")]
    init_centroids: InitCentroids,
}

#[derive(Clone, Copy, ValueEnum)]
enum InitCentroids {
    #[value(name = "random")]
    Rnd,

    #[value(name = "kmeans++")]
    PP,
}

#[derive(Debug, Clone, Copy, Default, Serialize)]
#[serde(rename_all = "UPPERCASE")]
struct Point {
    x: f64,
    y: f64,
}

#[derive(Serialize)]
struct Output<'a> {
    points: &'a [Point],
    centroids: &'a [Point],
    labels: &'a [usize],
}

fn load_csv(filename: &str) -> Result<Vec<Point>, Box<dyn Error>> {
    let mut reader = csv::Reader::from_path(filename)?;
    let mut points = Vec::new();

    for row in reader.records() {
        let row = row?;

        points.push(Point {
            x: row.get(3).ok_or("missing x column")?.parse()?,
            y: row.get(4).ok_or("missing y column")?.parse()?,
        });
    }

    Ok(points)
}

impl Point {
    fn sq_dist(&self, other: &Point) -> f64 {
        let dx = self.x - other.x;
        let dy = self.y - other.y;

        dx * dx + dy * dy
    }

    fn nearest(&self, centroids: &[Point]) -> (usize, f64) {
        centroids
            .iter()
            .enumerate()
            .map(|(i, c)| (i, self.sq_dist(c)))
            .min_by(|a, b| a.1.total_cmp(&b.1))
            .unwrap()
    }
}

fn init_centroids_rnd(points: &[Point], k: usize) -> Vec<Point> {
    let mut rng = rand::rng();

    index::sample(&mut rng, points.len(), k)
        .into_iter()
        .map(|i| points[i])
        .collect()
}

fn init_centroids_pp(points: &[Point], k: usize) -> Result<Vec<Point>, Box<dyn Error>> {
    let mut rng = rand::rng();
    let mut centroids = Vec::with_capacity(k);
    let mut distances = vec![f64::INFINITY; points.len()];

    centroids.push(points[rng.random_range(0..points.len())]);

    for i in 1..k {
        let mut total = 0.0;

        for (p, d) in points.iter().zip(&mut distances) {
            *d = d.min(p.sq_dist(&centroids[i - 1]));
            total += *d;
        }

        if total == 0.0 {
            return Err("not enough distinct points".into());
        }

        let r = rng.random::<f64>() * total;
        let mut cumulative = 0.0;

        for (j, &d) in distances.iter().enumerate() {
            cumulative += d;

            if r < cumulative {
                centroids.push(points[j]);
                break;
            }
        }
    }

    Ok(centroids)
}

fn assign(points: &[Point], centroids: &[Point], labels: &mut [usize]) -> (bool, f64) {
    let mut changed = false;
    let mut inertia = 0.0;

    for (p, label) in points.iter().zip(labels.iter_mut()) {
        let (j, dist) = p.nearest(centroids);

        inertia += dist;

        if *label != j {
            *label = j;
            changed = true;
        }
    }

    (changed, inertia)
}

fn update(
    points: &[Point],
    centroids: &mut [Point],
    labels: &[usize],
    sums: &mut [Point],
    counts: &mut [usize],
) {
    sums.fill(Point::default());
    counts.fill(0);

    for (p, &i) in points.iter().zip(labels) {
        sums[i].x += p.x;
        sums[i].y += p.y;
        counts[i] += 1;
    }

    for (i, c) in centroids.iter_mut().enumerate() {
        if counts[i] == 0 {
            continue;
        }

        let n = counts[i] as f64;

        c.x = sums[i].x / n;
        c.y = sums[i].y / n;
    }
}
