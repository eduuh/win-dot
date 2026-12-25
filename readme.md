# win-dot

Windows-side configuration: PowerShell profile, Windows Terminal, GlazeWM,
VS Code, keyboard, and the `.wslconfig` that sizes the WSL VM.

I keep the Windows half of my development setup here, separate from the Linux
configs in WSL. PowerShell scripts install packages through Scoop and winget,
and profile stubs load one tracked PowerShell profile across hosts.

The `dot` command uses this clone's Git directory with `$HOME` as its work tree.
No separate bare clone. [Architecture](docs/architecture.md) covers the
shared-index caveat and the gitignored files for private overrides.

Start with [Installation](#installation). This is a personal Windows setup,
not a portable installer: it checks tracked files out over `$HOME`, and the
Windows feature setup needs Administrator approval. Keep the clone on Windows.

## Where this repo lives

It has to sit on the **Windows filesystem** — everything here is read by Windows
applications, which cannot see into the WSL filesystem in any useful way.

There are two ways it gets there, and they land in the **same directory**:

| you start from | what clones it | path |
|---|---|---|
| Windows | the PowerShell steps below | `$HOME\projects\win-dot` |
| WSL | [`eduuh/dotfiles`](https://github.com/eduuh/dotfiles) `setup.sh` | `/mnt/c/Users/<you>/projects/win-dot` |

Those are the same folder seen from either side, so whichever you run first, the
other is a no-op rather than a second copy. The WSL setup also symlinks
`~/projects/win-dot` at it, so `wt`, `tat` and `bn` list it like any other repo
while the files stay on the Windows side.

In dotfiles that routing comes from naming the repo in **both**
`REGULAR_CLONE_REPOS` and `WINDOWS_CLONE_REPOS` — the first makes it a flat
clone, the second redirects that clone to the Windows filesystem. Either list on
its own silently puts it inside WSL, where Windows tooling cannot reach it.

This clone is also the git dir behind the `dot` command — there is no second,
bare copy of the repo. `dot` is plain git with that git dir and `$HOME` as the
work tree:

```powershell
git --git-dir="$HOME/projects/win-dot/.git" --work-tree="$HOME" <args>
```

So `dot status`, `dot add ~/.config/...`, `dot commit` and `dot push` all act on
the same history you see with plain `git` inside the repo. See
[`docs/architecture.md`](docs/architecture.md) for why, and for the one caveat
of sharing an index between two work trees.

## `.wslconfig`

`.wslconfig` in this repo is the source of truth for the WSL VM's resources, but
WSL reads it from `C:\Users\<you>\.wslconfig`, so it has to be copied there.
It is only read when the VM boots — after changing it, run `wsl --shutdown` from
Windows and start a new WSL session, or the old limits stay in force.

Only settings that actually deviate from the WSL2 defaults belong in it. The
defaults are 50% of host RAM and every logical processor, so a `processors=`
line is normally redundant — and an over-large value is clamped silently, which
makes the file look configured when it is not.

## Installation

Run in a normal, non-Administrator PowerShell window:

```powershell
# 1. Install or update Scoop
if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {
    Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
    Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression
} else {
    scoop update
}

# 2. Install Git
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    scoop install git
}

# 3. Download win-dot — skip if the WSL dotfiles setup already cloned it here
git clone https://github.com/eduuh/win-dot.git $HOME\projects\win-dot

# 4. Set everything up: dotfiles, Git identity, packages, WSL and Developer Mode.
#    Approve the one Administrator prompt.
& "$HOME\projects\win-dot\scripts\install.ps1"
```

Restart PowerShell after installation.

The script ends by listing anything that did not install and exits non-zero.
Re-run it to retry: finished steps are skipped. Files it replaces under `$HOME`
are copied to `~/.win-dot-backup` first. Restart Windows if WSL was just enabled.

## `opa`: 1Password without prompts

`.bin/opa` (Git Bash) and `.bin/opa.ps1` (PowerShell) run `op` as this machine's
own read-only service account, like `opa` in
[`eduuh/dotfiles`](https://github.com/eduuh/dotfiles). The token is never in this
repo: it is stored in `%LOCALAPPDATA%\opa\token`, encrypted for your Windows user.

To set up a machine, create a service account for it in 1Password, save its token
to a temporary file, then store it and delete the file:

```powershell
& "$HOME\.bin\opa.ps1" --set-token <file>
```

`install.ps1` does not set this up: it needs `op` installed and `~\.bin` on your PATH.
