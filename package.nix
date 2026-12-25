{
  lib,
  rustPlatform,
  makeWrapper,
  quickshell,
  awww,
  matugen,
  imagemagick,
  cava,
  bluez,
  dbus,
  libnotify,
  python3,
  bash,
  coreutils,
  findutils,
  gnugrep,
  curl,
}:

let
  pythonEnv = python3.withPackages (ps: [
    ps.dbus-python
    ps.pygobject3
  ]);

  mkPluginBin =
    { name, dir }:
    rustPlatform.buildRustPackage {
      pname = "flui-plugin-${name}";
      version = "0.1.0";
      src = lib.cleanSourceWith {
        src = dir;
        filter =
          path: type:
          let
            base = baseNameOf path;
          in
          base != "target" && base != "bin";
      };
      cargoLock.lockFile = dir + "/Cargo.lock";
    };

  weatherPlugin = mkPluginBin {
    name = "weather";
    dir = ./plugins/weather;
  };

  quotePlugin = mkPluginBin {
    name = "quote";
    dir = ./plugins/quote;
  };
in
rustPlatform.buildRustPackage {
  pname = "flui";
  version = "0.1.0";

  src = lib.cleanSourceWith {
    src = ./.;
    filter =
      path: type:
      let
        base = baseNameOf path;
        relPath = lib.removePrefix (toString ./. + "/") (toString path);
      in
      !(lib.hasPrefix "." base && base != ".config")
      && base != "flake.nix"
      && base != "flake.lock"
      && base != "package.nix"
      && base != "result"
      && base != "target"
      && relPath != "assets/screenshots"
      && relPath != "docs"
      && relPath != "README.md";
  };

  sourceRoot = "source/helpers";
  cargoLock.lockFile = ./helpers/Cargo.lock;

  nativeBuildInputs = [ makeWrapper ];

  postInstall = ''
    mkdir -p "$out/share/flui" "$out/bin"
    cp -r ../* "$out/share/flui/"
    chmod -R u+w "$out/share/flui"
    rm -rf "$out/share/flui/helpers/target" "$out/share/flui/plugins"/*/target

    mkdir -p "$out/share/flui/plugins/weather/bin" "$out/share/flui/plugins/quote/bin"
    cp -f "${weatherPlugin}/bin/weather" "$out/share/flui/plugins/weather/bin/weather"
    cp -f "${quotePlugin}/bin/quote" "$out/share/flui/plugins/quote/bin/quote"

    # Move compiled Rust helper binary into package bin
    # (Cargo already placed flui-helper in $out/bin/)

    # Create flui shell launcher
    cat <<'EOF' > "$out/bin/flui"
    #!/usr/bin/env bash
    set -e

    CONFIG_DIR="''${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
    mkdir -p "$CONFIG_DIR"

    if [ ! -f "$CONFIG_DIR/settings.json" ]; then
      if [ -f "$CONFIG_DIR/settings.json.example" ]; then
        cp "$CONFIG_DIR/settings.json.example" "$CONFIG_DIR/settings.json"
      elif [ -f "@FLUI_SHARE@/settings.json.example" ]; then
        cp "@FLUI_SHARE@/settings.json.example" "$CONFIG_DIR/settings.json"
      fi
    fi

    mkdir -p "$CONFIG_DIR/styles/themes/matugen"
    if [ ! -f "$CONFIG_DIR/styles/themes/matugen/Theme.qml" ]; then
      if [ -f "$CONFIG_DIR/styles/themes/matugen/Theme.qml.example" ]; then
        cp "$CONFIG_DIR/styles/themes/matugen/Theme.qml.example" "$CONFIG_DIR/styles/themes/matugen/Theme.qml"
      elif [ -f "@FLUI_SHARE@/styles/themes/matugen/Theme.qml.example" ]; then
        cp "@FLUI_SHARE@/styles/themes/matugen/Theme.qml.example" "$CONFIG_DIR/styles/themes/matugen/Theme.qml"
      fi
    fi

    if [ "$1" = "ipc" ]; then
      shift
      if [ -f "$CONFIG_DIR/shell.qml" ]; then
        exec quickshell -p "$CONFIG_DIR" ipc call flui "$@"
      fi
      exec quickshell -p "@FLUI_SHARE@" ipc call flui "$@"
    fi

    if [ -f "$CONFIG_DIR/shell.qml" ]; then
      exec quickshell -p "$CONFIG_DIR" "$@"
    fi

    exec quickshell -p "@FLUI_SHARE@" "$@"
    EOF

    substituteInPlace "$out/bin/flui" --replace "@FLUI_SHARE@" "$out/share/flui"
    chmod +x "$out/bin/flui"

    wrapProgram "$out/bin/flui" \
      --set FLUI_HELPER "$out/bin/flui-helper" \
      --prefix PATH : ${
        lib.makeBinPath [
          quickshell
          awww
          matugen
          imagemagick
          cava
          bluez
          dbus
          libnotify
          pythonEnv
          bash
          coreutils
          findutils
          gnugrep
          curl
        ]
      }:"$out/bin"
  '';

  meta = with lib; {
    description = "Fluid, minimalist Dynamic Island desktop shell built with Quickshell";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "flui";
  };
}
