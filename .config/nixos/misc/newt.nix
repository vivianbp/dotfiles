##
## Pangolin Newt client (site connector) on kerrigan, secrets via sops-nix
##
## WHERE THE SECRETS GO: ../secrets/newt.yaml (sops-encrypted, see ../.sops.yaml).
## Create/edit it with:
##     cd ~/.config/nixos && sops secrets/newt.yaml
## and put exactly these three keys in it (values from Pangolin dashboard > Sites > Add Site > Newt):
##     newt-id: <Newt ID>
##     newt-secret: <Newt secret>
##     newt-endpoint: https://pangolin.example.com    # your Pangolin URL
## Then: sudo nixos-rebuild switch --flake .#kerrigan
##
## Enabled automatically once secrets/newt.yaml exists, so a missing file
## doesn't break rebuilds. Uses nixpkgs' services.newt; the credentials reach it
## only through a root-only env file rendered at activation (never the Nix store).
##

{ config, lib, ... }:

let
  secretsFile = ../secrets/newt.yaml;
in
{
  options.services.kerriganNewt.enable = lib.mkOption {
    type = lib.types.bool;
    default = builtins.pathExists secretsFile;
    description = "Run the Pangolin Newt client (needs secrets/newt.yaml).";
  };

  config = lib.mkIf config.services.kerriganNewt.enable {
    sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];

    sops.secrets = {
      newt-id.sopsFile = secretsFile;
      newt-secret.sopsFile = secretsFile;
      newt-endpoint.sopsFile = secretsFile;
    };

    sops.templates."newt.env".content = ''
      NEWT_ID=${config.sops.placeholder.newt-id}
      NEWT_SECRET=${config.sops.placeholder.newt-secret}
      PANGOLIN_ENDPOINT=${config.sops.placeholder.newt-endpoint}
    '';

    services.newt = {
      enable = true;
      environmentFile = config.sops.templates."newt.env".path;
    };
  };
}
