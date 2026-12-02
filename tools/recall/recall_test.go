package main

import (
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
)

func TestParseHistory(t *testing.T) {
	recs := []Record{
		{100, 5, 0, "/a", "s1", "echo 'tab\there'\nsecond line"},
		{200, 12000, 1, "/b", "s2", "false"},
	}
	var data string
	for _, r := range recs {
		data += r.encode()
	}
	data += "garbage-without-fields\x00300\t1\t0\t/a\ts1" // malformed + truncated record
	got := parseHistory([]byte(data))
	if !reflect.DeepEqual(got, recs) {
		t.Fatalf("got %#v", got)
	}
}

func TestFilterHistory(t *testing.T) {
	recs := []Record{
		{1, 0, 0, "/a", "s1", "ls"},
		{2, 0, 0, "/b", "s2", "pwd"},
		{3, 0, 0, "/a", "s2", "ls"},
		{4, 0, 0, "/b", "s1", "make"},
	}
	cmds := func(rs []Record) (out []string) {
		for _, r := range rs {
			out = append(out, r.Cmd)
		}
		return
	}
	for _, tc := range []struct {
		scope string
		want  []string
	}{
		{"global", []string{"make", "ls", "pwd"}},
		{"cwd", []string{"ls"}},
		{"session", []string{"make", "ls"}},
	} {
		if got := cmds(filterHistory(recs, tc.scope, "/a", "s1")); !reflect.DeepEqual(got, tc.want) {
			t.Errorf("%s: got %v want %v", tc.scope, got, tc.want)
		}
	}
	if got := filterHistory(recs, "global", "", ""); got[1].TS != 3 {
		t.Errorf("dedup should keep the latest run, got ts %d", got[1].TS)
	}
}

func TestParseAtuinDuration(t *testing.T) {
	for in, want := range map[string]int64{"11ms": 11, "3s": 3000, "2m": 120000, "10h": 36000000, "13d": 1123200000, "0s": 0, "bogus": 0} {
		if got := parseAtuinDuration(in); got != want {
			t.Errorf("%s: got %d want %d", in, got, want)
		}
	}
}

func TestParseSnippets(t *testing.T) {
	src, err := os.ReadFile("testdata/git.bash")
	if err != nil {
		t.Fatal(err)
	}
	snips, err := parseSnippets("git.bash", src)
	if err != nil {
		t.Fatal(err)
	}
	var got []string
	for _, s := range snips {
		got = append(got, s.Group+"|"+s.Desc+"|"+s.Cmd)
	}
	want := []string{
		`git|Interactive rebase|git rebase -i "$(arg:commit)"`,
		`git|Interactive fixup|git commit --fixup="$(arg:commit)"`,
		`git|Interactive revert|git revert "$(arg:commit)"`,
		`git|Switch branch|git switch "$(arg:branch)"`,
		`git|See logs - including deleted|git log --all --full-history`,
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("got\n%s", strings.Join(got, "\n"))
	}
}

func resolveSrc(t *testing.T, src string, r resolver) (string, error) {
	t.Helper()
	f, err := parseFile([]byte("cmd:t() {\n  "+src+"\n}\n"), "t")
	if err != nil {
		t.Fatal(err)
	}
	return r.resolve(cmdFuncs(f, "t.bash")[0].body.Stmts[0])
}

func TestResolve(t *testing.T) {
	calls := 0
	ok := resolver{
		run: func(name string) (string, int, error) {
			calls++
			return map[string]string{"x": "a b", "q": `say "$HOME"`}[name], 0, nil
		},
		prompt: func(string) (string, error) { t.Fatal("unexpected prompt"); return "", nil },
	}
	for src, want := range map[string]string{
		`git switch $(arg:x)`:              `git switch 'a b'`,
		`git switch "$(arg:x)"`:            `git switch "a b"`,
		`echo "$(arg:q)" $(arg:q)`:         `echo "say \"\$HOME\"" 'say "$HOME"'`,
		`echo $(date) "$(arg:x)-$(arg:x)"`: `echo $(date) "a b-a b"`,
	} {
		calls = 0
		got, err := resolveSrc(t, src, ok)
		if err != nil || got != want {
			t.Errorf("%s: got %q (%v) want %q", src, got, err, want)
		}
		if strings.Count(src, "arg:x") > 1 && calls != 1 {
			t.Errorf("%s: picker ran %d times, want once", src, calls)
		}
	}
}

func TestResolveFallbackPrompt(t *testing.T) {
	var msg string
	r := resolver{
		run:    func(string) (string, int, error) { return "", 128, nil },
		prompt: func(m string) (string, error) { msg = m; return "main", nil },
	}
	got, err := resolveSrc(t, `git switch "$(arg:branch)"`, r)
	if err != nil || got != `git switch "main"` {
		t.Fatalf("got %q (%v)", got, err)
	}
	if !strings.Contains(msg, "arg:branch failed (exit 128)") || !strings.Contains(msg, "Ctrl-C to cancel") {
		t.Errorf("prompt should explain why and how to cancel: %q", msg)
	}

	r.prompt = func(string) (string, error) { return "", errCancelled }
	if _, err := resolveSrc(t, `git switch $(arg:branch)`, r); err != errCancelled {
		t.Errorf("want errCancelled, got %v", err)
	}
}

func TestSaveToInbox(t *testing.T) {
	dir := t.TempDir()
	os.WriteFile(filepath.Join(dir, "git.bash"), []byte("cmd:git() {\n  # TODO later\n  git status\n}\n"), 0o644)
	if n := countTodos(loadSnippets(dir)); n != 1 {
		t.Fatalf("todos before: %d", n)
	}
	for _, c := range []string{"kubectl get pods -A", "for i in 1 2; do\n  echo $i\ndone", "sleep 1; false", "a &\nb"} {
		if err := saveToInbox(dir, c); err != nil {
			t.Fatal(err)
		}
	}
	if err := saveToInbox(dir, "echo 'unterminated"); err == nil {
		t.Error("invalid bash should be rejected")
	}
	snips := loadSnippets(dir)
	if n := countTodos(snips); n != 5 {
		t.Fatalf("todos after: %d", n)
	}
	src, _ := os.ReadFile(filepath.Join(dir, "inbox.bash"))
	if !strings.HasPrefix(string(src), "cmd() {\n  # TODO: describe\n  kubectl get pods -A\n") {
		t.Errorf("inbox:\n%s", src)
	}
	if !strings.Contains(string(src), "{ sleep 1; false; }") || !strings.Contains(string(src), "{\na &\nb\n  }") {
		t.Errorf("multi-statement commands should be grouped:\n%s", src)
	}
}

func TestConvertNavi(t *testing.T) {
	src := `% k8s, common
@ utilities, common

; a comment
# Logs
kubectl logs -n <namespace> <pod>

# Patch
kubectl patch --patch='{"name":"<container>"}' "x-<pod>"

kubectl get pods \
  -A

# Two lines
cd /tmp
ls

# Select pod
$ pod: kubectl get pods \
  | fzf
$ ns: kubectl get ns --- --column 1
`
	out, warnings, err := convertNavi(src+"\n% misc\n# Other\nls\n", "k8s")
	if err != nil {
		t.Fatalf("%v\n%s", err, out)
	}
	if len(warnings) != 1 || !strings.Contains(warnings[0], "--column 1") {
		t.Errorf("want one warning about navi options, got %q", warnings)
	}
	snips, err := parseSnippets("k8s.bash", []byte(out))
	if err != nil {
		t.Fatal(err)
	}
	var got []string
	for _, s := range snips {
		got = append(got, s.Group+"|"+s.Desc+"|"+s.Cmd)
	}
	want := []string{
		`k8s|Logs|kubectl logs -n "$(arg:namespace)" "$(arg:pod)"`,
		`k8s|Patch|kubectl patch --patch='{"name":"'"$(arg:container)"'"}' "x-$(arg:pod)"`,
		"k8s|TODO: describe|kubectl get pods \\\n\t-A",
		"k8s|Two lines|{\n\tcd /tmp\n\tls\n}",
		"misc|Other|ls",
	}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("got\n%s\n\nout:\n%s", strings.Join(got, "\n"), out)
	}
	for _, def := range []string{"cmd() {\n", "cmd:misc() {\n", "# Select pod\narg:pod() {", "# FIXME(recall convert): navi options: --column 1\narg:ns() {\n  kubectl get ns\n}"} {
		if !strings.Contains(out, def) {
			t.Errorf("missing %q in:\n%s", def, out)
		}
	}
}

func TestSegmentStart(t *testing.T) {
	for _, tc := range []struct{ line, want string }{
		{"git sta", "git sta"},
		{"kubectl get pods | gr", "gr"},
		{"make && ./run", "./run"},
		{"echo $(git rev", "git rev"},
		{`echo "$(git rev`, "git rev"},
		{"diff <(sort a", "sort a"},
		{"echo `dat", "dat"},
		{`echo "a|b" 'c;d' x`, `echo "a|b" 'c;d' x`},
		{`echo a\|b`, `echo a\|b`},
		{"ls | ", ""},
	} {
		if got := tc.line[segmentStart(tc.line, len(tc.line)):]; got != tc.want {
			t.Errorf("%q: got %q want %q", tc.line, got, tc.want)
		}
	}
}

func TestGroupFromFileName(t *testing.T) {
	src := "cmd() {\n  # a\n  ls\n}\ncmd:() {\n  # b\n  pwd\n}\ncmd:git() {\n  # c\n  git status\n}\ncmd:git() {\n  # d\n  git log\n}\n"
	snips, err := parseSnippets("/x/k8s.bash", []byte(src))
	if err != nil {
		t.Fatal(err)
	}
	var got []string
	for _, s := range snips {
		got = append(got, s.Group+"|"+s.Desc)
	}
	if want := []string{"k8s|a", "k8s|b", "git|c", "git|d"}; !reflect.DeepEqual(got, want) {
		t.Fatalf("got %v", got)
	}
	dir := t.TempDir()
	file := filepath.Join(dir, "k8s.bash")
	os.WriteFile(file, []byte(src), 0o644)
	if s, err := findStmt(file, snips[3].Off); err != nil || printStmt(s) != "git log" {
		t.Errorf("second cmd:git block not found: %v", err)
	}
}

func TestRowsSearchOnlyCommand(t *testing.T) {
	row := historyRow(Record{TS: 0, Duration: 15000, Exit: 1, Cmd: "git\tlog\nx"}, 3600, false)
	f := strings.Split(row, "\t")
	if len(f) != 2 || !strings.Contains(f[1], "git") || strings.Contains(f[1], "1h") || strings.Contains(f[0], "git") {
		t.Errorf("history row fields: %q", f)
	}
	f = strings.Split(snippetRow(Snippet{Group: "k8s", Desc: "TODO: describe", Cmd: "kubectl get pods"}), "\t")
	if len(f) != 2 || !strings.Contains(f[1], "[k8s]") || !strings.Contains(f[1], "TODO") || !strings.Contains(f[1], "kubectl") {
		t.Errorf("snippet row fields: %q", f)
	}
}

func TestIgnore(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("RECALL_HISTORY", filepath.Join(dir, "history"))
	t.Setenv("RECALL_SNIPPETS", dir)
	hist := Record{1, 0, 0, "/", "s", "secret --token x"}.encode() + Record{2, 0, 0, "/", "s", "ls"}.encode()
	os.WriteFile(filepath.Join(dir, "history"), []byte(hist), 0o600)
	cmds := func(show bool) string {
		var buf strings.Builder
		if err := writeList(&buf, state{"global", "history", show}, "/", "s", 10); err != nil {
			t.Fatal(err)
		}
		var out []string
		for _, row := range strings.Split(strings.TrimSuffix(buf.String(), "\x00"), "\x00") {
			out = append(out, strings.SplitN(row, "\t", 4)[3])
		}
		return strings.Join(out, ",")
	}
	if err := toggleIgnored("secret --token x"); err != nil {
		t.Fatal(err)
	}
	if got := cmds(false); got != "ls" {
		t.Errorf("hidden: got %q", got)
	}
	if got := cmds(true); got != "ls,secret --token x" {
		t.Errorf("shown: got %q", got)
	}
	if b, _ := os.ReadFile(filepath.Join(dir, "history")); string(b) != hist {
		t.Error("history file must stay untouched")
	}
	toggleIgnored("secret --token x")
	if got := cmds(false); got != "ls,secret --token x" {
		t.Errorf("un-ignored: got %q", got)
	}
}

func TestPreview(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("RECALL_HISTORY", filepath.Join(dir, "history"))
	t.Setenv("RECALL_SNIPPETS", dir)
	hist := Record{1, 2000, 0, "/old", "s", "make"}.encode() + Record{50, 3000, 2, "/new", "s", "make"}.encode()
	os.WriteFile(filepath.Join(dir, "history"), []byte(hist), 0o600)
	os.WriteFile(filepath.Join(dir, "k8s.bash"), []byte("cmd:k8s() {\n  # List pods\n  kubectl get pods\n}\n"), 0o600)

	var buf strings.Builder
	if err := writePreview(&buf, "h", "make", 110); err != nil {
		t.Fatal(err)
	}
	if got := buf.String(); !strings.HasPrefix(got, "make\n") || !strings.Contains(got, "exit 2") || !strings.Contains(got, "/new") {
		t.Errorf("history preview should show the latest run: %q", got)
	}

	snips := loadSnippets(dir)
	if len(snips) != 1 {
		t.Fatalf("snippets: %v", snips)
	}
	buf.Reset()
	if err := writePreview(&buf, "s", snips[0].ID(), 0); err != nil {
		t.Fatal(err)
	}
	if got := buf.String(); !strings.Contains(got, "[k8s]") || !strings.Contains(got, "List pods") || !strings.Contains(got, "kubectl get pods") {
		t.Errorf("snippet preview: %q", got)
	}
	if got, err := resolveSnippet(snips[0].ID()); err != nil || got != "kubectl get pods" {
		t.Errorf("resolveSnippet: %q %v", got, err)
	}
}
