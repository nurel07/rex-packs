#!/bin/sh
# Sets up Reverb for this user. Safe to run again: it never replaces a file or link that is already there.
set -eu

here=$(cd "$(dirname "$0")" && pwd -P)
config=${REX_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/rex/init.lua}
packs=$(dirname "$config")/rex-packs
bin=$HOME/.local/bin

fail() { echo "reverb: $*" >&2; exit 1; }

link() {
  if [ "$(readlink "$2" || true)" = "$1" ]; then echo "  already there  $2"
  elif [ -e "$2" ] || [ -L "$2" ]; then echo "  SKIPPED        $2 already exists. Move it away, then run this again"
  else mkdir -p "$(dirname "$2")" && ln -s "$1" "$2" && echo "  added          $2"
  fi
}

command -v rex >/dev/null || fail "the rex command was not found. Run this in a Rex pane."
node -e 'require("util").parseArgs || process.exit(1)' 2>/dev/null || fail "Reverb needs Node.js 18.3 or later. Install it, then run this again."

# Rex loads the plugin from a folder beside its config, so a download kept elsewhere gets a link there
[ -e "$packs" ] || link "$(dirname "$here")" "$packs"
[ "$(cd "$packs" && pwd -P)" = "$(dirname "$here")" ] || fail "$packs is a different copy of rex-packs. Run the install.sh in that one."

if grep -qF 'rex-packs.reverb' "$config" 2>/dev/null; then echo "  already there  the Reverb line in $config"
else
  before=$(mktemp)
  [ ! -e "$config" ] || cat "$config" > "$before"
  # a last line without a line break would run into the new one
  [ -z "$(tail -c 1 "$before")" ] || echo >> "$config"
  echo 'rex.plugin{ name = "reverb", module = "rex-packs.reverb" }' >> "$config"
  if ! rex config check "$config" >/dev/null 2>&1; then
    cat "$before" > "$config"; rm "$before"
    fail "Rex could not load $config with Reverb in it, so the file is back as it was. Reverb needs Rex Server 1.1.0-preview.3 or later. If you have that, run rex config check to find other errors in the file."
  fi
  rm "$before"
  echo "  added          the Reverb line in $config"
fi

link "$here/bin/rex-reverb" "$bin/rex-reverb"
[ ! -d "$HOME/.claude" ] || link "$here" "$HOME/.claude/skills/reverb"
for dir in .agents .codex .pi .omp .cursor .gemini .copilot .config/opencode; do
  if [ -d "$HOME/$dir" ]; then link "$here" "$HOME/.agents/skills/reverb"; break; fi
done

rex config reload >/dev/null
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if rex block types | grep -q 'com.nurel07.reverb.page.* available'; then ready=1; break; fi
  sleep 0.5
done
[ -n "${ready:-}" ] || fail "Rex has not started Reverb. Look for the reason with: rex server status"

case ":$PATH:" in *":$bin:"*) ;; *) echo "  TO DO          add $bin to your PATH, so your agent finds rex-reverb" ;; esac
echo "Reverb is ready. Start a new agent session and ask it to \"review this plan in Reverb\"."
