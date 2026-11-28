package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"strconv"

	"game-linux-setup/internal/gamekit"
)

func steamCLI(args []string) error {
	f := flag.NewFlagSet(args[0], flag.ContinueOnError)
	asJSON := f.Bool("json", false, "JSON")
	root := f.String("root", "", "diretório Steam adicional")
	binary := f.String("binary", "", "executável a inspecionar (somente leitura)")
	if e := f.Parse(args[1:]); e != nil {
		return e
	}
	roots := gamekit.SteamRoots()
	if *root != "" {
		roots = append(roots, *root)
	}
	games, warnings := gamekit.DiscoverGames(roots)
	for _, w := range warnings {
		fmt.Fprintln(os.Stderr, "Aviso:", w)
	}
	if args[0] == "games" {
		if f.NArg() != 0 {
			return fmt.Errorf("uso: games [--json] [--root PATH]")
		}
		if *asJSON {
			return json.NewEncoder(os.Stdout).Encode(games)
		}
		for _, g := range games {
			fmt.Printf("%s  %s  instalado=%t flatpak=%t\n", g.AppID, g.Name, g.Installed, g.Flatpak)
		}
		if len(games) == 0 {
			fmt.Println("Nenhum manifest encontrado nos diretórios Steam.")
		}
		return nil
	}
	if f.NArg() != 1 {
		return fmt.Errorf("uso: launch [--json] [--root PATH] [--binary PATH] APPID")
	}
	id := f.Arg(0)
	if _, e := strconv.ParseUint(id, 10, 64); e != nil {
		return fmt.Errorf("AppID inválido")
	}
	game := gamekit.SteamGame{AppID: id, Name: "Steam App " + id}
	if id == "287700" {
		game.Name = "METAL GEAR SOLID V: THE PHANTOM PAIN"
	}
	found := false
	for _, g := range games {
		if g.AppID == id {
			game = g
			found = true
			break
		}
	}
	rec := gamekit.Recommend(game, gamekit.Diagnose())
	if !found {
		rec.Notes = append(rec.Notes, "Jogo não encontrado localmente: cliente Steam/sandbox e instalação não verificados.")
		rec.Options = "%command%"
		rec.Measurement = "%command%"
	}
	if *binary != "" {
		info, e := gamekit.InspectBinary(*binary)
		if e != nil {
			return e
		}
		rec.Binary = info
		rec.Notes = append(rec.Notes, "Cabeçalho identifica formato/arquitetura; não determina gargalo nem versão ideal do Proton.")
	}
	if *asJSON {
		return json.NewEncoder(os.Stdout).Encode(rec)
	}
	fmt.Print(rec.String())
	return nil
}
