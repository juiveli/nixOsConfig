{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    #lact.url = "/home/joonas/Documents/lact";
    vscode-server.url = "github:nix-community/nixos-vscode-server";
    vscodium.url = "path:./vscodium";
  };

  outputs =
    {
      self,
      #lact,
      nixpkgs,
      nixpkgs-unstable,
      vscode-server,
      vscodium,
      ...
    }:
    {
      # Define reusable modules in `nixosModules`.
      nixosModules = {
        packages =
          {
            config,
            lib,
            pkgs,
            ...
          }:

          let

            pkgs-unstable = import nixpkgs-unstable {
              system = pkgs.stdenv.hostPlatform.system;
              config = pkgs.config; # Inherit the config from the stable pkgs (e.g., allowUnfree)
            };

            # Block for GUI packages
            guiConfig = lib.mkIf config.custom.packages.gui.enable {
              programs.firefox = {
                enable = true;
                policies = {
                ExtensionSettings = let
                  moz = short: "https://addons.mozilla.org/firefox/downloads/latest/${short}/latest.xpi";
                  in {
                      "*".installation_mode = "blocked";

                      "uBlock0@raymondhill.net" = {
                        install_url       = moz "ublock-origin";
                        installation_mode = "force_installed";
                        updates_disabled  = true;
                      };
                    };
                };
              };

              environment.systemPackages = [
                vscodium.packages.${pkgs.stdenv.hostPlatform.system}.default
                pkgs.nemo-with-extensions
                pkgs.alacritty
                pkgs-unstable.lact
              ];

              systemd.packages = [ pkgs-unstable.lact ];
              systemd.services.lact = {
                description = "GPU Control Daemon";
                after = [ "multi-user.target" ];
                wantedBy = [ "multi-user.target" ];
                serviceConfig = {
                  ExecStart = "${pkgs-unstable.lact}/bin/lact daemon";
                };
                enable = true;
              };

            };

            # Block for GUI-less packages
            guilessConfig = lib.mkIf config.custom.packages.guiless.enable {
              services.pulseaudio.enable = false;
              security.rtkit.enable = true;
              services.pipewire = {
                enable = true;
                alsa.enable = true;
                alsa.support32Bit = true;
                pulse.enable = true;
              };

              virtualisation.containers.enable = true;
              virtualisation.podman = {
                enable = true;
                dockerCompat = false;
                defaultNetwork.settings.dns_enabled = true;
              };

              environment.systemPackages = [
                pkgs.git
                pkgs.dconf2nix
                pkgs.dig
              ];

              services.vscode-server.enable = true;
              services.vscode-server.installPath = [ "$HOME/.vscodium-server" ];

              systemd.user.services.auto-fix-vscode-server = {
                # This is the systemd equivalent of running 'systemctl --user enable'
                wantedBy = [ "multi-user.target" ];
              };

              documentation.nixos.enable = false; # I can google it...
            };

          in

          {

            imports = [ vscode-server.nixosModules.default ];

            options = {
              custom.packages.gui.enable = lib.mkEnableOption "Enable GUI-based packages I think are necessary defaults.";
              custom.packages.guiless.enable = lib.mkEnableOption "Enable GUI-less packages I think are necessary defaults.";
            };

            # Merge everything into the config
            config = lib.mkMerge [
              {
                nixpkgs.config.allowUnfree = lib.mkDefault true;
              }
              guiConfig
              guilessConfig
            ];

          };
      };
    };
}
