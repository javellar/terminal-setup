# Terminal setup

Makes terminal output easier to read, the same way on Mac, Linux (zsh), and
Windows (PowerShell).

- A line between commands, with the time, folder, and a red note if one failed
- A red **ADMIN** badge when the whole session is running as admin
- Editor-style colors for commands you type or paste
- `findtext <text> [folder]`: search files and see short snippets
- `show <command>`: run a command and copy the result, ready to paste

`findtext` and `show` hide common kinds of secrets. Add `--reveal` right after
the name to see them on screen. Other commands don't hide anything.

## Install on any machine

Replace javellar with the GitHub account that holds this repo.

**Mac or Linux (zsh)**

    git clone https://github.com/javellar/terminal-setup.git ~/terminal-setup && ~/terminal-setup/install.sh

**Windows (PowerShell)**

    git clone https://github.com/javellar/terminal-setup.git $HOME\terminal-setup; & $HOME\terminal-setup\install.ps1

Then open a new terminal. Keep the folder, because your shell loads it from
there. Windows PowerShell 5.1 and PowerShell 7 keep separate profiles, so run
the installer once in each one you use.

## Update

    git -C ~/terminal-setup pull

Then open a new terminal.

## Uninstall

Delete the `terminal-setup` block from `~/.zshrc` (Mac or Linux) or `$PROFILE`
(Windows). The installer saves a backup next to each file it changes.

## Rule for this repo

No passwords, keys, tokens, or company information, ever.
