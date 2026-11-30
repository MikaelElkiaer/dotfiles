package main

import (
	"bytes"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Record is one executed command. On disk: ts\tduration_ms\texit\tcwd\tsession\tcmd\0
// cmd is last so tabs and newlines inside it survive.
type Record struct {
	TS       int64
	Duration int64
	Exit     int
	Cwd      string
	Session  string
	Cmd      string
}

func (r Record) encode() string {
	return fmt.Sprintf("%d\t%d\t%d\t%s\t%s\t%s\x00", r.TS, r.Duration, r.Exit, r.Cwd, r.Session, r.Cmd)
}

func historyPath() string {
	if p := os.Getenv("RECALL_HISTORY"); p != "" {
		return p
	}
	base := os.Getenv("XDG_DATA_HOME")
	if base == "" {
		base = filepath.Join(os.Getenv("HOME"), ".local", "share")
	}
	return filepath.Join(base, "recall", "history")
}

// Ignored commands live beside the history file so the history itself stays append-only.
func ignoredPath() string { return historyPath() + ".ignored" }

func loadIgnored() (map[string]bool, error) {
	data, err := os.ReadFile(ignoredPath())
	if os.IsNotExist(err) {
		return map[string]bool{}, nil
	}
	set := map[string]bool{}
	for _, c := range bytes.Split(data, []byte{0}) {
		if len(c) > 0 {
			set[string(c)] = true
		}
	}
	return set, err
}

// toggleIgnored ignores cmd, or un-ignores it if it already is.
func toggleIgnored(cmd string) error {
	set, err := loadIgnored()
	if err != nil {
		return err
	}
	set[cmd] = !set[cmd]
	var buf bytes.Buffer
	for c, on := range set {
		if on {
			buf.WriteString(c + "\x00")
		}
	}
	if err := os.MkdirAll(filepath.Dir(ignoredPath()), 0o700); err != nil {
		return err
	}
	tmp := ignoredPath() + ".tmp"
	if err := os.WriteFile(tmp, buf.Bytes(), 0o600); err != nil {
		return err
	}
	return os.Rename(tmp, ignoredPath())
}

// parseHistory skips malformed records (e.g. a write cut short by a crash).
func parseHistory(data []byte) []Record {
	var recs []Record
	for _, raw := range bytes.Split(data, []byte{0}) {
		f := strings.SplitN(string(raw), "\t", 6)
		if len(f) < 6 || f[5] == "" {
			continue
		}
		ts, err1 := strconv.ParseInt(f[0], 10, 64)
		dur, err2 := strconv.ParseInt(f[1], 10, 64)
		exit, err3 := strconv.Atoi(f[2])
		if err1 != nil || err2 != nil || err3 != nil {
			continue
		}
		recs = append(recs, Record{ts, dur, exit, f[3], f[4], f[5]})
	}
	return recs
}

// shortcut: reads the whole file per listing; fine to a few hundred MB, index it if it gets slow.
func loadHistory() ([]Record, error) {
	data, err := os.ReadFile(historyPath())
	if os.IsNotExist(err) {
		return nil, nil
	}
	return parseHistory(data), err
}

// filterHistory returns newest first, one entry per distinct command (latest run wins).
func filterHistory(recs []Record, scope, cwd, session string) []Record {
	seen := map[string]bool{}
	var out []Record
	for i := len(recs) - 1; i >= 0; i-- {
		r := recs[i]
		if (scope == "cwd" && r.Cwd != cwd) || (scope == "session" && r.Session != session) || seen[r.Cmd] {
			continue
		}
		seen[r.Cmd] = true
		out = append(out, r)
	}
	return out
}

// importAtuin merges atuin's history in front of the existing file, skipping exact (ts, cmd) duplicates
// so running it twice is harmless.
func importAtuin() (int, error) {
	format := strings.Join([]string{"{time}", "{duration}", "{exit}", "{directory}", "{session}", "{command}"}, "\t")
	out, err := exec.Command("atuin", "history", "list", "--print0", "--tz", "+0", "--format", format).Output()
	if err != nil {
		return 0, fmt.Errorf("atuin history list: %w", err)
	}
	existing, err := loadHistory()
	if err != nil {
		return 0, err
	}
	seen := map[string]bool{}
	for _, r := range existing {
		seen[fmt.Sprint(r.TS, r.Cmd)] = true
	}
	var buf bytes.Buffer
	n := 0
	for _, raw := range bytes.Split(out, []byte{0}) {
		f := strings.SplitN(strings.TrimPrefix(string(raw), "\n"), "\t", 6)
		if len(f) < 6 || f[5] == "" {
			continue
		}
		t, err := time.Parse(time.DateTime, f[0])
		if err != nil {
			continue
		}
		exit, _ := strconv.Atoi(f[2])
		r := Record{t.Unix(), parseAtuinDuration(f[1]), exit, f[3], "atuin-" + f[4], f[5]}
		if seen[fmt.Sprint(r.TS, r.Cmd)] {
			continue
		}
		buf.WriteString(r.encode())
		n++
	}
	for _, r := range existing {
		buf.WriteString(r.encode())
	}
	path := historyPath()
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return 0, err
	}
	tmp := path + ".import"
	if err := os.WriteFile(tmp, buf.Bytes(), 0o600); err != nil {
		return 0, err
	}
	return n, os.Rename(tmp, path)
}

// parseAtuinDuration reads atuin's rounded single-unit durations ("11ms", "3s", "2m", "10h", "13d") as ms.
func parseAtuinDuration(s string) int64 {
	units := []struct {
		suffix string
		ms     float64
	}{{"ns", 1e-6}, {"µs", 1e-3}, {"us", 1e-3}, {"ms", 1}, {"s", 1e3}, {"m", 60e3}, {"h", 3600e3}, {"d", 86400e3}}
	for _, u := range units {
		if v, ok := strings.CutSuffix(s, u.suffix); ok {
			if n, err := strconv.ParseFloat(v, 64); err == nil {
				return int64(n * u.ms)
			}
		}
	}
	return 0
}

func fmtDur(ms int64) string {
	switch {
	case ms < 1000:
		return fmt.Sprintf("%dms", ms)
	case ms < 60_000:
		return fmt.Sprintf("%.1fs", float64(ms)/1000)
	case ms < 3_600_000:
		return fmt.Sprintf("%dm%02ds", ms/60_000, ms/1000%60)
	default:
		return fmt.Sprintf("%dh%02dm", ms/3_600_000, ms/60_000%60)
	}
}

func fmtAge(now, ts int64) string {
	d := now - ts
	switch {
	case d < 60:
		return fmt.Sprintf("%ds", max(d, 0))
	case d < 3600:
		return fmt.Sprintf("%dm", d/60)
	case d < 86400:
		return fmt.Sprintf("%dh", d/3600)
	case d < 86400*365:
		return fmt.Sprintf("%dd", d/86400)
	default:
		return fmt.Sprintf("%dy", d/(86400*365))
	}
}
