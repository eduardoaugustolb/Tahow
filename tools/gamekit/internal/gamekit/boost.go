package gamekit

// Boost: antigo wrapper game-boost (bash) reimplementado em Go dentro do gamekit.
// Aplica perfil de energia, GameMode, MangoHud e métricas, restaurando tudo
// ao final — inclusive em interrupção por sinal.

import (
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"
)

// ExitError preserva o código de saída do jogo sem tratá-lo como falha
// interna do gamekit.
type ExitError struct{ Code int }

func (e ExitError) Error() string {
	return fmt.Sprintf("processo encerrado com código %d", e.Code)
}

type BoostOptions struct {
	Command   []string
	Name      string        // sobrescreve o nome detectado
	DryRun    bool          // mostra o plano sem executar
	NoMetrics bool          // não inicia a coleta de métricas
	Interval  time.Duration // intervalo de amostragem (padrão 1s)
	Out       io.Writer
	Err       io.Writer
}

func (o BoostOptions) out() io.Writer {
	if o.Out != nil {
		return o.Out
	}
	return os.Stdout
}

func (o BoostOptions) errOut() io.Writer {
	if o.Err != nil {
		return o.Err
	}
	return os.Stderr
}

// BoostIdentity descobre nome, executável, AppID e origem do jogo.
func BoostIdentity(command []string, name, appID, gameID string, roots []string) SessionMeta {
	m := SessionMeta{Source: "outro"}
	if len(command) > 0 {
		m.Exe = filepath.Base(command[0])
	}
	id, source := appID, ""
	if id == "" && gameID != "" {
		id, source = gameID, "hydra"
	} else if id != "" {
		source = "steam"
	}
	if source != "" {
		m.Source = source
	}
	m.AppID = id
	m.Game = strings.TrimSpace(name)
	if m.Game == "" && source == "steam" && id != "" {
		m.Game = steamGameName(id, roots)
	}
	if m.Game == "" {
		m.Game = m.Exe
	}
	return m
}

func steamGameName(appID string, roots []string) string {
	games, _ := DiscoverGames(roots)
	for _, g := range games {
		if g.AppID == appID {
			return g.Name
		}
	}
	return ""
}

// WrapBoostCommand monta a cadeia de execução: MangoHud por fora e GameMode
// por dentro, como no wrapper original.
func WrapBoostCommand(command []string, tools map[string]bool) []string {
	cmd := append([]string{}, command...)
	if tools["gamemoderun"] {
		cmd = append([]string{"gamemoderun"}, cmd...)
	}
	if tools["mangohud"] {
		cmd = append([]string{"mangohud"}, cmd...)
	}
	return cmd
}

func envValue(env []string, key string) string {
	prefix := key + "="
	for _, e := range env {
		if strings.HasPrefix(e, prefix) {
			return strings.TrimPrefix(e, prefix)
		}
	}
	return ""
}

func setEnvValue(env []string, key, value string) []string {
	prefix := key + "="
	out := make([]string, 0, len(env)+1)
	for _, e := range env {
		if !strings.HasPrefix(e, prefix) {
			out = append(out, e)
		}
	}
	return append(out, prefix+value)
}

// BoostEnv acrescenta cache de shaders e a configuração de log do MangoHud,
// preservando o restante do ambiente e a configuração do usuário.
func BoostEnv(base []string, sessionDir string, withHud bool) []string {
	env := append([]string{}, base...)
	env = setEnvValue(env, "MESA_SHADER_CACHE_MAX_SIZE", "2G")
	if withHud {
		cfg := fmt.Sprintf("output_folder=%s,autostart_log=1,log_interval=1000,frame_timing", sessionDir)
		if prev := envValue(base, "MANGOHUD_CONFIG"); prev != "" {
			cfg += "," + prev
		}
		env = setEnvValue(env, "MANGOHUD_CONFIG", cfg)
	}
	return env
}

// RunBoost executa o jogo com o boost aplicado.
func RunBoost(o BoostOptions) error {
	if len(o.Command) == 0 || strings.TrimSpace(o.Command[0]) == "" {
		return errors.New("uso: boost [--dry-run] [--no-metrics] -- APP ARGS")
	}
	errOut := o.errOut()

	tools := map[string]bool{}
	for _, t := range []string{"gamemoderun", "mangohud", "powerprofilesctl"} {
		_, err := exec.LookPath(t)
		tools[t] = err == nil
	}
	wrapped := WrapBoostCommand(o.Command, tools)
	meta := BoostIdentity(o.Command, o.Name, os.Getenv("SteamAppId"), os.Getenv("GAMEID"), SteamRoots())

	if o.DryRun {
		fmt.Fprintln(errOut, "[boost] prévia (nada será alterado)")
		if tools["powerprofilesctl"] {
			if prev, err := powerProfile(); err == nil && prev != "performance" {
				fmt.Fprintf(errOut, "[boost] perfil de energia: %s -> performance (restaurado ao sair)\n", prev)
			}
		}
		fmt.Fprintf(errOut, "[boost] jogo: %s (exe=%s appid=%s origem=%s)\n", meta.Game, meta.Exe, meta.AppID, meta.Source)
		if o.NoMetrics {
			fmt.Fprintln(errOut, "[boost] métricas: desativadas")
		} else {
			fmt.Fprintf(errOut, "[boost] métricas: sessão em %s (a cada %s)\n", SessionsDir(), boostInterval(o.Interval))
		}
		fmt.Fprintln(errOut, "[boost] comando:", Display(wrapped))
		return nil
	}

	id, dir, err := NewSessionDir(meta.Game)
	if err != nil {
		return fmt.Errorf("criar sessão de métricas: %w", err)
	}
	if err := WriteSessionMeta(id, meta); err != nil {
		fmt.Fprintln(errOut, "[boost] aviso: não foi possível gravar meta.json:", err)
	}
	fmt.Fprintf(errOut, "[boost] sessão: %s (%s)\n", id, meta.Source)
	gameMarker := filepath.Join(os.Getenv("XDG_RUNTIME_DIR"), "tahow-game-session")
	if os.Getenv("XDG_RUNTIME_DIR") == "" { gameMarker = filepath.Join(os.TempDir(), "tahow-game-session") }
	if err := os.WriteFile(gameMarker, []byte(fmt.Sprintf("%d\n", os.Getpid())), 0600); err != nil {
		fmt.Fprintf(errOut, "[boost] aviso: não foi possível sinalizar modo de jogo ao Tahow: %v\n", err)
	} else { defer os.Remove(gameMarker) }

	// Perfil de energia: guarda o anterior e restaura no fim.
	prevProfile, profileChanged := raisePowerProfile(errOut)
	defer func() {
		if !profileChanged {
			return
		}
		if err := setPowerProfile(prevProfile); err != nil {
			fmt.Fprintf(errOut, "[boost] não foi possível restaurar o perfil %s: %v\n", prevProfile, err)
			return
		}
		fmt.Fprintf(errOut, "[boost] perfil restaurado: %s\n", prevProfile)
	}()

	if tools["gamemoderun"] {
		fmt.Fprintln(errOut, "[boost] GameMode ativado.")
	}
	if tools["mangohud"] {
		fmt.Fprintln(errOut, "[boost] MangoHud ativado (overlay + CSV).")
	}

	var agent *MetricsAgent
	if !o.NoMetrics {
		agent = StartMetricsAgent(id, boostInterval(o.Interval), errOut)
		defer agent.Stop()
	}

	fmt.Fprintf(errOut, "[boost] iniciando: %s\n", Display(o.Command))
	c := exec.Command(wrapped[0], wrapped[1:]...)
	c.Stdin = os.Stdin
	c.Stdout = o.out()
	c.Stderr = os.Stderr
	c.Env = BoostEnv(os.Environ(), dir, tools["mangohud"])

	return runWithSignals(c, errOut)
}

func boostInterval(d time.Duration) time.Duration {
	if d <= 0 {
		return time.Second
	}
	return d
}

// runWithSignals executa o filho e encaminha sinais. O primeiro sinal é
// repassado ao jogo; o segundo força o encerramento.
func runWithSignals(c *exec.Cmd, log io.Writer) error {
	sigs := make(chan os.Signal, 2)
	signal.Notify(sigs, os.Interrupt, syscall.SIGTERM, syscall.SIGHUP)
	done := make(chan struct{})
	defer func() {
		signal.Stop(sigs)
		close(done)
	}()

	if err := c.Start(); err != nil {
		return err
	}
	go func() {
		count := 0
		for {
			select {
			case <-done:
				return
			case s := <-sigs:
				if c.Process == nil {
					continue
				}
				count++
				if count > 1 {
					_ = c.Process.Kill()
					continue
				}
				_ = c.Process.Signal(s)
			}
		}
	}()

	err := c.Wait()
	fmt.Fprintf(log, "[boost] jogo encerrado\n")
	if err == nil {
		return nil
	}
	var exit *exec.ExitError
	if errors.As(err, &exit) {
		if status, ok := exit.Sys().(syscall.WaitStatus); ok && status.Signaled() {
			return ExitError{Code: 128 + int(status.Signal())}
		}
		if code := exit.ExitCode(); code >= 0 {
			return ExitError{Code: code}
		}
	}
	return err
}

func powerProfile() (string, error) {
	b, err := exec.Command("powerprofilesctl", "get").Output()
	if err != nil {
		return "", err
	}
	return strings.TrimSpace(string(b)), nil
}

func setPowerProfile(name string) error {
	return exec.Command("powerprofilesctl", "set", name).Run()
}

// raisePowerProfile tenta ativar o perfil performance. Falhas não impedem o jogo.
func raisePowerProfile(log io.Writer) (string, bool) {
	prev, err := powerProfile()
	if err != nil {
		return "", false
	}
	if prev == "" || prev == "performance" {
		return prev, false
	}
	if err := setPowerProfile("performance"); err != nil {
		fmt.Fprintln(log, "[boost] perfil performance indisponível; continuando.")
		return prev, false
	}
	fmt.Fprintln(log, "[boost] perfil performance ativado.")
	return prev, true
}
