package main

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"time"
)

const (
	reset  = "\x1b[0m"
	bold   = "\x1b[1m"
	dim    = "\x1b[2m"
	red    = "\x1b[31m"
	green  = "\x1b[32m"
	yellow = "\x1b[33m"
	cyan   = "\x1b[36m"
	strike = "\x1b[9m"
)

var (
	scopes  = []string{"global", "cwd", "session"}
	sources = []string{"history", "snippets"}
)

// state is the finder's current mode, kept in a file so fzf's reload commands can share it.
type state struct {
	Scope, Source string
	ShowIgnored   bool
}

func readState(path string) state {
	st := state{"global", "history", false}
	if b, err := os.ReadFile(path); err == nil {
		if f := strings.Fields(string(b)); len(f) == 3 {
			st = state{f[0], f[1], f[2] == "true"}
		}
	}
	return st
}

func (st state) write(path string) error {
	return os.WriteFile(path, []byte(fmt.Sprintf("%s %s %t\n", st.Scope, st.Source, st.ShowIgnored)), 0o600)
}

func next(list []string, cur string) string {
	for i, v := range list {
		if v == cur {
			return list[(i+1)%len(list)]
		}
	}
	return list[0]
}

func header(st state, todos int) string {
	return headerStatus(st, todos) + dim + "\nenter run · tab edit · ^o scope · ^r source · ^s save to inbox · ^x ignore · alt-x show ignored" + reset
}

// headerStatus is the header without key hints, for finders with their own bindings (supermux).
func headerStatus(st state, todos int) string {
	h := fmt.Sprintf("scope: %s · source: %s", st.Scope, st.Source)
	if todos > 0 {
		h += fmt.Sprintf(" · %s%d TODO%s", yellow, todos, reset)
	}
	if st.ShowIgnored {
		h += " · showing ignored"
	}
	return h
}

// oneLine keeps fzf rows on one line and free of the tab field delimiter.
func oneLine(s string) string { return strings.NewReplacer("\n", " ↵ ", "\t", " ").Replace(s) }

func historyRow(r Record, now int64, ignored bool) string {
	mark := green + "✓" + reset
	if r.Exit > 0 {
		mark = red + "✗" + reset
	} else if r.Exit < 0 {
		mark = dim + "·" + reset
	}
	durColor := dim
	if r.Duration >= 10_000 {
		durColor = yellow
	}
	prog, rest, _ := strings.Cut(oneLine(r.Cmd), " ")
	if rest != "" {
		rest = " " + rest
	}
	meta := fmt.Sprintf("%s %s%4s%s %s%7s%s ", mark, dim, fmtAge(now, r.TS), reset, durColor, fmtDur(r.Duration), reset)
	if ignored {
		return meta + "\t" + dim + strike + prog + rest + reset
	}
	return meta + "\t" + bold + prog + reset + rest
}

func snippetRow(s Snippet) string {
	todo := ""
	if s.Todo() {
		todo = yellow + "TODO " + reset
	}
	desc := s.Desc
	if s.Todo() {
		desc = strings.TrimSpace(strings.TrimPrefix(strings.TrimPrefix(desc, "TODO"), ":"))
	}
	meta := cyan + "»" + reset + " "
	return fmt.Sprintf("%s\t%s[%s]%s %s%s  %s%s%s", meta, cyan, s.Group, reset, todo, oneLine(desc), dim, oneLine(s.Cmd), reset)
}

// writeList emits NUL-terminated fzf rows: meta\tsearchable\tkind\tpayload, where payload is the command (h)
// or snippet id (s). Only searchable is matched: the command for history; group, description and command for snippets.
func writeList(w io.Writer, st state, cwd, session string, now int64) error {
	if st.Source != "snippets" {
		recs, err := loadHistory()
		if err != nil {
			return err
		}
		ignored, err := loadIgnored()
		if err != nil {
			return err
		}
		for _, r := range filterHistory(recs, st.Scope, cwd, session) {
			if ignored[r.Cmd] && !st.ShowIgnored {
				continue
			}
			fmt.Fprintf(w, "%s\th\t%s\x00", historyRow(r, now, ignored[r.Cmd]), r.Cmd)
		}
	}
	if st.Source != "history" {
		for _, s := range loadSnippets(snippetDir()) {
			fmt.Fprintf(w, "%s\ts\t%s\x00", snippetRow(s), s.ID())
		}
	}
	return nil
}

func shq(s string) string { return "'" + strings.ReplaceAll(s, "'", `'\''`) + "'" }

var errNoSelection = errors.New("no selection")

// pick runs the finder and returns ("run"|"edit", command).
func pick(query string) (string, string, error) {
	self, err := os.Executable()
	if err != nil {
		return "", "", err
	}
	stf, err := os.CreateTemp("", "recall-state-")
	if err != nil {
		return "", "", err
	}
	stf.Close()
	defer os.Remove(stf.Name())
	st := state{"global", "history", false}
	if err := st.write(stf.Name()); err != nil {
		return "", "", err
	}

	r, sf := shq(self), shq(stf.Name())
	reload := fmt.Sprintf("+reload(%s list --state %s)+transform-header(%s _header --state %s)", r, sf, r, sf)
	args := []string{
		"--ansi", "--read0", "--print0", "--delimiter", "\t", "--with-nth", "1,2", "--nth", "2", "--tabstop", "1", "--no-hscroll",
		"--scheme", "history", "--expect", "tab", "--height", "60%", "--layout", "reverse",
		"--with-shell", "bash -c", "--query", query,
		"--header", header(st, countTodos(loadSnippets(snippetDir()))),
		"--bind", fmt.Sprintf("ctrl-o:execute-silent(%s _cycle scope %s)%s", r, sf, reload),
		"--bind", fmt.Sprintf("ctrl-r:execute-silent(%s _cycle source %s)%s", r, sf, reload),
		"--bind", fmt.Sprintf("ctrl-s:execute-silent(%s _save-row {3} {4..})%s", r, reload),
		"--bind", fmt.Sprintf("ctrl-x:execute-silent(%s _ignore-row {3} {4..})%s", r, reload),
		"--bind", fmt.Sprintf("alt-x:execute-silent(%s _cycle ignored %s)%s", r, sf, reload),
	}
	var list bytes.Buffer
	if err := writeList(&list, st, cwd(), os.Getenv("RECALL_SESSION"), time.Now().Unix()); err != nil {
		return "", "", err
	}
	cmd := exec.Command("fzf", args...)
	cmd.Stdin, cmd.Stderr = &list, os.Stderr
	out, err := cmd.Output()
	var exitErr *exec.ExitError
	if errors.As(err, &exitErr) && (exitErr.ExitCode() == 1 || exitErr.ExitCode() == 130) {
		return "", "", errNoSelection
	}
	if err != nil {
		return "", "", fmt.Errorf("fzf: %w", err)
	}
	key, line, _ := strings.Cut(string(out), "\x00")
	line = strings.TrimSuffix(line, "\x00")
	f := strings.SplitN(line, "\t", 4)
	if len(f) != 4 {
		return "", "", errNoSelection
	}
	action := "run"
	if key == "tab" {
		action = "edit"
	}
	kind, payload := f[2], f[3]
	if kind == "h" {
		return action, payload, nil
	}
	resolved, err := resolveSnippet(payload)
	return action, resolved, err
}

// resolveSnippet turns a snippet id (file:offset) into a runnable command, prompting for placeholders on the tty.
func resolveSnippet(id string) (string, error) {
	i := strings.LastIndex(id, ":")
	off, err := strconv.ParseUint(id[i+1:], 10, 64)
	if i < 0 || err != nil {
		return "", fmt.Errorf("bad snippet id %q", id)
	}
	stmt, err := findStmt(id[:i], uint(off))
	if err != nil {
		return "", err
	}
	files, _ := snippetFiles(snippetDir())
	defer setTTY("icanon", "echo", "icrnl", "isig")()
	return ttyResolver(files).resolve(stmt)
}

// writePreview prints the full command and its details for a finder row (kind h: command, s: snippet id).
func writePreview(w io.Writer, kind, payload string, now int64) error {
	if kind == "s" {
		for _, s := range loadSnippets(snippetDir()) {
			if s.ID() == payload {
				fmt.Fprintf(w, "%s[%s]%s %s\n%s%s%s\n\n%s\n", cyan, s.Group, reset, s.Desc, dim, s.File, reset, s.Cmd)
				return nil
			}
		}
		return fmt.Errorf("snippet %q not found", payload)
	}
	recs, err := loadHistory()
	if err != nil {
		return err
	}
	for _, r := range filterHistory(recs, "global", "", "") {
		if r.Cmd == payload {
			fmt.Fprintf(w, "%s\n\n%sexit %d · took %s · %s ago\nran in %s%s\n", r.Cmd, dim, r.Exit, strings.TrimSpace(fmtDur(r.Duration)), fmtAge(now, r.TS), r.Cwd, reset)
			return nil
		}
	}
	fmt.Fprintln(w, payload)
	return nil
}

// setTTY applies stty settings and returns a func restoring the previous mode. Used for line mode
// because readline leaves the terminal raw during bind -x (no echo, Enter sends no newline).
func setTTY(settings ...string) func() {
	stty := func(args ...string) string {
		tty, err := os.Open("/dev/tty")
		if err != nil {
			return ""
		}
		defer tty.Close()
		cmd := exec.Command("stty", args...)
		cmd.Stdin = tty
		out, _ := cmd.Output()
		return strings.TrimSpace(string(out))
	}
	saved := stty("-g")
	stty(settings...)
	return func() {
		if saved != "" {
			stty(saved)
		}
	}
}

func cwd() string {
	d, _ := os.Getwd()
	return d
}

// segmentStart returns the byte offset where the command under the cursor begins: just after the last
// unquoted | & ; ( or backtick before point (covers |, &&, ||, $(, <(), skipping leading blanks.
func segmentStart(line string, point int) int {
	start, inS, inD := 0, false, false
	for i := 0; i < point; i++ {
		switch c := line[i]; {
		case c == '\\' && !inS:
			i++
		case c == '\'' && !inD:
			inS = !inS
		case c == '"' && !inS:
			inD = !inD
		case inS:
		case c == '`', c == '(' && (!inD || i > 0 && line[i-1] == '$'):
			start = i + 1
		case !inD && strings.IndexByte("|&;\n", c) >= 0:
			start = i + 1
		}
	}
	for start < point && (line[start] == ' ' || line[start] == '\t') {
		start++
	}
	return min(start, point)
}

// pickInline runs the finder for the segment under the cursor (point is in characters, like
// READLINE_POINT) and returns the action, the new line and the new cursor position.
func pickInline(line string, point int) (string, string, int, error) {
	runes := []rune(line)
	point = max(0, min(point, len(runes)))
	at := len(string(runes[:point]))
	start := segmentStart(line, at)
	action, cmd, err := pick(line[start:at])
	if err != nil {
		return "", "", 0, err
	}
	before, after := line[:start], line[at:]
	// inserting into a larger command: never run a line you haven't seen
	if strings.TrimSpace(before) != "" || strings.TrimSpace(after) != "" {
		action = "edit"
	}
	return action, before + cmd + after, len([]rune(before + cmd)), nil
}
