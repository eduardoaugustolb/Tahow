package gamekit

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
)

type Report struct {
	Distro  string
	Family  string
	Session string
	GPUs    []string
	Tools   map[string]bool
	Proton  []string
}

func Family(id, like string) string {
	for _, v := range strings.Fields(id + " " + like) {
		switch v {
		case "arch", "manjaro", "endeavouros":
			return "arch"
		case "ubuntu", "debian", "linuxmint", "pop":
			return "debian"
		case "fedora", "rhel", "centos":
			return "fedora"
		case "opensuse", "opensuse-tumbleweed", "suse":
			return "suse"
		}
	}
	return "unknown"
}
func Diagnose() Report {
	r := Report{Distro: "unknown", Session: os.Getenv("XDG_SESSION_TYPE"), Tools: map[string]bool{}}
	b, _ := os.ReadFile("/etc/os-release")
	values := map[string]string{}
	for _, l := range strings.Split(string(b), "\n") {
		k, v, ok := strings.Cut(l, "=")
		if ok {
			values[k] = strings.Trim(v, "\"'")
		}
	}
	r.Distro = values["PRETTY_NAME"]
	r.Family = Family(values["ID"], values["ID_LIKE"])
	for _, t := range []string{"gamemoderun", "gamemoded", "mangohud", "gamescope", "mangoapp", "steam", "vulkaninfo", "powerprofilesctl"} {
		_, e := exec.LookPath(t)
		r.Tools[t] = e == nil
	}
	cards, _ := filepath.Glob("/sys/class/drm/card[0-9]*/device/vendor")
	for _, p := range cards {
		b, e := os.ReadFile(p)
		if e == nil {
			vendor := strings.TrimSpace(string(b))
			names := map[string]string{"0x1002": "AMD", "0x10de": "NVIDIA", "0x8086": "Intel"}
			if n := names[vendor]; n != "" {
				vendor = n
			}
			r.GPUs = append(r.GPUs, vendor)
		}
	}
	home, _ := os.UserHomeDir()
	roots := []string{filepath.Join(home, ".steam/root"), filepath.Join(home, ".local/share/Steam"), filepath.Join(home, ".var/app/com.valvesoftware.Steam/data/Steam")}
	seen := map[string]bool{}
	for _, root := range roots {
		for _, pattern := range []string{"compatibilitytools.d/*", "steamapps/common/Proton*"} {
			paths, _ := filepath.Glob(filepath.Join(root, pattern))
			for _, p := range paths {
				real, e := filepath.EvalSymlinks(p)
				if e == nil && !seen[real] {
					seen[real] = true
					r.Proton = append(r.Proton, p)
				}
			}
		}
	}
	sort.Strings(r.Proton)
	return r
}
func (r Report) String() string {
	var b strings.Builder
	fmt.Fprintf(&b, "Distro: %s (%s)\nSessão: %s\nGPU: %s\n", r.Distro, r.Family, r.Session, strings.Join(r.GPUs, ", "))
	keys := []string{}
	for k := range r.Tools {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	for _, k := range keys {
		status := "ausente"
		if r.Tools[k] {
			status = "disponível"
		}
		fmt.Fprintf(&b, "  %-18s %s\n", k, status)
	}
	fmt.Fprintln(&b, "\nProton instalado:")
	for _, p := range r.Proton {
		fmt.Fprintln(&b, "  "+p)
	}
	if len(r.Proton) == 0 {
		fmt.Fprintln(&b, "  Nenhuma instalação encontrada nos diretórios padrão.")
	}
	return b.String()
}
func InstallPlan(r Report) ([]string, error) {
	packages := []string{}
	for _, t := range []string{"gamemoderun", "mangohud", "gamescope"} {
		if !r.Tools[t] {
			p := t
			if t == "gamemoderun" {
				p = "gamemode"
			}
			packages = append(packages, p)
		}
	}
	if len(packages) == 0 {
		return nil, nil
	}
	var cmd []string
	switch r.Family {
	case "arch":
		cmd = []string{"sudo", "pacman", "-S", "--needed"}
	case "debian":
		cmd = []string{"sudo", "apt-get", "install"}
	case "fedora":
		cmd = []string{"sudo", "dnf", "install"}
	case "suse":
		cmd = []string{"sudo", "zypper", "install"}
	default:
		return nil, errors.New("distro sem adaptador de instalação; instale GameMode, MangoHud e Gamescope manualmente")
	}
	return append(cmd, packages...), nil
}

type Profile struct {
	Name      string   `json:"name"`
	Command   []string `json:"command"`
	GameMode  bool     `json:"gamemode"`
	HUD       bool     `json:"hud"`
	Gamescope bool     `json:"gamescope"`
	FPS       int      `json:"fps,omitempty"`
}
type Config struct {
	Profiles []Profile `json:"profiles"`
}

func ConfigPath() (string, error) {
	d, e := os.UserConfigDir()
	return filepath.Join(d, "gamekit", "profiles.json"), e
}
func Load() (Config, error) {
	p, e := ConfigPath()
	if e != nil {
		return Config{}, e
	}
	b, e := os.ReadFile(p)
	if errors.Is(e, os.ErrNotExist) {
		return Config{}, nil
	}
	if e != nil {
		return Config{}, e
	}
	var c Config
	e = json.Unmarshal(b, &c)
	return c, e
}
func Save(c Config) error {
	p, e := ConfigPath()
	if e != nil {
		return e
	}
	if e = os.MkdirAll(filepath.Dir(p), 0700); e != nil {
		return e
	}
	b, e := json.MarshalIndent(c, "", "  ")
	if e != nil {
		return e
	}
	f, e := os.CreateTemp(filepath.Dir(p), "profiles-*.json")
	if e != nil {
		return e
	}
	defer os.Remove(f.Name())
	if e = f.Chmod(0600); e == nil {
		_, e = f.Write(b)
	}
	closeErr := f.Close()
	if e != nil {
		return e
	}
	if closeErr != nil {
		return closeErr
	}
	return os.Rename(f.Name(), p)
}
func Build(p Profile, tools map[string]bool) ([]string, error) {
	if len(p.Command) == 0 || p.Command[0] == "" {
		return nil, errors.New("comando vazio")
	}
	if p.FPS < 0 {
		return nil, errors.New("FPS deve ser >= 0")
	}
	cmd := append([]string{}, p.Command...)
	if p.HUD && !p.Gamescope {
		if !tools["mangohud"] {
			return nil, errors.New("instale mangohud")
		}
		cmd = append([]string{"mangohud"}, cmd...)
	}
	if p.Gamescope {
		if !tools["gamescope"] {
			return nil, errors.New("instale gamescope")
		}
		prefix := []string{"gamescope", "-f"}
		if p.HUD {
			if !tools["mangoapp"] {
				return nil, errors.New("Gamescope com HUD requer mangoapp")
			}
			prefix = append(prefix, "--mangoapp")
		}
		if p.FPS > 0 {
			prefix = append(prefix, "-r", fmt.Sprint(p.FPS))
		}
		cmd = append(append(prefix, "--"), cmd...)
	}
	if p.GameMode {
		if !tools["gamemoderun"] {
			return nil, errors.New("instale gamemode")
		}
		cmd = append([]string{"gamemoderun"}, cmd...)
	}
	return cmd, nil
}
func Execute(argv []string) error {
	if len(argv) == 0 {
		return nil
	}
	c := exec.Command(argv[0], argv[1:]...)
	c.Stdin = os.Stdin
	c.Stdout = os.Stdout
	c.Stderr = os.Stderr
	return c.Run()
}
func Display(argv []string) string {
	a := []string{}
	for _, s := range argv {
		a = append(a, "'"+strings.ReplaceAll(s, "'", "'\\''")+"'")
	}
	return strings.Join(a, " ")
}
