{
  description = ''
    Nix tooling for rendering Remotion videos with Chrome Headless Shell
    and FFmpeg.
  '';

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    flake-utils.url = "github:numtide/flake-utils";
    chrome-headless-shell = {
      url = "https://storage.googleapis.com/chrome-for-testing-public/149.0.7790.0/linux64/chrome-headless-shell-linux64.zip";
      flake = false;
    };
  };

  outputs = {
    self,
    nixpkgs,
    flake-utils,
    chrome-headless-shell,
  }: let
    mkRpathLibs = pkgs:
      with pkgs; [
        alsa-lib
        atk
        at-spi2-atk
        at-spi2-core
        libgbm
        nss
        nspr
        libx11
        libxcomposite
        libxdamage
        libxext
        libxfixes
        libxrandr
        libxshmfence
        libdrm
        gtk3
        pango
        mesa
        cups
        glib
        dbus
        expat
        libpng
        freetype
        zlib
        bzip2
        libxcb
        libxkbcommon
        wayland
        systemd
        stdenv.cc.cc
      ];
  in
    {
      lib = {
        patchRemotionCompositor = pkgs: {
          compositorDir,
          chromeHeadlessShell,
          ffmpeg ? pkgs.ffmpeg_7-full,
        }: ''
          if [ -f "${compositorDir}/ffmpeg" ]; then
            rm -f "${compositorDir}/ffmpeg" "${compositorDir}/ffprobe"
            ln -sf ${ffmpeg}/bin/ffmpeg "${compositorDir}/ffmpeg"
            ln -sf ${ffmpeg}/bin/ffprobe "${compositorDir}/ffprobe"
          fi

          COMPOSITOR_BIN="${compositorDir}/remotion"
          if [ -f "$COMPOSITOR_BIN" ] && command -v patchelf &> /dev/null; then
            patchelf --set-interpreter \
              ${pkgs.stdenv.cc.bintools.dynamicLinker} "$COMPOSITOR_BIN"
            patchelf --force-rpath --set-rpath \
              "${compositorDir}:${pkgs.lib.makeLibraryPath (mkRpathLibs pkgs)}" \
              "$COMPOSITOR_BIN"
          fi

          export CHROME_PATH="${chromeHeadlessShell}/bin/chrome-headless-shell"
        '';
      };
    }
    // flake-utils.lib.eachDefaultSystem (system: let
      pkgs = import nixpkgs {inherit system;};

      chrome-headless-shell-pkg = pkgs.stdenv.mkDerivation {
        name = "chrome-headless-shell";
        version = "149.0.7790.0";
        src = chrome-headless-shell;
        nativeBuildInputs = [pkgs.patchelf];
        dontUnpack = true;
        installPhase = ''
          mkdir -p $out/libexec/chrome-headless-shell
          cp -r $src/. $out/libexec/chrome-headless-shell/
          chmod -R u+w $out/libexec/chrome-headless-shell/
          patchelf --set-interpreter ${pkgs.stdenv.cc.bintools.dynamicLinker} \
            $out/libexec/chrome-headless-shell/chrome-headless-shell
          patchelf --set-rpath ${pkgs.lib.makeLibraryPath (mkRpathLibs pkgs)} \
            $out/libexec/chrome-headless-shell/chrome-headless-shell
          mkdir -p $out/bin
          ln -s $out/libexec/chrome-headless-shell/chrome-headless-shell $out/bin/
        '';
      };
    in let
      ffmpeg = pkgs.ffmpeg_7-full;

      demoSrc = pkgs.lib.cleanSourceWith {
        name = "remotion-demo-src";
        src = ./remotion-demo;
        filter = path: _type: let
          base = baseNameOf path;
        in
          base != "node_modules" && base != "out";
      };

      remotion-demo-render-pkg = pkgs.writeShellScriptBin "remotion-demo-render" ''
        #!/usr/bin/env bash
        set -euo pipefail
        export PATH="${pkgs.patchelf}/bin:${pkgs.bun}/bin:${pkgs.nodejs}/bin:${ffmpeg}/bin:$PATH"
        export CHROME_PATH=${chrome-headless-shell-pkg}/bin/chrome-headless-shell
        dir="''${1:-remotion-demo}"
        cd "$dir"
        bun install
        ${self.lib.patchRemotionCompositor pkgs {
          compositorDir = "$PWD/node_modules/@remotion/compositor-linux-x64-gnu";
          chromeHeadlessShell = chrome-headless-shell-pkg;
          ffmpeg = ffmpeg;
        }}
        bun run render
      '';
    in {
      packages = {
        chrome-headless-shell = chrome-headless-shell-pkg;

        remotion-demo = pkgs.stdenv.mkDerivation {
          name = "remotion-demo";
          src = demoSrc;
          buildInputs = [
            chrome-headless-shell-pkg
            pkgs.bun
            pkgs.nodejs
            pkgs.patchelf
            ffmpeg
          ];
          buildPhase = ''
            export CHROME_PATH=${chrome-headless-shell-pkg}/bin/chrome-headless-shell
            bun install --frozen-lockfile
            ${self.lib.patchRemotionCompositor pkgs {
              compositorDir = "$PWD/node_modules/@remotion/compositor-linux-x64-gnu";
              chromeHeadlessShell = chrome-headless-shell-pkg;
              ffmpeg = ffmpeg;
            }}
            bun run render
          '';
          installPhase = ''
            mkdir -p $out
            cp out/demo.webm $out/demo.webm
          '';
          meta = {
            description = "Simple Remotion demo (nix-remotion) rendered via patched chrome-headless-shell";
          };
        };

        remotion-demo-render = remotion-demo-render-pkg;

        default = chrome-headless-shell-pkg;
      };

      devShells.default = pkgs.mkShell {
        name = "remotion-chrome-dev";
        buildInputs = [
          chrome-headless-shell-pkg
          pkgs.bun
          pkgs.nodejs
          pkgs.patchelf
          remotion-demo-render-pkg
        ];
        shellHook = ''
          export CHROME_PATH="${chrome-headless-shell-pkg}/bin/chrome-headless-shell"
          echo "Patched chrome-headless-shell: $CHROME_PATH"
          echo "Render the demo with: remotion-demo-render"
        '';
      };
    });
}
