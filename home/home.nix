{ config, lib, pkgs, pkgs-unstable, user, ... }:

let
  dotfiles = "${config.home.homeDirectory}/.dotfiles";
in

{
  home.username = user;
  home.homeDirectory = "/Users/${user}";
  home.stateVersion = "26.05";

  home.packages = with pkgs; [
    # Plain binary, not programs.neovim: that module writes its own
    # ~/.config/nvim/init.lua, which collides with the symlinked LazyVim config.
    # Unstable tracks upstream releases; stable pins at branch-release time.
    pkgs-unstable.neovim-unwrapped

    # daily cli
    eza
    bat
    ripgrep
    fd
    jq
    yazi
    htop
    btop
    wget
    # Unstable, both of them: youtube changes its player every few weeks and a
    # yt-dlp frozen with the stable channel starts getting HTTP 403 on the
    # media download. When that happens again: `nix flake update
    # nixpkgs-unstable`, then rebuild.
    pkgs-unstable.yt-dlp
    # spotify links (track/album/playlist) -> tagged local files; the audio
    # itself is matched on youtube. Carries its own yt-dlp, hence unstable too.
    # Wrapped by the `spot` function below.
    pkgs-unstable.spotdl
    ffmpeg

    # languages / clouds
    python3
    rustup
    awscli2
    # client only (psql, pg_dump) for working with remote/docker databases
    postgresql
    # native build deps (e.g. nvim plugins like telescope-fzf-native)
    cmake

    # git tooling
    gh
    glab
    lazygit
    mergiraf

    # secrets of the home NAS repo (~/Projects/talos): stacks/*/secrets.sops.env
    # are edited with `sops <file>`. The age key itself is not in this repo:
    # ~/Library/Application Support/sops/age/keys.txt, copy in Bitwarden.
    sops
    age

    # macos
    mas

    tmux

    nerd-fonts.jetbrains-mono
  ];

  fonts.fontconfig.enable = true;

  home.sessionVariables = {
    # Processes started by launchd (the brew-managed herdr server, and so every
    # shell in a herdr pane) get no locale at all, so zsh falls back to "C" and
    # counts starship's multibyte "❯" as three columns. Every redraw then
    # lands two cells to the right and leaves stale ghost text behind
    # (autosuggestions, completion lists). Ghostty sets LANG itself, so this
    # only matters for shells whose parent did not: herdr, tmux, ssh.
    LANG = "en_US.UTF-8";

    EDITOR = "nvim";
    VISUAL = "nvim";
    BAT_THEME = "Dracula";
  };

  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    # fzf-tab loads at order 900: after compinit, before syntax highlighting
    plugins = [
      {
        name = "fzf-tab";
        src = pkgs.zsh-fzf-tab;
        file = "share/fzf-tab/fzf-tab.plugin.zsh";
      }
    ];

    history = {
      size = 5000;
      share = true;
      ignoreSpace = true;
      ignoreAllDups = true;
      saveNoDups = true;
      findNoDups = true;
    };

    shellAliases = {
      l = "eza";
      ld = "eza -lD";
      lf = "eza -lF --color=always | grep -v /";
      lh = "eza -dl .* --group-directories-first";
      ll = "eza -al --group-directories-first";
      ls = "eza -alF --color=always --sort=size | grep -v /";
      lt = "eza -al --sort=modified";

      cat = "bat --paging=never";
      ".." = "cd ..";

      vi = "nvim";
      vim = "nvim";
      view = "nvim -R";
      vimdiff = "nvim -d";

      # regenerate ~/AGENTS.md after editing either agents file (see below)
      agents-sync = "cat ~/.dotfiles/config/agents/AGENTS.md ~/.dotfiles/config/agents/AGENTS.local.md > ~/AGENTS.md";

      docker = "export TMPDIR=/tmp && docker";
      yt1080 = "yt-dlp -f 'bestvideo[height<=1080][ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best'";
    };

    initContent = ''
      # secrets live outside the repo, template: .envs.example
      [[ -f "$HOME/.envs" ]] && source "$HOME/.envs"

      bindkey -e
      bindkey '^p' history-search-backward
      bindkey '^n' history-search-forward

      zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
      zstyle ':completion:*' list-colors "''${(s.:.)LS_COLORS}"
      zstyle ':completion:*' menu no

      zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -1 --color=always $realpath'
      zstyle ':fzf-tab:complete:__zoxide_z:*' fzf-preview 'eza -1 --color=always $realpath'

      # `spot <spotify url>...` downloads tracks, albums or playlists into
      # ~/Music/spotdl as Artist/Album/NN - Title.m4a. m4a with the bitrate
      # option disabled keeps youtube's AAC stream as is instead of
      # re-encoding it. Already downloaded files are skipped, extra spotdl
      # flags pass through.
      spot() {
        if (( $# == 0 )); then
          echo "usage: spot <spotify url>... [spotdl flags]" >&2
          return 1
        fi
        local dir="$HOME/Music/spotdl"
        mkdir -p "$dir" &&
          spotdl download "$@" --format m4a --bitrate disable \
            --output "$dir/{album-artist}/{album}/{track-number} - {title}.{output-ext}"
      }

      # iPod (Rockbox, FAT32 with 2048-byte sectors): the FSKit FAT driver in
      # macOS 26 fails to mount it, the legacy msdosfs kext still works.
      # `ipod` mounts it at ~/ipod, `ipod eject` unmounts and ejects.
      ipod() {
        local part
        part=$(diskutil list external physical | awk '$2 == "DOS_FAT_32" && $3 == "IPOD" { print $NF }')
        if [[ -z "$part" ]]; then
          echo "ipod: no IPOD volume found, is it plugged in?" >&2
          return 1
        fi
        if [[ "$1" == "eject" ]]; then
          diskutil eject "''${part%s*}"
          return
        fi
        if mount | command grep -q "^/dev/$part on "; then
          echo "ipod: already mounted at $HOME/ipod"
          return 0
        fi
        mkdir -p "$HOME/ipod" &&
          sudo mount_msdos -u "$(id -u)" -g "$(id -g)" "/dev/$part" "$HOME/ipod" &&
          echo "ipod: mounted at $HOME/ipod"
      }
    '';
  };

  programs.starship = {
    enable = true;
    enableZshIntegration = true;
    settings = {
      add_newline = false;
      format = "$directory$git_branch$git_status$cmd_duration$line_break$character";
      character = {
        success_symbol = "[❯](purple)";
        error_symbol = "[❯](red)";
      };
      cmd_duration.format = "[$duration]($style) ";
    };
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
    options = [ "--cmd" "cd" ];
  };

  # node/pnpm versions: global defaults here, per-project overrides
  # via .nvmrc / .node-version / mise.toml
  programs.mise = {
    enable = true;
    enableZshIntegration = true;
    globalConfig = {
      tools = {
        node = "lts";
        pnpm = "latest";
      };
    };
  };

  programs.git = {
    enable = true;

    includes = [
      {
        condition = "gitdir:~/Projects/demoboost/**";
        path = "~/Projects/demoboost/.gitconfig";
      }
    ];

    settings = {
      user = {
        name = "Pavel Hrakovich";
        email = "pgrekovich@users.noreply.github.com";
      };

      alias = {
        current-branch = "!git branch 2> /dev/null | sed -e '/^[^*]/d' -e 's/* \\(.*\\)/\\1/'";
        a = "!git add . && git s";
        ch = "checkout";
        c = "commit -m";
        ac = "commit -am";
        s = "status --short --branch";
        d = "diff";
        l = "!git pull origin $(git current-branch) --rebase";
        h = "!git push origin $(git current-branch)";
        lh = "!git l && git h";
        r = "!git rm $(git ls-files --deleted) && git status";
        lg = "log --pretty=format:'%Cred%h%Creset%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)%an%Creset' --abbrev-commit";
      };

      core = {
        editor = "nvim";
        excludesfile = "~/.gitignore_global";
      };
      pull.rebase = true;
      merge.conflictStyle = "diff3";
      merge.mergiraf = {
        name = "mergiraf";
        driver = "mergiraf merge --git %O %A %B -s %S -x %X -y %Y -p %P -l %L";
      };
    };
  };

  # Keeps the photo share of the home NAS (talos) mounted at /Volumes/photos,
  # where the Lightroom catalog expects its originals. macOS drops an SMB mount
  # on every sleep and network change and never brings it back, so this runs at
  # login, on every network change (configd rewrites resolv.conf) and once a
  # minute: a no-op while the share answers, silent when the NAS is out of
  # reach, a remount otherwise. Log: ~/Library/Logs/talos-photos.log, written
  # only when something was done.
  launchd.agents.talos-photos = {
    enable = true;
    config = {
      ProgramArguments = [
        "${pkgs.writeShellScript "talos-photos" ''
          host=talos.local
          url="smb://ph@$host/photos"
          mnt=/Volumes/photos

          log() { echo "$(/bin/date '+%Y-%m-%d %H:%M:%S') $*"; }
          mounted() { /sbin/mount -t smbfs | /usr/bin/grep -q " on $mnt ("; }
          # A share that died in its sleep still shows up in `mount` but hangs
          # on access, so probe it under a 5 second alarm.
          # The subshell keeps the shell's own "Alarm clock" notice out of the log.
          alive() { ( /usr/bin/perl -e 'alarm shift; exec @ARGV' 5 /usr/bin/stat -f %N "$mnt/." ) >/dev/null 2>&1; }
          # Consecutive ticks on which the mounted share did not answer.
          strikes="''${TMPDIR:-/tmp}/talos-photos.strikes"

          if mounted && alive; then /bin/rm -f "$strikes"; exit 0; fi
          # Not at home (or the NAS is down): stay quiet until the next tick.
          /usr/bin/nc -z -G 2 "$host" 445 >/dev/null 2>&1 || exit 0

          if mounted; then
            # Right after a wake smbfs is usually just reconnecting and answers
            # again within a minute, so only a share that stayed silent for
            # three ticks in a row is treated as dead. Dropping it sooner would
            # pull a working disk from under Lightroom.
            n=$(( $(/bin/cat "$strikes" 2>/dev/null || echo 0) + 1 ))
            echo "$n" > "$strikes"
            [ "$n" -lt 3 ] && exit 0
            log "$mnt is mounted but silent for $n checks, dropping it"
            # diskutil, not umount -f: umount(8) is root-only even for a share
            # the user mounted (EPERM), DiskArbitration is not.
            /usr/sbin/diskutil unmount force "$mnt" >/dev/null || { log "could not drop the dead mount"; exit 1; }
            /bin/rm -f "$strikes"
          fi

          # NetFS takes the password from the login keychain (saved on the
          # first manual connect in Finder), so none is stored here.
          if out=$(/usr/bin/osascript -e "mount volume \"$url\"" 2>&1) && mounted; then
            log "mounted $url at $mnt"
          else
            log "mount failed: $out"
            exit 1
          fi
        ''}"
      ];
      RunAtLoad = true;
      StartInterval = 60;
      WatchPaths = [ "/var/run/resolv.conf" ];
      ProcessType = "Background";
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/talos-photos.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/talos-photos.log";
    };
  };

  # Edit-in-place configs: the real files stay in the repo,
  # home locations just point at them. No rebuild needed after edits.
  home.file.".config/nvim".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/config/nvim/.config/nvim";
  home.file.".tmux.conf".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/config/tmux/.tmux.conf";
  home.file.".config/karabiner".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/config/karabiner/.config/karabiner";
  home.file.".config/ghostty".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/config/ghostty/.config/ghostty";
  home.file.".gitignore_global".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/config/git/.gitignore_global";
  # Only the one file: herdr keeps its sockets, logs and session state in the
  # same directory, so the directory itself can't be a symlink into the repo.
  home.file.".config/herdr/config.toml".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/config/herdr/.config/herdr/config.toml";
  # Same story one level down: the navigator plugin keeps jump-back state next
  # to its config, so only config.toml is linked.
  home.file.".config/herdr/plugins/config/herdr-navigator/config.toml".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/config/herdr/.config/herdr/plugins/config/herdr-navigator/config.toml";

  # Rex (superlogical.com) ships no Homebrew cask, so the app is installed by
  # hand (README, manual steps). Its cli sits inside the bundle and is on no
  # PATH; link it into ~/.local/bin. The link dangles until Rex.app exists.
  home.file.".local/bin/rex".source =
    config.lib.file.mkOutOfStoreSymlink "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex";

  home.file.".config/neovide/config.toml".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/config/neovide/.config/neovide/config.toml";

  # Only the file: the menu bar app rewrites it through the link.
  # The com.pgrekovich.afkd.* LaunchAgents and the login item are the app's own
  # and follow this file.
  home.file.".config/afkd/config.json".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/config/afkd/.config/afkd/config.json";

  home.file.".finicky.js".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/config/finicky/.finicky.js";

  # macOS `login` greets every new shell with "Last login: ...". An empty
  # ~/.hushlogin is the documented way to silence it. Contents are irrelevant,
  # only the file has to exist.
  home.file.".hushlogin".text = "";

  # Agent instructions, two layers: the tracked AGENTS.md is the public base,
  # config/agents/AGENTS.local.md (gitignored, same pattern as zsh .envs) holds
  # private additions. ~/AGENTS.md is the merge of the two - a real file, not a
  # symlink, since no agent CLI has a portable include mechanism (codex has
  # none at all). Rebuilt on every switch; after editing either part without
  # switching, re-run the merge with the agents-sync alias.
  home.activation.mergeAgentsMd = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ -f "${dotfiles}/config/agents/AGENTS.local.md" ]; then
      run /bin/sh -c "cat '${dotfiles}/config/agents/AGENTS.md' '${dotfiles}/config/agents/AGENTS.local.md' > \"$HOME/AGENTS.md\""
    else
      run /bin/sh -c "cat '${dotfiles}/config/agents/AGENTS.md' > \"$HOME/AGENTS.md\""
    fi
  '';
  # T3 Code background service: keeps the Mac's T3 server up with the app's
  # window closed, so the phone still reaches it over Tailscale. The server and
  # its LaunchAgent are T3's own (it downloads and updates its runtime under
  # ~/.t3), so this only asks its CLI to install them when they are missing.
  # The CLI comes with the t3-code cask's app. service.env is seeded once and
  # then left alone, because `t3 up` rewrites it.
  home.activation.t3Service = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ -x "$HOME/.t3/bin/t3" ]; then
      if [ ! -e "$HOME/.t3/service.env" ]; then
        run /bin/sh -c "umask 077; printf 'T3CODE_TELEMETRY_ENABLED=false\nDO_NOT_TRACK=1\nT3CODE_LAN=true\n' > \"$HOME/.t3/service.env\""
      fi
      if [ ! -e "$HOME/Library/LaunchAgents/com.t3tools.t3code.service.plist" ]; then
        run "$HOME/.t3/bin/t3" service install
      fi
    fi
  '';
  home.file.".claude/CLAUDE.md".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/AGENTS.md";
}
