{
  description = "scriptorium.com : redbean contenant SILE, sile-gabc et gabc-engine";

  inputs = {
    # Les sources tierces sont les « .src » de ce nixpkgs : ce sont celles du
    # SILE dont on veut reproduire le rendu.
    nixpkgs.url = "github:NixOS/nixpkgs/a349d4b3ce421fa2a68b233bf13609665ebf0884";
    cosmopolitan = {
      url = "github:jperon/cosmopolitan/49df6c9aae7cef3771f9b61123b04aa3ffdbc98d";
      flake = false;
    };
    # Code Lua embarqué, aux révisions fixées.
    # Remplaçables par « --override-input ».
    sile-gabc = {
      # Fetcher git : le schéma « github: » (tarball) ignore submodules=1,
      # et vendor/gabc (gabc-engine) manquerait.
      url = "git+https://github.com/jperon/sile-gabc?rev=568888c3dcb7bc2a16fea4bb9af9f041090d8d72&submodules=1";
      flake = false;
    };
    sile-lilypond = {
      url = "github:jperon/sile-lilypond/9fadad818dabfa597bfd4f5afe2205e82e4d990d";
      flake = false;
    };
    # Conversion de partitions vers LilyPond et gravure de secours, liées dans
    # l'exécutable.
    scoretk = {
      url = "github:jperon/scoretk/fbef1975da4c4ec1081b257f5c3a49ec2aac5f55";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      cosmopolitan,
      sile-gabc,
      sile-lilypond,
      scoretk,
    }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      inherit (pkgs) lib stdenv;

      # Chaîne : le paquet cosmocc qu'attend le Makefile dans .cosmocc/3.9.2.
      cosmocc =
        pkgs.runCommand "cosmocc-3.9.2"
          {
            nativeBuildInputs = [ pkgs.unzip ];
            archive = pkgs.fetchurl {
              url = "https://github.com/jart/cosmopolitan/releases/download/3.9.2/cosmocc-3.9.2.zip";
              sha256 = "f4ff13af65fcd309f3f1cfd04275996fb7f72a4897726628a8c9cf732e850193";
            };
          }
          ''
            mkdir -p $out
            unzip -q $archive -d $out
          '';

      # Sources tierces dépliées, avec les correctifs de nixpkgs.
      deplier =
        nom: paquet: extra:
        stdenv.mkDerivation (
          {
            name = "source-${nom}";
            inherit (paquet) src;
            nativeBuildInputs = [ pkgs.zstd ];
            patches = paquet.patches or [ ];
            dontConfigure = true;
            dontBuild = true;
            dontFixup = true;
            installPhase = "cp -r . $out";
          }
          // extra
        );
      lua = pkgs.luajitPackages;
      sources = pkgs.linkFarm "scriptorium-sources" (
        lib.mapAttrs (nom: p: deplier nom p { }) {
          inherit (pkgs) sile harfbuzz expat;
          inherit (lua) lpeg luautf8 luafilesystem luaexpat;
          lua-zlib = lua.lua-zlib;
        }
        // {
          # Le correctif APNG de nixpkgs est appliqué dans postPatch.
          libpng = deplier "libpng" pkgs.libpng { inherit (pkgs.libpng) postPatch; };
        }
      );

      # Arbre cosmopolitan avec tout ce que redbean demande déjà compilé.
      arbrePourArch =
        arch:
        let
          optionM = if arch == "x86_64" then "m=" else "m=aarch64";
          cibleMakefile =
            if arch == "x86_64" then
              "o//tool/net/redbean"
            else
              "o/aarch64/tool/net/redbean";
          suffixe = lib.optionalString (arch != "x86_64") "-${arch}";
        in
        stdenv.mkDerivation {
          name = "cosmopolitan-redbean${suffixe}";
          src = cosmopolitan;
          nativeBuildInputs = [ pkgs.gnumake ];
          dontConfigure = true;
          dontFixup = true;
          postPatch = ''
            # Point d'accroche de notre exécutable : posé ici pour que le
            # Makefile ne change plus après la compilation de l'arbre.
            sed -i 's|^include tool/net/BUILD.mk$|&\n-include tool/scriptorium/BUILD.mk|' Makefile
            grep -q '^-include tool/scriptorium/BUILD.mk$' Makefile
            mkdir -p .cosmocc
            ln -s ${cosmocc} .cosmocc/3.9.2
          '';
          buildPhase = ''
            make -j$NIX_BUILD_CORES ${optionM} ${cibleMakefile}
          '';
          installPhase = ''
            rm -rf o/tmp
            find o -name '*.dbg' -delete
            cp -a . $out
          '';
        };
      arbre = arbrePourArch "x86_64";

      # Bibliothèques et modules C : ne dépend que des sources cosmopolitan,
      # pas de l'arbre compilé.
      bibliothequesPourArch =
        arch:
        let
          suffixe = lib.optionalString (arch != "x86_64") "-${arch}";
        in
        stdenv.mkDerivation {
          name = "libscriptorium${suffixe}";
          src = lib.fileset.toSource {
            root = ./.;
            fileset = lib.fileset.unions [
              ./cosmo/config
              ./scripts/bibliotheques.sh
            ];
          };
          dontConfigure = true;
          dontFixup = true;
          buildPhase = ''
            ARCH=${arch} JOBS=$NIX_BUILD_CORES bash scripts/bibliotheques.sh \
              ${cosmopolitan} ${cosmocc} ${sources} build
          '';
          installPhase = ''
            mkdir -p $out
            cp build/libscriptorium.a $out
          '';
        };
      bibliotheques = bibliothequesPourArch "x86_64";

      versionScoretk = (lib.importTOML "${scoretk}/Cargo.toml").workspace.package.version;

      # Crates de la liaison (empreintes de son Cargo.lock) et de la
      # bibliothèque standard de Rust, pour « build-std » : elles sont fournies
      # avec ses sources.
      cratesScoretk = pkgs.rustPlatform.importCargoLock { lockFile = ./cosmo/scoretk/Cargo.lock; };
      cratesTout = pkgs.runCommand "scoretk-crates" { } ''
        mkdir $out
        for d in ${pkgs.rustPlatform.rustLibSrc}/vendor/* ${cratesScoretk}/*-*; do
          ln -sfn "$d" "$out/''${d##*/}"
        done
      '';

      # scoretk en bibliothèque statique, gravure comprise. Cible musl, mais
      # liée à cosmopolitan : sans zone rouge, adresses absolues et TLS émulé
      # (cosmo/scoretk/emutls.c). « -Z » demande RUSTC_BOOTSTRAP. En aarch64,
      # x18 et x28 sont réservés par cosmopolitan.
      scoretkLibPourArch =
        arch:
        let
          cibleMusl = "${arch}-unknown-linux-musl";
          rustflags =
            if arch == "x86_64" then
              "-C no-redzone=y -C relocation-model=static -Z tls-model=emulated"
            else
              "-C relocation-model=static -Z tls-model=emulated -C target-feature=+reserve-x18,+reserve-x28,-outline-atomics";
          suffixe = lib.optionalString (arch != "x86_64") "-${arch}";
        in
        stdenv.mkDerivation {
          name = "libscoretk-${versionScoretk}${suffixe}";
          src = lib.fileset.toSource {
            root = ./cosmo/scoretk;
            fileset = lib.fileset.unions [
              ./cosmo/scoretk/Cargo.toml
              ./cosmo/scoretk/Cargo.lock
              ./cosmo/scoretk/src
            ];
          };
          nativeBuildInputs = [
            pkgs.cargo
            pkgs.rustc
          ];
          dontConfigure = true;
          dontFixup = true;
          buildPhase = ''
            mkdir -p $TMPDIR/b $TMPDIR/cargo
            cp -r . $TMPDIR/b/liaison
            cp -r --no-preserve=mode ${scoretk} $TMPDIR/b/scoretk
            printf '%s\n' '[source.crates-io]' 'replace-with = "fige"' \
              '[source.fige]' 'directory = "${cratesTout}"' > $TMPDIR/cargo/config.toml
            CARGO_HOME=$TMPDIR/cargo CARGO_BUILD_JOBS=$NIX_BUILD_CORES \
            CARGO_TARGET_DIR=$TMPDIR/cible \
            __CARGO_TESTS_ONLY_SRC_ROOT=${pkgs.rustPlatform.rustLibSrc} \
            RUSTC_BOOTSTRAP=1 SCORETK_VERSION=${versionScoretk} \
            RUSTFLAGS="${rustflags}" \
              cargo build --offline --locked --release \
                --manifest-path $TMPDIR/b/liaison/Cargo.toml \
                --target ${cibleMusl} -Z build-std=std,panic_unwind
          '';
          installPhase = ''
            install -Dm644 $TMPDIR/cible/${cibleMusl}/release/libstk.a \
              $out/libscoretk.a
          '';
        };
      scoretk-lib = scoretkLibPourArch "x86_64";

      # Le programme « scoretk » des mêmes sources : pour les vérifications
      # seulement, il n'est pas distribué.
      scoretk-programme = pkgs.rustPlatform.buildRustPackage {
        pname = "scoretk";
        version = versionScoretk;
        src = scoretk;
        cargoLock.lockFile = "${scoretk}/Cargo.lock";
        cargoBuildFlags = [
          "-p"
          "scoretk-cli"
        ];
        doCheck = false;
      };

      # Éditeur CodeMirror 6 et afficheur PDF.js empaquetés hors ligne : des
      # scripts minifiés (IIFE, sans source map), plus les licences des paquets.
      editeur = pkgs.buildNpmPackage {
        pname = "scriptorium-editeur";
        version = "0.1";
        src = ./web;
        npmDepsHash = "sha256-ckUR+cmvCVLg3GBnh5ml0E9JnxeIrav1oxSwS1l/31s=";
        npmBuildScript = "build";
        doCheck = true;
        checkPhase = ''
          runHook preCheck
          node --test tests/*.test.js
          runHook postCheck
        '';
        installPhase = ''
          runHook preInstall
          install -Dm644 dist/editeur.js $out/editeur.js
          install -Dm644 dist/apercu.js $out/apercu.js
          install -Dm644 dist/confort.js $out/confort.js
          install -Dm644 dist/pdf.worker.js $out/pdf.worker.js
          cp --no-preserve=mode node_modules/pdfjs-dist/LICENSE $out/pdfjs-dist-LICENSE
          for f in node_modules/*/LICENSE* node_modules/*/*/LICENSE*; do
            [ -f "$f" ] || continue
            rel=''${f#node_modules/}
            install -Dm644 "$f" "$out/licences/''${rel%/*}/''${rel##*/}"
          done
          runHook postInstall
        '';
      };

      # Licences de tout ce qui est embarqué, prises dans les sources.
      licences =
        let
          tiers = lib.genAttrs [
            "penlight"
            "cassowary"
            "cldr"
            "fluent"
            "loadkit"
            "vstruct"
            "luaepnf"
          ] (nom: pkgs.luajitPackages.${nom}.src);
          copies = lib.concatStrings (
            lib.mapAttrsToList (nom: src: "copier ${nom} ${src}\n") (
              tiers
              // {
                inherit cosmopolitan sile-gabc sile-lilypond;
              }
            )
          );
        in
        pkgs.runCommand "scriptorium-licences"
          { nativeBuildInputs = [ pkgs.python3Packages.fonttools ]; }
          ''
          copier() {
            mkdir -p $out/$1
            trouve=0
            for f in "$2"/LICEN* "$2"/COPYING* "$2"/lpeg.html "$2"/libtexpdf/COPYING*; do
              [ -f "$f" ] || continue
              cp --no-preserve=mode "$f" $out/$1/
              trouve=1
            done
            # Sans fichier de licence, elle est annoncée dans le README.
            [ $trouve = 1 ] || cp --no-preserve=mode "$2"/README* $out/$1/
          }
          for d in ${sources}/*; do copier "''${d##*/}" "$d"; done
          copier scoretk ${scoretk}
          cp --no-preserve=mode ${scoretk}/NOTICE $out/scoretk/
          # Les crates liées, et de quoi les construire.
          for d in ${cratesScoretk}/*-*; do copier "crates/''${d##*/}" "$d"; done
          # La bibliothèque standard de Rust et celles de ses dépendances que
          # la cible musl lie.
          std=${pkgs.rustPlatform.rustLibSrc}
          copier crates/rust-std $std/portable-simd
          cp --no-preserve=mode $std/compiler-builtins/LICENSE.txt \
            $out/crates/rust-std/LICENSE-compiler-builtins.txt
          for n in addr2line adler2 cfg-if gimli hashbrown libc memchr miniz_oxide \
            object rustc-demangle; do
            d=$(echo $std/vendor/$n-[0-9]*)
            copier "crates/''${d##*/}" "$d"
          done
          ${copies}
          # CodeMirror (MIT) et PDF.js (Apache-2.0) de l'interface web.
          mkdir -p $out/editeur
          cp -r --no-preserve=mode ${editeur}/licences/. $out/editeur/
          cp --no-preserve=mode ${editeur}/pdfjs-dist-LICENSE $out/editeur/pdfjs-dist-LICENSE
          # Polices embarquées : notice exacte de leurs tables « name »
          # (champs 0, 13, 14) et texte complet de l'OFL 1.1 présent dans
          # gabc-engine, sans l'en-tête de droits d'une autre police.
          mkdir -p $out/polices
          python3 - $out/polices ${policesModele}/*.otf <<'PY'
import sys
from pathlib import Path
from fontTools.ttLib import TTFont

sortie = Path(sys.argv[1])
for chemin in sys.argv[2:]:
    police = TTFont(chemin)
    noms = police["name"]
    champs = []
    for ident in (0, 13, 14):
        rec = noms.getName(ident, 3, 1, 0x409) or noms.getName(ident, 1, 0, 0)
        if rec is not None:
            champs.append(rec.toUnicode())
    (sortie / (Path(chemin).stem + ".txt")).write_text(
        "\n".join(champs) + "\n", encoding="utf-8")
PY
          awk 'vu || /^SIL OPEN FONT LICENSE$/ { vu = 1; print }' \
            ${sile-gabc}/vendor/gabc/LICENSE-OFL.txt \
            > $out/polices/LICENSE-OFL.txt
        '';

      # Contenu Lua de /zip : sa modification ne recompile rien en C.
      # Consignées par les documents que l'exécutable écrit.
      versionSile = pkgs.sile.version;
      revGabc = sile-gabc.rev or "inconnu";

      # Polices des documents, livrées dans /zip/sile/polices/ ; un fichier du
      # même nom dans <données>/polices/ l'emporte à l'usage. Les paquets
      # nixpkgs de ces polices ne contiennent pas de fichier de licence
      # (OFL-1.1 dans leurs métadonnées) : aucune n'est embarquée.
      policesModele = pkgs.runCommand "scriptorium-polices" { } ''
        mkdir -p $out
        for f in LinLibertine_R LinLibertine_RI LinLibertine_RB LinLibertine_RBI; do
          install -m644 "${pkgs.libertine}/share/fonts/opentype/public/$f.otf" "$out/$f.otf"
        done
        install -m644 ${pkgs.eb-garamond}/share/fonts/opentype/EBGaramond12-Regular.otf \
          $out/EBGaramond-Regular.otf
      '';

      contenu = pkgs.runCommand "scriptorium-contenu" { nativeBuildInputs = [ pkgs.luajitPackages.moonscript ]; } ''
        bash ${./scripts/assembler.sh} $out ${./lua} \
          ${pkgs.sile}/share/sile \
          ${pkgs.sile.passthru.luaEnv}/share/lua/5.1 \
          ${sile-gabc} ${licences} \
          ${versionSile} ${revGabc} ${sile-lilypond} ${editeur}/editeur.js \
          ${editeur}/apercu.js ${editeur}/pdf.worker.js \
          ${editeur}/confort.js ${./web/aide} ${policesModele} ${git}
      '';

      scriptorium =
        pkgs.runCommand "scriptorium-0.2.1"
          {
            nativeBuildInputs = [ pkgs.zip ];
            meta.mainProgram = "scriptorium.com";
          }
          ''
            bash ${./scripts/emballer.sh} ${natif}/bin/scriptorium.com ${contenu} \
              $out/bin/scriptorium.com
          '';

      # redbean relié à libscriptorium, à partir de l'arbre compilé, pour une
      # architecture : le .dbg est ensuite réuni à l'autre par apelink.
      natifPourArch =
        arch:
        let
          arbreArch = arbrePourArch arch;
          bibliothequesArch = bibliothequesPourArch arch;
          scoretkLibArch = scoretkLibPourArch arch;
          optionM = if arch == "x86_64" then "m=" else "m=aarch64";
          cibleMakefile =
            if arch == "x86_64" then
              "o//tool/scriptorium/scriptorium.dbg"
            else
              "o/aarch64/tool/scriptorium/scriptorium.dbg";
          cheminDbg =
            if arch == "x86_64" then
              "o/tool/scriptorium/scriptorium.dbg"
            else
              "o/aarch64/tool/scriptorium/scriptorium.dbg";
          suffixe = lib.optionalString (arch != "x86_64") "-${arch}";
        in
        stdenv.mkDerivation {
          pname = "scriptorium-natif${suffixe}";
          version = "0.1";
          src = lib.fileset.toSource {
            root = ./cosmo;
            fileset = lib.fileset.unions [
              ./cosmo/BUILD.mk
              ./cosmo/scriptorium.c
              ./cosmo/coeurs.c
              ./cosmo/scoretk/module.c
              ./cosmo/scoretk/emutls.c
            ];
          };
          nativeBuildInputs = [ pkgs.gnumake ];
          dontConfigure = true;
          # Un exécutable APE ne supporte ni strip ni patchelf.
          dontFixup = true;
          buildPhase = ''
            # cp -a garde les dates : make ne recompile pas l'arbre.
            cp -a ${arbreArch} ../arbre
            chmod -R u+w ../arbre
            mkdir -p ../arbre/tool/scriptorium/lib
            cp BUILD.mk scriptorium.c coeurs.c ../arbre/tool/scriptorium/
            cp scoretk/module.c ../arbre/tool/scriptorium/scoretk.c
            cp scoretk/emutls.c ../arbre/tool/scriptorium/
            cp ${scoretkLibArch}/libscoretk.a ../arbre/tool/scriptorium/lib/
            cp ${bibliothequesArch}/libscriptorium.a ../arbre/tool/scriptorium/lib/
            make -C ../arbre -j$NIX_BUILD_CORES ${optionM} ${cibleMakefile}
          '';
          installPhase = ''
            install -Dm755 ../arbre/${cheminDbg} $out/scriptorium.elf
          '';
        };
      natifX86_64 = natifPourArch "x86_64";
      natifAarch64 = natifPourArch "aarch64";
      natif = pkgs.runCommand "scriptorium-natif-0.1" { dontFixup = true; } ''
        mkdir -p $out/bin
        sh ${cosmocc}/bin/apelink \
          -l ${cosmocc}/bin/ape-x86_64.elf -l ${cosmocc}/bin/ape-aarch64.elf \
          -M ${cosmocc}/bin/ape-m1.c \
          -o $out/bin/scriptorium.com ${natifX86_64}/scriptorium.elf \
          ${natifAarch64}/scriptorium.elf
      '';

      # git 2.98.0 portable : un binaire par architecture (compilé par
      # scripts/git.sh avec cosmocc), réunis en APE dans la dérivation finale.
      # Le correctif de git et les sources de git ne sont jamais recopiés
      # dans le dépôt : ce sont des fetchurl aux empreintes fixées.
      gitSources = pkgs.fetchurl {
        url = "https://www.kernel.org/pub/software/scm/git/git-2.98.0.tar.gz";
        sha256 = "c11dc31fe699c007d646d1d109be63afceb6da1e0c33b71b6e0e7bab4b95bca7";
      };
      gitCorrectif = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/ahgamut/superconfigure/7c3859baa528abeaeedf2acb8cc0fda27f645fe2/web/git/minimal.diff";
        sha256 = "e37233c897a110390b56d0ee7b55e470c410b2d681cf2e3bb7b495494c6740d3";
      };
      gitPourArch =
        arch:
        stdenv.mkDerivation {
          name = "git-cosmo-${arch}-2.98.0";
          src = lib.fileset.toSource {
            root = ./.;
            fileset = lib.fileset.unions [ ./scripts/git.sh ./scripts/git-windows.patch ];
          };
          nativeBuildInputs = [
            pkgs.gnumake
            pkgs.gnutar
            pkgs.gzip
            pkgs.patch
            pkgs.perl
            pkgs.xz
            (pkgs.python3.withPackages (ps: [
              ps.jinja2
              ps.jsonschema
            ]))
          ];
          dontConfigure = true;
          # Ni strip ni patchelf sur un exécutable cosmopolitan.
          dontFixup = true;
          buildPhase = ''
            bash scripts/git.sh ${arch} ${cosmocc} ${pkgs.zlib.src} \
              ${pkgs.mbedtls.src} ${pkgs.curl.src} ${gitSources} \
              ${gitCorrectif} $out
          '';
          installPhase = "true";
        };
      gitX86_64 = gitPourArch "x86_64";
      gitAarch64 = gitPourArch "aarch64";
      git = pkgs.runCommand "git-2.98.0-cosmo" { dontFixup = true; } ''
        mkdir -p $out/libexec/git-core $out/share $out/licences
        sh ${cosmocc}/bin/apelink \
          -l ${cosmocc}/bin/ape-x86_64.elf -l ${cosmocc}/bin/ape-aarch64.elf \
          -M ${cosmocc}/bin/ape-m1.c \
          -o $out/libexec/git-core/git ${gitX86_64}/git ${gitAarch64}/git
        sh ${cosmocc}/bin/apelink \
          -l ${cosmocc}/bin/ape-x86_64.elf -l ${cosmocc}/bin/ape-aarch64.elf \
          -M ${cosmocc}/bin/ape-m1.c \
          -o $out/libexec/git-core/git-remote-http \
          ${gitX86_64}/git-remote-http ${gitAarch64}/git-remote-http
        cp $out/libexec/git-core/git-remote-http \
          $out/libexec/git-core/git-remote-https
        cp ${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt $out/share/ca-bundle.crt
        cp -r ${gitX86_64}/licences/. $out/licences/
        cat >$out/licences/SOURCES.txt <<'EOF'
        git est un programme séparé, sous GPL version 2 (voir git/COPYING).
        Il n'est pas lié à Scriptorium : Scriptorium le lance comme
        sous-processus, sans le lier à ses bibliothèques.
        Sources de git et des bibliothèques liées pour HTTP :
        - git ${lib.removeSuffix ".tar.gz" (lib.removePrefix "git-" gitSources.name)} : ${gitSources.url}
        - curl ${pkgs.curl.version} : ${lib.head pkgs.curl.src.urls}
        - mbedtls ${pkgs.mbedtls.version} : ${pkgs.mbedtls.src.url} (révision ${pkgs.mbedtls.src.rev})
        - zlib ${pkgs.zlib.version} : ${pkgs.zlib.src.url}
        Le script de construction est scripts/git.sh dans le dépôt de
        Scriptorium (https://github.com/jperon/scriptorium.git) ; les
        correctifs de git y sont les fichiers
        scripts/git*.patch lorsqu'ils existent, et, pour cette version,
        le correctif minimal fixé sous le nom gitCorrectif dans flake.nix.
        Les licences de git, curl, mbedtls et zlib sont dans les
        sous-dossiers git/, curl/, mbedtls/ et zlib/ à côté de ce fichier.
        EOF
        chmod 755 $out/libexec/git-core/git $out/libexec/git-core/git-remote-http \
          $out/libexec/git-core/git-remote-https
      '';

      # Archive des sources de git embarqué, pour publication.
      sourcesGit = pkgs.runCommand "git-sources.tar.gz" { } ''
        tmp=$(mktemp -d)
        cp ${gitSources} "$tmp/git-2.98.0.tar.gz"
        cp ${gitCorrectif} "$tmp/minimal.diff"
        cp ${./scripts/git-windows.patch} "$tmp/git-windows.patch"
        cp ${./scripts/git.sh} "$tmp/git.sh"
        tar -czf $out -C "$tmp" git-2.98.0.tar.gz minimal.diff git-windows.patch git.sh
      '';

      # Polices du test : une OpenType à contours CFF et une TrueType.
      polices = {
        SCRIPTORIUM_POLICE_OTF = "${pkgs.libertinus}/share/fonts/opentype/LibertinusSerif-Regular.otf";
        SCRIPTORIUM_POLICE_TTF = "${pkgs.dejavu_fonts}/share/fonts/truetype/DejaVuSerif.ttf";
      };
    in
    {
      checks.${system} = {
        natif =
          pkgs.runCommand "scriptorium-test-natif"
            (
              polices
              // {
                nativeBuildInputs = [
                  pkgs.poppler-utils
                  pkgs.luajitPackages.moonscript
                ];
              }
            )
            ''
              # Un APE se lance par le shell et dépose son chargeur dans HOME.
              export HOME=$TMPDIR
              moonc -o natif.lua ${./tests/natif.moon}
              sh ${scriptorium}/bin/scriptorium.com -i natif.lua \
                "$SCRIPTORIUM_POLICE_OTF" "$SCRIPTORIUM_POLICE_TTF" natif.pdf
              test "$(pdftotext natif.pdf - | grep -c 'Glória')" = 2
              test "$(pdffonts natif.pdf | grep -c 'Identity-H *yes yes yes')" = 2
              mkdir $out
              cp natif.pdf $out
            '';

        # Une passe SILE complète sur un document d'une page.
        document =
          pkgs.runCommand "scriptorium-test-document" { nativeBuildInputs = [ pkgs.poppler-utils ]; }
            ''
              export HOME=$TMPDIR
              bash ${./tests/document.sh} ${scriptorium}/bin/scriptorium.com ${./tests/document} \
                ${pkgs.libertine}/share/fonts $out
            '';

        # Écriture d'un document depuis les fixtures neutres du modèle :
        # erreurs de manifeste et de données, priorité de --donnees, liens
        # symboliques, puis une passe SILE et la boucle grave.
        document-ecrire =
          pkgs.runCommand "scriptorium-test-document-ecrire"
            {
              nativeBuildInputs = [
                pkgs.poppler-utils
              ];
            }
            ''
              export HOME=$TMPDIR
              bash ${./tests/document-ecrire.sh} ${scriptorium}/bin/scriptorium.com \
                ${./tests/fixtures} ${pkgs.libertine}/share/fonts \
                ${pkgs.eb-garamond}/share/fonts $out
            '';

        # sile-lilypond avec le LilyPond de nixpkgs, qui n'entre pas dans
        # l'exécutable : comparaison au SILE ordinaire, « grave », erreurs.
        lilypond =
          let
            demo = pkgs.symlinkJoin {
              name = "polices-demo";
              paths = [
                pkgs.gentium-plus
                pkgs.hack-font
              ];
            };
          in
          pkgs.runCommand "scriptorium-test-lilypond"
            {
              nativeBuildInputs = [
                pkgs.curl
                pkgs.lilypond
                pkgs.poppler-utils
              ];
            }
            ''
              export HOME=$TMPDIR
              bash ${./tests}/lilypond.sh ${scriptorium}/bin/scriptorium.com ${sile-lilypond} \
                ${pkgs.sile}/bin/sile \
                ${
                  pkgs.makeFontsConf {
                    fontDirectories = [
                      demo
                      pkgs.gyre-fonts
                    ];
                  }
                } \
                ${demo}/share/fonts ${pkgs.libertine}/share/fonts \
                ${pkgs.eb-garamond}/share/fonts ${scoretk-programme}/bin/scoretk $out
            '';

        # Le module scoretk rend ce que rend le programme des mêmes sources.
        scoretk = pkgs.runCommand "scriptorium-test-scoretk" { nativeBuildInputs = [ pkgs.luajitPackages.moonscript ]; } ''
          export HOME=$TMPDIR
          bash ${./tests}/scoretk.sh ${scriptorium}/bin/scriptorium.com \
            ${scoretk-programme}/bin/scoretk ${scoretk}/tests/corpus $out
        '';

        # Interface web : le test tests/web.sh exige un modèle de document
        # complet (données, générateur, paquet SILE) désigné par un chemin ;
        # les fixtures neutres de tests/fixtures ne suffisent pas (un seul
        # jour d'ordo, aucune pièce, pas les polices du modèle), il se lance
        # hors flake (voir docs/technique.md). Le test minimal, lui, se
        # contente des fixtures : tests/web-fumee.sh démarre le serveur et
        # vérifie quelques pages (bash tests/web-fumee.sh result/bin/scriptorium.com).

        # La boucle de passes, sur un document d'une page.
        grave = pkgs.runCommand "scriptorium-test-grave" { } ''
          export HOME=$TMPDIR
          bash ${./tests/grave.sh} ${scriptorium}/bin/scriptorium.com ${./tests/grave} \
            ${pkgs.libertine}/share/fonts $out
        '';

        # git portable : tests/git.sh sans réseau, avec python3 et le git
        # de nixpkgs (son git-http-backend sert les contrôles HTTP locaux).
        git = pkgs.runCommand "scriptorium-test-git"
          { nativeBuildInputs = [ pkgs.python3 pkgs.git pkgs.openssl ]; }
          ''
            export HOME=$TMPDIR
            bash ${./tests}/git.sh ${git} --http
            touch $out
          '';

        # depot_git avec le git embarqué dans scriptorium.com (/zip/git) :
        # serveur d'essai local, python3 et le git de nixpkgs pour le
        # dépôt nu, HOME inscriptible en bac à sable.
        depot-git = pkgs.runCommand "scriptorium-test-depot-git"
          { nativeBuildInputs = [ pkgs.python3 pkgs.git pkgs.luajitPackages.moonscript ]; }
          ''
            export HOME=$TMPDIR
            bash ${./.}/tests/depot-git.sh ${scriptorium}/bin/scriptorium.com
            touch $out
          '';

        # Test du module système (chemins, renommage, copie de repli).
        systeme = pkgs.runCommand "scriptorium-test-systeme"
          { nativeBuildInputs = [ pkgs.luajitPackages.moonscript ]; }
          ''
            export HOME=$TMPDIR
            moonc -o systeme.lua ${./tests/systeme.moon}
            sh ${scriptorium}/bin/scriptorium.com -i systeme.lua
            touch $out
          '';

        # Test de l'arrêt des sous-processus (SIGTERM répété, escalade SIGKILL).
        processus-arret = pkgs.runCommand "scriptorium-test-processus-arret"
          { nativeBuildInputs = [ pkgs.luajitPackages.moonscript ]; }
          ''
            export HOME=$TMPDIR
            mkdir -p scriptorium
            moonc -o scriptorium/processus.lua ${./lua/scriptorium/processus.moon}
            moonc -o processus-arret.lua ${./tests/processus-arret.moon}
            sh ${scriptorium}/bin/scriptorium.com -i processus-arret.lua "$PWD"
            touch $out
          '';

        # Test du module jetons (mémoire partagée, concurrence).
        jetons = pkgs.runCommand "scriptorium-test-jetons"
          { nativeBuildInputs = [ pkgs.luajitPackages.moonscript ]; }
          ''
            export HOME=$TMPDIR
            moonc -o jetons.lua ${./tests/jetons.moon}
            sh ${scriptorium}/bin/scriptorium.com -i jetons.lua
            touch $out
          '';

        # Contrôle permanent des noms globaux dans le code MoonScript.
        globales = pkgs.runCommand "scriptorium-test-globales"
          { nativeBuildInputs = [ pkgs.luajitPackages.moonscript pkgs.luajitPackages.luacheck ]; }
          ''
            sh ${./tests/globales.sh} ${./.}
            touch $out
          '';
      };

      packages.${system} = {
        default = scriptorium;
        inherit
          scriptorium
          natif
          contenu
          editeur
          licences
          cosmocc
          sources
          arbre
          bibliotheques
          scoretk-lib
          scoretk-programme
          policesModele
          git
          ;
        git-sources = sourcesGit;
        natif-x86_64 = natifX86_64;
        natif-aarch64 = natifAarch64;
      };

      devShells.${system}.default = pkgs.mkShell (
        polices
        // {
          packages = [
            pkgs.gnumake
            pkgs.luajitPackages.moonscript
            pkgs.unzip
            pkgs.poppler-utils
            pkgs.zip
          ];
          SCRIPTORIUM_SILE = "${pkgs.sile}/share/sile";
          SCRIPTORIUM_LUAENV = "${pkgs.sile.passthru.luaEnv}/share/lua/5.1";
          SCRIPTORIUM_SILE_GABC = sile-gabc;
          SCRIPTORIUM_SILE_GABC_REV = revGabc;
          SCRIPTORIUM_SILE_VERSION = versionSile;
          SCRIPTORIUM_POLICES_DOCUMENT = "${pkgs.libertine}/share/fonts";
          SCRIPTORIUM_SILE_LILYPOND = sile-lilypond;
          SCRIPTORIUM_LICENCES = licences;
          SCRIPTORIUM_ARBRE = arbre;
          SCRIPTORIUM_COSMOCC = cosmocc;
          SCRIPTORIUM_SOURCES = sources;
          SCRIPTORIUM_SCORETK = scoretk-lib;
        }
      );
    };
}
