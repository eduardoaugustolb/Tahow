package gamekit

import (
	"slices"
	"testing"
)

func TestAdaptiveResolution(t *testing.T) {
	if got := (dimensions{1920, 1080}).adaptiveBase(); got != (dimensions{1280, 720}) {
		t.Fatalf("base 16:9: %v", got)
	}
	if got := (dimensions{1920, 1200}).adaptiveBase(); got != (dimensions{1152, 720}) {
		t.Fatalf("base 16:10: %v", got)
	}
	if got := (dimensions{1920, 1200}).scaled(80); got != (dimensions{1536, 960}) {
		t.Fatalf("16:10 a 80%%: %v", got)
	}
	if got := (dimensions{2560, 1080}).scaled(70); got != (dimensions{1792, 756}) {
		t.Fatalf("ultrawide a 70%%: %v", got)
	}
	for _, tc := range []struct {
		scale int
		fps   float64
		want  int
	}{{100, 27, 90}, {90, 30, 90}, {90, 36, 100}, {60, 20, 60}} {
		if got := adaptiveScale(tc.scale, 30, tc.fps); got != tc.want {
			t.Errorf("escala %d com %.1f FPS: %d, queria %d", tc.scale, tc.fps, got, tc.want)
		}
	}

	cmd := AdaptiveCommand([]string{"gamemoderun", "gamescope", "-f", "--", "wine", "PES 2019.exe"}, true, 30, "/tmp/gamekit", "/tmp/stats")
	if !slices.Equal(cmd[len(cmd)-7:], []string{"--", "/tmp/gamekit", "adaptive-session", "30", "/tmp/stats", "wine", "PES 2019.exe"}) {
		t.Fatalf("comando inesperado: %q", cmd)
	}
}
