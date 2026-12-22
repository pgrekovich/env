{ user, lib, pkgs, ... }:

let
  # macOS system shortcuts live in com.apple.symbolichotkeys under numeric ids
  # (undocumented by Apple, but stable). Each one listed here gets switched
  # off; the comment is what the id means in System Settings > Keyboard.
  disabledHotkeys = {
    "64" = "Show Spotlight search (cmd+space) - belongs to Raycast";

    # Layout switching is already handled twice over, by the Karabiner
    # Left CMD -> en / Right CMD -> ru rules and by AppleFnUsageType below.
    # ctrl+space on top of that only collides with IDE completion and tmux.
    "60" = "Select the previous input source (ctrl+space)";
    "61" = "Select the next input source (ctrl+opt+space)";

    # ctrl+arrows move between Spaces, which fights Hyper Navigation and
    # pane movement in tmux/nvim.
    "79" = "Move left a space (ctrl+left)";
    "80" = "Move right a space (ctrl+right)";
    "81" = "Move up a space (ctrl+up)";
    "82" = "Move down a space (ctrl+down)";

    # fn is claimed by AppleFnUsageType = 1 for input sources, so the
    # Emoji & Symbols binding on the same key has to go.
    "164" = "Show Emoji & Symbols (globe/fn)";
  };

  # One `-dict-add` per id, deliberately not a single `defaults write` of the
  # whole AppleSymbolicHotKeys dict: that replaces the value outright, so every
  # id macOS already stores there and this file doesn't mention would be lost.
  # Activation runs as root (postUserActivation is gone in 26.05), so drop into
  # the user's context the way nix-darwin writes its own user defaults.
  # Applied at login, like the other keyboard settings here.
  # File types Neovide takes over from TextEdit. duti accepts either a UTI or
  # a bare extension; extensions cover what macOS has no distinct UTI for.
  editorFileTypes = [
    "public.plain-text"
    "public.source-code"
    "public.shell-script"
    "net.daringfireball.markdown"
    "public.json"
    "public.xml"
    "public.yaml"
    "conf"
    "log"
    "toml"
    # Not here on purpose: "env" and "nix". No installed app declares a UTI for
    # them, so macOS gives such files a dynamic one (dyn.*) and Launch Services
    # refuses a default handler for it (error -50 on every rebuild).
  ];

  # nvim is a terminal binary with no .app bundle, so Launch Services cannot
  # make it a handler at all. Neovide is a GUI frontend over the same nvim and
  # the same ~/.config/nvim, and it does have a bundle. The id is read off the
  # installed app instead of hardcoded, and this runs after the homebrew step
  # that installs it.
  setDefaultEditor = ''
    if [ -e /Applications/Neovide.app ]; then
      neovide_id=$(/usr/bin/defaults read /Applications/Neovide.app/Contents/Info CFBundleIdentifier)
      for type in ${lib.concatStringsSep " " editorFileTypes}; do
        launchctl asuser "$(id -u -- ${user})" sudo --user=${user} -- \
          ${pkgs.duti}/bin/duti -s "$neovide_id" "$type" all || true
      done
    else
      echo "Neovide is not installed, skipping default editor setup" >&2
    fi
  '';

  # Clamshell + external USB-C hub: deep standby breaks wake (USB ports lose
  # power, the hub reboots, the whole hub -> DP alt mode -> monitor chain has
  # to renegotiate). On AC the system never sleeps (power.sleep.computer
  # below) and never hibernates; -c touches AC only, so on battery the stock
  # standby/hibernatemode 3 still protects a sleeping laptop from draining
  # to zero. No typed nix-darwin options for pmset, hence the raw call.
  # displaysleep 25: paired with the 10-minute screen saver below, the saver
  # runs for 15 minutes before the monitor blanks; the system stays awake.
  acPowerSettings = ''
    /usr/bin/pmset -c standby 0 hibernatemode 0 displaysleep 25
  '';

  # Screen saver after 10 minutes idle (Lock Screen > "Start Screen Saver
  # when inactive"). This is a system-wide idle timer, not lock-screen-only,
  # so anything shorter interrupts plain reading. idleTime lives in the
  # ByHost domain, which needs -currentHost and is therefore out of reach of
  # system.defaults.CustomUserPreferences.
  setScreensaverIdle = ''
    launchctl asuser "$(id -u -- ${user})" sudo --user=${user} -- \
      defaults -currentHost write com.apple.screensaver idleTime -int 600
  '';

  # The battle-net cask is an `installer manual`: brew only unpacks Blizzard's
  # setup wizard into the Caskroom and prints "run: open ..." into a log that
  # scrolls past during a rebuild, so the app never shows up on a fresh
  # machine. There is no silent mode for the wizard - the best we can do is
  # pop it up in the user's session until Battle.net.app exists.
  runBattleNetInstaller = ''
    if [ ! -e /Applications/Battle.net.app ]; then
      for setup in /opt/homebrew/Caskroom/battle-net/*/Battle.net-Setup.app; do
        [ -e "$setup" ] || continue
        echo "Battle.net is not installed, opening the Blizzard setup wizard" >&2
        launchctl asuser "$(id -u -- ${user})" sudo --user=${user} -- \
          /usr/bin/open "$setup" || true
        break
      done
    fi
  '';

  disableHotkey = id: what: ''
    # ${what}
    launchctl asuser "$(id -u -- ${user})" sudo --user=${user} -- \
      defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys \
        -dict-add ${id} '<dict><key>enabled</key><false/></dict>'
  '';
in

{
  # Determinate Nix manages the daemon itself, nix-darwin must not touch it.
  nix.enable = false;

  nixpkgs.config.allowUnfree = true;
  nixpkgs.hostPlatform = "aarch64-darwin";

  system.primaryUser = user;
  users.users.${user} = {
    home = "/Users/${user}";
  };
  system.stateVersion = 6;

  networking.computerName = "trench";
  networking.hostName = "trench";
  networking.localHostName = "trench";

  system.startup.chime = false;

  # AC only (systemsetup under the hood): the display sleeps, the system
  # does not. Instant wake in clamshell, nothing for the hub to renegotiate.
  power.sleep.computer = "never";

  system.defaults = {
    NSGlobalDomain = {
      KeyRepeat = 2;
      InitialKeyRepeat = 15;
      AppleShowAllExtensions = true;
      "com.apple.sound.beep.feedback" = 0;  # no sound on volume change

      # Alert volume at 10%. macOS stores this as e^(pct-1) rather than the
      # percentage itself: 100% = 1.0, 50% = 0.6065307, 10% = 0.4065697.
      "com.apple.sound.beep.volume" = 0.4065697;
      "com.apple.swipescrolldirection" = true;  # natural scrolling

      # Hold a key to repeat it instead of showing the accent popup
      ApplePressAndHoldEnabled = false;

      # macOS rewriting what you type is never wanted while coding
      NSAutomaticCapitalizationEnabled = false;
      NSAutomaticDashSubstitutionEnabled = false;
      NSAutomaticPeriodSubstitutionEnabled = false;
      NSAutomaticQuoteSubstitutionEnabled = false;
      NSAutomaticSpellingCorrectionEnabled = false;
      NSAutomaticInlinePredictionEnabled = false;

      AppleInterfaceStyleSwitchesAutomatically = true;  # follow day/night
      AppleSpacesSwitchOnActivate = true;
      AppleEnableSwipeNavigateWithScrolls = true;
    };
    dock = {
      autohide = true;
      show-recents = false;
      show-process-indicators = true;
      mru-spaces = false;      # keep Spaces in a fixed order
      expose-group-apps = false;  # Mission Control: don't group by application
      tilesize = 71;
      magnification = false;
      minimize-to-application = false;
      wvous-br-corner = 1;  # bottom-right hot corner off (kills Quick Note)
    };
    finder = {
      # new windows open in ~ instead of Recents
      NewWindowTarget = "Home";
      FXPreferredViewStyle = "Nlsv";
      CreateDesktop = false;
      AppleShowAllFiles = true;        # hidden files visible
      ShowPathbar = true;
      ShowStatusBar = false;
      FXDefaultSearchScope = "SCcf";   # search the current folder, not the whole Mac
      ShowHardDrivesOnDesktop = false;
      ShowExternalHardDrivesOnDesktop = true;
    };

    menuExtraClock.ShowSeconds = true;

    # lock as soon as the screen saver starts, no grace period
    screensaver = {
      askForPassword = true;
      askForPasswordDelay = 0;
    };

    # native screenshots go to the clipboard (Shottr handles the rest)
    screencapture.target = "clipboard";
    WindowManager.GloballyEnabled = false;  # Stage Manager off

    # settings without typed options
    CustomUserPreferences = {
      NSGlobalDomain."com.apple.sound.uiaudio.enabled" = 0;

      # Mouse tracking speed. Same key doubles as the "Pointer acceleration"
      # toggle in Mouse > Advanced: -1 turns acceleration off entirely.
      # Trackpad speed is left at the macOS default (never changed).
      NSGlobalDomain."com.apple.mouse.scaling" = 0.875;

      # US English with Polish region formats; input languages in priority order
      NSGlobalDomain.AppleLocale = "en_US@rg=plzzzz";
      NSGlobalDomain.AppleLanguages = [ "en-US" "ru-PL" "pl-PL" ];

      # The badge that pops up next to the cursor on every layout switch.
      # With fn and both CMD keys all switching layouts, it is constant noise.
      # kCFPreferencesAnyApplication is the same domain as NSGlobalDomain.
      NSGlobalDomain.TSMLanguageIndicatorEnabled = 0;

      # Keyboard layouts and the fn key. Applied at login, so the input
      # sources only show up after logging out and back in.
      "com.apple.HIToolbox" = {
        AppleFnUsageType = 1;  # fn switches input source
        AppleEnabledInputSources = [
          {
            InputSourceKind = "Keyboard Layout";
            "KeyboardLayout ID" = 0;
            "KeyboardLayout Name" = "U.S.";
          }
          {
            InputSourceKind = "Keyboard Layout";
            "KeyboardLayout ID" = 19456;
            "KeyboardLayout Name" = "Russian";
          }
          {
            InputSourceKind = "Keyboard Layout";
            "KeyboardLayout ID" = 30788;
            "KeyboardLayout Name" = "Polish Pro";
          }
          {
            "Bundle ID" = "com.apple.CharacterPaletteIM";
            InputSourceKind = "Non Keyboard Input Method";
          }
          {
            "Bundle ID" = "com.apple.PressAndHold";
            InputSourceKind = "Non Keyboard Input Method";
          }
        ];
      };
    };
  };

  system.activationScripts.postActivation.text =
    lib.concatStrings (lib.mapAttrsToList disableHotkey disabledHotkeys)
    + setDefaultEditor
    + acPowerSettings
    + setScreensaverIdle
    + runBattleNetInstaller;

  nix-homebrew = {
    enable = true;
    inherit user;
  };

  homebrew = {
    enable = true;
    # "uninstall" removes anything not listed here but keeps app data;
    # "zap" would also wipe preferences/caches on removal - too risky if a
    # cask gets renamed upstream or a line is dropped by accident.
    onActivation.cleanup = "uninstall";
    onActivation.autoUpdate = true;
    # laishulu/homebrew ships macism as a prebuilt release binary. nixpkgs
    # has macism too, but its build pulls in the whole Swift 5.10 toolchain
    # from source (swift, swiftpm, llbuild - nothing cached for darwin), so
    # a rebuild would compile a compiler to get one 100 KB binary.
    taps = [ "laishulu/homebrew" "pgrekovich/tap" ];
    # ai clis move too fast for nixpkgs stable, brew keeps them fresh
    brews = [
      "opencode"
      # terminal multiplexer for agent sessions
      "herdr"
      # switches the keyboard input source from the cli; nvim uses it to keep
      # normal mode on an ASCII layout (see config/nvim .../config/autocmds.lua).
      # Spelled with the full tap prefix on purpose: brew refuses to load a
      # formula from a third-party tap unless it is trusted, and the module's
      # `trusted: true` in the Brewfile only takes effect on fully qualified
      # names. Plain "macism" taps fine and then fails to install.
      "laishulu/homebrew/macism"
    ];
    casks = [
      # password managers first - nothing else is reachable without them
      "1password"
      "bitwarden"
      "ghostty"
      "karabiner-elements"
      "raycast"
      "google-chrome"
      "brave-browser"
      # privacy-focused chromium browser (helium.computer)
      "helium-browser"
      "docker-desktop"
      "spotify"
      "telegram"
      "slack"
      "shottr"
      "finicky"
      "todoist-app"
      "fastmail"
      "obsidian"
      "discord"
      "the-unarchiver"
      "tailscale-app"
      "claude-code"
      "claude"
      "chatgpt"
      "calibre"
      "alt-tab"
      "localsend"
      # menu bar wrapper around syncthing; syncs ~/daedalus and ~/Sync with the
      # home NAS (talos). Device identity and folders live in
      # ~/Library/Application Support/Syncthing and survive a reinstall.
      "syncthing-app"
      "qlmarkdown"
      "google-drive"
      "transmission"
      "zoom"
      "iina"
      # blizzard game launcher; manual installer, finished by runBattleNetInstaller
      "battle-net"
      "bettercapture"
      "betterdisplay"
      # menu bar manager: open source, replaces bartender
      "jordanbaird-ice"
      # menu bar toolkit: keep-awake, system monitor, per-app volume mixer,
      # smooth wheel scrolling, app uninstaller, update checker - replaced
      # mos, appcleaner, latest and the hand-installed Amphetamine
      "vorssaint"
      # on-device voice-to-text dictation (whisper); hotkey-driven, works in any app
      "voiceink"
      # ai cli that ships as a cask rather than a formula
      "codex"
      # theo's gui for orchestrating ai coding agents (t3.codes)
      "t3-code"
      # desktop client for opencode; the cli is the "opencode" formula above
      "opencode-desktop"
      # herdr's desktop app (herdr.dev): terminals and agents on this mac and on
      # the home servers. The cli is the "herdr" formula above.
      "herdr-app"
      # gui frontend for nvim, so macOS has an .app to hand files to
      "neovide-app"
      # own app, own tap; the full name is what makes brew trust it (see macism)
      "pgrekovich/tap/afkd"
    ];
    # No masApps on purpose. mas needs an App Store login before the switch
    # and fails the whole activation when it can't reach one, so App Store
    # apps (Xcode, Fantastical) are installed by hand.
  };
}
