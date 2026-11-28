package gamekit

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestDiscoveryExternalAndDuplicate(t *testing.T) {
	root := t.TempDir()
	lib := t.TempDir()
	must := func(p, s string) {
		t.Helper()
		if e := os.MkdirAll(filepath.Dir(p), 0700); e != nil {
			t.Fatal(e)
		}
		if e := os.WriteFile(p, []byte(s), 0600); e != nil {
			t.Fatal(e)
		}
	}
	must(filepath.Join(root, "steamapps/libraryfolders.vdf"), `"libraryfolders" { "0" { "path" "`+lib+`" } }`)
	must(filepath.Join(lib, "steamapps/appmanifest_287700.acf"), `"AppState" { "appid" "287700" "name" "MGSV" "installdir" "MGSV" }`)
	os.MkdirAll(filepath.Join(lib, "steamapps/common/MGSV"), 0700)
	games, w := DiscoverGames([]string{root, root})
	if len(games) != 1 || len(w) != 0 || !games[0].Installed || games[0].AppID != "287700" {
		t.Fatalf("%+v %v", games, w)
	}
}
func TestVDF(t *testing.T) {
	v, e := ParseVDF(`// comment
"AppState" { "name" "a \"quoted\" game" "path" "C:\\games" }`)
	if e != nil || text(object(v, "AppState"), "name") != `a "quoted" game` {
		t.Fatalf("%v %v", v, e)
	}
	for _, s := range []string{`"x" {`, `"x" "unterminated`, `}`} {
		if _, e := ParseVDF(s); e == nil {
			t.Fatalf("accepted %s", s)
		}
	}
}
func TestRecommendationSandbox(t *testing.T) {
	r := Report{Tools: map[string]bool{"gamemoderun": true, "mangohud": true}}
	rec := Recommend(SteamGame{AppID: "287700"}, r)
	if rec.Options != "gamemoderun %command%" || strings.Contains(rec.Options, "PROTON_NO") {
		t.Fatal(rec)
	}
	rec = Recommend(SteamGame{Flatpak: true}, r)
	if rec.Options != "%command%" || rec.Measurement != "%command%" {
		t.Fatal(rec)
	}
}
func TestInspectBinary(t *testing.T) {
	exe, e := os.Executable()
	if e != nil {
		t.Fatal(e)
	}
	info, e := InspectBinary(exe)
	if e != nil || !strings.HasPrefix(info, "ELF") {
		t.Fatalf("%s %v", info, e)
	}
	p := filepath.Join(t.TempDir(), "fake.exe")
	os.WriteFile(p, []byte("not an executable"), 0600)
	if _, e := InspectBinary(p); e == nil {
		t.Fatal("fake accepted")
	}
}
