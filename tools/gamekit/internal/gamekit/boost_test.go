package gamekit

import (
	"os"
	"path/filepath"
	"reflect"
	"testing"
)

func TestWrapBoostCommand(t *testing.T) {
	cmd := []string{"/games/pes2019", "--arg"}
	tools := map[string]bool{"gamemoderun": true, "mangohud": true}
	got := WrapBoostCommand(cmd, tools)
	want := []string{"mangohud", "gamemoderun", "/games/pes2019", "--arg"}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("got %v want %v", got, want)
	}
	// Não altera o comando original nem adiciona wrappers ausentes.
	if !reflect.DeepEqual(cmd, []string{"/games/pes2019", "--arg"}) {
		t.Fatalf("comando original modificado: %v", cmd)
	}
	if got := WrapBoostCommand(cmd, map[string]bool{}); !reflect.DeepEqual(got, cmd) {
		t.Fatalf("wrappers ausentes: %v", got)
	}
}

func TestBoostEnv(t *testing.T) {
	base := []string{"PATH=/bin", "MESA_SHADER_CACHE_MAX_SIZE=1G", "MANGOHUD_CONFIG=fps_only"}
	env := BoostEnv(base, "/tmp/sessão", true)
	if v := envValue(env, "MESA_SHADER_CACHE_MAX_SIZE"); v != "2G" {
		t.Fatalf("cache: %q", v)
	}
	if v := envValue(env, "MANGOHUD_CONFIG"); v != "output_folder=/tmp/sessão,autostart_log=1,log_interval=1000,frame_timing,fps_only" {
		t.Fatalf("mangohud: %q", v)
	}
	if v := envValue(env, "PATH"); v != "/bin" {
		t.Fatalf("PATH perdido: %q", v)
	}
	// Sem HUD, a configuração do usuário não é tocada.
	env = BoostEnv(base, "/tmp", false)
	if v := envValue(env, "MANGOHUD_CONFIG"); v != "fps_only" {
		t.Fatalf("mangohud sem HUD: %q", v)
	}
}

func TestBoostIdentitySteam(t *testing.T) {
	root := t.TempDir()
	apps := filepath.Join(root, "steamapps")
	if err := os.MkdirAll(filepath.Join(apps, "common", "Test Game"), 0o755); err != nil {
		t.Fatal(err)
	}
	manifest := `"AppState"
{
	"appid"		"12345"
	"name"		"Test Game"
	"installdir"	"Test Game"
}`
	if err := os.WriteFile(filepath.Join(apps, "appmanifest_12345.acf"), []byte(manifest), 0o644); err != nil {
		t.Fatal(err)
	}
	meta := BoostIdentity([]string{"/games/test.sh", "arg"}, "", "12345", "", []string{root})
	if meta.Game != "Test Game" || meta.Source != "steam" || meta.AppID != "12345" || meta.Exe != "test.sh" {
		t.Fatalf("%+v", meta)
	}
	// Nome explícito vence a detecção.
	meta = BoostIdentity([]string{"pes2019"}, "PES 2019", "", "", nil)
	if meta.Game != "PES 2019" || meta.Source != "outro" {
		t.Fatalf("%+v", meta)
	}
	// Hydra usa GAMEID quando não há AppID Steam.
	meta = BoostIdentity([]string{"wine", "game.exe"}, "", "", "umu-42", nil)
	if meta.Source != "hydra" || meta.AppID != "umu-42" || meta.Game != "wine" {
		t.Fatalf("%+v", meta)
	}
}

func TestNewSessionDirUnique(t *testing.T) {
	t.Setenv("HOME", t.TempDir())
	id1, dir1, err := NewSessionDir("Meu Jogo / Teste")
	if err != nil {
		t.Fatal(err)
	}
	id2, dir2, err := NewSessionDir("Meu Jogo / Teste")
	if err != nil {
		t.Fatal(err)
	}
	if id1 == id2 || dir1 == dir2 {
		t.Fatalf("sessões colidiram: %s %s", id1, id2)
	}
	if filepath.Dir(dir1) != SessionsDir() {
		t.Fatalf("fora do diretório canônico: %s", dir1)
	}
	if got := sanitizeSessionLabel("Meu Jogo / Teste"); got != "Meu_Jogo___Teste" {
		t.Fatalf("sanitize: %q", got)
	}
}
