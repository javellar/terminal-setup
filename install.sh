#!/bin/bash
# Points ~/.zshrc at this folder. Safe to run more than once.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
rc="$HOME/.zshrc"
if ! command -v zsh >/dev/null; then
  echo "FAIL: zsh is not installed on this machine."
  exit 1
fi
touch "$rc"
backup="$rc.backup-$(date +%Y%m%d-%H%M%S)"
cp "$rc" "$backup"

# Remove our earlier lines, then add one fresh block at the end.
sed -e '/^# >>> terminal-setup >>>$/,/^# <<< terminal-setup <<<$/d' \
    -e '/^source ~\/\.friendly-terminal\.zsh$/d' \
    -e '/^source .*zsh-syntax-highlighting\.zsh"*$/d' \
    -e '/^zle_highlight=(default:fg=#D4D4D4 paste:none)$/d' \
    -e '/^ZSH_HIGHLIGHT_STYLES\[/d' \
    "$backup" > "$rc"
{
  echo '# >>> terminal-setup >>>'
  echo "source \"$here/friendly-terminal.zsh\""
  echo '# <<< terminal-setup <<<'
} >> "$rc"

# Editor-style colors come from a small add-on.
found=no
for dir in /opt/homebrew /usr/local /usr; do
  if [ -r "$dir/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ]; then found=yes; fi
done
if [ "$found" = no ]; then
  if command -v brew >/dev/null; then
    brew install zsh-syntax-highlighting || echo "NOTE: the color add-on did not install. Everything else will work."
  else
    echo "NOTE: for editor-style colors, install zsh-syntax-highlighting with your package manager."
  fi
fi
echo "Your old settings are saved in $backup"
echo "PASS: installed. Open a new terminal."
