package gamekit

import (
	"debug/elf"
	"debug/pe"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"unicode"
)

// ParseVDF handles quoted/bare tokens, nested objects, escapes and comments.
type VDF map[string]any

func ParseVDF(s string) (VDF, error) {
	tokens := []string{}
	for i := 0; i < len(s); {
		if unicode.IsSpace(rune(s[i])) {
			i++
			continue
		}
		if i+1 < len(s) && s[i:i+2] == "//" {
			for i < len(s) && s[i] != '\n' {
				i++
			}
			continue
		}
		if s[i] == '{' || s[i] == '}' {
			tokens = append(tokens, string(s[i]))
			i++
			continue
		}
		if s[i] == '"' {
			i++
			var b strings.Builder
			closed := false
			for i < len(s) {
				c := s[i]
				i++
				if c == '"' {
					closed = true
					break
				}
				if c == '\\' && i < len(s) && (s[i] == '"' || s[i] == '\\') {
					c = s[i]
					i++
				}
				b.WriteByte(c)
			}
			if !closed {
				return nil, fmt.Errorf("VDF: string sem fechamento")
			}
			tokens = append(tokens, b.String())
			continue
		}
		start := i
		for i < len(s) && !unicode.IsSpace(rune(s[i])) && s[i] != '{' && s[i] != '}' {
			i++
		}
		tokens = append(tokens, s[start:i])
	}
	pos := 0
	var parse func(bool, int) (VDF, error)
	parse = func(nested bool, depth int) (VDF, error) {
		if depth > 64 {
			return nil, fmt.Errorf("VDF: nesting excessivo")
		}
		m := VDF{}
		for pos < len(tokens) {
			k := tokens[pos]
			pos++
			if k == "}" {
				if nested {
					return m, nil
				}
				return nil, fmt.Errorf("VDF: fechamento inesperado")
			}
			if k == "{" || pos == len(tokens) {
				return nil, fmt.Errorf("VDF: chave inválida")
			}
			v := tokens[pos]
			pos++
			if v == "{" {
				child, e := parse(true, depth+1)
				if e != nil {
					return nil, e
				}
				m[k] = child
			} else if v == "}" {
				return nil, fmt.Errorf("VDF: valor inválido")
			} else {
				m[k] = v
			}
		}
		if nested {
			return nil, fmt.Errorf("VDF: objeto sem fechamento")
		}
		return m, nil
	}
	return parse(false, 0)
}
func text(v VDF, k string) string { s, _ := v[k].(string); return s }
func object(v VDF, k string) VDF  { m, _ := v[k].(VDF); return m }

type SteamGame struct {
	Source    string `json:"source,omitempty"`
	AppID     string `json:"appid"`
	Name      string `json:"name"`
	Directory string `json:"directory,omitempty"`
	Flatpak   bool   `json:"flatpak"`
	Installed bool   `json:"installed"`
}

func SteamRoots() []string {
	h, _ := os.UserHomeDir()
	return []string{filepath.Join(h, ".steam/root"), filepath.Join(h, ".steam/steam"), filepath.Join(h, ".local/share/Steam"), filepath.Join(h, ".var/app/com.valvesoftware.Steam/data/Steam")}
}
func DiscoverGames(roots []string) ([]SteamGame, []string) {
	games := []SteamGame{}
	warnings := []string{}
	seen := map[string]bool{}
	for _, root := range roots {
		if _, e := os.Stat(root); e != nil {
			continue
		}
		libraries := []string{root}
		flatpak := strings.Contains(root, "com.valvesoftware.Steam")
		b, e := os.ReadFile(filepath.Join(root, "steamapps/libraryfolders.vdf"))
		if e == nil {
			v, e := ParseVDF(string(b))
			if e != nil {
				warnings = append(warnings, e.Error())
			} else {
				for _, entry := range object(v, "libraryfolders") {
					if m, ok := entry.(VDF); ok {
						if p := text(m, "path"); p != "" {
							libraries = append(libraries, p)
						}
					} else if p, ok := entry.(string); ok && filepath.IsAbs(p) {
						libraries = append(libraries, p)
					}
				}
			}
		}
		for _, lib := range libraries {
			manifests, _ := filepath.Glob(filepath.Join(lib, "steamapps/appmanifest_*.acf"))
			for _, path := range manifests {
				real, e := filepath.EvalSymlinks(path)
				if e != nil || seen[real] {
					continue
				}
				seen[real] = true
				b, e := os.ReadFile(path)
				if e != nil {
					warnings = append(warnings, e.Error())
					continue
				}
				v, e := ParseVDF(string(b))
				if e != nil {
					warnings = append(warnings, path+": "+e.Error())
					continue
				}
				a := object(v, "AppState")
				id, name, dir := text(a, "appid"), text(a, "name"), text(a, "installdir")
				if _, e := strconv.ParseUint(id, 10, 64); e != nil || name == "" {
					continue
				}
				if dir == "" || filepath.Base(dir) != dir || dir == "." || dir == ".." {
					warnings = append(warnings, path+": installdir inválido")
					continue
				}
				full := filepath.Join(lib, "steamapps/common", dir)
				st, e := os.Stat(full)
				games = append(games, SteamGame{AppID: id, Name: name, Directory: full, Flatpak: flatpak, Installed: e == nil && st.IsDir()})
			}
		}
	}
	sort.Slice(games, func(i, j int) bool { return games[i].Name < games[j].Name })
	return games, warnings
}

// InspectBinary reads executable headers only; it never executes game files.
func InspectBinary(path string) (string, error) {
	if f, e := elf.Open(path); e == nil {
		defer f.Close()
		return fmt.Sprintf("ELF %s %s (Linux)", f.Class, f.Machine), nil
	}
	if f, e := pe.Open(path); e == nil {
		defer f.Close()
		return fmt.Sprintf("PE machine=0x%x (Windows/Proton)", f.Machine), nil
	}
	return "", fmt.Errorf("binário não reconhecido como ELF/PE: %s", path)
}

type LaunchRecommendation struct {
	Game        SteamGame `json:"game"`
	Options     string    `json:"options"`
	Measurement string    `json:"measurement"`
	Basis       string    `json:"basis"`
	Notes       []string  `json:"notes"`
	Sources     []string  `json:"sources"`
	Binary      string    `json:"binary,omitempty"`
}

func Recommend(g SteamGame, r Report) LaunchRecommendation {
	rec := LaunchRecommendation{Game: g, Options: "%command%", Measurement: "%command%", Basis: "baseline adaptada à máquina; ganho ainda não medido", Sources: []string{"https://github.com/FeralInteractive/gamemode", "https://github.com/ValveSoftware/Proton"}, Notes: []string{"Compare FPS médio, 1% lows, frametime e temperatura na mesma cena; máximo desempenho exige medição por jogo.", "Gamescope, limites de FPS e flags de sincronização não são adicionados automaticamente.", "A escolha do Proton é feita em Propriedades > Compatibilidade, separadamente dos launch options."}}
	if !g.Flatpak {
		if r.Tools["gamemoderun"] {
			rec.Options = "gamemoderun %command%"
		} else {
			rec.Notes = append(rec.Notes, "GameMode não encontrado no host.")
		}
		rec.Measurement = rec.Options
		if r.Tools["mangohud"] {
			rec.Measurement = "mangohud " + rec.Options
		}
	} else {
		rec.Notes = append(rec.Notes, "Steam Flatpak: ferramentas do host não comprovam disponibilidade no sandbox; baseline sem wrappers.")
	}
	if g.AppID == "287700" {
		rec.Basis = "perfil MGSV + baseline adaptada à máquina; sem tweak específico validado"
		rec.Notes = append(rec.Notes, "METAL GEAR SOLID V: THE PHANTOM PAIN: não há boost específico validado neste catálogo; não desabilitar esync/fsync nem forçar WineD3D por padrão.")
		rec.Sources = append(rec.Sources, "https://store.steampowered.com/app/287700/")
	}
	return rec
}
func (rec LaunchRecommendation) String() string {
	var b strings.Builder
	fmt.Fprintf(&b, "%s [%s]\n\nLaunch options:\n%s\n\nMedição (opcional):\n%s\n\nBase: %s\n", rec.Game.Name, rec.Game.AppID, rec.Options, rec.Measurement, rec.Basis)
	if rec.Binary != "" {
		fmt.Fprintln(&b, "Binário:", rec.Binary)
	}
	for _, n := range rec.Notes {
		fmt.Fprintln(&b, "•", n)
	}
	if rec.Game.Source != "local" {
		fmt.Fprintln(&b, "\nCole em Steam > Propriedades > Geral > Opções de inicialização.")
	}
	return b.String()
}
