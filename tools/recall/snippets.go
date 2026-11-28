package main

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"

	"mvdan.cc/sh/v3/syntax"
)

// Snippet is one statement inside a `cmd:<group>() { ... }` function.
type Snippet struct {
	File  string
	Off   uint
	Group string
	Desc  string
	Cmd   string
}

func (s Snippet) ID() string { return fmt.Sprintf("%s:%d", s.File, s.Off) }
func (s Snippet) Todo() bool { return strings.HasPrefix(s.Desc, "TODO") }

func snippetDir() string {
	if d := os.Getenv("RECALL_SNIPPETS"); d != "" {
		return d
	}
	base := os.Getenv("XDG_CONFIG_HOME")
	if base == "" {
		base = filepath.Join(os.Getenv("HOME"), ".config")
	}
	return filepath.Join(base, "recall", "snippets")
}

func snippetFiles(dir string) ([]string, error) { return filepath.Glob(filepath.Join(dir, "*.bash")) }

func parseFile(src []byte, name string) (*syntax.File, error) {
	return syntax.NewParser(syntax.KeepComments(true), syntax.Variant(syntax.LangBash)).Parse(bytes.NewReader(src), name)
}

type cmdFunc struct {
	group string
	body  *syntax.Block
}

// cmdFuncs returns the top-level `cmd:<group>` functions with a `{ }` body, in source order.
// `cmd` or `cmd:` without a group takes the file name (git.bash → git).
func cmdFuncs(f *syntax.File, file string) []cmdFunc {
	var out []cmdFunc
	for _, st := range f.Stmts {
		fn, ok := st.Cmd.(*syntax.FuncDecl)
		if !ok || fn.Name == nil {
			continue
		}
		group, ok := strings.CutPrefix(fn.Name.Value, "cmd:")
		if !ok {
			if fn.Name.Value != "cmd" {
				continue
			}
			group = ""
		}
		if group == "" {
			group = strings.TrimSuffix(filepath.Base(file), ".bash")
		}
		if b, ok := fn.Body.Cmd.(*syntax.Block); ok {
			out = append(out, cmdFunc{group, b})
		}
	}
	return out
}

func parseSnippets(file string, src []byte) ([]Snippet, error) {
	f, err := parseFile(src, file)
	if err != nil {
		return nil, err
	}
	var out []Snippet
	for _, fn := range cmdFuncs(f, file) {
		for _, s := range fn.body.Stmts {
			out = append(out, Snippet{file, s.Pos().Offset(), fn.group, describe(s), printStmt(s)})
		}
	}
	return out, nil
}

// describe uses the comment directly above the statement, else a trailing one.
func describe(s *syntax.Stmt) string {
	desc := ""
	for _, c := range s.Comments {
		if c.Hash.Offset() < s.Pos().Offset() {
			desc = c.Text
		} else if desc == "" {
			desc = c.Text
		}
	}
	return strings.TrimSpace(desc)
}

func printStmt(s *syntax.Stmt) string {
	cp := *s
	cp.Comments = nil
	var buf bytes.Buffer
	syntax.NewPrinter().Print(&buf, &cp)
	return strings.TrimSpace(buf.String())
}

// loadSnippets skips files that fail to parse, warning on stderr so one broken file doesn't hide the rest.
func loadSnippets(dir string) []Snippet {
	files, _ := snippetFiles(dir)
	var out []Snippet
	for _, file := range files {
		src, err := os.ReadFile(file)
		if err == nil {
			var s []Snippet
			if s, err = parseSnippets(file, src); err == nil {
				out = append(out, s...)
			}
		}
		if err != nil {
			fmt.Fprintf(os.Stderr, "recall: skipping %s: %v\n", file, err)
		}
	}
	return out
}

func countTodos(snips []Snippet) int {
	n := 0
	for _, s := range snips {
		if s.Todo() {
			n++
		}
	}
	return n
}

// findStmt locates the snippet statement at byte offset off in file.
func findStmt(file string, off uint) (*syntax.Stmt, error) {
	src, err := os.ReadFile(file)
	if err != nil {
		return nil, err
	}
	f, err := parseFile(src, file)
	if err != nil {
		return nil, err
	}
	for _, fn := range cmdFuncs(f, file) {
		for _, s := range fn.body.Stmts {
			if s.Pos().Offset() == off {
				return s, nil
			}
		}
	}
	return nil, fmt.Errorf("no snippet at %s:%d (file changed?)", file, off)
}

var errCancelled = errors.New("cancelled")

// noPickerExit is what the picker runner exits with when arg:<name> isn't defined (navi's free-text variables).
const noPickerExit = 254

type resolver struct {
	// run executes picker arg:<name> and returns its trimmed stdout and exit code.
	run func(name string) (string, int, error)
	// prompt asks the user for a value; errCancelled on EOF.
	prompt func(msg string) (string, error)
}

// argName returns "commit" for $(arg:commit), "" for any other command substitution.
func argName(cs *syntax.CmdSubst) string {
	if len(cs.Stmts) != 1 {
		return ""
	}
	call, ok := cs.Stmts[0].Cmd.(*syntax.CallExpr)
	if !ok || len(call.Args) != 1 || len(cs.Stmts[0].Redirs) > 0 {
		return ""
	}
	name, ok := strings.CutPrefix(call.Args[0].Lit(), "arg:")
	if !ok {
		return ""
	}
	return name
}

// resolve replaces every $(arg:x) in s with the picked value, quoted for its context, and prints the result.
func (r resolver) resolve(s *syntax.Stmt) (string, error) {
	values := map[string]string{}
	var failure error
	value := func(name string) (string, bool) {
		if v, ok := values[name]; ok {
			return v, true
		}
		v, code, err := r.run(name)
		if err != nil || code != 0 || v == "" {
			why := "returned nothing"
			if code == noPickerExit {
				why = "has no picker"
			} else if err != nil {
				why = "failed: " + err.Error()
			} else if code != 0 {
				why = fmt.Sprintf("failed (exit %d)", code)
			}
			v, err = r.prompt(fmt.Sprintf("arg:%s %s — enter %s manually, or Ctrl-C to cancel: ", name, why, name))
			if err != nil {
				failure = err
				return "", false
			}
		}
		values[name] = v
		return v, true
	}
	replace := func(parts []syntax.WordPart, quoted bool) {
		for i, p := range parts {
			cs, ok := p.(*syntax.CmdSubst)
			if !ok || failure != nil {
				continue
			}
			name := argName(cs)
			if name == "" {
				continue
			}
			v, ok := value(name)
			if !ok {
				return
			}
			if quoted {
				v = strings.NewReplacer(`\`, `\\`, `"`, `\"`, `$`, `\$`, "`", "\\`").Replace(v)
			} else if q, err := syntax.Quote(v, syntax.LangBash); err == nil {
				v = q
			} else {
				failure = fmt.Errorf("arg:%s: cannot quote value: %w", name, err)
				return
			}
			parts[i] = &syntax.Lit{Value: v}
		}
	}
	syntax.Walk(s, func(n syntax.Node) bool {
		switch n := n.(type) {
		case *syntax.Word:
			replace(n.Parts, false)
		case *syntax.DblQuoted:
			replace(n.Parts, true)
		}
		return failure == nil
	})
	if failure != nil {
		return "", failure
	}
	return printStmt(s), nil
}

// ttyResolver runs pickers with all snippet files sourced, attached to the terminal.
func ttyResolver(files []string) resolver {
	return resolver{
		run: func(name string) (string, int, error) {
			tty, err := os.OpenFile("/dev/tty", os.O_RDWR, 0)
			if err != nil {
				return "", 0, err
			}
			defer tty.Close()
			script := `for f in "${@:2}"; do source "$f"; done; declare -F "arg:$1" >/dev/null || exit ` + fmt.Sprint(noPickerExit) + `; "arg:$1"`
			cmd := exec.Command("bash", append([]string{"-c", script, "recall", name}, files...)...)
			cmd.Stdin, cmd.Stderr = tty, tty
			out, err := cmd.Output()
			var exitErr *exec.ExitError
			if errors.As(err, &exitErr) {
				return "", exitErr.ExitCode(), nil
			}
			return strings.TrimRight(string(out), "\n"), 0, err
		},
		prompt: func(msg string) (string, error) {
			tty, err := os.OpenFile("/dev/tty", os.O_RDWR, 0)
			if err != nil {
				return "", err
			}
			defer tty.Close()
			// Ctrl-C as the EOF char instead of SIGINT: a signal would also hit the shell running the widget
			defer setTTY("-isig", "eof", "^C")()
			fmt.Fprintf(tty, "\x1b[33m%s\x1b[0m", msg)
			buf := make([]byte, 64*1024)
			n, err := tty.Read(buf) // line mode: returns one line, or a partial one on EOF
			line := string(buf[:n])
			if err != nil || !strings.HasSuffix(line, "\n") {
				fmt.Fprintln(tty)
				return "", errCancelled
			}
			return strings.TrimRight(line, "\r\n"), nil
		},
	}
}

const inboxTodo = "# TODO: describe"

// groupStatements wraps `a; b` in braces, since each statement in a cmd: body is its own snippet.
func groupStatements(cmd string) (string, error) {
	parsed, err := parseFile([]byte(cmd), "cmd")
	if err != nil || len(parsed.Stmts) < 2 {
		return cmd, err
	}
	if strings.Contains(cmd, "\n") || strings.HasSuffix(cmd, ";") || strings.HasSuffix(cmd, "&") {
		return "{\n" + cmd + "\n  }", nil
	}
	return "{ " + cmd + "; }", nil
}

// saveToInbox appends cmd under a TODO comment at the end of cmd() in <dir>/inbox.bash.
func saveToInbox(dir, cmd string) error {
	cmd = strings.TrimSpace(cmd)
	cmd, err := groupStatements(cmd)
	if err != nil {
		return fmt.Errorf("not valid bash, not saving: %w", err)
	}
	path := filepath.Join(dir, "inbox.bash")
	insert := "  " + inboxTodo + "\n  " + cmd + "\n"
	src, err := os.ReadFile(path)
	if os.IsNotExist(err) {
		src, err = nil, nil
	}
	if err != nil {
		return err
	}
	f, err := parseFile(src, path)
	if err != nil {
		return fmt.Errorf("%s: %w", path, err)
	}
	var b *syntax.Block
	for _, fn := range cmdFuncs(f, path) {
		if fn.group == "inbox" {
			b = fn.body
		}
	}
	if b == nil {
		// bash rejects an empty `{ }`, so create the function with this first entry
		if len(src) > 0 {
			src = append(src, '\n')
		}
		return os.WriteFile(path, append(src, "cmd() {\n"+insert+"}\n"...), 0o644)
	}
	at := int(b.Rbrace.Offset())
	if at > 0 && src[at-1] != '\n' {
		insert = "\n" + insert
	}
	out := append(append(append([]byte{}, src[:at]...), insert...), src[at:]...)
	return os.WriteFile(path, out, 0o644)
}
