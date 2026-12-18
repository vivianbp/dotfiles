{ ... }:
{
  nix.distributedBuilds = true;
  nix.extraOptions = ''
    builders-use-substitutes = true
    connect-timeout = 1
    fallback = true
  '';
  nix.buildMachines = [{
    hostName = "kerrigan";
    system = "x86_64-linux";
    sshUser = "nix-ssh";
    sshKey = "/home/vboysepe/.ssh/ans";
    maxJobs = 8;
    supportedFeatures = [ "nixos-test" "benchmark" "big-parallel" "kvm" ];
  }{
    hostName = "kerrigan.kity.love";
    system = "x86_64-linux";
    sshUser = "nix-ssh";
    sshKey = "/home/vboysepe/.ssh/ans";
    maxJobs = 8;
    supportedFeatures = [ "nixos-test" "benchmark" "big-parallel" "kvm" ];
  }];



  nix.settings = {
    substituters = [
      "http://10.0.1.177:5000?priority=10"
      "http://kerrigan.kity.love:5000"
    ];
    trusted-public-keys = [
      "kerrigan.local:fg3tlyeJqGWEzz355TcSE6zuEQmm137FiSEjLPAaZoQ="
    ];
  };
  # ...existing distributedBuilds / extraOptions / buildMachines unchanged

}
