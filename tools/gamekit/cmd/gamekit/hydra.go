package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"game-linux-setup/internal/gamekit"
	"os"
)

func hydraCLI(args []string) error {
	f := flag.NewFlagSet("hydra", flag.ContinueOnError)
	db := f.String("db", "", "caminho do diretório hydra-db")
	asJSON := f.Bool("json", false, "JSON")
	if e := f.Parse(args); e != nil {
		return e
	}
	if f.NArg() != 0 {
		return fmt.Errorf("uso: hydra [--db PATH] [--json]")
	}
	paths := gamekit.HydraPaths()
	if *db != "" {
		paths = []string{*db}
		if _, e := os.Stat(*db); e != nil {
			return e
		}
	}
	games, warnings := gamekit.DiscoverHydra(paths)
	for _, w := range warnings {
		fmt.Fprintln(os.Stderr, "Aviso:", w)
	}
	if *asJSON {
		return json.NewEncoder(os.Stdout).Encode(games)
	}
	for _, g := range games {
		fmt.Println(g.String())
	}
	if len(games) == 0 {
		fmt.Println("Nenhum jogo Hydra com executável cadastrado encontrado. Use --db PATH ou local --path EXECUTÁVEL.")
	}
	return nil
}
func localCLI(args []string) error {
	f := flag.NewFlagSet("local", flag.ContinueOnError)
	path := f.String("path", "", "executável do jogo")
	name := f.String("name", "", "nome do jogo")
	id := f.String("appid", "", "AppID Steam conhecido (opcional)")
	asJSON := f.Bool("json", false, "JSON")
	if e := f.Parse(args); e != nil {
		return e
	}
	if *path == "" || f.NArg() != 0 {
		return fmt.Errorf("uso: local --path EXECUTÁVEL [--name NOME] [--appid ID] [--json]")
	}
	rec, e := gamekit.LocalRecommendation(*path, *name, *id, gamekit.Diagnose())
	if e != nil {
		return e
	}
	if *asJSON {
		return json.NewEncoder(os.Stdout).Encode(rec)
	}
	fmt.Print(rec.String())
	fmt.Println("No Hydra, prefira os toggles GameMode/MangoHud do launcher; não cole o template Steam sem verificar sua sintaxe.")
	return nil
}
