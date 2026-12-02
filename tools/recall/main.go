// recall: one fzf finder over shell history and bash snippets.
package main

import (
	"errors"
	"flag"
	"fmt"
	"os"
	"time"
)

const usage = `usage: recall <command>

  init bash          print the bash hook (history recording + ctrl-r finder)
  pick [-line L] [-point N]
                     open the finder for the command under the cursor; prints
                     "run|edit", the new cursor position, then the new line
  list [-scope S] [-source K]
                     print finder rows (scope: global|cwd|session, source: history|snippets)
  resolve ID         print snippet ID (file:offset, from list) as a command, prompting for placeholders
  save CMD           add CMD to inbox.bash under a TODO comment
  todos              print the number of TODO snippets
  import atuin       merge atuin's history into recall's (safe to re-run)
  convert navi [-o DIR] [-f] FILE.cheat...
                     write each navi cheat file as DIR/FILE.bash (default DIR: snippet dir)

env: RECALL_HISTORY (history file), RECALL_SNIPPETS (dir of *.bash snippet files)
`

func main() {
	if err := run(os.Args[1:]); err != nil {
		if errors.Is(err, errNoSelection) || errors.Is(err, errCancelled) {
			os.Exit(1)
		}
		fmt.Fprintln(os.Stderr, "recall:", err)
		os.Exit(1)
	}
}

func run(args []string) error {
	if len(args) == 0 {
		fmt.Fprint(os.Stderr, usage)
		return errors.New("missing command")
	}
	cmd, args := args[0], args[1:]
	fs := flag.NewFlagSet(cmd, flag.ContinueOnError)
	switch cmd {
	case "init":
		if len(args) != 1 || args[0] != "bash" {
			return errors.New("usage: recall init bash")
		}
		os.Stdout.WriteString(bashInit)
	case "pick":
		line := fs.String("line", "", "current command line (READLINE_LINE)")
		point := fs.Int("point", -1, "cursor position in characters (READLINE_POINT); default end of line")
		if err := fs.Parse(args); err != nil {
			return err
		}
		if *point < 0 {
			*point = len([]rune(*line))
		}
		action, newLine, newPoint, err := pickInline(*line, *point)
		if err != nil {
			return err
		}
		fmt.Printf("%s\n%d\n%s", action, newPoint, newLine)
	case "list":
		statePath := fs.String("state", "", "finder state file (internal)")
		scope := fs.String("scope", "global", "global|cwd|session")
		source := fs.String("source", "history", "history|snippets")
		if err := fs.Parse(args); err != nil {
			return err
		}
		st := state{*scope, *source, false}
		if *statePath != "" {
			st = readState(*statePath)
		}
		return writeList(os.Stdout, st, cwd(), os.Getenv("RECALL_SESSION"), time.Now().Unix())
	case "resolve":
		if len(args) != 1 {
			return errors.New("usage: recall resolve ID")
		}
		cmd, err := resolveSnippet(args[0])
		if err == nil {
			fmt.Println(cmd)
		}
		return err
	case "save":
		if len(args) != 1 {
			return errors.New("usage: recall save CMD")
		}
		return saveToInbox(snippetDir(), args[0])
	case "todos":
		fmt.Println(countTodos(loadSnippets(snippetDir())))
	case "import":
		if len(args) != 1 || args[0] != "atuin" {
			return errors.New("usage: recall import atuin")
		}
		n, err := importAtuin()
		if err == nil {
			fmt.Printf("imported %d commands into %s\n", n, historyPath())
		}
		return err
	case "convert":
		if len(args) == 0 || args[0] != "navi" {
			return errors.New("usage: recall convert navi [-o DIR] [-f] FILE.cheat...")
		}
		dir := fs.String("o", snippetDir(), "output directory")
		force := fs.Bool("f", false, "overwrite existing files")
		if err := fs.Parse(args[1:]); err != nil {
			return err
		}
		if fs.NArg() == 0 {
			return errors.New("usage: recall convert navi [-o DIR] [-f] FILE.cheat...")
		}
		return convertNaviFiles(*dir, *force, fs.Args())

	// internal, used by the finder's key bindings
	case "_cycle":
		if len(args) != 2 {
			return errors.New("usage: recall _cycle scope|source|ignored STATE")
		}
		st := readState(args[1])
		switch args[0] {
		case "scope":
			st.Scope = next(scopes, st.Scope)
		case "source":
			st.Source = next(sources, st.Source)
		case "ignored":
			st.ShowIgnored = !st.ShowIgnored
		}
		return st.write(args[1])
	case "_header":
		statePath := fs.String("state", "", "finder state file")
		short := fs.Bool("short", false, "omit key hints")
		if err := fs.Parse(args); err != nil {
			return err
		}
		st, todos := readState(*statePath), countTodos(loadSnippets(snippetDir()))
		if *short {
			fmt.Print(headerStatus(st, todos))
		} else {
			fmt.Print(header(st, todos))
		}
	case "_preview":
		if len(args) != 2 {
			return errors.New("usage: recall _preview h|s PAYLOAD")
		}
		return writePreview(os.Stdout, args[0], args[1], time.Now().Unix())
	case "_save-row":
		if len(args) == 2 && args[0] == "h" {
			return saveToInbox(snippetDir(), args[1])
		}
	case "_ignore-row":
		if len(args) == 2 && args[0] == "h" {
			return toggleIgnored(args[1])
		}
	default:
		fmt.Fprint(os.Stderr, usage)
		return fmt.Errorf("unknown command %q", cmd)
	}
	return nil
}
