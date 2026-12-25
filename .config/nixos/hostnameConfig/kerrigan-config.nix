{ ... }:
{
  imports = [
    ../hardwareConfig/kerrigan-hw.nix
    ../hardwareConfig/kerrigan-disk.nix
    ../misc/zfs.nix
    ../misc/podman.nix
    ../misc/dotfiles-snapshot.nix
  ];

  networking.hostName = "kerrigan";

  virtualisation.docker.enable = true;

  programs.zhist.enable = true;

  services.claudeTmux.enable = true; # restore Claude tmux tabs at boot, hourly snapshot
  services.claudeRouteWatch.enable = true; # route work from stickynotes board to each project's Claude (tmux window)
  services.claudeRouteWatch.createDirs = true; # also make ~/projects/<name> when a project is new on the board

  nix.settings.tarball-ttl = 86400; # cache flake inputs for 24h; prevents nix develop from hitting network on every remote build invocation
  
  
  
  ##### zfs #####
  boot.supportedFilesystems = [ "zfs" ];
  boot.zfs.forceImportRoot = false;
  networking.hostId = "0b504b7c";  # head -c4 /dev/urandom | od -A none -t x4


  system.stateVersion = "25.11";
}
