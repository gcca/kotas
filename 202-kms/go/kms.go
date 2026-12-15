package main

import (
	"encoding/csv"
	"encoding/json"
	"flag"
	"fmt"
	"math/rand/v2"
	"os"
	"strconv"
)

func main() {
	parseArgs()

	points, err := loadCsv(Args.CsvName)
	if err != nil {
		panic(err)
	}

	k := Args.K

	if k <= 0 || k > len(points) {
		fmt.Fprintln(os.Stderr, "Invalid number of clusters")
		os.Exit(1)
	}

	centroids := Args.InitCentroids(points, k)

	labels := make([]int, len(points))

	const maxIter = 100

	sums := make([]Point, len(centroids))
	counts := make([]int, len(centroids))

	assign(points, centroids, labels)

	for i := range maxIter {
		update(points, centroids, labels, sums, counts)

		changed, inertia := assign(points, centroids, labels)

		fmt.Fprintf(os.Stderr, "Iteration %d: %.4f\n", i+1, inertia)

		if !changed {
			fmt.Fprintln(os.Stderr, "Converged:", i+1)
			break
		}
	}

	err = json.NewEncoder(os.Stdout).Encode(map[string]any{
		"points":    points,
		"centroids": centroids,
		"labels":    labels,
	})
	if err != nil {
		panic(err)
	}
}

type Point struct {
	X, Y float64
}

func loadCsv(filename string) ([]Point, error) {
	file, err := os.Open(filename)
	if err != nil {
		return nil, err
	}
	defer file.Close()

	rows, err := csv.NewReader(file).ReadAll()
	if err != nil {
		return nil, err
	}

	if len(rows) < 2 || len(rows[0]) < 5 {
		return nil, fmt.Errorf("invalid CSV dimensions")
	}

	points := make([]Point, len(rows)-1)

	for i, row := range rows[1:] {
		x, err := strconv.ParseFloat(row[3], 64)
		if err != nil {
			return nil, err
		}

		y, err := strconv.ParseFloat(row[4], 64)
		if err != nil {
			return nil, err
		}

		points[i] = Point{x, y}
	}

	return points, nil
}

func (p Point) SqDist(q Point) float64 {
	dx := p.X - q.X
	dy := p.Y - q.Y

	return dx*dx + dy*dy
}

func initCentroidsRnd(points []Point, k int) []Point {
	indices := rand.Perm(len(points))
	centroids := make([]Point, k)

	for i := range k {
		centroids[i] = points[indices[i]]
	}

	return centroids
}

func initCentroidsKPp(points []Point, k int) []Point {
	centroids := make([]Point, k)
	distances := make([]float64, len(points))

	for i, p := range points {
		distances[i] = p.SqDist(centroids[0])
	}

	centroids[0] = points[rand.IntN(len(points))]

	for i := 1; i < k; i++ {
		var total float64

		for j, p := range points {
			distances[j] = min(distances[j], p.SqDist(centroids[i-1]))
			total += distances[j]
		}

		if total == 0 {
			panic("not enough distinct points")
		}

		r := rand.Float64() * total

		var cumulative float64

		for j, d := range distances {
			cumulative += d

			if r < cumulative {
				centroids[i] = points[j]
				break
			}
		}
	}

	return centroids
}

func (p Point) Nearest(centroids []Point) (int, float64) {
	nearest := 0
	minDist := p.SqDist(centroids[0])

	for i := 1; i < len(centroids); i++ {
		dist := p.SqDist(centroids[i])

		if dist < minDist {
			minDist = dist
			nearest = i
		}
	}

	return nearest, minDist
}

func assign(points, centroids []Point, labels []int) (bool, float64) {
	var inertia float64
	changed := false

	for i, p := range points {
		j, dist := p.Nearest(centroids)

		inertia += dist

		if labels[i] != j {
			labels[i] = j
			changed = true
		}
	}

	return changed, inertia
}

func update(points, centroids []Point, labels []int, sums []Point, counts []int) {
	clear(sums)
	clear(counts)

	for i, p := range points {
		j := labels[i]

		sums[j].X += p.X
		sums[j].Y += p.Y
		counts[j]++
	}

	for j := range centroids {
		if counts[j] == 0 {
			continue
		}

		n := float64(counts[j])

		centroids[j] = Point{
			X: sums[j].X / n,
			Y: sums[j].Y / n,
		}
	}
}

var Args = struct {
	InitCentroids func([]Point, int) []Point
	CsvName       string
	K             int
}{
	InitCentroids: initCentroidsKPp,
	CsvName:       "iris.csv",
	K:             3,
}

func parseArgs() {
	flag.Func("init_centroids", "random or kmeans++ (default \"kmeans++\")", func(s string) error {
		switch s {
		case "random":
			Args.InitCentroids = initCentroidsRnd
		case "kmeans++":
			Args.InitCentroids = initCentroidsKPp
		default:
			return fmt.Errorf("invalid initialization method: %s", s)
		}

		return nil
	})
	flag.StringVar(&Args.CsvName, "csv", Args.CsvName, "CSV path")
	flag.IntVar(&Args.K, "k", Args.K, "k value")
	flag.Parse()
}
