package gamekit

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"math"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"
)

const modeControl = "GAMESCOPE_XWAYLAND_MODE_CONTROL"

type dimensions struct{ width, height int }

const initialWidth, initialHeight = 1280, 720

func (d dimensions) adaptiveBase() dimensions {
	factor := min(1, float64(initialWidth)/float64(d.width), float64(initialHeight)/float64(d.height))
	return dimensions{max(1, int(math.Round(float64(d.width)*factor))), max(1, int(math.Round(float64(d.height)*factor)))}
}

func (d dimensions) scaled(percent int) dimensions {
	return dimensions{(d.width*percent + 50) / 100, (d.height*percent + 50) / 100}
}

func adaptiveScale(scale, target int, fps float64) int {
	switch {
	case fps < float64(target)*0.95:
		return max(60, scale-10)
	case fps > float64(target)*1.15:
		return min(100, scale+10)
	default:
		return scale
	}
}

func AdaptiveCommand(argv []string, wrapped bool, target int, executable, stats string) []string {
	index := 0
	if wrapped {
		index++
	}
	separator := index + 1
	for argv[separator] != "--" {
		separator++
	}
	cmd := append([]string{}, argv[:separator]...)
	cmd = append(cmd, "--backend", "wayland", "--force-windows-fullscreen", "-S", "fit",
		"-w", strconv.Itoa(initialWidth), "-h", strconv.Itoa(initialHeight), "-T", stats,
		"--", executable, "adaptive-session", strconv.Itoa(target), stats)
	return append(cmd, argv[separator+1:]...)
}

func ExecuteAdaptive(argv []string, wrapped bool, target int, executable string) error {
	dir, err := os.MkdirTemp("", "gamekit-adaptive-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(dir)
	stats := filepath.Join(dir, "stats")
	if err := syscall.Mkfifo(stats, 0600); err != nil {
		return err
	}
	// Keep a reader open even if the session helper fails during startup.
	keepOpen, err := os.OpenFile(stats, os.O_RDWR|syscall.O_NONBLOCK, 0)
	if err != nil {
		return err
	}
	defer keepOpen.Close()
	return Execute(AdaptiveCommand(argv, wrapped, target, executable, stats))
}

func monitorDimensions(ctx context.Context, pid int) (dimensions, error) {
	var clients []struct {
		PID, Monitor int
	}
	data, err := exec.CommandContext(ctx, "hyprctl", "-j", "clients").Output()
	if err != nil {
		return dimensions{}, err
	}
	if err := json.Unmarshal(data, &clients); err != nil {
		return dimensions{}, err
	}
	var monitors []struct {
		ID, Width, Height, Transform int
	}
	data, err = exec.CommandContext(ctx, "hyprctl", "-j", "monitors").Output()
	if err != nil {
		return dimensions{}, err
	}
	if err := json.Unmarshal(data, &monitors); err != nil {
		return dimensions{}, err
	}
	for _, client := range clients {
		if client.PID != pid {
			continue
		}
		for _, monitor := range monitors {
			if monitor.ID == client.Monitor && monitor.Width > 0 && monitor.Height > 0 {
				if monitor.Transform%2 != 0 {
					return dimensions{monitor.Height, monitor.Width}, nil
				}
				return dimensions{monitor.Width, monitor.Height}, nil
			}
		}
	}
	return dimensions{}, fmt.Errorf("monitor da janela do Gamescope indisponível")
}

func AdaptiveSession(target int, stats string, argv []string) error {
	if os.Getenv("GAMESCOPE_WAYLAND_DISPLAY") == "" || os.Getenv("DISPLAY") == "" {
		return fmt.Errorf("a sessão adaptativa deve rodar dentro do Gamescope")
	}
	info, err := os.Stat(stats)
	if err != nil {
		return err
	}
	if info.Mode()&os.ModeNamedPipe == 0 {
		return fmt.Errorf("telemetria deve usar um FIFO")
	}
	probe, stop := context.WithTimeout(context.Background(), time.Second)
	data, err := exec.CommandContext(probe, "xprop", "-root", "GAMESCOPE_PID").Output()
	stop()
	if err != nil {
		return fmt.Errorf("identificar sessão Gamescope: %w", err)
	}
	_, value, ok := strings.Cut(string(data), "=")
	pid, err := strconv.Atoi(strings.TrimSpace(value))
	if !ok || err != nil || pid <= 0 {
		return fmt.Errorf("PID da sessão Gamescope indisponível")
	}
	reader, err := os.OpenFile(stats, os.O_RDONLY|syscall.O_NONBLOCK, 0)
	if err != nil {
		return err
	}
	defer reader.Close()

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	scanDone := make(chan struct{})
	defer func() {
		cancel()
		reader.Close()
		<-scanDone
	}()
	samples := make(chan float64, 1)
	go func() {
		defer close(scanDone)
		defer close(samples)
		scanner := bufio.NewScanner(reader)
		for scanner.Scan() {
			value, ok := strings.CutPrefix(scanner.Text(), "fps=")
			fps, err := strconv.ParseFloat(value, 64)
			if ok && err == nil && fps > 0 && !math.IsInf(fps, 0) {
				select {
				case samples <- fps:
				default:
				}
			}
		}
	}()

	done := make(chan error, 1)
	go func() { done <- Execute(argv) }()
	ticker := time.NewTicker(2 * time.Second)
	defer ticker.Stop()
	scale, pending := 100, 100
	applied := dimensions{initialWidth, initialHeight}
	candidate, consecutive := 100, 0
	var lastChange time.Time
	warned := false
	for {
		select {
		case err := <-done:
			return err
		case fps, ok := <-samples:
			if !ok {
				fmt.Fprintln(os.Stderr, "Resolução adaptativa suspensa: telemetria encerrada")
				return <-done
			}
			// shortcut: FPS médio do compositor, use frametime do jogo quando houver telemetria confiável.
			next := adaptiveScale(scale, target, fps)
			if next != candidate {
				candidate, consecutive = next, 0
			}
			consecutive++
			required := 2
			if next > scale {
				required = 3
			}
			if consecutive >= required && time.Since(lastChange) >= 30*time.Second {
				pending = next
			} else {
				pending = scale
			}
		case <-ticker.C:
			probe, stop := context.WithTimeout(ctx, time.Second)
			monitor, err := monitorDimensions(probe, pid)
			stop()
			if err != nil {
				if !warned {
					fmt.Fprintln(os.Stderr, "Resolução adaptativa suspensa:", err)
				}
				warned = true
				pending, consecutive = scale, 0
				continue
			}
			warned = false
			mode := monitor.adaptiveBase().scaled(pending)
			if mode == applied {
				continue
			}
			probe, stop = context.WithTimeout(ctx, time.Second)
			value := fmt.Sprintf("0, %d, %d, 1", mode.width, mode.height)
			err = exec.CommandContext(probe, "xprop", "-root", "-f", modeControl, "32c", "-set", modeControl, value).Run()
			stop()
			if err != nil {
				fmt.Fprintln(os.Stderr, "Resolução adaptativa suspensa:", err)
				return <-done
			}
			fmt.Fprintf(os.Stderr, "Resolução adaptativa: solicitado %dx%d (%d%%), meta %d FPS\n", mode.width, mode.height, pending, target)
			applied, scale, consecutive, lastChange = mode, pending, 0, time.Now()
		}
	}
}
