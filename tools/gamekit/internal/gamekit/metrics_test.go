package gamekit

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestSessionStoreAndSummaries(t *testing.T) {
	t.Setenv("HOME", t.TempDir())
	id, dir, err := NewSessionDir("PES 2019")
	if err != nil {
		t.Fatal(err)
	}
	meta := SessionMeta{Game: "PES 2019", Exe: "pes2019.exe", AppID: "2195250", Source: "steam"}
	if err := WriteSessionMeta(id, meta); err != nil {
		t.Fatal(err)
	}
	fps, frame, gpu := 59.5, 16.8, 72.0
	samples := []Sample{
		{Ts: 1_000_000, Fps: &fps, Frametime: &frame, GpuUtil: &gpu},
		{Ts: 2_000_000, Fps: &fps, Frametime: &frame, GpuUtil: &gpu},
	}
	for _, s := range samples {
		if err := AppendSample(id, s); err != nil {
			t.Fatal(err)
		}
	}
	got, err := ReadSession(id)
	if err != nil || len(got) != 2 || *got[0].Fps != fps {
		t.Fatalf("%v %+v", err, got)
	}
	if m, err := ReadSessionMeta(id); err != nil || m.Game != meta.Game {
		t.Fatalf("%+v %v", m, err)
	}
	if _, err := os.Stat(filepath.Join(dir, "metrics.jsonl")); err != nil {
		t.Fatal(err)
	}

	ids, err := ListSessions()
	if err != nil || len(ids) != 1 || ids[0] != id {
		t.Fatalf("%v %v", ids, err)
	}
	summaries, err := ListSessionSummaries()
	if err != nil || len(summaries) != 1 {
		t.Fatalf("%v %v", summaries, err)
	}
	s := summaries[0]
	if s.Game != "PES 2019" || s.Samples != 2 || s.AvgFPS == nil || *s.AvgFPS != fps || s.Duration != "1s" {
		t.Fatalf("%+v", s)
	}

	var out bytes.Buffer
	FormatSessionList(&out, summaries)
	if !strings.Contains(out.String(), "PES 2019") || !strings.Contains(out.String(), "59.5") {
		t.Fatalf("tabela: %s", out.String())
	}
	out.Reset()
	if err := FormatSession(&out, id); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(out.String(), "Sessão "+id) || !strings.Contains(out.String(), "FPS") {
		t.Fatalf("resumo: %s", out.String())
	}
}

func TestLegacySessionsRemainVisible(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)
	legacy := filepath.Join(home, ".local", "share", "game-boost", "sessions", "Old_2026-11-12_13-55-44")
	if err := os.MkdirAll(legacy, 0o755); err != nil {
		t.Fatal(err)
	}
	meta := `{"game":"Rise of the Tomb Raider","exe":"rise.exe","appid":"391220","source":"steam"}`
	if err := os.WriteFile(filepath.Join(legacy, "meta.json"), []byte(meta), 0o644); err != nil {
		t.Fatal(err)
	}
	fps := 48.0
	line, _ := json.Marshal(Sample{Ts: 1, Fps: &fps})
	if err := os.WriteFile(filepath.Join(legacy, "metrics.jsonl"), append(line, '\n'), 0o644); err != nil {
		t.Fatal(err)
	}

	ids, err := ListSessions()
	if err != nil || len(ids) != 1 || ids[0] != "Old_2026-11-12_13-55-44" {
		t.Fatalf("%v %v", ids, err)
	}
	if got := SessionDir("Old_2026-11-12_13-55-44"); got != legacy {
		t.Fatalf("legado não resolvido: %s", got)
	}
	summaries, err := ListSessionSummaries()
	if err != nil || len(summaries) != 1 || summaries[0].Game != "Rise of the Tomb Raider" {
		t.Fatalf("%+v %v", summaries, err)
	}
}

func TestParseMangoLast(t *testing.T) {
	p := filepath.Join(t.TempDir(), "log.csv")
	content := "fps,frametime,cpu_load\n60.0,16.6,10\n59.0,16.9,12\n"
	if err := os.WriteFile(p, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
	fps, ft := parseMangoLast(p)
	if fps == nil || ft == nil || *fps != 59.0 || *ft != 16.9 {
		t.Fatalf("%v %v", fps, ft)
	}
}

func TestStatsAndSparkline(t *testing.T) {
	avg, min, max := Stats([]float64{10, 20, 30})
	if avg != 20 || min != 10 || max != 30 {
		t.Fatalf("%v %v %v", avg, min, max)
	}
	if got := Percentile([]float64{30, 10, 20}, 0.5); got != 20 {
		t.Fatalf("p50: %v", got)
	}
	spark := Sparkline([]float64{1, 2, 3, 4}, 4)
	if len([]rune(spark)) != 4 {
		t.Fatalf("sparkline: %q", spark)
	}
}
