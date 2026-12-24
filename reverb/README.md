# Reverb

Review a document in Rex and send your notes back to your coding agent.

When you ask your agent to let you review a plan or a draft, it opens in a floating pane over your work. Leave notes on the lines you want changed and press `s` to submit. Your agent gets each note with its line number and makes the changes.

Markdown is formatted, with colored code blocks. Other text files are shown as they are.

## Requirements

- Rex Server 1.1.0-preview.3 or later, on macOS or Linux
- Node.js 18.3 or later

## Install

Run this in a Rex pane, on the machine where your Rex server and your agent run:

```sh
git clone https://github.com/nurel07/rex-packs ~/.config/rex/rex-packs
~/.config/rex/rex-packs/reverb/install.sh
```

If you already have `rex-packs` for another plugin, run only the second line.

Then start a new agent session, so it picks up the skill.

If you use Codex, start it with `codex --no-daemon`. It normally runs commands in a shared background program, which can't tell which Rex pane you are in.

I've tested Reverb with Claude Code, Codex and Oh My Pi. Other agents that support skills should work too.

The script never replaces a file you already have. It adds one line to your Rex config, `~/.config/rex/init.lua`, and creates these links:

- `~/.local/bin/rex-reverb`, the command
- `~/.claude/skills/reverb`, the skill for Claude Code
- `~/.agents/skills/reverb`, the skill for Codex, Oh My Pi, Pi, OpenCode, Cursor, Gemini CLI and Copilot

It skips the skill links for agents you don't have. At the end it reloads Rex and checks that Reverb started.

To update:

```sh
git -C ~/.config/rex/rex-packs pull && rex config reload
```

To remove it, delete the Reverb line from `~/.config/rex/init.lua`, then run:

```sh
rm -f ~/.local/bin/rex-reverb ~/.claude/skills/reverb ~/.agents/skills/reverb
rex config reload
```

## Use it

Ask your agent in your own words:

- "Let me review this plan"
- "Let me annotate plan.md"
- "Let me review the PR description before you post it"
- "Let me review the commit message in a split", to keep the chat in view

Or use the command. In Claude Code it's `/reverb`, in Codex it's `$reverb`:

- `/reverb plan.md` opens a file
- `/reverb` opens the plan or draft your agent just wrote
- `/reverb plan.md in a split` keeps the chat in view

Then, in the pane:

1. Click a line, or move to it with `j` and `k` and press `enter`.
2. Type your note and press `enter` to save it.
3. Press `s` to submit.

Write a note as an instruction, like "make this shorter", and your agent edits the file. End it with a question mark and you get an answer in the chat instead.

After making changes, your agent opens the file again so you can check them. Submit without notes when you're happy with it.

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
| `--split` | Opens the review to the right of your pane instead of on top |

The exit code is 0 when you submit, 2 when you cancel and 1 for an error. An agent that doesn't support skills can still use Reverb by running this command.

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
| `s` | Submit the review |
| `q` or `esc` | Cancel the review. If you have notes, it asks before discarding them |
| `esc` in a note | Close the note without saving |
| `?` | Show the keys |

## Good to know

- Your notes survive a restart of the Rex server.
- Reverb can't open documents over 200,000 characters or 10,000 blocks. A block is a paragraph, heading, list item, table row or line of code.
- During a review, a copy of your document sits in a private temporary folder. It is deleted when the review ends.

## Credits

Reverb is based on the [annotate-document](https://github.com/umputun/agterm/tree/master/cookbook/annotate-document) recipe for agterm by Umputun. It includes [markdown-it](https://github.com/markdown-it/markdown-it) and [highlight.js](https://github.com/highlightjs/highlight.js). The licenses are in this folder and in `lib`.
