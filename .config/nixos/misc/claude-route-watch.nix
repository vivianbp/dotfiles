# claude-route-watch: serve the stickynotes board's ▶ buttons by typing each project's work prompt into its Claude (tmux window).
# Copy to your NixOS config (e.g. misc/claude-route-watch.nix), import it in the host's modules, then set
#   services.claudeRouteWatch.enable = true;
# Run only one watcher: stop any hand-started `claude-route watch` first.
{ config, lib, pkgs, ... }:
let
  cfg = config.services.claudeRouteWatch;
in
{
  options.services.claudeRouteWatch = {
    enable = lib.mkEnableOption "the stickynotes claude-route watcher (user service)";
    user = lib.mkOption {
      type = lib.types.str;
      default = "vboysepe";
      description = "User whose tmux session and Claude windows are driven (lingering is enabled for them).";
    };
    script = lib.mkOption {
      type = lib.types.str;
      default = "%h/projects/stickynotes/scripts/claude-route";
      description = "Path to claude-route (%h = the user's home).";
    };
    url = lib.mkOption {
      type = lib.types.str;
      default = "http://127.0.0.1:8787";
      description = "Stickynotes server address.";
    };
    createDirs = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Also create ~/projects/<name> for projects that are new on the board.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.users.${cfg.user}.linger = true; # the user manager runs at boot without a login

    systemd.user.services.claude-route-watch = {
      description = "Stickynotes ▶ buttons: type work prompts into each project's Claude (tmux)";
      wantedBy = [ "default.target" ];
      after = [ "claude-tmux-restore.service" ]; # harmless if that unit isn't defined
      # claude-route is a python3 script that calls tmux and zsh (ccdd), which starts claude.
      path = with pkgs; [ python3 tmux zsh coreutils gnugrep gawk gnused iproute2 ]
        ++ [ "/run/current-system/sw/bin" ];
      environment.STICKY_URL = cfg.url;
      serviceConfig = {
        ExecStart = "${cfg.script} watch" + lib.optionalString cfg.createDirs " --create-dirs";
        Restart = "on-failure";
        RestartSec = 5;
        KillMode = "process"; # never take tmux or the Claude windows down with the watcher
      };
    };
  };
}
