{
  config,
  lib,
  pkgs,
  username,
  inputs,
  ...
}:
let
  # nixpkgs figé pour VirtualBox (voir l'input nixpkgs-vbox dans flake.nix)
  vboxPkgs = import inputs.nixpkgs-vbox {
    inherit (pkgs.stdenv.hostPlatform) system;
    config.allowUnfree = true; # extension pack (licence PUEL)
  };
in
{
  options.lucas.vbox.enable = lib.mkEnableOption "VirtualBox hôte";

  config = lib.mkMerge [
    {
      virtualisation.docker = {
        enable = true;
        autoPrune.enable = true;
      };
      environment.systemPackages = with pkgs; [
        lazydocker
        docker-compose
      ];
    }

    (lib.mkIf config.lucas.vbox.enable {
      virtualisation.virtualbox.host = {
        enable = true;
        enableExtensionPack = true; # USB 2/3, RDP — compilé localement (long)
        # VirtualBox et son extension pack viennent du nixpkgs figé : le paquet ne
        # change pas aux mises à jour, donc pas de recompilation. Seul le module
        # noyau (court) est reconstruit quand le noyau change.
        package = vboxPkgs.virtualbox;
      };
      # Le module NixOS prend l'extension pack dans pkgs : même version figée
      nixpkgs.overlays = [ (_: _: { inherit (vboxPkgs) virtualboxExtpack; }) ];
      users.users.${username}.extraGroups = [ "vboxusers" ];
    })
  ];
}
