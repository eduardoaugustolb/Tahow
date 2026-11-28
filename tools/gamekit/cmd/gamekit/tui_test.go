package main

import (
	"encoding/json"
	"game-linux-setup/internal/gamekit"
	tea "github.com/charmbracelet/bubbletea"
	"os/exec"
	"path/filepath"
	"testing"
)

func TestCLIProfileReplacement(t *testing.T) {
	t.Setenv("XDG_CONFIG_HOME", t.TempDir())
	if e := run([]string{"add", "--gamemode=false", "sample", "--", "/bin/true", "literal space"}); e != nil {
		t.Fatal(e)
	}
	if e := run([]string{"add", "sample", "--", "other"}); e == nil {
		t.Fatal("duplicate accepted")
	}
	if e := run([]string{"add", "--replace", "--gamemode=false", "sample", "--", "/bin/echo", "new"}); e != nil {
		t.Fatal(e)
	}
	c, e := gamekit.Load()
	if e != nil || len(c.Profiles) != 1 || c.Profiles[0].Command[1] != "new" {
		t.Fatalf("%+v %v", c, e)
	}
}
func TestTUIUsesCLI(t *testing.T) {
	t.Setenv("XDG_CONFIG_HOME", t.TempDir())
	exe := filepath.Join(t.TempDir(), "gamekit")
	build := exec.Command("go", "build", "-buildvcs=false", "-o", exe, ".")
	if b, e := build.CombinedOutput(); e != nil {
		t.Fatalf("build: %s %v", b, e)
	}
	m := model{cli: exe, height: 24}
	m.newProfile(gamekit.Profile{Name: "UI test", Command: []string{"/bin/echo", "space arg", "$(literal)"}})
	cmd, e := m.saveForm()
	if e != nil {
		t.Fatal(e)
	}
	result := cmd().(resultMsg)
	if result.err != nil {
		t.Fatalf("%v %s", result.err, result.output)
	}
	state := m.refresh()().(loadedMsg).state
	if len(state.profiles) != 1 || state.profiles[0].Command[2] != "$(literal)" {
		t.Fatalf("%+v", state.profiles)
	}
	m.editor = nil
	m.state = state
	m.tab = 1
	next, _ := m.Update(tea.KeyMsg{Type: tea.KeyRunes, Runes: []rune{'e'}})
	edited := next.(model)
	edited.editor.values[2] = "edited argument"
	cmd, e = edited.saveForm()
	if e != nil {
		t.Fatal(e)
	}
	if result = cmd().(resultMsg); result.err != nil {
		t.Fatalf("%v %s", result.err, result.output)
	}
	var profiles []gamekit.Profile
	if e = m.query([]string{"profiles"}, &profiles); e != nil || len(profiles) != 1 || profiles[0].Command[1] != "edited argument" {
		t.Fatalf("%+v %v", profiles, e)
	}
	next, cmd = m.Update(tea.KeyMsg{Type: tea.KeyRunes, Runes: []rune{'d'}})
	if cmd != nil {
		t.Fatal("deleted without confirmation")
	}
	next, cmd = next.(model).Update(tea.KeyMsg{Type: tea.KeyEnter})
	if cmd == nil {
		t.Fatal("missing delete action")
	}
	if result = cmd().(resultMsg); result.err != nil {
		t.Fatal(result)
	}
	b, e := exec.Command(exe, "profiles").Output()
	if e != nil {
		t.Fatal(e)
	}
	json.Unmarshal(b, &profiles)
	if len(profiles) != 0 {
		t.Fatal("not removed")
	}
}
func TestFormTypingDoesNotQuit(t *testing.T) {
	m := model{}
	m.newProfile(gamekit.Profile{})
	next, cmd := m.Update(tea.KeyMsg{Type: tea.KeyRunes, Runes: []rune{'q'}})
	if cmd != nil || next.(model).editor.values[0] != "q" {
		t.Fatal("q must type in form")
	}
}
