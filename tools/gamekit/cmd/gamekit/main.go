package main

import (
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"os"
	"os/exec"
	"strconv"

	"game-linux-setup/internal/gamekit"
	tea "github.com/charmbracelet/bubbletea"
)

const help = `gamekit — Linux gaming toolkit

  gamekit tui                         Interface interativa (padrão)
  gamekit doctor [--json]              Diagnóstico de distro, GPU e ferramentas
  gamekit setup [--apply]              Plano de instalação; --apply executa
  gamekit profiles                    Lista apps/perfis
  gamekit add [opções] NOME -- APP ARGS
      --gamemode=true --hud=false --gamescope=false --fps=0
  gamekit remove NOME                 Remove perfil
  gamekit play [--dry-run] [--target-fps FPS] NOME        Inicia app com perfil de jogo
  gamekit run [--dry-run] --target-fps FPS -- APP ARGS
                                      Inicia comando com resolução adaptativa
  gamekit boost [--dry-run] [--no-metrics] [--name NOME] -- APP ARGS
                                      Boost completo: perfil performance,
                                      GameMode, MangoHud e métricas
  gamekit metrics [--json] [-last] [list|SESSÃO]
                                      Sessões de métricas (TUI sem argumentos)
  gamekit games [--json] [--root PATH] Lista jogos Steam
  gamekit launch [--json] [--root PATH] [--binary PATH] APPID
                                      Gera launch options por jogo
  gamekit hydra [--db PATH] [--json]   Descobre jogos cadastrados no Hydra
  gamekit local --path EXECUTÁVEL      Analisa jogo local/Hydra
  gamekit proton                      Lista Proton e orientação de escolha

Flags de add devem vir antes do nome. FPS requer Gamescope.
--target-fps ativa resolução adaptativa experimental no Gamescope + Hyprland.
`

func main() {
	if e := run(os.Args[1:]); e != nil {
		var exit gamekit.ExitError
		if errors.As(e, &exit) {
			os.Exit(exit.Code)
		}
		fmt.Fprintln(os.Stderr, "Erro:", e)
		os.Exit(1)
	}
}
func run(args []string) error {
	if len(args) == 0 {
		args = []string{"tui"}
	}
	switch args[0] {
	case "help", "--help", "-h":
		fmt.Print(help)
		return nil
	case "doctor":
		if len(args) > 1 && args[1] == "--json" {
			return json.NewEncoder(os.Stdout).Encode(gamekit.Diagnose())
		}
		fmt.Print(gamekit.Diagnose().String())
		return nil
	case "proton":
		fmt.Print(gamekit.Diagnose().String())
		fmt.Printf("%s", protonAdvice)
		return nil
	case "setup":
		if len(args) > 2 || (len(args) == 2 && args[1] != "--apply") {
			return errors.New("uso: setup [--apply]")
		}
		cmd, e := gamekit.InstallPlan(gamekit.Diagnose())
		if e != nil {
			return e
		}
		if len(cmd) == 0 {
			fmt.Println("Ferramentas base já instaladas.")
			return nil
		}
		fmt.Println(gamekit.Display(cmd))
		fmt.Println("A disponibilidade depende da versão e dos repositórios habilitados. Drivers Vulkan/32-bit devem corresponder à GPU.")
		if len(args) == 2 {
			return gamekit.Execute(cmd)
		}
		return nil
	case "hydra":
		return hydraCLI(args[1:])
	case "local":
		return localCLI(args[1:])
	case "boost":
		return boostCLI(args[1:])
	case "metrics":
		return metricsCLI(args[1:])
	case "games", "launch":
		return steamCLI(args)
	case "profiles":
		c, e := gamekit.Load()
		if e != nil {
			return e
		}
		return json.NewEncoder(os.Stdout).Encode(c.Profiles)
	case "add":
		f := flag.NewFlagSet("add", flag.ContinueOnError)
		replace := f.Bool("replace", false, "substituir perfil existente")
		gm := f.Bool("gamemode", true, "GameMode")
		hud := f.Bool("hud", false, "HUD")
		gs := f.Bool("gamescope", false, "Gamescope")
		fps := f.Int("fps", 0, "FPS Gamescope")
		if e := f.Parse(args[1:]); e != nil {
			return e
		}
		a := f.Args()
		if len(a) < 3 || a[1] != "--" {
			return errors.New("uso: add [flags] NOME -- APP ARGS")
		}
		if *fps < 0 || (*fps > 0 && !*gs) {
			return errors.New("FPS deve ser >= 0 e requer --gamescope")
		}
		c, e := gamekit.Load()
		if e != nil {
			return e
		}
		for i, p := range c.Profiles {
			if p.Name == a[0] {
				if !*replace {
					return errors.New("perfil já existe; use --replace para atualizar")
				}
				c.Profiles = append(c.Profiles[:i], c.Profiles[i+1:]...)
				break
			}
		}
		c.Profiles = append(c.Profiles, gamekit.Profile{Name: a[0], Command: a[2:], GameMode: *gm, HUD: *hud, Gamescope: *gs, FPS: *fps})
		return gamekit.Save(c)
	case "remove":
		if len(args) != 2 {
			return errors.New("uso: remove NOME")
		}
		c, e := gamekit.Load()
		if e != nil {
			return e
		}
		for i, p := range c.Profiles {
			if p.Name == args[1] {
				c.Profiles = append(c.Profiles[:i], c.Profiles[i+1:]...)
				return gamekit.Save(c)
			}
		}
		return errors.New("perfil não encontrado")
	case "adaptive-session":
		if len(args) < 4 {
			return errors.New("sessão adaptativa incompleta")
		}
		target, err := strconv.Atoi(args[1])
		if err != nil || target <= 0 {
			return errors.New("meta de FPS inválida")
		}
		return gamekit.AdaptiveSession(target, args[2], args[3:])
	case "play", "run":
		f := flag.NewFlagSet(args[0], flag.ContinueOnError)
		dry := f.Bool("dry-run", false, "prévia")
		target := f.Int("target-fps", 0, "meta para resolução adaptativa experimental (0 desativa)")
		if e := f.Parse(args[1:]); e != nil {
			return e
		}
		if args[0] == "run" {
			if *target <= 0 || f.NArg() == 0 {
				return errors.New("uso: run [--dry-run] --target-fps FPS -- APP ARGS (FPS > 0)")
			}
			return playProfile(gamekit.Profile{Command: f.Args(), Gamescope: true}, *target, *dry)
		}
		if f.NArg() != 1 {
			return errors.New("uso: play [--dry-run] [--target-fps FPS] NOME")
		}
		c, e := gamekit.Load()
		if e != nil {
			return e
		}
		if *target < 0 {
			return errors.New("meta de FPS deve ser >= 0")
		}
		for _, p := range c.Profiles {
			if p.Name == f.Arg(0) {
				return playProfile(p, *target, *dry)
			}
		}
		return errors.New("perfil não encontrado")
	case "tui":
		exe, e := os.Executable()
		if e != nil {
			return e
		}
		_, e = tea.NewProgram(model{cli: exe, loading: true, height: 24, tab: 1}, tea.WithAltScreen()).Run()
		return e
	default:
		return fmt.Errorf("comando desconhecido: %s\n%s", args[0], help)
	}
}

func playProfile(p gamekit.Profile, target int, dry bool) error {
	if target > 0 && !p.Gamescope {
		return errors.New("--target-fps requer um perfil com Gamescope")
	}
	cmd, e := gamekit.Build(p, gamekit.Diagnose().Tools)
	if e != nil {
		return e
	}
	if target > 0 {
		executable, err := os.Executable()
		if err != nil {
			return err
		}
		if dry {
			fmt.Println(gamekit.Display(gamekit.AdaptiveCommand(cmd, p.GameMode, target, executable, "<FIFO temporário>")))
			return nil
		}
		if os.Getenv("HYPRLAND_INSTANCE_SIGNATURE") == "" || os.Getenv("WAYLAND_DISPLAY") == "" {
			return errors.New("--target-fps requer Hyprland em Wayland")
		}
		for _, tool := range []string{"hyprctl", "xprop"} {
			if _, err := exec.LookPath(tool); err != nil {
				return fmt.Errorf("instale %s: %w", tool, err)
			}
		}
		return gamekit.ExecuteAdaptive(cmd, p.GameMode, target, executable)
	}
	fmt.Println(gamekit.Display(cmd))
	if dry {
		return nil
	}
	return gamekit.Execute(cmd)
}

const protonAdvice = `Proton: use o estável oferecido pelo Steam como ponto de partida.
Teste Experimental ou GE por jogo quando houver problemas específicos.
Instale versões oficiais pelo Steam; GE pode ser gerenciado pelo ProtonUp-Qt.
No Steam: Propriedades do jogo > Compatibilidade > selecionar versão.
Para otimizar o processo real do jogo: opções de inicialização
  gamemoderun %command%
Envolver apenas o cliente Steam já aberto não garante GameMode no jogo.
Flatpak exige ferramentas/extensões dentro do sandbox.
Compare FPS, frametime e temperatura na mesma cena antes e depois.
`
