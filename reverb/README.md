# Reverb

Review a document in Rex and send your notes back to your coding agent.

Ask your agent to let you review a plan, a document or a draft. It opens in a floating pane over your work. Leave notes on the lines you want changed and press `q`. Your agent gets each note with its line number and makes the changes.

Markdown is formatted, code is highlighted, and any other text file is shown as it is.

## Requirements

- Rex Server 1.1.0-preview.3 or later, on macOS or Linux
- Node.js 18.3 or later

## Install

Run this in a Rex pane, on the machine where your Rex server and your agent run:

```sh
git clone https://github.com/nurel07/rex-packs ~/.config/rex/rex-packs
~/.config/rex/rex-packs/reverb/install.sh
```

Already have `rex-packs` for another plugin? Run only the second line.

Then start a new agent session and ask it to "review this plan in Reverb".

**Using Codex?** Start it with `codex --no-daemon`. Otherwise its commands run in a shared background program that can't tell which Rex pane you are in.

Reverb is tested with Claude Code, Codex and Oh My Pi. Other agents that support skills should work the same way.

The script never replaces a file you already have. It:

- adds one line to your Rex config, `~/.config/rex/init.lua`
- links the `rex-reverb` command into `~/.local/bin`
- links the skill into `~/.claude/skills` for Claude Code
- links the skill into `~/.agents/skills` for Codex, Oh My Pi, Pi, OpenCode, Cursor, Gemini CLI and Copilot
- reloads Rex and checks that Reverb started

To update:

```sh
git -C ~/.config/rex/rex-packs pull && rex config reload
```

To remove it, delete the Reverb line from `~/.config/rex/init.lua`, then run:

```sh
rm -f ~/.local/bin/rex-reverb ~/.claude/skills/reverb ~/.agents/skills/reverb
rex config reload
```

## Use it without an agent

Run the command in a Rex pane. It waits for your review, then prints the notes.

```sh
rex-reverb review plan.md
```

```
## plan.md (file-level)
split this into two plans

## plan.md:12-15 ( )
this paragraph contradicts task 3
```

| Option | What it does |
| --- | --- |
| `--title TEXT` | Shows a title in place of the file name |
| `--size PERCENT` | Sets the pane size, 95 by default |
| `--fit` | Fits the pane to a short draft, such as a commit message |

The exit code is 0 when you submit, 2 when you cancel and 1 for an error. Any agent that can run a command can use it.

## Keys

| Key | Action |
| --- | --- |
| `j` / `k`, arrows | Next or previous block |
| `space`, `page up`, `page down` | Move by page |
| `g` / `G` | First or last block |
| `enter`, or click a line | Write or edit a note |
| `f` | Write a note for the whole file |
| `shift+enter` | New line inside a note |
| `d` | Delete the note on this block |
| `n` / `p` | Next or previous note |
| `q` | Submit |
| `esc` | Cancel the review, or close an open note |
| `?` | Show the keys |

## Good to know

- Your notes survive a restart of the Rex server.
- Documents over 200,000 characters or 10,000 blocks are too long for the pane.
- The document is copied to a private temporary folder during the review and deleted when it ends.

## Credits

Reverb is based on the [annotate-document](https://github.com/umputun/agterm/tree/master/cookbook/annotate-document) recipe for agterm by Umputun. It includes [markdown-it](https://github.com/markdown-it/markdown-it) and [highlight.js](https://github.com/highlightjs/highlight.js). The licenses are in this folder and in `lib`.
