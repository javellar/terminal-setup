# friendly-terminal.zsh - easier-to-read output for zsh on Mac and Linux.
# Loaded from the end of ~/.zshrc by install.sh. To undo, delete the
# "terminal-setup" block there.

# Only for terminals you type in, never for scripts.
[[ -o interactive ]] || return 0

# Let pasted commands contain "# comments" without errors.
setopt interactive_comments

# --- Prompt: a line between commands, then time, folder, and any failure ---
# A red ADMIN badge and a red # mean the whole shell is running as root.
setopt prompt_subst
PROMPT=$'\n%F{244}${(r:$COLUMNS::─:)}%f\n%(!.%K{red}%F{white}%B ADMIN %b%f%k  .)%F{244}%D{%H:%M:%S}%f  %B%F{cyan}%~%f%b%(?..  %F{red}✗ failed, code %?%f)\n%B%(!.%F{red}#%f.❯)%b '

# --- Tell commands and results apart ---
# What you type or paste is cyan. Results start under an "output" label.
zle_highlight=(default:fg=cyan paste:none)
# The label turns red when the command includes sudo.
_friendly_output_label() {
  if [[ " $3 " == *[[:space:]]sudo[[:space:]]* ]]; then
    print -P "%B%F{red}── output (command uses sudo) ──%f%b"
  else
    print -P "%F{244}── output ──%f"
  fi
}
autoload -Uz add-zsh-hook
add-zsh-hook preexec _friendly_output_label

# --- Color and readable sizes ---
export CLICOLOR=1
alias ll='ls -lh'
alias grep='grep --color=auto'
alias df='df -h'
alias du='du -h'

# --- Hide things that look like secrets ---
# A safety net, not a guarantee: it only knows common patterns.
_friendly_mask() {
  local live=-u
  case "$OSTYPE" in darwin*) live=-l ;; esac
  LC_ALL=C sed -E "$live" -f /dev/fd/3 3<<'RULES'
s/-----BEGIN [A-Z ]*PRIVATE KEY-----.*-----END [A-Z ]*PRIVATE KEY-----/[hidden private key]/g
/^-----BEGIN [A-Z ]*PRIVATE KEY-----$/,/^-----END [A-Z ]*PRIVATE KEY-----$/s/.*/[hidden private key]/
s#(hooks\.slack\.com)/(services|workflows|triggers)/[A-Za-z0-9_/-]+#\1/[hidden]#g
s#(discord(app)?\.com/api/webhooks)/[A-Za-z0-9_/-]+#\1/[hidden]#g
s#(://[^/:@[:space:]]+):[^/@[:space:]]+@#\1:[hidden]@#g
s/(^|[^A-Za-z0-9])(sk-|xox[a-z]-|xapp-|gh[pousr]_|github_pat_|glpat-|AKIA|ASIA|AIza)[A-Za-z0-9_-]{12,}/\1\2[hidden]/g
s/eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]+/[hidden]/g
s/([Bb]earer |[Bb]asic )[A-Za-z0-9_.+\/=-]{16,}/\1[hidden]/g
s/(([Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Pp][Aa][Ss][Ss][Ww][Dd]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Tt][Oo][Kk][Ee][Nn]|([Aa][Pp][Ii]|[Mm][Aa][Ss][Tt][Ee][Rr]|[Aa][Cc][Cc][Ee][Ss][Ss]|[Pp][Rr][Ii][Vv][Aa][Tt][Ee]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Ss][Ii][Gg][Nn][Ii][Nn][Gg]|[Ee][Nn][Cc][Rr][Yy][Pp][Tt][Ii][Oo][Nn]|[Ss][Aa][Ll][Tt]|[Aa][Uu][Tt][Hh]|[Aa][Cc][Cc][Oo][Uu][Nn][Tt]|[Ss][Hh][Aa][Rr][Ee][Dd])[_-]?[Kk][Ee][Yy]|_KEY)(\\?["'])?[[:space:]]*[=:][[:space:]]*(\\?["'])?)[^][:space:]"'$<{(\\[][^[:space:]"',\\]{3,}/\1[hidden]/g
RULES
}

# --- findtext: search files, showing a short snippet of each match ---
#   findtext hooks.slack.com ~/ai-proto     (no folder = current folder)
#   findtext --reveal SLACK ~/ai-proto      (show hidden values)
# Ignores upper/lower case. Shows 3 matches per file and counts the rest.
# Skips binary files and anything macOS won't let Terminal read.
findtext() {
  local filter=_friendly_mask
  if [ "$1" = "--reveal" ]; then filter=cat; shift; fi
  if [ $# -eq 0 ]; then
    echo "Usage: findtext [--reveal] <text> [folder]"
    return 2
  fi
  LC_ALL=C command grep -rnIiF --null --color=never -e "$1" "${2:-.}" /dev/null 2>/dev/null |
    LC_ALL=C tr '\000' '\001' | $filter |
    FINDTEXT="$1" LC_ALL=C awk '
      function rest() { if (n > 3) printf "    ... and %d more in this file\n", n - 3 }
      BEGIN { want = tolower(ENVIRON["FINDTEXT"]) }
      {
        cut = index($0, "\001")
        if (!cut) next
        file = substr($0, 1, cut - 1)
        text = substr($0, cut + 1)
        colon = index(text, ":")
        line = substr(text, 1, colon - 1)
        text = substr(text, colon + 1)
        if (file != last) { rest(); printf "\n\033[1;36m%s\033[0m\n", file; last = file; n = 0; files++ }
        n++; total++
        if (index(text, "[hidden")) hid++
        if (n > 3) next
        at = index(tolower(text), want)
        from = at > 50 ? at - 50 : 1
        snip = substr(text, from, 140 + length(want))
        gsub(/[\t\033\r]/, " ", snip)
        sub(/^ +/, "", snip)
        printf "  line %s: %s%s%s\n", line, (from > 1 ? "..." : ""), snip, (from + 140 + length(want) <= length(text) ? "..." : "")
        fflush()
      }
      END {
        rest(); printf "\n%d matching lines in %d files\n", total, files
        if (hid) print "Values that look like secrets are hidden. Use findtext --reveal to see them."
      }'
}

# Shorten very long lines on screen.
_friendly_clip() {
  LC_ALL=C awk '{ if (length($0) > 400) printf "%s ... [%d more characters]\n", substr($0, 1, 400), length($0) - 400; else print; fflush() }'
}

# --- show: run a command, label the result, copy it ready to paste ---
#   show git status
#   show 'df -h | head -5'      (quote anything with | > && or ;)
#   show --reveal cat .env      (hidden values on screen, never in the copy)
show() {
  local filter=_friendly_mask
  if [[ "$1" == "--reveal" ]]; then filter=cat; shift; fi
  if (( $# == 0 )); then
    print "Usage: show [--reveal] <command>    Quote it if it contains | > && or ;"
    return 2
  fi

  local log code begin=$SECONDS
  log=$(mktemp "${TMPDIR:-/tmp}/show.XXXXXX") || return 1

  {
    if (( $# == 1 )); then
      { eval "$1" } 2>&1 | tee "$log" | $filter | _friendly_clip
    else
      { "$@" } 2>&1 | tee "$log" | $filter | _friendly_clip
    fi
    code=$pipestatus[1]

    print
    if (( code == 0 )); then
      print -P "%B%F{green}✓ Done%f%b in $(( SECONDS - begin ))s"
    else
      print -P "%B%F{red}✗ Failed%f%b with code $code after $(( SECONDS - begin ))s"
    fi

    if (( $+commands[pbcopy] )); then
      # Copy the command, its output, and the result, without color codes
      # or anything that looks like a secret.
      {
        print -r -- "\$ $*"
        LC_ALL=C sed $'s/\x1b\\[[0-9;]*[a-zA-Z]//g' "$log"
        print -r -- "[exit code $code]"
      } | _friendly_mask | pbcopy
      print -P "%F{244}Copied, with likely secrets hidden. Still look it over before you paste it.%f"
    fi
  } always {
    # Always remove the temporary copy, even after Ctrl-C.
    rm -f "$log"
  }
  return $code
}

# --- Editor-style colors for commands you type or paste ---
# Uses zsh-syntax-highlighting. Skipped if it isn't installed.
# This has to stay last in the file.
for _friendly_plugin in /opt/homebrew /usr/local /usr; do
  _friendly_plugin+=/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
  if [[ -r $_friendly_plugin ]]; then
    source "$_friendly_plugin"
    zle_highlight=(default:fg=#D4D4D4 paste:none)
    ZSH_HIGHLIGHT_STYLES[command]='fg=#FFC83D,bold'
    ZSH_HIGHLIGHT_STYLES[builtin]='fg=#FFC83D,bold'
    ZSH_HIGHLIGHT_STYLES[function]='fg=#FFC83D,bold'
    ZSH_HIGHLIGHT_STYLES[alias]='fg=#FFC83D,bold'
    ZSH_HIGHLIGHT_STYLES[reserved-word]='fg=#C586C0'
    ZSH_HIGHLIGHT_STYLES[single-quoted-argument]='fg=#CE9178'
    ZSH_HIGHLIGHT_STYLES[double-quoted-argument]='fg=#CE9178'
    ZSH_HIGHLIGHT_STYLES[dollar-double-quoted-argument]='fg=#9CDCFE'
    ZSH_HIGHLIGHT_STYLES[single-hyphen-option]='fg=#569CD6'
    ZSH_HIGHLIGHT_STYLES[double-hyphen-option]='fg=#569CD6'
    ZSH_HIGHLIGHT_STYLES[comment]='fg=#6A9955'
    ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=#F44747'
    break
  fi
done
unset _friendly_plugin
