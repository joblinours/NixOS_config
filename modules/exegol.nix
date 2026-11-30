# Exegol (environnement de pentest en conteneur Docker), installé avec uv.
#
# Le wrapper et le serveur MCP ne viennent pas de nixpkgs : `uv tool` les installe
# dans ~/.local/share/uv/tools, toujours à la dernière version publiée sur PyPI.
#  - exegol      : le wrapper (`exegol install`, `exegol start`…)
#  - exegol-mcp  : serveur MCP pour les assistants IA (Claude Code, Claude Desktop…)
# Ce sont deux outils uv séparés : exegol-mcp épingle sa propre version de la
# bibliothèque exegol (5.1.x), alors qu'`exegol[mcp]` ferait redescendre le wrapper.
#
# Le service utilisateur exegol-sync installe/met à jour les deux à chaque
# ouverture de session puis chaque semaine. À la main : `exegol-sync`.
# Journal : journalctl --user -u exegol-sync
#
# Exegol Studio (extension VS Code) n'est pas sur le Marketplace de Microsoft :
# `exegol-studio-install` récupère le .vsix sur Open VSX et l'installe dans VS Code.
{ pkgs, username, ... }:
let
  # Python géré par uv (~/.local/share/uv/python) plutôt que celui du store :
  # un `nix-collect-garbage` ne casse pas les venvs. Il tourne grâce à nix-ld.
  # Version épinglée : sur le Python le plus récent, certaines dépendances
  # (pydantic-core) n'ont pas encore de wheel et la compilation échoue.
  uvEnv = ''
    export UV_MANAGED_PYTHON=1
    export UV_PYTHON=3.13
    bin="$HOME/.local/bin"
    export PATH="$bin:$PATH"
  '';

  exegol-sync = pkgs.writeShellApplication {
    name = "exegol-sync";
    runtimeInputs = with pkgs; [
      uv
      git
      coreutils
      gnugrep
      claude-code
    ];
    text = ''
      ${uvEnv}
      for outil in exegol exegol-mcp; do
        if [ -x "$bin/$outil" ]; then
          uv tool upgrade "$outil"
        else
          uv tool install "$outil"
        fi
      done

      # Complétion zsh (le dossier est ajouté au fpath dans home/jobl1n0urs.nix).
      # N'aboutit qu'une fois l'EULA acceptée (premier `exegol` lancé à la main).
      comp="$HOME/.local/share/zsh/site-functions"
      mkdir -p "$comp"
      if timeout 30 exegol completion zsh </dev/null >"$comp/_exegol.tmp" 2>/dev/null \
          && grep -q '^#compdef' "$comp/_exegol.tmp"; then
        mv "$comp/_exegol.tmp" "$comp/_exegol"
      else
        rm -f "$comp/_exegol.tmp"
      fi

      # Claude Code : déclare le serveur MCP une fois (portée utilisateur).
      # stdio : Claude Code lance exegol-mcp lui-même ; possible car l'utilisateur
      # est dans le groupe docker (sinon il faudrait le mode http avec sudo).
      if ! claude mcp get exegol-mcp >/dev/null 2>&1; then
        claude mcp add --scope user exegol-mcp -- "$bin/exegol-mcp" --type stdio \
          || echo "Claude Code : ajout du serveur MCP exegol-mcp impossible" >&2
      fi
    '';
  };

  exegol-studio-install = pkgs.writeShellApplication {
    name = "exegol-studio-install";
    runtimeInputs = with pkgs; [
      curl
      coreutils
    ];
    # `code` : celui de la session (programs.vscode dans home/jobl1n0urs.nix)
    text = ''
      if ! command -v code >/dev/null; then
        echo "VS Code (code) introuvable dans le PATH" >&2
        exit 1
      fi
      tmp=$(mktemp -d)
      trap 'rm -rf "$tmp"' EXIT
      echo "Téléchargement d'Exegol Studio (Open VSX, éditeur « exegol »)…"
      curl -fL --retry 3 -o "$tmp/exegol-studio.vsix" \
        "https://open-vsx.org/vscode/gallery/publishers/exegol/vsextensions/exegol-studio/latest/vspackage"
      code --install-extension "$tmp/exegol-studio.vsix" --force
      echo "Installé. Dans VS Code : icône Exegol Studio → Settings → Support → System check."
    '';
  };
in
{
  environment.systemPackages = [
    exegol-sync
    exegol-studio-install
    (pkgs.xhost or pkgs.xorg.xhost) # affichage des applis graphiques des conteneurs (X11)
  ];

  # ~/.local/bin (où uv place exegol et exegol-mcp) dans le PATH de toute la
  # session, y compris VS Code lancé depuis le menu : Exegol Studio y cherche la CLI.
  environment.localBinInPath = true;

  # Docker (modules/virtualisation.nix) : mode root obligatoire, Exegol ne
  # supporte pas Docker rootless. L'utilisateur est dans le groupe docker
  # (modules/common.nix) : exegol sans sudo, et le « System check » de Studio passe.

  systemd.user.services.exegol-sync = {
    description = "Installation / mise à jour d'Exegol et d'exegol-mcp (uv)";
    unitConfig.ConditionUser = username;
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${exegol-sync}/bin/exegol-sync";
    };
  };

  systemd.user.timers.exegol-sync = {
    description = "Mise à jour d'Exegol à l'ouverture de session puis chaque semaine";
    wantedBy = [ "timers.target" ];
    unitConfig.ConditionUser = username;
    timerConfig = {
      OnStartupSec = "2min"; # laisse le temps au réseau de monter
      OnCalendar = "weekly";
      Persistent = true;
      RandomizedDelaySec = "10min";
    };
  };
}
