package gamekit

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"github.com/syndtr/goleveldb/leveldb"
	"github.com/syndtr/goleveldb/leveldb/opt"
	"github.com/syndtr/goleveldb/leveldb/util"
)

type HydraGame struct {
	Title         string `json:"title"`
	ObjectID      string `json:"objectId"`
	Shop          string `json:"shop"`
	Executable    string `json:"executablePath"`
	WinePrefix    string `json:"winePrefixPath"`
	Proton        string `json:"protonPath"`
	LaunchOptions string `json:"launchOptions"`
	GameMode      bool   `json:"autoRunGamemode"`
	HUD           bool   `json:"autoRunMangohud"`
	Deleted       bool   `json:"isDeleted"`
	Available     bool   `json:"available"`
}

func HydraPaths() []string {
	d, e := os.UserConfigDir()
	if e != nil {
		return nil
	}
	return []string{filepath.Join(d, "hydralauncher/hydra-db"), filepath.Join(d, "Hydra/hydra-db"), filepath.Join(d, "hydra/hydra-db")}
}
func DiscoverHydra(paths []string) ([]HydraGame, []string) {
	games := []HydraGame{}
	warnings := []string{}
	seenDB := map[string]bool{}
	seenGames := map[string]bool{}
	for _, path := range paths {
		if _, e := os.Stat(path); e != nil {
			continue
		}
		real, e := filepath.EvalSymlinks(path)
		if e != nil || seenDB[real] {
			continue
		}
		seenDB[real] = true
		db, e := leveldb.OpenFile(real, &opt.Options{ReadOnly: true, ErrorIfMissing: true})
		if e != nil {
			warnings = append(warnings, fmt.Sprintf("Hydra %s: %v; feche o Hydra antes de tentar novamente", path, e))
			continue
		}
		it := db.NewIterator(util.BytesPrefix([]byte("!games!")), nil)
		for it.Next() {
			var g HydraGame
			if e := json.Unmarshal(it.Value(), &g); e != nil {
				warnings = append(warnings, "registro de jogo Hydra inválido")
				continue
			}
			if g.Deleted || g.Executable == "" {
				continue
			}
			key := g.Shop + ":" + g.ObjectID + ":" + g.Executable
			if seenGames[key] {
				continue
			}
			seenGames[key] = true
			st, e := os.Stat(g.Executable)
			g.Available = e == nil && st.Mode().IsRegular()
			games = append(games, g)
		}
		if e := it.Error(); e != nil {
			warnings = append(warnings, e.Error())
		}
		it.Release()
		db.Close()
	}
	sort.Slice(games, func(i, j int) bool { return games[i].Title < games[j].Title })
	return games, warnings
}
func LocalRecommendation(path, name, appID string, r Report) (LaunchRecommendation, error) {
	full, e := filepath.Abs(path)
	if e != nil {
		return LaunchRecommendation{}, e
	}
	st, e := os.Stat(full)
	if e != nil {
		return LaunchRecommendation{}, e
	}
	if !st.Mode().IsRegular() {
		return LaunchRecommendation{}, fmt.Errorf("informe o executável do jogo, não uma pasta")
	}
	info, e := InspectBinary(full)
	if e != nil {
		return LaunchRecommendation{}, e
	}
	if name == "" {
		name = filepath.Base(full)
	}
	rec := Recommend(SteamGame{AppID: appID, Name: name, Directory: filepath.Dir(full), Installed: true, Source: "local"}, r)
	rec.Binary = info
	rec.Notes[2] = "Preserve o runner Wine/Proton e o prefixo configurados no launcher; formato do binário não determina o melhor runner."
	rec.Notes = append(rec.Notes, "Origem local/Hydra. %command% é um template do processo do jogo; não é um argumento do executável.", "Identidade por nome/caminho não é comprovada; informe --appid apenas se conhecer o ID Steam correto.")
	if strings.HasPrefix(info, "PE") {
		rec.Notes = append(rec.Notes, "Windows: use o Wine/Proton e prefixo do launcher; não execute o .exe diretamente nem troque o prefixo por padrão.")
	} else {
		rec.Notes = append(rec.Notes, "Linux nativo: o perfil pode usar o executável diretamente.")
	}
	return rec, nil
}
func (g HydraGame) String() string {
	return fmt.Sprintf("%s [%s:%s]\nExecutável: %s\nDisponível: %t\nPrefixo Wine: %s\nProton: %s\nOpções atuais: %s\nGameMode Hydra: %t · MangoHud Hydra: %t\n", g.Title, g.Shop, g.ObjectID, g.Executable, g.Available, g.WinePrefix, g.Proton, g.LaunchOptions, g.GameMode, g.HUD)
}
