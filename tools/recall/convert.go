package main

import (
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"
)

// navi placeholder, same pattern navi uses: <name>
var naviVar = regexp.MustCompile(`^<([A-Za-z_][A-Za-z0-9_-]*)>`)

// naviPlaceholders turns <x> into $(arg:x), quoted to fit where it stands:
// bare → "$(arg:x)", in "..." → $(arg:x), in '...' → '"$(arg:x)"'.
func naviPlaceholders(s string) string {
	var b strings.Builder
	inS, inD := false, false
	for i := 0; i < len(s); {
		c := s[i]
		switch {
		case c == '\\' && !inS && i+1 < len(s):
			b.WriteString(s[i : i+2])
			i += 2
			continue
		case c == '\'' && !inD:
			inS = !inS
		case c == '"' && !inS:
			inD = !inD
		case c == '<':
			if m := naviVar.FindStringSubmatch(s[i:]); m != nil {
				sub := "$(arg:" + m[1] + ")"
				switch {
				case inS:
					sub = `'"` + sub + `"'`
				case !inD:
					sub = `"` + sub + `"`
				}
				b.WriteString(sub)
				i += len(m[0])
				continue
			}
		}
		b.WriteByte(c)
		i++
	}
	return b.String()
}

type naviEntry struct {
	desc  string
	lines []string
}

type naviArg struct {
	name, desc, fixme string
	lines             []string
}

// convertNavi translates one .cheat file into recall snippet source.
// `% a, b` → cmd:a(), `# desc` + lines → a snippet, `$ x: cmd` → arg:x(). `@` imports and `;` comments
// are dropped (recall sources every snippet file). Lines it can't translate become FIXME comments.
func convertNavi(src, name string) (string, []string, error) {
	var (
		order    []string
		groups   = map[string][]naviEntry{}
		args     []naviArg
		warnings []string
		group    = "misc"
		desc     string
		cur      *naviEntry
		arg      *naviArg
	)
	flush := func() {
		if cur != nil {
			if _, ok := groups[group]; !ok {
				order = append(order, group)
			}
			groups[group] = append(groups[group], *cur)
			cur = nil
		}
	}
	for n, line := range strings.Split(src, "\n") {
		trimmed := strings.TrimSpace(line)
		if arg != nil { // continuation of a multi-line $ definition
			arg.lines = append(arg.lines, line)
			if !strings.HasSuffix(trimmed, `\`) {
				arg = nil
			}
			continue
		}
		switch {
		case trimmed == "":
			flush()
		case strings.HasPrefix(trimmed, "%"):
			flush()
			tag, _, _ := strings.Cut(strings.TrimSpace(trimmed[1:]), ",")
			group = regexp.MustCompile(`[^A-Za-z0-9_-]+`).ReplaceAllString(strings.TrimSpace(tag), "-")
			desc = ""
		case strings.HasPrefix(trimmed, "@"), strings.HasPrefix(trimmed, ";"):
		case strings.HasPrefix(trimmed, "#"):
			flush()
			desc = strings.TrimSpace(trimmed[1:])
		case strings.HasPrefix(trimmed, "$"):
			flush()
			name, body, ok := strings.Cut(strings.TrimSpace(trimmed[1:]), ":")
			if !ok {
				warnings = append(warnings, fmt.Sprintf("line %d: unrecognised variable %q", n+1, trimmed))
				continue
			}
			a := naviArg{name: strings.TrimSpace(name), desc: desc}
			body = strings.TrimSpace(body)
			if before, opts, ok := strings.Cut(body, " --- "); ok {
				warnings = append(warnings, fmt.Sprintf("line %d: $ %s: navi options %q not converted", n+1, a.name, opts))
				a.fixme = "# FIXME(recall convert): navi options: " + opts + "\n"
				body = before
			}
			a.lines = append(a.lines, body)
			args = append(args, a)
			desc = ""
			if strings.HasSuffix(body, `\`) {
				arg = &args[len(args)-1]
			}
		default:
			if cur == nil {
				d := desc
				if d == "" {
					d = "TODO: describe"
				}
				cur = &naviEntry{desc: d}
				desc = ""
			}
			cur.lines = append(cur.lines, line)
		}
	}
	flush()

	var b strings.Builder
	for _, g := range order {
		if g == name {
			b.WriteString("cmd() {\n") // group defaults to the file name
		} else {
			fmt.Fprintf(&b, "cmd:%s() {\n", g)
		}
		for i, e := range groups[g] {
			if i > 0 {
				b.WriteString("\n")
			}
			cmd := naviPlaceholders(strings.TrimSpace(strings.Join(e.lines, "\n")))
			grouped, err := groupStatements(cmd)
			if err != nil {
				warnings = append(warnings, fmt.Sprintf("%q: not valid bash after conversion, left as FIXME: %v", e.desc, err))
				fmt.Fprintf(&b, "  # FIXME(recall convert): %s\n", e.desc)
				for _, l := range strings.Split(cmd, "\n") {
					fmt.Fprintf(&b, "  # %s\n", l)
				}
				continue
			}
			fmt.Fprintf(&b, "  # %s\n  %s\n", e.desc, grouped)
		}
		b.WriteString("}\n\n")
	}
	for _, a := range args {
		if a.desc != "" {
			fmt.Fprintf(&b, "# %s\n", a.desc)
		}
		fmt.Fprintf(&b, "%sarg:%s() {\n  %s\n}\n\n", a.fixme, a.name, naviPlaceholders(strings.Join(a.lines, "\n")))
	}
	out := strings.TrimRight(b.String(), "\n") + "\n"
	if _, err := parseFile([]byte(out), "converted"); err != nil {
		return out, warnings, fmt.Errorf("converted output is not valid bash: %w", err)
	}
	return out, warnings, nil
}

// convertNaviFiles writes <dir>/<name>.bash for each .cheat file; existing files are kept unless force.
func convertNaviFiles(dir string, force bool, files []string) error {
	pickers := map[string]string{}
	failed := false
	for _, file := range files {
		src, err := os.ReadFile(file)
		if err != nil {
			return err
		}
		name := strings.TrimSuffix(filepath.Base(file), ".cheat")
		out, warnings, err := convertNavi(string(src), name)
		for _, w := range warnings {
			fmt.Fprintf(os.Stderr, "%s: %s\n", file, w)
		}
		if err != nil {
			fmt.Fprintf(os.Stderr, "%s: %v\n", file, err)
			failed = true
			continue
		}
		dest := filepath.Join(dir, name+".bash")
		if _, err := os.Stat(dest); err == nil && !force {
			fmt.Fprintf(os.Stderr, "%s: exists, skipping (use -f to overwrite)\n", dest)
			failed = true
			continue
		}
		if err := os.WriteFile(dest, []byte(out), 0o644); err != nil {
			return err
		}
		snips, _ := parseSnippets(dest, []byte(out))
		names := regexp.MustCompile(`(?m)^arg:([^(]+)\(\)`).FindAllStringSubmatch(out, -1)
		for _, m := range names {
			if prev, ok := pickers[m[1]]; ok {
				fmt.Fprintf(os.Stderr, "%s: arg:%s also defined in %s; all files are sourced, the last one wins\n", dest, m[1], prev)
			}
			pickers[m[1]] = dest
		}
		fmt.Printf("%s: %d snippets, %d pickers\n", dest, len(snips), len(names))
	}
	if failed {
		return fmt.Errorf("some files were not converted")
	}
	return nil
}
