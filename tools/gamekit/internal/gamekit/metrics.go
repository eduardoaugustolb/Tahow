package gamekit

// Sessões de métricas do boost, portadas do projeto game-boost-metrics.
// O agente roda como goroutine do próprio gamekit — não há binário auxiliar.

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Sample é um retrato do sistema em um instante. Campos em ponteiro:
// nil significa "sensor indisponível". As chaves JSON são as mesmas do
// gbm-agent para que sessões antigas continuem legíveis.
type Sample struct {
	Ts        int64    `json:"ts"` // unix microssegundos
	GpuFreq   *float64 `json:"gpu_freq_mhz"`
	GpuTemp   *float64 `json:"gpu_temp_c"`
	GpuPower  *float64 `json:"gpu_power_w"`
	GpuUtil   *float64 `json:"gpu_util_pct"`
	CpuFreq   *float64 `json:"cpu_freq_mhz"`
	CpuTemp   *float64 `json:"cpu_temp_c"`
	MemTotal  *float64 `json:"mem_total_mb"`
	MemUsed   *float64 `json:"mem_used_mb"`
	SwapUsed  *float64 `json:"swap_used_mb"`
	Fps       *float64 `json:"fps"`
	Frametime *float64 `json:"frametime_ms"`
}

func readFloat(path string) *float64 {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil
	}
	v, err := strconv.ParseFloat(strings.TrimSpace(string(b)), 64)
	if err != nil {
		return nil
	}
	return &v
}

func fp(v float64) *float64 { return &v }

func fileExists(p string) bool { _, err := os.Stat(p); return err == nil }

// Collector mantém os caminhos descobertos uma única vez.
type Collector struct {
	Hwmon    string   // hwmon da GPU
	CpuTemp  string   // k10temp/coretemp
	CpuFreqs []string // scaling_cur_freq de cada CPU online
	UtilPath string   // gpu_busy_percent
}

func NewCollector() *Collector {
	c := &Collector{}
	entries, _ := os.ReadDir("/sys/class/drm")
	for _, e := range entries {
		if !strings.HasPrefix(e.Name(), "card") {
			continue
		}
		dev := "/sys/class/drm/" + e.Name() + "/device"
		hwmons, err := os.ReadDir(dev + "/hwmon")
		if err != nil {
			continue
		}
		for _, h := range hwmons {
			p := dev + "/hwmon/" + h.Name()
			if fileExists(p+"/freq1_input") && fileExists(p+"/power1_input") {
				c.Hwmon = p
				if fileExists(dev + "/gpu_busy_percent") {
					c.UtilPath = dev + "/gpu_busy_percent"
				}
				break
			}
		}
		if c.Hwmon != "" {
			break
		}
	}
	if entries, err := os.ReadDir("/sys/class/hwmon"); err == nil {
		for _, e := range entries {
			p := "/sys/class/hwmon/" + e.Name()
			b, err := os.ReadFile(p + "/name")
			if err != nil {
				continue
			}
			switch strings.TrimSpace(string(b)) {
			case "k10temp", "coretemp":
				if fileExists(p + "/temp1_input") {
					c.CpuTemp = p + "/temp1_input"
				}
			}
			if c.CpuTemp != "" {
				break
			}
		}
	}
	if entries, err := os.ReadDir("/sys/devices/system/cpu"); err == nil {
		for _, e := range entries {
			name := e.Name()
			if len(name) <= 3 || name[3] < '0' || name[3] > '9' {
				continue
			}
			p := "/sys/devices/system/cpu/" + name + "/cpufreq/scaling_cur_freq"
			if fileExists(p) {
				c.CpuFreqs = append(c.CpuFreqs, p)
			}
		}
	}
	return c
}

// Collect faz uma leitura completa. Custo: ~15 reads de arquivos pequenos.
func (c *Collector) Collect(fps, frametime *float64) Sample {
	a := Sample{Ts: time.Now().UnixMicro(), Fps: fps, Frametime: frametime}
	if c.Hwmon != "" {
		if v := readFloat(c.Hwmon + "/freq1_input"); v != nil {
			a.GpuFreq = fp(*v / 1e6) // kHz -> MHz
		}
		if v := readFloat(c.Hwmon + "/temp1_input"); v != nil {
			a.GpuTemp = fp(*v / 1000)
		}
		if v := readFloat(c.Hwmon + "/power1_input"); v != nil {
			a.GpuPower = fp(*v / 1e6) // uW -> W
		}
		if c.UtilPath != "" {
			a.GpuUtil = readFloat(c.UtilPath)
		}
	}
	if c.CpuTemp != "" {
		if v := readFloat(c.CpuTemp); v != nil {
			a.CpuTemp = fp(*v / 1000)
		}
	}
	a.CpuFreq = c.cpuFreqAverage()
	total, used, swap := meminfo()
	a.MemTotal, a.MemUsed, a.SwapUsed = total, used, swap
	return a
}

func (c *Collector) cpuFreqAverage() *float64 {
	if len(c.CpuFreqs) == 0 {
		return nil
	}
	var sum float64
	for _, p := range c.CpuFreqs {
		if v := readFloat(p); v != nil {
			sum += *v
		}
	}
	return fp(sum / float64(len(c.CpuFreqs)) / 1000) // kHz -> MHz
}

func meminfo() (*float64, *float64, *float64) {
	b, err := os.ReadFile("/proc/meminfo")
	if err != nil {
		return nil, nil, nil
	}
	var total, avail, swapTotal, swapFree float64
	for _, line := range strings.Split(string(b), "\n") {
		fields := strings.Fields(line)
		if len(fields) < 2 {
			continue
		}
		v, err := strconv.ParseFloat(fields[1], 64)
		if err != nil {
			continue
		}
		switch {
		case strings.HasPrefix(line, "MemTotal:"):
			total = v
		case strings.HasPrefix(line, "MemAvailable:"):
			avail = v
		case strings.HasPrefix(line, "SwapTotal:"):
			swapTotal = v
		case strings.HasPrefix(line, "SwapFree:"):
			swapFree = v
		}
	}
	return fp(total / 1024), fp((total - avail) / 1024), fp((swapTotal - swapFree) / 1024)
}

// ---- armazenamento das sessões ----

// SessionsDir é o diretório canônico do gamekit.
func SessionsDir() string {
	home, err := os.UserHomeDir()
	if err != nil {
		return filepath.Join(os.TempDir(), "gamekit", "sessions")
	}
	return filepath.Join(home, ".local", "share", "gamekit", "sessions")
}

// LegacySessionsDir mantém visíveis as sessões gravadas pelo game-boost antigo.
func LegacySessionsDir() string {
	home, err := os.UserHomeDir()
	if err != nil {
		return filepath.Join(os.TempDir(), "game-boost", "sessions")
	}
	return filepath.Join(home, ".local", "share", "game-boost", "sessions")
}

func sessionRoots() []string { return []string{SessionsDir(), LegacySessionsDir()} }

// SessionDir resolve uma sessão no diretório novo e, se preciso, no legado.
func SessionDir(id string) string {
	if strings.TrimSpace(id) == "" || strings.ContainsAny(id, `/\`) {
		return filepath.Join(SessionsDir(), id)
	}
	for _, root := range sessionRoots() {
		p := filepath.Join(root, id)
		if fileExists(p) {
			return p
		}
	}
	return filepath.Join(SessionsDir(), id)
}

// SessionMeta é gravado no início da sessão.
type SessionMeta struct {
	Game   string `json:"game"`
	Exe    string `json:"exe"`
	AppID  string `json:"appid"`
	Source string `json:"source"`
}

func WriteSessionMeta(id string, m SessionMeta) error {
	dir := filepath.Join(SessionsDir(), id)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return err
	}
	b, err := json.Marshal(m)
	if err != nil {
		return err
	}
	b = append(b, '\n')
	return os.WriteFile(filepath.Join(dir, "meta.json"), b, 0o644)
}

func ReadSessionMeta(id string) (SessionMeta, error) {
	var m SessionMeta
	b, err := os.ReadFile(filepath.Join(SessionDir(id), "meta.json"))
	if err != nil {
		return m, err
	}
	err = json.Unmarshal(b, &m)
	return m, err
}

// NewSessionDir cria o diretório de uma nova sessão, sem reaproveitar um
// nome existente no diretório novo ou no legado.
func NewSessionDir(label string) (string, string, error) {
	base := sanitizeSessionLabel(label) + "_" + time.Now().Format("2006-01-02_15-04-05")
	root := SessionsDir()
	if err := os.MkdirAll(root, 0o755); err != nil {
		return "", "", err
	}
	id := base
	for n := 2; ; n++ {
		taken := false
		for _, r := range sessionRoots() {
			if fileExists(filepath.Join(r, id)) {
				taken = true
				break
			}
		}
		if !taken {
			break
		}
		id = fmt.Sprintf("%s-%d", base, n)
	}
	dir := filepath.Join(root, id)
	return id, dir, os.Mkdir(dir, 0o755)
}

func sanitizeSessionLabel(label string) string {
	label = strings.TrimSpace(label)
	if label == "" {
		label = "sessao"
	}
	var b strings.Builder
	for _, r := range label {
		switch {
		case r >= 'a' && r <= 'z', r >= 'A' && r <= 'Z', r >= '0' && r <= '9',
			r == '.', r == '_', r == '-':
			b.WriteRune(r)
		default:
			b.WriteByte('_')
		}
	}
	return b.String()
}

func AppendSample(id string, s Sample) error {
	dir := filepath.Join(SessionsDir(), id)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return err
	}
	f, err := os.OpenFile(filepath.Join(dir, "metrics.jsonl"), os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o644)
	if err != nil {
		return err
	}
	defer f.Close()
	b, err := json.Marshal(s)
	if err != nil {
		return err
	}
	_, err = f.Write(append(b, '\n'))
	return err
}

func ReadSession(id string) ([]Sample, error) {
	f, err := os.Open(filepath.Join(SessionDir(id), "metrics.jsonl"))
	if err != nil {
		return nil, err
	}
	defer f.Close()
	var out []Sample
	sc := bufio.NewScanner(f)
	sc.Buffer(make([]byte, 0, 64*1024), 1024*1024)
	for sc.Scan() {
		var s Sample
		if err := json.Unmarshal(sc.Bytes(), &s); err == nil {
			out = append(out, s)
		}
	}
	return out, sc.Err()
}

// ListSessions retorna IDs das sessões, mais recentes primeiro.
func ListSessions() ([]string, error) {
	type entry struct {
		id  string
		mod time.Time
	}
	seen := map[string]entry{}
	for _, root := range sessionRoots() {
		entries, err := os.ReadDir(root)
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil {
			return nil, err
		}
		for _, e := range entries {
			if !e.IsDir() {
				continue
			}
			p := filepath.Join(root, e.Name(), "metrics.jsonl")
			st, err := os.Stat(p)
			if err != nil {
				continue
			}
			if prev, ok := seen[e.Name()]; !ok || st.ModTime().After(prev.mod) {
				seen[e.Name()] = entry{e.Name(), st.ModTime()}
			}
		}
	}
	list := make([]entry, 0, len(seen))
	for _, e := range seen {
		list = append(list, e)
	}
	sort.Slice(list, func(i, j int) bool {
		if list[i].mod.Equal(list[j].mod) {
			return list[i].id > list[j].id
		}
		return list[i].mod.After(list[j].mod)
	})
	out := make([]string, len(list))
	for i, e := range list {
		out[i] = e.id
	}
	return out, nil
}

// MetricsAgent coleta amostras em segundo plano enquanto o jogo roda.
type MetricsAgent struct {
	done chan struct{}
	wg   sync.WaitGroup
}

// StartMetricsAgent inicia a coleta em intervalos regulares. O CSV do
// MangoHud é lido do próprio diretório da sessão.
func StartMetricsAgent(id string, interval time.Duration, log io.Writer) *MetricsAgent {
	if interval <= 0 {
		interval = time.Second
	}
	if log == nil {
		log = io.Discard
	}
	a := &MetricsAgent{done: make(chan struct{})}
	a.wg.Add(1)
	go func() {
		defer a.wg.Done()
		col := NewCollector()
		if col.Hwmon == "" {
			fmt.Fprintln(log, "[boost] aviso: hwmon da GPU não encontrado (clocks/temperatura ausentes)")
		}
		dir := filepath.Join(SessionsDir(), id)
		tick := time.NewTicker(interval)
		defer tick.Stop()
		for {
			select {
			case <-a.done:
				return
			case <-tick.C:
				fps, frametime := tailMango(dir)
				if err := AppendSample(id, col.Collect(fps, frametime)); err != nil {
					fmt.Fprintln(log, "[boost] erro gravando métrica:", err)
				}
			}
		}
	}()
	return a
}

// Stop encerra a coleta e espera a última gravação terminar.
func (a *MetricsAgent) Stop() {
	if a == nil {
		return
	}
	select {
	case <-a.done:
	default:
		close(a.done)
	}
	a.wg.Wait()
}

// tailMango devolve fps/frametime da última linha completa do CSV mais novo.
func tailMango(dir string) (*float64, *float64) {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return nil, nil
	}
	newest := ""
	var newestMod time.Time
	for _, e := range entries {
		if e.IsDir() || !strings.HasSuffix(e.Name(), ".csv") {
			continue
		}
		p := filepath.Join(dir, e.Name())
		info, err := e.Info()
		if err != nil {
			continue
		}
		if newest == "" || info.ModTime().After(newestMod) {
			newest, newestMod = p, info.ModTime()
		}
	}
	if newest == "" {
		return nil, nil
	}
	return parseMangoLast(newest)
}

// parseMangoLast lê o cabeçalho + última linha completa do CSV do MangoHud.
func parseMangoLast(path string) (*float64, *float64) {
	f, err := os.Open(path)
	if err != nil {
		return nil, nil
	}
	defer f.Close()
	sc := bufio.NewScanner(f)
	sc.Buffer(make([]byte, 0, 64*1024), 1024*1024)
	var header []string
	var last string
	for sc.Scan() {
		line := sc.Text()
		if strings.HasPrefix(line, "fps") || strings.Contains(line, "frametime") {
			header = strings.Split(line, ",")
			continue
		}
		if strings.TrimSpace(line) != "" {
			last = line
		}
	}
	if header == nil || last == "" {
		return nil, nil
	}
	fields := strings.Split(last, ",")
	if len(fields) != len(header) {
		return nil, nil
	}
	var fps, ft *float64
	for i, h := range header {
		v, err := strconv.ParseFloat(strings.TrimSpace(fields[i]), 64)
		if err != nil {
			continue
		}
		switch strings.TrimSpace(h) {
		case "fps":
			fps = &v
		case "frametime":
			ft = &v
		}
	}
	return fps, ft
}
