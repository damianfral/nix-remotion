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

  outputs = inputs @ {
    self,
    nixpkgs,
    flake-utils,
    ...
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
      overlays.default = final: prev: {
        chrome-headless-shell = final.stdenv.mkDerivation {
          name = "chrome-headless-shell";
          version = "149.0.7790.0";
          src = inputs.chrome-headless-shell;
          nativeBuildInputs = [final.patchelf];
          dontUnpack = true;
          installPhase = ''
            mkdir -p $out/libexec/chrome-headless-shell
            cp -r $src/. $out/libexec/chrome-headless-shell/
            chmod -R u+w $out/libexec/chrome-headless-shell/
            patchelf --set-interpreter ${final.stdenv.cc.bintools.dynamicLinker} \
              $out/libexec/chrome-headless-shell/chrome-headless-shell
            patchelf --set-rpath ${final.lib.makeLibraryPath (mkRpathLibs final)} \
              $out/libexec/chrome-headless-shell/chrome-headless-shell
            mkdir -p $out/bin
            ln -s $out/libexec/chrome-headless-shell/chrome-headless-shell $out/bin/
          '';
        };
        remotion-render = with final;
          writeShellScriptBin "remotion-render" ''
            set -euo pipefail
            export PATH="${final.patchelf}/bin:${bun}/bin:${nodejs}/bin:${ffmpeg_7-full}/bin:$PATH"
            export CHROME_PATH=${chrome-headless-shell}/bin/chrome-headless-shell
            dir="''${1:-./}"
            composition="''${2}"
            outName="''${3:-out/demo.webm}"
            entry="''${4:-src/index.tsx}"
            cd "$dir"
            bun install
            ${self.lib.patchRemotionCompositor final {
              compositorDir = "$PWD/node_modules/@remotion/compositor-linux-x64-gnu";
              chromeHeadlessShell = final.chrome-headless-shell;
              ffmpeg = ffmpeg_7-full;
            }}
            ${self.lib.renderRemotion {
              entry = "$entry";
              composition = "$composition";
              out = "$outName";
            }}
          '';
      };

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

        renderRemotion = {
          entry,
          composition,
          out,
          chromePath ? "$CHROME_PATH",
        }: ''
          ./node_modules/.bin/remotion render "${entry}" "${composition}" "${out}" \
            --browser-executable="${chromePath}" \
            --chrome-mode=headless-shell \
            --audio-codec=opus \
            --chrome-flag=--no-sandbox \
            --chrome-flag=--disable-setuid-sandbox \
            --chrome-flag=--disable-dev-shm-usage \
            --chrome-flag=--disable-gpu
        '';

        mkRemotionVideo = pkgs: {
          src,
          composition,
          entry ? "src/index.tsx",
          outName ? "${composition}.webm",
        }:
          pkgs.stdenv.mkDerivation {
            name = "remotion-video-${composition}";
            src = pkgs.lib.cleanSourceWith {
              src = src;
              filter = name: _type: let
                base = baseNameOf name;
              in
                base != "node_modules" && base != "out";
            };
            buildInputs = [
              pkgs.chrome-headless-shell
              pkgs.bun
              pkgs.nodejs
              pkgs.patchelf
              pkgs.ffmpeg_7-full
            ];
            dontConfigure = true;
            buildPhase = ''
              export CHROME_PATH=${pkgs.chrome-headless-shell}/bin/chrome-headless-shell
              export PATH="${pkgs.patchelf}/bin:${pkgs.bun}/bin:${pkgs.nodejs}/bin:${pkgs.ffmpeg_7-full}/bin:$PATH"
              bun install --frozen-lockfile
              ${self.lib.patchRemotionCompositor pkgs {
                compositorDir = "$PWD/node_modules/@remotion/compositor-linux-x64-gnu";
                chromeHeadlessShell = pkgs.chrome-headless-shell;
                ffmpeg = pkgs.ffmpeg_7-full;
              }}
              mkdir -p "$(dirname "$out/${outName}")"
              ${self.lib.renderRemotion {
                inherit entry composition;
                out = "$out/${outName}";
              }}
            '';
            installPhase = "true";
          };

        mkRemotionDevShell = pkgs: {
          src,
          composition,
          outName ? "out/demo.webm",
          entry ? "src/index.tsx",
        }:
          pkgs.mkShell {
            buildInputs = [
              pkgs.chrome-headless-shell
              pkgs.bun
              pkgs.nodejs
              pkgs.patchelf
              pkgs.ffmpeg_7-full
              pkgs.remotion-render
            ];
            shellHook = ''
              export CHROME_PATH=${pkgs.chrome-headless-shell}/bin/chrome-headless-shell
              echo "remotion-render ready:"
              echo "  remotion-render ${src} ${composition} ${outName} ${entry}   # render this project"
              echo "  remotion-render <dir> [comp] [out] [entry]                # render any project"
            '';
          };
      };
    }
    // flake-utils.lib.eachDefaultSystem (system: let
      pkgs = import nixpkgs {
        inherit system;
        overlays = [self.overlays.default];
      };
    in {
      packages = rec {
        chrome-headless-shell = pkgs.chrome-headless-shell;
        remotion-demo = self.lib.mkRemotionVideo pkgs {
          src = ./remotion-demo;
          composition = "RemotionDemo";
          outName = "demo.webm";
        };
        remotion-render = pkgs.remotion-render;
        default = chrome-headless-shell;
      };

      devShells.default = self.lib.mkRemotionDevShell pkgs {
        src = "./remotion-demo";
        composition = "RemotionDemo";
      };
    });
}
