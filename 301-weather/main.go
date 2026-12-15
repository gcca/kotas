package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"time"
)

type City struct {
	Slug      string  `json:"slug"`
	Name      string  `json:"name"`
	Latitude  float64 `json:"latitude"`
	Longitude float64 `json:"longitude"`
}

type Result[T any] struct {
	Rows         []T    `json:"rows"`
	RowsAffected int64  `json:"rows_affected"`
	Error        string `json:"error"`
}

var client = &http.Client{
	Timeout: 5 * time.Second,
}

func main() {
	http.HandleFunc("GET /readyz", readyz)
	http.HandleFunc("GET /cities", cities)
	http.HandleFunc("POST /cities", createCity)
	http.HandleFunc("GET /cities/{slug}", city)
	http.HandleFunc("GET /cities/{slug}/weather", weather)

	log.Fatal(http.ListenAndServe(":8000", nil))
}

func readyz(w http.ResponseWriter, _ *http.Request) {
	io.WriteString(w, "🍻")
}

func cities(w http.ResponseWriter, r *http.Request) {
	const query = "SELECT slug, name, latitude, longitude FROM city ORDER BY slug"

	rows, err := queryCities(r.Context(), query)
	if err != nil {
		http.Error(w, "Query failed", http.StatusBadGateway)
		return
	}

	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(rows)
}

func city(w http.ResponseWriter, r *http.Request) {
	c, ok := getCity(w, r)
	if !ok {
		return
	}

	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(c)
}

func weather(w http.ResponseWriter, r *http.Request) {
	c, ok := getCity(w, r)
	if !ok {
		return
	}

	temp, err := temperature(r.Context(), c)
	if err != nil {
		http.Error(w, "Weather service failed", http.StatusBadGateway)
		return
	}

	result := struct {
		City        string  `json:"city"`
		Temperature float64 `json:"temperature_c"`
	}{
		City:        c.Name,
		Temperature: temp,
	}

	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(result)
}

func getCity(w http.ResponseWriter, r *http.Request) (City, bool) {
	const query = "SELECT slug, name, latitude, longitude FROM city WHERE slug = ?"

	rows, err := queryCities(r.Context(), query, r.PathValue("slug"))
	if err != nil {
		http.Error(w, "Query failed", http.StatusBadGateway)
		return City{}, false
	}

	if len(rows) == 0 {
		http.NotFound(w, r)
		return City{}, false
	}

	return rows[0], true
}

func rqlite[T any](ctx context.Context, path, query string, args ...any) (Result[T], error) {
	const endpoint = "http://localhost:4001/db/"

	statement := append([]any{query}, args...)

	body, err := json.Marshal([][]any{statement})
	if err != nil {
		return Result[T]{}, err
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint+path, bytes.NewReader(body))
	if err != nil {
		return Result[T]{}, err
	}

	req.Header.Set("Content-Type", "application/json")

	resp, err := client.Do(req)
	if err != nil {
		return Result[T]{}, err
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return Result[T]{}, errors.New(resp.Status)
	}

	var response struct {
		Results []Result[T] `json:"results"`
	}

	if err := json.NewDecoder(resp.Body).Decode(&response); err != nil {
		return Result[T]{}, err
	}

	if len(response.Results) == 0 {
		return Result[T]{}, errors.New("missing result")
	}

	result := response.Results[0]

	if result.Error != "" {
		return Result[T]{}, errors.New(result.Error)
	}

	return result, nil
}

func queryCities(ctx context.Context, query string, args ...any) ([]City, error) {
	result, err := rqlite[City](ctx, "query?associative", query, args...)
	return result.Rows, err
}

func temperature(ctx context.Context, c City) (float64, error) {
	const endpoint = "https://api.open-meteo.com/v1/forecast?latitude=%f&longitude=%f&current=temperature_2m"

	url := fmt.Sprintf(endpoint, c.Latitude, c.Longitude)

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return 0, err
	}

	resp, err := client.Do(req)
	if err != nil {
		return 0, err
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return 0, errors.New(resp.Status)
	}

	var result struct {
		Current struct {
			Temperature *float64 `json:"temperature_2m"`
		} `json:"current"`
	}

	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return 0, err
	}

	if result.Current.Temperature == nil {
		return 0, errors.New("missing temperature")
	}

	return *result.Current.Temperature, nil
}

func createCity(w http.ResponseWriter, r *http.Request) {
	var c City

	if err := json.NewDecoder(r.Body).Decode(&c); err != nil {
		http.Error(w, "Invalid JSON", http.StatusBadRequest)
		return
	}

	if c.Slug == "" || c.Name == "" {
		http.Error(w, "Missing slug or name", http.StatusBadRequest)
		return
	}

	const query = `
    INSERT INTO city (slug, name, latitude, longitude)
    VALUES (?, ?, ?, ?)
    ON CONFLICT (slug) DO NOTHING
  `

	affected, err := execute(r.Context(), query, c.Slug, c.Name, c.Latitude, c.Longitude)
	if err != nil {
		http.Error(w, "Insert failed", http.StatusBadGateway)
		return
	}

	if affected == 0 {
		http.Error(w, "City allready exists", http.StatusConflict)
		return
	}

	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusCreated)
	json.NewEncoder(w).Encode(c)
}

func execute(ctx context.Context, query string, args ...any) (int64, error) {
	result, err := rqlite[struct{}](ctx, "execute", query, args...)
	return result.RowsAffected, err
}
