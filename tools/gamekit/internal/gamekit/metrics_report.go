package gamekit

// Relatórios das sessões de métricas: tabela, resumo textual e helpers
// usados também pela TUI.

import (
	"fmt"
	"io"
	"math"
	"time"
)

// SessionSummary é o resumo de uma sessão, usado pela CLI (--json) e TUI.
type SessionSummary struct {
	ID       string   `json:"id"`
	Game     string   `json:"game,omitempty"`
	Source   string   `json:"source,omitempty"`
	Samples  int      `json:"samples"`
	Duration string   `json:"duration,omitempty"`
	AvgFPS   *float64 `json:"avg_fps,omitempty"`
	AvgGPU   *float64 `json:"avg_gpu_pct,omitempty"`
}

// ListSessionSummaries lê todas as sessões e calcula o resumo.
func ListSessionSummaries() ([]SessionSummary, error) {
	ids, err := ListSessions()
	if err != nil {
		return nil, err
	}
	out := make([]SessionSummary, 0, len(ids))
	for _, id := range ids {
		s := SessionSummary{ID: id}
		if m, err := ReadSessionMeta(id); err == nil {
			s.Game, s.Source = m.Game, m.Source
		}
		samples, err := ReadSession(id)
		if err != nil {
			continue
		}
		s.Samples = len(samples)
		s.Duration = SessionDuration(samples)
		if v, ok := average(samples, func(x Sample) *float64 { return x.Fps }); ok {
			s.AvgFPS = &v
		}
		if v, ok := average(samples, func(x Sample) *float64 { return x.GpuUtil }); ok {
			s.AvgGPU = &v
		}
		out = append(out, s)
	}
	return out, nil
}

// SessionDuration devolve a duração aproximada entre a primeira e a última amostra.
func SessionDuration(samples []Sample) string {
	if len(samples) < 2 {
		return ""
	}
	return (time.Duration(samples[len(samples)-1].Ts-samples[0].Ts) * time.Microsecond).Round(time.Second).String()
}

// FormatSessionList escreve a tabela de sessões (pipe-friendly).
func FormatSessionList(w io.Writer, sessions []SessionSummary) {
	if len(sessions) == 0 {
		fmt.Fprintln(w, "nenhuma sessão gravada ainda (rode um jogo com: gamekit boost -- APP)")
		return
	}
	fmt.Fprintf(w, "%-30s %8s %10s %10s %10s\n", "SESSÃO", "AMOSTRAS", "DURAÇÃO", "FPS MÉD", "GPU MÉD")
	for _, s := range sessions {
		name := s.ID
		if s.Game != "" {
			name = s.Game + " (" + s.Source + ")"
		}
		fps, gpu := "—", "—"
		if s.AvgFPS != nil {
			fps = fmt.Sprintf("%.1f", *s.AvgFPS)
		}
		if s.AvgGPU != nil {
			gpu = fmt.Sprintf("%.0f%%", *s.AvgGPU)
		}
		fmt.Fprintf(w, "%-30s %8d %10s %10s %10s\n", name, s.Samples, s.Duration, fps, gpu)
	}
}

// MetricSeries é uma série nomeada extraída das amostras.
type MetricSeries struct {
	Label  string
	Unit   string
	Values []float64
}

func seriesValues(samples []Sample, get func(Sample) *float64) []float64 {
	var out []float64
	for _, s := range samples {
		if v := get(s); v != nil {
			out = append(out, *v)
		}
	}
	return out
}

// SampleSeries devolve todas as séries conhecidas, na ordem de exibição.
func SampleSeries(samples []Sample) []MetricSeries {
	return []MetricSeries{
		{"FPS", "", seriesValues(samples, func(a Sample) *float64 { return a.Fps })},
		{"Frametime", " ms", seriesValues(samples, func(a Sample) *float64 { return a.Frametime })},
		{"GPU util", "%", seriesValues(samples, func(a Sample) *float64 { return a.GpuUtil })},
		{"GPU freq", " MHz", seriesValues(samples, func(a Sample) *float64 { return a.GpuFreq })},
		{"GPU temp", " °C", seriesValues(samples, func(a Sample) *float64 { return a.GpuTemp })},
		{"GPU power", " W", seriesValues(samples, func(a Sample) *float64 { return a.GpuPower })},
		{"CPU freq", " MHz", seriesValues(samples, func(a Sample) *float64 { return a.CpuFreq })},
		{"CPU temp", " °C", seriesValues(samples, func(a Sample) *float64 { return a.CpuTemp })},
	}
}

// FormatSession escreve o resumo textual de uma sessão.
func FormatSession(w io.Writer, id string) error {
	samples, err := ReadSession(id)
	if err != nil {
		return err
	}
	if len(samples) == 0 {
		fmt.Fprintf(w, "sessão %s vazia ou inexistente\n", id)
		return nil
	}
	fmt.Fprintf(w, "Sessão %s — %d amostras", id, len(samples))
	if d := SessionDuration(samples); d != "" {
		fmt.Fprintf(w, " — %s de duração", d)
	}
	fmt.Fprintln(w)
	for _, s := range SampleSeries(samples) {
		if len(s.Values) == 0 {
			continue
		}
		med, min, max := Stats(s.Values)
		fmt.Fprintf(w, "  %-10s med %6.1f%s  min %6.1f  max %6.1f  %s\n",
			s.Label, med, s.Unit, min, max, Sparkline(s.Values, 60))
	}
	if fts := seriesValues(samples, func(a Sample) *float64 { return a.Frametime }); len(fts) > 10 {
		p95 := Percentile(fts, 0.95)
		if p95 > 0 {
			fmt.Fprintf(w, "  %-10s p95 = %.1f ms (≈ %.0f fps no pior 5%%)\n", "Frametime", p95, 1000/p95)
		}
	}
	return nil
}

// Stats devolve média, mínimo e máximo.
func Stats(v []float64) (avg, min, max float64) {
	if len(v) == 0 {
		return 0, 0, 0
	}
	min, max = math.MaxFloat64, -math.MaxFloat64
	var sum float64
	for _, x := range v {
		sum += x
		if x < min {
			min = x
		}
		if x > max {
			max = x
		}
	}
	return sum / float64(len(v)), min, max
}

// Percentile usa ordenação simples (séries pequenas, leitura interativa).
func Percentile(v []float64, p float64) float64 {
	if len(v) == 0 {
		return 0
	}
	s := append([]float64(nil), v...)
	for i := 1; i < len(s); i++ {
		for j := i; j > 0 && s[j] < s[j-1]; j-- {
			s[j], s[j-1] = s[j-1], s[j]
		}
	}
	idx := int(p * float64(len(s)-1))
	if idx < 0 {
		idx = 0
	}
	if idx >= len(s) {
		idx = len(s) - 1
	}
	return s[idx]
}

// Sparkline desenha a série em blocos unicode.
func Sparkline(vals []float64, width int) string {
	if len(vals) == 0 || width <= 0 {
		return ""
	}
	runes := []rune("▁▂▃▄▅▆▇█")
	step := float64(len(vals)) / float64(width)
	out := make([]rune, 0, width)
	_, min, max := Stats(vals)
	for i := 0; i < width; i++ {
		idx := int(float64(i) * step)
		if idx >= len(vals) {
			idx = len(vals) - 1
		}
		norm := 0.0
		if max > min {
			norm = (vals[idx] - min) / (max - min)
		}
		out = append(out, runes[int(norm*float64(len(runes)-1))])
	}
	return string(out)
}

func average(samples []Sample, get func(Sample) *float64) (float64, bool) {
	vals := seriesValues(samples, get)
	if len(vals) == 0 {
		return 0, false
	}
	avg, _, _ := Stats(vals)
	return avg, true
}
