package gamekit

import (
	"reflect"
	"testing"
)

func TestBuild(t *testing.T) {
	tools := map[string]bool{"gamemoderun": true, "gamescope": true, "mangoapp": true, "mangohud": true}
	p := Profile{Command: []string{"game", "arg with spaces", "$(echo bad)"}, GameMode: true, Gamescope: true, HUD: true, FPS: 120}
	got, e := Build(p, tools)
	want := []string{"gamemoderun", "gamescope", "-f", "--mangoapp", "-r", "120", "--", "game", "arg with spaces", "$(echo bad)"}
	if e != nil || !reflect.DeepEqual(got, want) {
		t.Fatalf("%v %v", got, e)
	}
	delete(tools, "mangoapp")
	if _, e = Build(p, tools); e == nil {
		t.Fatal("missing mangoapp accepted")
	}
}
func TestPlan(t *testing.T) {
	for _, f := range []string{"arch", "debian", "fedora", "suse"} {
		cmd, e := InstallPlan(Report{Family: f, Tools: map[string]bool{"mangohud": true, "gamescope": true}})
		if e != nil || cmd[len(cmd)-1] != "gamemode" {
			t.Fatalf("%s: %v %v", f, cmd, e)
		}
	}
	if _, e := InstallPlan(Report{Family: "unknown"}); e == nil {
		t.Fatal("unknown distro accepted")
	}
}
func TestConfig(t *testing.T) {
	t.Setenv("XDG_CONFIG_HOME", t.TempDir())
	c := Config{Profiles: []Profile{{Name: "game", Command: []string{"/a b", "literal;arg"}}}}
	if e := Save(c); e != nil {
		t.Fatal(e)
	}
	got, e := Load()
	if e != nil || !reflect.DeepEqual(c, got) {
		t.Fatalf("%v %v", got, e)
	}
}
func TestFamily(t *testing.T) {
	if Family("custom", "arch linux") != "arch" || Family("pop", "ubuntu debian") != "debian" || Family("other", "") != "unknown" {
		t.Fatal("distro resolution")
	}
}
