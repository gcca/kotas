//go:build ignore

package main

import (
	"encoding/json"
	"fmt"
	"os"
)

type Person struct {
	Name string `json:"name"`
	Age int `json:"age"`
}

func main() {
	data, err := os.ReadFile("input.json")
	if err != nil {
		panic(err)
	}

	var person Person
	err = json.Unmarshal(data, &person);
	if err != nil {
		panic(err)
	}
	
	fmt.Println(person);
}
