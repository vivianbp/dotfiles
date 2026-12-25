{ config, pkgs, ... }:
let
  user = "vboysepe";
  home = "/home/${user}";
  host = config.networking.hostName;

  # Commit the dotfiles working tree (~/.cfg bare repo) to origin/test/<host>
  # without touching HEAD, the index or any files, so uncommitted or unpushed
  # work on this machine is always on GitHub after a switch.
  dotfiles-snapshot = pkgs.writeShellApplication {
    name = "dotfiles-snapshot";
    runtimeInputs = with pkgs; [ git openssh coreutils ];
    text = ''
      export GIT_DIR=${home}/.cfg GIT_WORK_TREE=${home}
      export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10"
      cd ${home}
      branch="test/${host}"
      last="refs/dotfiles-snapshot/${host}" # last snapshot pushed from here

      head=$(git rev-parse -q --verify HEAD) || exit 0

      # Build the snapshot tree in a throwaway index: HEAD + tracked edits
      # anywhere + new (non-ignored) files under .config/nixos.
      idx=$(mktemp)
      trap 'rm -f "$idx"' EXIT
      export GIT_INDEX_FILE=$idx
      git read-tree HEAD
      git add -u
      # No ':!lockfiles' exclusion: lockfiles is gitignored, so git add skips it
      # anyway, and naming an ignored path (even as an exclude) makes git exit 1.
      git add -- .config/nixos
      tree=$(git write-tree)
      unset GIT_INDEX_FILE

      prev=$(git rev-parse -q --verify "$last") || prev=
      if [ -n "$prev" ] && [ "$(git rev-parse "$prev^{tree}")" = "$tree" ]; then
        echo "dotfiles-snapshot: $branch already up to date"
        exit 0
      fi

      if [ "$(git rev-parse "HEAD^{tree}")" = "$tree" ]; then
        snap=$head # nothing uncommitted; still push any unpushed commits
      else
        # Chain onto the previous snapshot while HEAD hasn't moved, so the
        # branch keeps a history of each switch; restart from HEAD otherwise.
        parent=$head
        if [ -n "$prev" ] && git merge-base --is-ancestor "$head" "$prev"; then
          parent=$prev
        fi
        snap=$(git commit-tree "$tree" -p "$parent" \
          -m "snapshot ${host} $(date '+%F %T')" \
          -m "Uncommitted work at nixos-rebuild on ${host}, on top of $(git rev-parse --short "$head").")
      fi

      git push -q origin "+$snap:refs/heads/$branch"
      git update-ref "$last" "$snap"
      echo "dotfiles-snapshot: pushed $(git rev-parse --short "$snap") to origin/$branch"
    '';
  };
in
{
  environment.systemPackages = [ dotfiles-snapshot ];

  # Runs on `nixos-rebuild switch` / `test` only (not boot, no network then).
  # Never fails the switch.
  system.activationScripts.dotfilesSnapshot.text = ''
    case "''${NIXOS_ACTION:-}" in
      switch|test)
        if [ -d ${home}/.cfg ]; then
          ${pkgs.util-linux}/bin/runuser -u ${user} -- env HOME=${home} \
            ${pkgs.coreutils}/bin/timeout 30 ${dotfiles-snapshot}/bin/dotfiles-snapshot \
            || echo "dotfiles-snapshot: failed (non-fatal)" >&2
        fi
        ;;
    esac
  '';
}
