##
## UW eduroam (EAP-TLS) for NetworkManager, secrets via sops-nix
##
## Mirrors what SecureW2 JoinNow configures: SSID eduroam, EAP-TLS, outer identity
## anonymous@uw.edu, server radius.uw.edu validated against the USERTrust RSA root.
##
## The device cert, its key, the cert identity and (optionally) the key passphrase live in
## ../secrets/eduroam.yaml (sops, see ../.sops.yaml). Expected keys:
##   eduroam-identity      cert identity (UPN/email/CN from the issued cert)
##   eduroam-client-cert   PEM client certificate
##   eduroam-private-key   PEM private key (may be passphrase-encrypted)
##   eduroam-key-password  passphrase for the key; omit if the key is unencrypted
##
## Enabled automatically once secrets/eduroam.yaml exists, so a missing file
## doesn't break rebuilds.
##

{ config, lib, ... }:

let
  cfg = config.services.uwEduroam;
  secretsFile = ../secrets/eduroam.yaml;
in
{
  options.services.uwEduroam = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = builtins.pathExists secretsFile;
      description = "Declare the UW eduroam NetworkManager profile (needs secrets/eduroam.yaml).";
    };
    encryptedKey = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether eduroam-private-key is passphrase-encrypted (needs eduroam-key-password).";
    };
  };

  config = lib.mkIf cfg.enable {
    sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];

    sops.secrets = {
      eduroam-client-cert.sopsFile = secretsFile;
      eduroam-private-key.sopsFile = secretsFile;
      eduroam-identity.sopsFile = secretsFile;
    }
    // lib.optionalAttrs cfg.encryptedKey {
      eduroam-key-password.sopsFile = secretsFile;
    };

    # Rendered at activation; ensureProfiles substitutes $VARS from it
    sops.templates."eduroam.env".content = ''
      EDUROAM_IDENTITY=${config.sops.placeholder.eduroam-identity}
    '' + lib.optionalString cfg.encryptedKey ''
      EDUROAM_KEY_PASSWORD=${config.sops.placeholder.eduroam-key-password}
    '';

    networking.networkmanager.enable = true;
    networking.networkmanager.ensureProfiles = {
      environmentFiles = [ config.sops.templates."eduroam.env".path ];

      profiles.eduroam = {
        connection = {
          id = "eduroam";
          type = "wifi";
          autoconnect = "true";
        };
        wifi = {
          ssid = "eduroam";
          mode = "infrastructure";
        };
        wifi-security.key-mgmt = "wpa-eap";
        "802-1x" = {
          eap = "tls";
          identity = "$EDUROAM_IDENTITY";
          anonymous-identity = "anonymous@uw.edu";
          ca-cert = "${./uw-eduroam-ca.pem}"; # public root CA, fine in the store
          domain-suffix-match = "radius.uw.edu";
          client-cert = config.sops.secrets.eduroam-client-cert.path;
          private-key = config.sops.secrets.eduroam-private-key.path;
        }
        // lib.optionalAttrs cfg.encryptedKey {
          private-key-password = "$EDUROAM_KEY_PASSWORD";
        };
        ipv4.method = "auto";
        ipv6 = {
          method = "auto";
          addr-gen-mode = "stable-privacy";
        };
      };
    };
  };
}
