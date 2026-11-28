package main

import (
	"encoding/json"
	"fmt"
	"net/url"
	"os/exec"
	"strconv"
	"strings"

	"game-linux-setup/internal/gamekit"
	tea "github.com/charmbracelet/bubbletea"
	"github.com/charmbracelet/lipgloss"
)

// The TUI is a CLI client. Queries and mutations cross the same command boundary
// used by scripts, including validation, persistence and execution.
type appState struct {
	report   gamekit.Report
	profiles []gamekit.Profile
	games    []gamekit.SteamGame
	hydra    []gamekit.HydraGame
	metrics  []gamekit.SessionSummary
	warnings []string
}
type loadedMsg struct{ state appState }
type libraryMsg struct {
	kind, path string
	games      []gamekit.SteamGame
	hydra      []gamekit.HydraGame
	err        error
}
type resultMsg struct {
	output string
	err    error
	reload bool
}
type doneMsg struct{ err error }
type form struct {
	kind     string
	field    int
	values   []string
	labels   []string
	original string
}
type model struct {
	steamRoot, hydraDB          string
	cli                         string
	state                       appState
	tab, cursor, offset, height int
	loading                     bool
	detail                      string
	confirm                     []string
	editor                      *form
}

func (m model) query(args []string, dst any) error {
	c := exec.Command(m.cli, args...)
	var stderr strings.Builder
	c.Stderr = &stderr
	b, e := c.Output()
	if e != nil {
		return fmt.Errorf("%s: %s", args[0], strings.TrimSpace(stderr.String()))
	}
	if e = json.Unmarshal(b, dst); e != nil {
		return e
	}
	if warning := strings.TrimSpace(stderr.String()); warning != "" {
		return fmt.Errorf("%s", warning)
	}
	return nil
}
func (m model) refresh() tea.Cmd {
	return func() tea.Msg {
		s := appState{}
		steamArgs := []string{"games", "--json"}
		if m.steamRoot != "" {
			steamArgs = append(steamArgs, "--root", m.steamRoot)
		}
		hydraArgs := []string{"hydra", "--json"}
		if m.hydraDB != "" {
			hydraArgs = append(hydraArgs, "--db", m.hydraDB)
		}
		for _, q := range []struct {
			args []string
			dst  any
		}{{[]string{"doctor", "--json"}, &s.report}, {[]string{"profiles"}, &s.profiles}, {steamArgs, &s.games}, {hydraArgs, &s.hydra}, {[]string{"metrics", "--json"}, &s.metrics}} {
			if e := m.query(q.args, q.dst); e != nil {
				s.warnings = append(s.warnings, e.Error())
			}
		}
		return loadedMsg{s}
	}
}
func (m model) command(args []string, reload bool) tea.Cmd {
	return func() tea.Msg {
		b, e := exec.Command(m.cli, args...).CombinedOutput()
		return resultMsg{string(b), e, reload}
	}
}
func (m model) process(args []string) tea.Cmd {
	return tea.ExecProcess(exec.Command(m.cli, args...), func(e error) tea.Msg { return doneMsg{e} })
}
func (m model) Init() tea.Cmd { return m.refresh() }
func (m model) count() int {
	switch m.tab {
	case 1:
		return len(m.state.profiles)
	case 2:
		return len(m.state.games)
	case 3:
		return len(m.state.hydra)
	case 4:
		return len(m.state.metrics)
	}
	return 0
}
func (m *model) newProfile(p gamekit.Profile) {
	executable, arguments := "", ""
	if len(p.Command) > 0 {
		executable = p.Command[0]
		arguments = strings.Join(p.Command[1:], "\n")
	}
	m.editor = &form{kind: "profile", labels: []string{"Nome", "Executável ou runner (ex.: wine)", "Argumentos (um por linha; Enter adiciona linha)", "GameMode (true/false)", "HUD (true/false)", "Gamescope (true/false)", "FPS (0 = sem limite)"}, values: []string{p.Name, executable, arguments, strconv.FormatBool(p.GameMode), strconv.FormatBool(p.HUD), strconv.FormatBool(p.Gamescope), strconv.Itoa(p.FPS)}}
}
func (m model) saveForm() (tea.Cmd, error) {
	f := m.editor
	switch f.kind {
	case "profile":
		if strings.TrimSpace(f.values[0]) == "" {
			return nil, fmt.Errorf("informe o nome")
		}
		if f.original != "" && f.original != f.values[0] {
			return nil, fmt.Errorf("para renomear, crie outro perfil")
		}
		if strings.TrimSpace(f.values[1]) == "" {
			return nil, fmt.Errorf("informe o executável ou runner")
		}
		argv := []string{f.values[1]}
		if f.values[2] != "" {
			argv = append(argv, strings.Split(f.values[2], "\n")...)
		}
		args := []string{"add"}
		if f.original != "" {
			args = append(args, "--replace")
		}
		for i, key := range []string{"gamemode", "hud", "gamescope"} {
			if _, e := strconv.ParseBool(f.values[i+3]); e != nil {
				return nil, e
			}
			args = append(args, "--"+key+"="+f.values[i+3])
		}
		fps, e := strconv.Atoi(f.values[6])
		if e != nil || fps < 0 {
			return nil, fmt.Errorf("FPS inválido")
		}
		args = append(args, "--fps", strconv.Itoa(fps), f.values[0], "--")
		args = append(args, argv...)
		return m.command(args, true), nil
	case "local":
		return m.command([]string{"local", "--path", f.values[0], "--name", f.values[1], "--appid", f.values[2]}, false), nil
	case "steamroot":
		return func() tea.Msg {
			var games []gamekit.SteamGame
			e := m.query([]string{"games", "--json", "--root", f.values[0]}, &games)
			return libraryMsg{kind: f.kind, path: f.values[0], games: games, err: e}
		}, nil
	case "hydradb":
		return func() tea.Msg {
			var games []gamekit.HydraGame
			e := m.query([]string{"hydra", "--json", "--db", f.values[0]}, &games)
			return libraryMsg{kind: f.kind, path: f.values[0], hydra: games, err: e}
		}, nil
	}
	return nil, fmt.Errorf("formulário inválido")
}
func (m model) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	switch v := msg.(type) {
	case tea.WindowSizeMsg:
		m.height = v.Height
	case libraryMsg:
		m.loading = false
		if v.err != nil {
			m.detail = v.err.Error()
		} else {
			m.editor = nil
			m.cursor = 0
			if v.kind == "steamroot" {
				m.steamRoot = v.path
				m.state.games = v.games
			} else {
				m.hydraDB = v.path
				m.state.hydra = v.hydra
			}
			m.detail = "Biblioteca carregada."
		}
	case loadedMsg:
		m.state = v.state
		m.loading = false
		if m.cursor >= m.count() {
			m.cursor = 0
		}
	case resultMsg:
		m.loading = false
		m.detail = strings.TrimSpace(v.output)
		if m.detail == "" && v.err == nil {
			m.detail = "Alteração salva."
		}
		if len(m.confirm) > 0 {
			m.detail += "\n\nEnter confirma · Esc cancela"
		}
		if v.err != nil {
			m.confirm = nil
			m.detail += "\nErro: " + v.err.Error()
		} else {
			m.editor = nil
			if v.reload {
				m.loading = true
				return m, m.refresh()
			}
		}
	case doneMsg:
		if v.err != nil {
			m.detail = v.err.Error()
		} else {
			m.detail = "Execução concluída."
		}
		m.loading = true
		return m, m.refresh()
	case tea.KeyMsg:
		if v.String() == "ctrl+c" {
			return m, tea.Quit
		}
		if m.loading {
			return m, nil
		}
		if m.editor != nil {
			f := m.editor
			switch v.String() {
			case "esc":
				m.editor = nil
			case "tab", "down":
				f.field = (f.field + 1) % len(f.values)
			case "shift+tab", "up":
				f.field = (f.field + len(f.values) - 1) % len(f.values)
			case "enter":
				if f.kind == "profile" && f.field == 2 {
					f.values[2] += "\n"
				}
			case "ctrl+s":
				cmd, e := m.saveForm()
				if e != nil {
					m.detail = e.Error()
				} else {
					m.loading = true
					return m, cmd
				}
			case "backspace":
				r := []rune(f.values[f.field])
				if len(r) > 0 {
					f.values[f.field] = string(r[:len(r)-1])
				}
			case "ctrl+u":
				f.values[f.field] = ""
			default:
				if v.Type == tea.KeyRunes {
					f.values[f.field] += string(v.Runes)
				} else if v.Type == tea.KeySpace {
					f.values[f.field] += " "
				}
			}
			return m, nil
		}
		if len(m.confirm) > 0 {
			switch v.String() {
			case "esc":
				m.confirm = nil
				m.detail = "Cancelado."
			case "enter":
				args := m.confirm
				m.confirm = nil
				if args[0] == "setup" {
					return m, m.process(args)
				}
				m.loading = true
				return m, m.command(args, true)
			}
			return m, nil
		}
		switch v.String() {
		case "q":
			return m, tea.Quit
		case "tab", "right":
			m.tab = (m.tab + 1) % 6
			m.cursor = 0
			m.offset = 0
			m.detail = ""
		case "left":
			m.tab = (m.tab + 5) % 6
			m.cursor = 0
			m.offset = 0
			m.detail = ""
		case "up", "k":
			if m.cursor > 0 {
				m.cursor--
			}
		case "down", "j":
			if m.cursor < m.count()-1 {
				m.cursor++
			}
		case "pgdown":
			m.offset += 5
		case "pgup":
			m.offset -= 5
			if m.offset < 0 {
				m.offset = 0
			}
		case "r":
			m.loading = true
			return m, m.refresh()
		case "esc":
			m.detail = ""
			m.offset = 0
		case "n":
			m.newProfile(gamekit.Profile{GameMode: true})
		case "a":
			m.editor = &form{kind: "local", labels: []string{"Executável", "Nome", "AppID conhecido (opcional)"}, values: []string{"", "", ""}}
		case "b":
			if m.tab == 2 {
				m.editor = &form{kind: "steamroot", labels: []string{"Diretório Steam/SteamLibrary"}, values: []string{""}}
			} else if m.tab == 3 {
				m.editor = &form{kind: "hydradb", labels: []string{"Diretório hydra-db"}, values: []string{""}}
			}
		case "e":
			if m.tab == 1 && m.count() > 0 {
				m.newProfile(m.state.profiles[m.cursor])
				m.editor.original = m.state.profiles[m.cursor].Name
			}
		case "d":
			if m.tab == 1 && m.count() > 0 {
				p := m.state.profiles[m.cursor]
				m.confirm = []string{"remove", p.Name}
				m.detail = "Remover perfil " + p.Name + "? Enter confirma · Esc cancela"
			}
		case "v":
			if m.tab == 1 && m.count() > 0 {
				m.loading = true
				return m, m.command([]string{"play", "--dry-run", m.state.profiles[m.cursor].Name}, false)
			}
		case "i":
			if m.tab == 2 && m.count() > 0 {
				g := m.state.games[m.cursor]
				cmd := []string{"steam", "-applaunch", g.AppID}
				if g.Flatpak {
					cmd = []string{"flatpak", "run", "com.valvesoftware.Steam", "-applaunch", g.AppID}
				}
				m.newProfile(gamekit.Profile{Name: g.Name, Command: cmd})
				m.detail = "Launch options do jogo são configuradas no Steam; wrappers do cliente não otimizam o processo do jogo."
			}
			if m.tab == 3 && m.count() > 0 {
				g := m.state.hydra[m.cursor]
				if g.Shop != "steam" && g.Shop != "gog" && g.Shop != "custom" {
					m.detail = "Cadastre o comando do runner em Novo perfil."
				} else {
					m.newProfile(gamekit.Profile{Name: g.Title, Command: []string{"xdg-open", "hydralauncher://run?shop=" + url.QueryEscape(g.Shop) + "&objectId=" + url.QueryEscape(g.ObjectID)}})
					m.detail = "Launcher preserva runner/prefixo e opções do Hydra. Revise antes de salvar."
				}
			}
		case "enter":
			switch m.tab {
			case 1:
				if m.count() > 0 {
					return m, m.process([]string{"play", m.state.profiles[m.cursor].Name})
				}
			case 2:
				if m.count() > 0 {
					m.loading = true
					args := []string{"launch"}
					if m.steamRoot != "" {
						args = append(args, "--root", m.steamRoot)
					}
					args = append(args, m.state.games[m.cursor].AppID)
					return m, m.command(args, false)
				}
			case 3:
				if m.count() > 0 {
					g := m.state.hydra[m.cursor]
					m.loading = true
					return m, m.command([]string{"local", "--path", g.Executable, "--name", g.Title}, false)
				}
			case 4:
				if m.count() > 0 {
					m.loading = true
					return m, m.command([]string{"metrics", m.state.metrics[m.cursor].ID}, false)
				}
			case 5:
				m.confirm = []string{"setup", "--apply"}
				m.loading = true
				return m, m.command([]string{"setup"}, false)
			}
		}
	}
	return m, nil
}
func (m model) View() string {
	title := lipgloss.NewStyle().Bold(true).Foreground(lipgloss.Color("120"))
	tabs := []string{"Máquina", "Perfis", "Steam", "Hydra", "Métricas", "Setup"}
	tabs[m.tab] = "[" + tabs[m.tab] + "]"
	body := ""
	if m.editor != nil {
		body = "Editor · Tab muda campo · Ctrl+U limpa · Ctrl+S salva/executa · Esc cancela\n\n"
		for i, l := range m.editor.labels {
			mark := "  "
			if i == m.editor.field {
				mark = "› "
			}
			body += mark + l + ": " + m.editor.values[i] + "\n"
		}
	} else {
		switch m.tab {
		case 0:
			body = m.state.report.String()
		case 1:
			body = "n novo · e editar · d remover · v prévia · Enter jogar\n\n"
		case 2:
			body = "Enter analisar · i criar perfil de lançamento · b biblioteca extra\n\n"
		case 3:
			body = "Enter analisar · i criar perfil de lançamento · b banco personalizado\n\n"
		case 4:
			body = "Enter abre o resumo da sessão · r atualiza\n\n"
		case 5:
			body = "Enter mostra plano e pede confirmação para instalar."
		}
		start := m.cursor - 3
		if start < 0 {
			start = 0
		}
		end := start + 7
		if end > m.count() {
			end = m.count()
		}
		for i := start; i < end; i++ {
			mark := "  "
			if i == m.cursor {
				mark = "› "
			}
			switch m.tab {
			case 1:
				p := m.state.profiles[i]
				body += fmt.Sprintf("%s%s · GameMode:%t HUD:%t Gamescope:%t FPS:%d\n", mark, p.Name, p.GameMode, p.HUD, p.Gamescope, p.FPS)
			case 2:
				g := m.state.games[i]
				body += mark + g.Name + " [" + g.AppID + "]\n"
			case 3:
				g := m.state.hydra[i]
				body += mark + g.Title + "\n"
			case 4:
				s := m.state.metrics[i]
				name := s.ID
				if s.Game != "" {
					name = s.Game + " · " + s.Source
				}
				fps := "—"
				if s.AvgFPS != nil {
					fps = fmt.Sprintf("%.1f", *s.AvgFPS)
				}
				body += fmt.Sprintf("%s%s · %d amostras · %s fps · %s\n", mark, name, s.Samples, fps, s.Duration)
			}
		}
		if m.count() == 0 && m.tab >= 1 && m.tab <= 4 {
			if m.tab == 4 {
				body += "Nenhuma sessão. Rode: gamekit boost -- APP\n"
			} else {
				body += "Nenhum item. n cria perfil · a analisa executável local.\n"
			}
		}
	}
	if m.loading {
		body += "\nCarregando…"
	}
	if len(m.state.warnings) > 0 {
		body += "\n" + strings.Join(m.state.warnings, "\n")
	}
	if m.detail != "" {
		body += "\n\n" + m.detail
	}
	lines := strings.Split(body, "\n")
	available := m.height - 7
	if available < 3 {
		available = 3
	}
	offset := m.offset
	if offset > len(lines)-1 {
		offset = len(lines) - 1
	}
	if offset < 0 {
		offset = 0
	}
	end := offset + available
	if end > len(lines) {
		end = len(lines)
	}
	body = strings.Join(lines[offset:end], "\n")
	return title.Render("GAMEKIT / Gaming Control Center") + "\n\n" + strings.Join(tabs, "   ") + "\n\n" + body + "\n\nTab navega · n novo perfil · a jogo local · PgUp/PgDn rola · r atualiza · q sai\n"
}
