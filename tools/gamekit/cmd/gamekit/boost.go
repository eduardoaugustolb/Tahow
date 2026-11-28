package main

import (
	"flag"
	"fmt"
	"time"

	"game-linux-setup/internal/gamekit"
)

func boostCLI(args []string) error {
	f := flag.NewFlagSet("boost", flag.ContinueOnError)
	dry := f.Bool("dry-run", false, "mostra o plano sem executar")
	noMetrics := f.Bool("no-metrics", false, "não coleta métricas")
	name := f.String("name", "", "nome do jogo para a sessão")
	interval := f.Duration("interval", time.Second, "intervalo de amostragem")
	if err := f.Parse(args); err != nil {
		return err
	}
	if f.NArg() == 0 {
		return fmt.Errorf("uso: boost [--dry-run] [--no-metrics] [--name NOME] -- APP ARGS")
	}
	return gamekit.RunBoost(gamekit.BoostOptions{
		Command:   f.Args(),
		Name:      *name,
		DryRun:    *dry,
		NoMetrics: *noMetrics,
		Interval:  *interval,
	})
}
