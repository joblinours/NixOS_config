# AnythingLLM Desktop : AppImage installée par le script officiel
# (curl -fsSL https://cdn.anythingllm.com/latest/installer.sh | sh → ~/AnythingLLMDesktop.AppImage)
#
# Problème sur NixOS : au démarrage, AnythingLLM télécharge les moteurs Prisma
# (base SQLite) pour la plateforme « linux-nixos », qui n'existe pas chez Prisma :
# il reçoit une page d'erreur au lieu d'une archive (« not in gzip format ») et reste bloqué.
# La commande `anythingllm` (et l'entrée du menu) place d'abord les moteurs
# « debian-openssl-3.0.x » sous le nom attendu, puis lance l'AppImage.
# Mise à jour d'AnythingLLM : relancer le script officiel, rien d'autre à faire.
{
  config,
  pkgs,
  username,
  ...
}:
let
  anythingllm = pkgs.writeShellApplication {
    name = "anythingllm";
    runtimeInputs = with pkgs; [
      config.programs.appimage.package # appimage-run (modules/apps.nix)
      curl
      gzip
      coreutils
      gnugrep
      findutils
      file
    ];
    text = ''
      appimage="$HOME/AnythingLLMDesktop.AppImage"
      if [ ! -f "$appimage" ]; then
        echo "AnythingLLM n'est pas installé. Lance d'abord :" >&2
        echo "  curl -fsSL https://cdn.anythingllm.com/latest/installer.sh | sh" >&2
        exit 1
      fi

      # Même dossier que celui d'appimage-run : l'extraction sert aussi au lancement
      appdir="''${XDG_CACHE_HOME:-$HOME/.cache}/appimage-run/$(sha256sum "$appimage" | cut -d' ' -f1)"
      if [ ! -d "$appdir" ]; then
        mkdir -p "$(dirname "$appdir")"
        appimage-run -x "$appdir" "$appimage"
      fi

      # Icône pour l'entrée du menu
      icon=$(find "$appdir" -maxdepth 1 -name '*.png' | head -n 1)
      if [ -n "$icon" ]; then
        install -Dm644 "$icon" "$HOME/.local/share/icons/hicolor/512x512/apps/anythingllm.png"
      fi

      # Version des moteurs Prisma (hash de commit) embarquée dans l'appli,
      # plus les dossiers déjà créés par une tentative précédente
      engines="$HOME/.config/anythingllm-desktop/storage/.prisma/engines"
      mkdir -p "$engines"
      hashes=$(
        {
          grep -rhoaE '"enginesVersion" *: *"[0-9a-f]{40}"' "$appdir" 2>/dev/null \
            | grep -oE '[0-9a-f]{40}' || true
          find "$engines" -mindepth 1 -maxdepth 1 -type d -printf '%f\n'
        } | sort -u
      )

      base="https://binaries.prisma.sh/all_commits"
      for h in $hashes; do
        d="$engines/$h"
        mkdir -p "$d"
        # nom attendu par AnythingLLM : fichier source chez Prisma
        for pair in \
          "libquery_engine-linux-nixos.so.node:libquery_engine.so.node.gz" \
          "schema-engine-linux-nixos:schema-engine.gz"; do
          cible="$d/''${pair%%:*}"
          source="''${pair#*:}"
          if [ -f "$cible" ] && file -b "$cible" | grep -q ELF; then
            continue
          fi
          rm -f "$cible" "$cible.gz"
          echo "Prisma : téléchargement de $source ($h)…"
          if curl -fsSL "$base/$h/debian-openssl-3.0.x/$source" | gunzip > "$cible.tmp"; then
            chmod +x "$cible.tmp"
            mv "$cible.tmp" "$cible"
          else
            rm -f "$cible.tmp"
            echo "Prisma : échec pour $source ($h)" >&2
          fi
        done
      done

      exec appimage-run "$appimage" --no-sandbox "$@"
    '';
  };
in
{
  environment.systemPackages = [ anythingllm ];

  home-manager.users.${username}.xdg.desktopEntries.anythingllm = {
    name = "AnythingLLM";
    genericName = "Assistant IA local";
    exec = "anythingllm %U";
    icon = "anythingllm";
    terminal = false;
    categories = [
      "Office"
      "Utility"
    ];
  };
}
