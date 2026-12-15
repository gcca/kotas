package main

import (
	_ "embed"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/url"
	"time"
)

import (
	"github.com/cbroglie/mustache"
)

func main() {
	http.HandleFunc("GET /readyz", readyz)
	http.HandleFunc("GET /today", today)
	http.HandleFunc("GET /xi", xi)

	http.HandleFunc("GET /todo", todoIndex)
	http.HandleFunc("GET /todo/list", todoList)

	fmt.Println("Starting...")
	log.Fatal(http.ListenAndServe(":8000", nil))
}

//go:embed poo
var portrait string

func readyz(res http.ResponseWriter, _ *http.Request) {
	dbres, err := http.Get("http://localhost:4001/readyz")

	if err != nil {
		return
	}

	defer dbres.Body.Close()

	body, err := io.ReadAll(dbres.Body)

	if err != nil {
		return
	}

	fmt.Println(string(body))
	
	io.WriteString(res, "🍻")
}

func today(res http.ResponseWriter, _ *http.Request) {
	now := time.Now()
	year, month, today := now.Date()

	first := time.Date(year, month, 1, 0, 0, 0, 0, now.Location())
	days := first.AddDate(0, 1, -1).Day()
	offset := int(first.Weekday())

	fmt.Fprintf(res, "        %s %d\n\n", month, year)
	fmt.Fprintln(res, " Su  Mo  Tu  We  Th  Fr  Sa")

	for range offset {
		fmt.Fprint(res, "    ")
	}

	for day := 1; day < today; day++ {
		fmt.Fprintf(res, " %2d ", day)

		if (offset+day)%7 == 0 {
			fmt.Fprintln(res)
		}
	}

	fmt.Fprintf(res, "[%2d]", today)
	if (offset+today)%7 == 0 {
		fmt.Fprintln(res)
	}

	for day := today + 1; day <= days; day++ {
		fmt.Fprintf(res, " %2d ", day)

		if (offset+day)%7 == 0 {
			fmt.Fprintln(res)
		}
	}

	fmt.Fprintln(res)
}

func xi(res http.ResponseWriter, _ *http.Request) {
	res.Header().Set("Content-Type", "text/plain; charset=utf-8")
	io.WriteString(res, portrait)
}

//go:embed tmplt/index.mustache
var todoTmpltIndex string

func todoIndex(res http.ResponseWriter, _ *http.Request) {
	s, _ := mustache.Render(todoTmpltIndex)

	io.WriteString(res, s)
}

//go:embed tmplt/list.mustache
var todoTmpltList string

func todoList(res http.ResponseWriter, req *http.Request) {
	var client = &http.Client{
		Timeout: 5 * time.Second,
	}

	query := url.Values{}
	query.Set("q", "SELECT title FROM todo LIMIT 50")

	endpoint := "http://localhost:4001/db/query?" + query.Encode()

	dbreq, err := http.NewRequestWithContext(req.Context(), http.MethodGet, endpoint, nil)

	if err != nil {
		http.Error(res, err.Error(), http.StatusInternalServerError)
		return
	}

	dbres, err := client.Do(dbreq)

	if err != nil {
		http.Error(res, "Service unavailable", http.StatusBadGateway)
		return
	}

	defer dbres.Body.Close()

	if dbres.StatusCode != http.StatusOK {
		http.Error(res, "Service request failed", http.StatusBadGateway)
	}

	var result struct {
		Results []struct {
			Values [][]string `json:"values"`
			Error  string     `json:"error"`
		} `json:"results"`
	}

	if err := json.NewDecoder(dbres.Body).Decode(&result); err != nil {
		http.Error(res, "Invalid result", http.StatusBadGateway)
		return
	}

	if len(result.Results) == 0 || result.Results[0].Error != "" {
		http.Error(res, "Query failed", http.StatusBadGateway)
		return
	}

	var todos []string
	for _, row := range result.Results[0].Values {
		if len(row) > 0 {
			todos = append(todos, row[0])
		}
	}

	s, err := mustache.Render(todoTmpltList, map[string]any{
		"todos": todos,
	})

	if err != nil {
		http.Error(res, err.Error(), http.StatusInternalServerError)
		return
	}

	res.Header().Set("Content-Type", "text/html; charset=utf-8")
	io.WriteString(res, s)
}
