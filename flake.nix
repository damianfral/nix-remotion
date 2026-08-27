{
  description = ''
    Nix tooling for rendering Remotion videos with Chrome Headless Shell
    and FFmpeg.
  '';

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    flake-utils.url = "github:numtide/flake-utils";
    chrome-headless-shell = {
      url = "https://storage.googleapis.com/chrome-for-testing-public/152.0.7977.64/linux64/chrome-headless-shell-linux64.zip";
      flake = false;
    };
    bun2nix = {
      url = "github:nix-community/bun2nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs @ {
    self,
    nixpkgs,
    flake-utils,
    bun2nix,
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
        bun2nix = bun2nix.packages.${final.system}.default;

        chrome-headless-shell = final.stdenv.mkDerivation {
          name = "chrome-headless-shell";
          version = "152.0.7977.64";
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

        patch-remotion-compositor = final.writeShellScriptBin "patch-remotion-compositor" ''
          set -euo pipefail
          dir="''${1}"
          export PATH="${final.patchelf}/bin:${final.ffmpeg-full}/bin:${final.chrome-headless-shell}/bin:$PATH"
          ${self.lib.patchRemotionCompositor final {
            compositorDir = "$dir/node_modules/@remotion/compositor-linux-x64-gnu";
            chromeHeadlessShell = final.chrome-headless-shell;
            ffmpeg = final.ffmpeg-full;
          }}
        '';

        remotion-render = final.writeShellScriptBin "remotion-render" ''
          set -euo pipefail
          dir="$1"
          entry="$2"
          composition="$3"
          props="$4"
          outdir="$5"
          outfile="$outdir/$composition.webm"
          pushd "$dir"
          export PATH="${final.nodejs}/bin:${final.chrome-headless-shell}/bin:$PWD/node_modules/.bin:$dir/node_modules/.bin:$PATH"
          mkdir -p "$(dirname "$outfile")"
          export CHROME_PATH="${final.chrome-headless-shell}/bin/chrome-headless-shell"
          remotion render "$entry" "$composition" "$outfile" \
            --browser-executable=${final.chrome-headless-shell}/bin/chrome-headless-shell \
            --chrome-mode=headless-shell \
            --codec=vp9 \
            --audio-codec=opus \
            --chrome-flag=--no-sandbox \
            --chrome-flag=--disable-setuid-sandbox \
            --chrome-flag=--disable-dev-shm-usage \
            --chrome-flag=--disable-gpu \
            ''${props:+'--props="$props"'}
          popd
        '';
      };

      lib = {
        patchRemotionCompositor = pkgs: {
          compositorDir,
          chromeHeadlessShell,
          ffmpeg ? pkgs.ffmpeg-full,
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
        '';

        mkRemotionVideoBun = pkgs: {
          src,
          composition,
          entry ? "src/index.tsx",
          bunNix,
          props ? {},
        }: let
          bunDeps = pkgs.bun2nix.fetchBunDeps {inherit bunNix;};
          propsFile = pkgs.writeText "remotion-props.json" (builtins.toJSON props);
        in
          pkgs.bun2nix.mkDerivation {
            pname = "remotion-video-${composition}";
            version = "1.0.0";
            src = pkgs.lib.cleanSourceWith {
              src = src;
              filter = name: _type: let
                base = baseNameOf name;
              in
                base != "node_modules" && base != "out";
            };
            inherit bunDeps;
            bunInstallFlags = ["--backend=copyfile" "--no-cache"];
            buildInputs = [
              pkgs.chrome-headless-shell
              pkgs.patch-remotion-compositor
              pkgs.remotion-render
            ];
            buildPhase = ''
              patch-remotion-compositor .
              remotion-render . "${entry}" "${composition}" "${propsFile}" "$out"
            '';
            installPhase = "true";
          };

        mkRemotionDevShell = pkgs: {
          src,
          composition,
          entry,
          outDir ? "out",
          props ? {},
        }:
          let
            propsFile = pkgs.writeText "remotion-props.json" (builtins.toJSON props);
          in
            pkgs.mkShell {
              buildInputs = [
                pkgs.chrome-headless-shell
                pkgs.bun
                pkgs.nodejs
                pkgs.patchelf
                pkgs.ffmpeg-full
                pkgs.patch-remotion-compositor
                pkgs.remotion-render
              ];
              shellHook = ''
                ( cd ${src} && bun install )
                patch-remotion-compositor ${src}
                echo "Remotion dev shell ready."
                echo "Compositor patched. Render with:"
                echo "  remotion-render ${src} ${entry} ${composition} ${propsFile} ${outDir}"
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
        default = chrome-headless-shell;
        chrome-headless-shell = pkgs.chrome-headless-shell;
        remotion-video = self.lib.mkRemotionVideoBun pkgs {
          src = ./remotion-video;
          entry = "./src/index.tsx";
          composition = "RemotionDemo";
          bunNix = ./remotion-video/bun.nix;
          props = { title = "nix-remotion"; };
        };
        remotion-render = pkgs.remotion-render;
        patch-remotion-compositor = pkgs.patch-remotion-compositor;
      };

      devShells.default = self.lib.mkRemotionDevShell pkgs {
        src = ./remotion-video;
        composition = "RemotionDemo";
        entry = "./src/index.tsx";
      };
    });
}
