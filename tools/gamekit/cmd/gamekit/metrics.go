package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"strings"

	"game-linux-setup/internal/gamekit"
	tea "github.com/charmbracelet/bubbletea"
	"github.com/charmbracelet/lipgloss"
)

func metricsCLI(args []string) error {
	f := flag.NewFlagSet("metrics", flag.ContinueOnError)
	asJSON := f.Bool("json", false, "JSON")
	last := f.Bool("last", false, "resumo da sessão mais recente")
	if err := f.Parse(args); err != nil {
		return err
	}
	if f.NArg() > 1 {
		return fmt.Errorf("uso: metrics [--json] [-last] [list|SESSÃO]")
	}

	sessions, err := gamekit.ListSessionSummaries()
	if err != nil {
		return err
	}
	if *asJSON {
		return json.NewEncoder(os.Stdout).Encode(sessions)
	}
	if *last {
		if len(sessions) == 0 {
			fmt.Println("nenhuma sessão gravada ainda (rode um jogo com: gamekit boost -- APP)")
			return nil
		}
		return gamekit.FormatSession(os.Stdout, sessions[0].ID)
	}
	if f.NArg() == 1 {
		if f.Arg(0) == "list" {
			gamekit.FormatSessionList(os.Stdout, sessions)
			return nil
		}
		return gamekit.FormatSession(os.Stdout, f.Arg(0))
	}

	_, err = tea.NewProgram(newMetricsModel(), tea.WithAltScreen()).Run()
	return err
}

type metricsMode int

const (
	metricsList metricsMode = iota
	metricsDetail
)

var (
	mTitleStyle = lipgloss.NewStyle().Bold(true).Foreground(lipgloss.Color("212")).MarginBottom(1)
	mSelStyle   = lipgloss.NewStyle().Foreground(lipgloss.Color("212")).Bold(true)
	mNormStyle  = lipgloss.NewStyle().Foreground(lipgloss.Color("252"))
	mDimStyle   = lipgloss.NewStyle().Foreground(lipgloss.Color("245"))
	mBarStyle   = lipgloss.NewStyle().Foreground(lipgloss.Color("86"))
	mHeadStyle  = lipgloss.NewStyle().Foreground(lipgloss.Color("213")).Bold(true)
)

type metricsModel struct {
	mode     metricsMode
	sessions []gamekit.SessionSummary
	cursor   int
	id       string
	samples  []gamekit.Sample
	meta     gamekit.SessionMeta
	err      error
}

func newMetricsModel() metricsModel {
	sessions, err := gamekit.ListSessionSummaries()
	return metricsModel{mode: metricsList, sessions: sessions, err: err}
}

func (m metricsModel) Init() tea.Cmd { return nil }

func (m metricsModel) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	switch v := msg.(type) {
	case tea.KeyMsg:
		switch v.String() {
		case "ctrl+c", "q":
			return m, tea.Quit
		case "esc":
			m.mode = metricsList
			return m, nil
		case "up", "k":
			if m.mode == metricsList && m.cursor > 0 {
				m.cursor--
			}
		case "down", "j":
			if m.mode == metricsList && m.cursor < len(m.sessions)-1 {
				m.cursor++
			}
		case "enter":
			if m.mode == metricsList && len(m.sessions) > 0 {
				m.id = m.sessions[m.cursor].ID
				m.samples, m.err = gamekit.ReadSession(m.id)
				if meta, err := gamekit.ReadSessionMeta(m.id); err == nil {
					m.meta = meta
				}
				m.mode = metricsDetail
			}
		}
	}
	return m, nil
}

func (m metricsModel) View() string {
	if m.err != nil {
		return fmt.Sprintf("erro: %v\n", m.err)
	}
	if m.mode == metricsDetail {
		return m.detailView()
	}
	return m.listView()
}

func (m metricsModel) listView() string {
	var b strings.Builder
	b.WriteString(mTitleStyle.Render("▲ gamekit metrics"))
	b.WriteString("\n\n")
	if len(m.sessions) == 0 {
		b.WriteString(mDimStyle.Render("nenhuma sessão gravada ainda (rode um jogo com: gamekit boost -- APP)\n"))
	}
	for i, s := range m.sessions {
		label := s.ID
		if s.Game != "" {
			label = s.Game + " · " + s.Source
		}
		fps, gpu := "—", "—"
		if s.AvgFPS != nil {
			fps = fmt.Sprintf("%.1f", *s.AvgFPS)
		}
		if s.AvgGPU != nil {
			gpu = fmt.Sprintf("%.0f%%", *s.AvgGPU)
		}
		line := fmt.Sprintf(" %-30s %6d amostras  fps %6s  gpu %5s  %s", label, s.Samples, fps, gpu, s.Duration)
		if i == m.cursor {
			b.WriteString(mSelStyle.Render("▸ " + line))
		} else {
			b.WriteString(mNormStyle.Render("  " + line))
		}
		b.WriteString("\n")
	}
	b.WriteString("\n" + mDimStyle.Render("↑/↓ navega · enter abre · q sai"))
	b.WriteString("\n")
	return b.String()
}

func (m metricsModel) detailView() string {
	var b strings.Builder
	label := m.id
	if m.meta.Game != "" {
		label = m.meta.Game + " · " + m.meta.Source
	}
	b.WriteString(mTitleStyle.Render("▲ " + label))
	b.WriteString("\n")
	b.WriteString(mDimStyle.Render(fmt.Sprintf("%d amostras · %s\n\n", len(m.samples), gamekit.SessionDuration(m.samples))))
	for _, s := range gamekit.SampleSeries(m.samples) {
		if len(s.Values) == 0 {
			continue
		}
		med, min, max := gamekit.Stats(s.Values)
		fmt.Fprintf(&b, " %-10s med %7.1f%s  min %7.1f  max %7.1f  %s\n",
			mHeadStyle.Render(s.Label), med, s.Unit, min, max,
			mBarStyle.Render(gamekit.Sparkline(s.Values, 50)))
	}
	if fts := frametimes(m.samples); len(fts) > 10 {
		p95 := gamekit.Percentile(fts, 0.95)
		if p95 > 0 {
			fmt.Fprintf(&b, "\n frametime p95: %.1f ms (≈ %.0f fps no pior 5%%)\n", p95, 1000/p95)
		}
	}
	b.WriteString("\n" + mDimStyle.Render("esc volta · q sai"))
	b.WriteString("\n")
	return b.String()
}

func frametimes(samples []gamekit.Sample) []float64 {
	var out []float64
	for _, s := range samples {
		if s.Frametime != nil {
			out = append(out, *s.Frametime)
		}
	}
	return out
}
