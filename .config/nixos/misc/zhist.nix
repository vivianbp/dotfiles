# zhist — zsh history with cwd/exit/duration and an fzf picker.
# https://github.com/overflowy/zhist
# Opt in per host with `programs.zhist.enable = true;`.
# After first enabling on a host, run once: zhist import ~/.zsh_history
{ config, lib, pkgs, ... }:
let
  cfg = config.programs.zhist;
  zhist = pkgs.buildGoModule rec {
    pname = "zhist";
    version = "1.2.2";
    src = pkgs.fetchFromGitHub {
      owner = "overflowy";
      repo = "zhist";
      rev = "v${version}";
      hash = "sha256-PJxvFzkRQL9AB95HKEf6YHKgUsO+FmGygnRj7U2ZJYc=";
    };
    vendorHash = null; # go.mod has no dependencies
    doCheck = false;
    ldflags = [ "-s" "-w" ];
    meta.mainProgram = "zhist";
  };
  bin = lib.getExe zhist;
in
{
  options.programs.zhist = {
    enable = lib.mkEnableOption "zhist zsh history (replaces the zsh history file)";
    arrowMode = lib.mkOption {
      type = lib.types.enum [ "step" "picker" "none" ];
      default = "step";
      description = ''
        step:   Up/Down step through this directory's history inline,
                Ctrl-Up/Ctrl-Down through global history (zhist-arrows.zsh).
        picker: zhist default, Up/Down on an empty line open the fzf picker.
        none:   leave the arrow keys alone.
        Ctrl-R opens the picker in every mode.
      '';
    };
    autosuggest = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Use zhist as the zsh-autosuggestions strategy.";
    };
    exclude = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "ls" "clear" "pwd" "exit" ];
      description = "Commands whose first word matches are not recorded.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ zhist pkgs.fzf ];

    programs.zsh = {
      histSize = lib.mkForce 100000;
      setOptions = [
        "HIST_IGNORE_DUPS"
        "HIST_FIND_NO_DUPS"
        "HIST_REDUCE_BLANKS"
        "HIST_VERIFY"
        "BANG_HIST"
      ];
      # zhist owns persistence; keep native history in memory only.
      # mkAfter so this runs after oh-my-zsh sets HISTFILE/SAVEHIST.
      interactiveShellInit = lib.mkAfter ''
        unset HISTFILE
        SAVEHIST=0
        HIST_EXCLUDE=(${lib.escapeShellArgs cfg.exclude})
        eval "$(${bin} init${lib.optionalString (cfg.arrowMode != "picker") " -no-arrow-binds"})"
        ${lib.optionalString (cfg.arrowMode == "step") "source ${./zhist-arrows.zsh}"}
        ${lib.optionalString cfg.autosuggest ''
          _zsh_autosuggest_strategy_zhist() { suggestion=$(${bin} search -limit 1 -- "$1") }
          ZSH_AUTOSUGGEST_STRATEGY=(zhist)
        ''}
      '';
    };
  };
}
