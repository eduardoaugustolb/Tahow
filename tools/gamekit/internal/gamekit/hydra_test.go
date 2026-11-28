package gamekit

import (
	"encoding/json"
	"github.com/syndtr/goleveldb/leveldb"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestHydraDiscovery(t *testing.T) {
	p := filepath.Join(t.TempDir(), "hydra-db")
	exe, e := os.Executable()
	if e != nil {
		t.Fatal(e)
	}
	db, e := leveldb.OpenFile(p, nil)
	if e != nil {
		t.Fatal(e)
	}
	g := HydraGame{Title: "Test Game", Shop: "steam", ObjectID: "287700", Executable: exe, GameMode: true, WinePrefix: "/prefix", LaunchOptions: "existing"}
	b, _ := json.Marshal(g)
	db.Put([]byte("!games!steam:287700"), b, nil)
	g.Deleted = true
	b, _ = json.Marshal(g)
	db.Put([]byte("!games!deleted"), b, nil)
	db.Put([]byte("!auth!secret"), []byte("not game JSON"), nil)
	db.Close()
	games, w := DiscoverHydra([]string{p, p})
	if len(w) != 0 || len(games) != 1 || !games[0].Available || games[0].LaunchOptions != "existing" {
		t.Fatalf("%+v %v", games, w)
	}
	db, e = leveldb.OpenFile(p, nil)
	if e != nil {
		t.Fatal(e)
	}
	defer db.Close()
	after, e := db.Get([]byte("!games!steam:287700"), nil)
	var saved HydraGame
	json.Unmarshal(after, &saved)
	if e != nil || saved.LaunchOptions != "existing" {
		t.Fatal("record changed")
	}
}
func TestLocalPath(t *testing.T) {
	exe, e := os.Executable()
	if e != nil {
		t.Fatal(e)
	}
	rec, e := LocalRecommendation(exe, "Local", "", Report{Tools: map[string]bool{}})
	if e != nil || !strings.HasPrefix(rec.Binary, "ELF") {
		t.Fatalf("%+v %v", rec, e)
	}
	if _, e := LocalRecommendation(t.TempDir(), "", "", Report{}); e == nil {
		t.Fatal("directory accepted")
	}
	if _, e := LocalRecommendation("/nonexistent/gamekit.exe", "", "", Report{}); e == nil {
		t.Fatal("missing file accepted")
	}
}
