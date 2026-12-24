---
name: reverb
description: Let the user review a document or draft in a floating Rex pane and get their notes back by line. Use for any text that is not a diff - a plan, a markdown or text document, a PR body, an issue comment, a commit message - when the user says "reverb", "/reverb", "review this file", "review this plan", "let me annotate this", "let me review the PR body first" or "review this draft before posting". Only works in the Rex terminal (REX_BLOCK is set). Not for diffs.
allowed-tools: Bash(rex-reverb:*)
---

# Reverb

## Launch

```bash
rex-reverb review <file>
```

If the user names no file, open the plan or draft you just wrote. Save it to a temp file first if it is only in the chat.
If there is nothing to review, ask what to open.

If the command isn't found, run `bin/rex-reverb` from this skill's folder.

It opens the file in a pane and waits until the user is done, which can take longer than a command is allowed to
run. Run it as a background task if you are told when those finish, otherwise in the foreground with the longest
timeout you have. Say the review is open, then wait for the command to end. Don't poll it.

- `--fit` sizes the pane for a short draft: a commit message, a comment, a short PR body.
- `--split` opens the review beside your pane instead of on top of it. Use it when the user asks for a split or wants to
  see the chat while reviewing.
- `--title "<what it is>"` replaces the file name in the header. Use it when the file is a temp file.

The result:

- exit 0: stdout is the notes. Empty means the user submitted with none, and the review is done.
- exit 2: the user cancelled. Stop, change nothing.
- exit 1: tell the user what stderr says.

If the command was killed before the user finished, the pane is still open. Its stderr starts with
`rex-reverb: page <folder>`. Run `rex-reverb result <folder>` for the answer, with the same
exit codes. While it says `still open`, don't open a second review and don't treat this one as finished.

## Notes

```
## docs/plan.md (file-level)
split this into two plans

## docs/plan.md:12-15 ( )
this paragraph contradicts task 3
```

Each note names the source lines of a paragraph, heading, list item, table row or code line. Paths are relative to
the folder the command ran in, absolute outside it.

1. A note is a question when it ends with `?` or asks for an explanation, for example `explain this` or `what is X`.
   Answer it in chat and change nothing for it.
2. Every other note is an instruction to change the file at that place. Make the changes.
3. Open the review again so the user can check the result. Stop when it comes back empty or cancelled.

## Review a draft before it goes out

1. Write the draft to a file in a new temp folder: `draft.md` for a PR, issue or comment, `draft.txt` for a commit
   message. The extension decides whether markdown is formatted.
2. Review it with `--title` naming what it is and where it goes, for example `--title "PR comment: owner/repo#42"`.
3. Apply the notes to the draft and review it again. Any later edit, yours or the user's, needs another review.
4. Cancelled means not approved: post and commit nothing, and ask the user what to do with the draft.
5. An empty review approves the text. Commit a commit message from that file (`git commit -F`) if the user asked for
   the commit. For anything posted, name the action and the destination and wait for a clear go-ahead, then post from
   the same file.
