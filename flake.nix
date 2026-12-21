{
  description = "Flui - Fluid, minimalist Dynamic Island shell built with Quickshell";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems =
        f: nixpkgs.lib.genAttrs supportedSystems (system: f (import nixpkgs { inherit system; }));
    in
    {
      # Standard Nixpkgs Overlay
      overlays.default = final: prev: {
        flui = final.callPackage ./package.nix { };
      };

      # Packages
      packages = forAllSystems (pkgs: {
        default = pkgs.callPackage ./package.nix { };
        flui = pkgs.callPackage ./package.nix { };
      });

      # Formatter
      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);

      # Home Manager Module
      homeManagerModules.default =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          cfg = config.programs.flui;
        in
        {
          options.programs.flui = {
            enable = lib.mkEnableOption "Flui desktop shell";

            package = lib.mkPackageOption self.packages.${pkgs.system} "flui" {
              default = [ "default" ];
            };

            systemd = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Whether to start Flui automatically with graphical-session.target via systemd.";
              };
            };

            bluetoothTransfer = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = "Install Bluetooth OBEX file transfer and D-Bus agent dependencies (bluez, dbus, libnotify, python3 with dbus-python and pygobject3).";
              };
            };
          };

          config = lib.mkIf cfg.enable {
            home.packages = [
              cfg.package
            ]
            ++ lib.optionals cfg.bluetoothTransfer.enable [
              pkgs.bluez
              pkgs.dbus
              pkgs.libnotify
              (pkgs.python3.withPackages (ps: [
                ps.dbus-python
                ps.pygobject3
              ]))
            ];

            systemd.user.services.flui = lib.mkIf cfg.systemd.enable {
              Unit = {
                Description = "Flui desktop shell";
                PartOf = [ "graphical-session.target" ];
                After = [ "graphical-session.target" ];
              };

              Service = {
                Type = "simple";
                ExecStart = "${cfg.package}/bin/flui";
                Restart = "on-failure";
                RestartSec = 2;
              };

              Install = {
                WantedBy = [ "graphical-session.target" ];
              };
            };
          };
        };

      homeManagerModules.flui = self.homeManagerModules.default;

      # NixOS Module (system-level enablement)
      nixosModules.default =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          cfg = config.programs.flui;
        in
        {
          options.programs.flui = {
            enable = lib.mkEnableOption "Flui desktop shell";
            package = lib.mkPackageOption self.packages.${pkgs.system} "flui" {
              default = [ "default" ];
            };
          };

          config = lib.mkIf cfg.enable {
            environment.systemPackages = [ cfg.package ];
          };
        };

      nixosModules.flui = self.nixosModules.default;
    };
}
