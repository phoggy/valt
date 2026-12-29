{
  description = "valt - Public key encryption for files, archives and backups";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";
    flake-utils.url = "github:numtide/flake-utils";
    rayvn = {
      url = "github:phoggy/rayvn";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
    };
    mrld = {
      url = "github:phoggy/mrld";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
    };
  };

  outputs = { self, nixpkgs, flake-utils, rayvn, mrld }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        rayvnPkg = rayvn.packages.${system}.default;
        mrldPkg = mrld.packages.${system}.default;

        # The paper key PDF needs typst 0.15 or later, the first to support variable fonts (see etc/fonts), but
        # nixpkgs 26.05 has 0.14. Use typst's release binary until nixpkgs catches up, then switch to pkgs.typst.
        typstVersion = "0.15.1";
        typstReleases = {
          x86_64-darwin = { target = "x86_64-apple-darwin"; hash = "sha256-f5/dlYSGYkXemnngrdj5I2+ub0CopF4sR3HMwU204Po="; };
          aarch64-darwin = { target = "aarch64-apple-darwin"; hash = "sha256-SPYu0DSqOnl4MJV5rGygAEXi7w2nMRToryfP2OdNwFo="; };
          x86_64-linux = { target = "x86_64-unknown-linux-musl"; hash = "sha256-ptB30Kle7VouunFbLa4GvpVPYkzL+FdYoD84ne0zEYw="; };
          aarch64-linux = { target = "aarch64-unknown-linux-musl"; hash = "sha256-WqjXSj2QbmDqEqZqwvN/ju8bFMutcYKnReOToQwj3O4="; };
        };
        typstPkg = let release = typstReleases.${system}; in pkgs.stdenv.mkDerivation {
          pname = "typst";
          version = typstVersion;
          src = pkgs.fetchurl {
            url = "https://github.com/typst/typst/releases/download/v${typstVersion}/typst-${release.target}.tar.xz";
            inherit (release) hash;
          };
          sourceRoot = "typst-${release.target}";
          dontConfigure = true;
          dontBuild = true;
          installPhase = ''
            install -Dm755 typst "$out/bin/typst"
            install -Dm644 LICENSE "$out/share/licenses/typst/LICENSE"
          '';
          meta = with pkgs.lib; {
            description = "Markup-based typesetting system";
            homepage = "https://typst.app";
            license = licenses.asl20;
            platforms = builtins.attrNames typstReleases;
          };
        };

        # Signing needs minisign 2.0 or later, for post-quantum (SLH-DSA) keys (see lib/sign.sh), but nixpkgs has 0.12.
        # Build 2.0 with nixpkgs' own recipe until nixpkgs catches up, then switch back to pkgs.minisign.
        minisignVersion = "2.0.0"; # a name of its own, which a release's version update leaves alone
        minisignPkg = pkgs.minisign.overrideAttrs (old: {
          version = minisignVersion;
          src = pkgs.fetchFromGitHub {
            owner = "jedisct1";
            repo = "minisign";
            rev = minisignVersion;
            hash = "sha256-+prpTA2S62NZZiLhy2q48uV99Lr1i/Q1Gl0Yz+urwG0=";
          };
        });

        # On Linux, Nix's programs do not look where the system keeps its time zones, so with TZ set to a named one (e.g.
        # America/New_York) they would take times as UTC, and call the zone 'America'
        timeZones = "${pkgs.tzdata}/share/zoneinfo";
        timeZoneArgs = pkgs.lib.optionalString pkgs.stdenv.isLinux ''--set-default TZDIR "${timeZones}"'';

        # The date of the commit being built, for --version
        commitDate = let date = self.lastModifiedDate or "19700101"; in
          "${builtins.substring 0 4 date}-${builtins.substring 4 2 date}-${builtins.substring 6 2 date}";

        # Runtime dependencies
        runtimeDeps = [
          pkgs.bash
          rayvnPkg
          pkgs.age
          pkgs.gawk
          pkgs.gnused
          pkgs.gnugrep
          pkgs.coreutils
          pkgs.diffutils
          pkgs.findutils
          pkgs.gnutar
          pkgs.xz
          pkgs.phraze
          mrldPkg
          pkgs.curl
          pkgs.openssl
          pkgs.jq
          minisignPkg
          pkgs.qrtool
          typstPkg
          pkgs.exiftool
          pkgs.qpdf
        ];

        # Minimal runtime dependencies for recovery (decryption and archive extraction)
        recoverDeps = [
          pkgs.bash
          rayvnPkg
          pkgs.age
          minisignPkg
          pkgs.gawk
          pkgs.gnused
          pkgs.gnugrep
          pkgs.coreutils
          pkgs.diffutils
          pkgs.findutils
          pkgs.gnutar
          pkgs.xz
          pkgs.jq
        ];

        valt = pkgs.stdenv.mkDerivation {
          pname = "valt";
          version = "0.10.0";
          src = self;

          nativeBuildInputs = [ pkgs.makeWrapper ];

          dontBuild = true;

          installPhase = ''
            runHook preInstall

            # Install bin/
            install -Dm755 bin/valt "$out/bin/valt"

            # Install lib/
            mkdir -p "$out/share/valt/lib"
            cp lib/*.sh "$out/share/valt/lib/"

            # Install etc/
            mkdir -p "$out/share/valt/etc"
            cp -r etc/* "$out/share/valt/etc/"

            # Install shell completions
            install -Dm644 completions/valt.bash "$out/share/bash-completion/completions/valt"
            install -Dm644 completions/valt.zsh "$out/share/zsh/site-functions/_valt"

            # Install rayvn.pkg, which has the version and release date (or, after a release, VERSION+ and no date), adding
            # what was built. projectNixRun is what 'nix run' runs this build with (see valtCommand):
            # the latest, for one of a development version (its projectVersion ends with '+')
            runFlake="github:phoggy/valt/v$version"
            if grep -q "^projectVersion='.*+'" rayvn.pkg; then runFlake='github:phoggy/valt'; fi
            sed '/^projectFlake=/d; /^projectBuildRev=/d; /^projectBuildDate=/d; /^projectNixpkgsRev=/d' \
                rayvn.pkg > "$out/share/valt/rayvn.pkg"
            cat >> "$out/share/valt/rayvn.pkg" <<EOF

# What was built (added by Nix build)
projectFlake='github:phoggy/valt/release'
projectNixRun='$runFlake'
projectBuildRev='${self.shortRev or self.dirtyShortRev or ""}'
projectBuildDate='${commitDate}'
projectNixpkgsRev='${nixpkgs.shortRev}'
EOF

            # Wrap valt with runtime dependencies on PATH. Include $out/bin so rayvn.up can find 'rayvn.up' and 'valt'
            # via PATH lookup for project root resolution. The paper key PDF uses the fonts in etc/fonts.
            wrapProgram "$out/bin/valt" \
              --prefix PATH : "$out/bin:${pkgs.lib.makeBinPath runtimeDeps}" ${timeZoneArgs}

            runHook postInstall
          '';

          # patchShebangs rewrites #!/usr/bin/env bash to the non-interactive
          # bash, which lacks builtins like compgen. Restore the shebangs so
          # they resolve via PATH, where the wrapper provides bash-interactive.
          postFixup = ''
            for f in "$out/bin/.valt-wrapped" "$out/share/valt/lib/"*.sh; do
              if [ -f "$f" ]; then
                sed -i "1s|^#\\!.*/bin/bash.*|#!/usr/bin/env bash|" "$f"
              fi
            done
          '';

          meta = with pkgs.lib; {
            description = "Public key encryption for files, archives and backups, using age and minisign";
            homepage = "https://github.com/phoggy/valt";
            license = licenses.gpl3Only;
            platforms = platforms.unix;
          };
        };

        # Minimal recovery package with just decryption deps
        valtRecover = pkgs.stdenv.mkDerivation {
          pname = "valt-recover";
          version = "0.10.0";
          src = self;

          nativeBuildInputs = [ pkgs.makeWrapper ];

          dontBuild = true;

          installPhase = ''
            runHook preInstall

            # Install only what's needed for decryption
            install -Dm755 bin/valt "$out/bin/valt"

            mkdir -p "$out/share/valt/lib"
            cp lib/*.sh "$out/share/valt/lib/"

            # etc/ without the fonts, which only the paper key PDF uses
            mkdir -p "$out/share/valt/etc"
            cp -r etc/* "$out/share/valt/etc/"
            rm -rf "$out/share/valt/etc/fonts"

            # Install rayvn.pkg, which has the version and release date (or, after a release, VERSION+ and no date), adding
            # what was built. projectNixRun is what 'nix run' runs this build with (see valtCommand):
            # the latest, for one of a development version (its projectVersion ends with '+')
            runFlake="github:phoggy/valt/v$version"
            if grep -q "^projectVersion='.*+'" rayvn.pkg; then runFlake='github:phoggy/valt'; fi
            sed '/^projectFlake=/d; /^projectBuildRev=/d; /^projectBuildDate=/d; /^projectNixpkgsRev=/d' \
                rayvn.pkg > "$out/share/valt/rayvn.pkg"
            cat >> "$out/share/valt/rayvn.pkg" <<EOF

# What was built (added by Nix build)
projectFlake='github:phoggy/valt/release'
projectNixRun='$runFlake#recover'
projectBuildRev='${self.shortRev or self.dirtyShortRev or ""}'
projectBuildDate='${commitDate}'
projectNixpkgsRev='${nixpkgs.shortRev}'
EOF

            # Wrap with minimal deps for recovery.
            # Include $out/bin for rayvn.up project root resolution. Heirs recover with another's key, so they are
            # not reminded about paper keys.
            wrapProgram "$out/bin/valt" \
              --prefix PATH : "$out/bin:${pkgs.lib.makeBinPath recoverDeps}" \
              --set VALT_NO_PAPER_KEY_REMINDERS 1 ${timeZoneArgs}

            # For decoding the paper key QR code (see etc/key-doc-template.typ).
            # It says so when it finds none, which qrtool itself does not.
            substitute etc/recover-qrtool.sh "$out/bin/qrtool" --replace-fail '@qrtool@' "${pkgs.qrtool}/bin/qrtool"
            chmod 755 "$out/bin/qrtool"
            rm "$out/share/valt/etc/recover-qrtool.sh"

            runHook postInstall
          '';

          postFixup = ''
            for f in "$out/bin/.valt-wrapped" "$out/share/valt/lib/"*.sh; do
              if [ -f "$f" ]; then
                sed -i "1s|^#\\!.*/bin/bash.*|#!/usr/bin/env bash|" "$f"
              fi
            done
          '';

          meta = with pkgs.lib; {
            description = "valt recovery tool - minimal decryption support";
            homepage = "https://github.com/phoggy/valt";
            license = licenses.gpl3Only;
            platforms = platforms.unix;
          };
        };
      in
      {
        packages = {
          default = valt;
          valt = valt;
          recover = valtRecover;

          # What an archive's README uses to open it without valt, for 'nix shell': nixpkgs' own minisign is too old
          tools = pkgs.symlinkJoin { name = "valt-tools"; paths = [ pkgs.age minisignPkg ]; };
        };

        apps = {
          default = {
            type = "app";
            program = "${valt}/bin/valt";
          };
          valt = {
            type = "app";
            program = "${valt}/bin/valt";
          };
          recover = {
            type = "app";
            program = "${valtRecover}/bin/valt";
          };
          qrtool = {
            type = "app";
            program = "${valtRecover}/bin/qrtool";
          };
        };

        devShells.default = pkgs.mkShell {
          buildInputs = runtimeDeps ++ [
            pkgs.shellcheck
          ];
          shellHook = ''
            export PATH="${self}/bin:$PATH"
            ${pkgs.lib.optionalString pkgs.stdenv.isLinux ''export TZDIR="''${TZDIR:-${timeZones}}"''}
            [[ $- == *i* ]] && echo "valt dev shell ready"
          '';
        };
      }
    );
}
