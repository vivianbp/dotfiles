{ pkgs, ... }:
{
  # Podman alongside docker: no dockerCompat (it would clash with docker.enable),
  # so use `podman`, not `docker`. Rootless works for normal users via /etc/subuid.
  virtualisation.podman = {
    enable = true;
    dockerCompat = false;
    defaultNetwork.settings.dns_enabled = true; # containers resolve each other by name
    autoPrune = {
      enable = true;
      dates = "weekly";
    };
  };

  environment.systemPackages = with pkgs; [
    podman-compose
  ];
}
