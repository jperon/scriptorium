{
  description = "scriptorium.com : redbean avec les modules natifs de SILE";

  inputs = {
    # Les sources tierces sont les « .src » de ce nixpkgs : ce sont celles du
    # SILE dont on veut reproduire le rendu.
    nixpkgs.url = "github:NixOS/nixpkgs/a349d4b3ce421fa2a68b233bf13609665ebf0884";
    cosmopolitan = {
      url = "github:jperon/cosmopolitan/675370ee428bf48b77b22383679fcb9294d55fdb";
      flake = false;
    };
  };

  outputs =
    { self, nixpkgs, cosmopolitan }:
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
      arbre = stdenv.mkDerivation {
        name = "cosmopolitan-redbean";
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
          make -j$NIX_BUILD_CORES m= o//tool/net/redbean
        '';
        installPhase = ''
          rm -rf o/tmp
          find o -name '*.dbg' -delete
          cp -a . $out
        '';
      };

      # Bibliothèques et modules C : ne dépend que des sources cosmopolitan,
      # pas de l'arbre compilé.
      bibliotheques = stdenv.mkDerivation {
        name = "libscriptorium";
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
          JOBS=$NIX_BUILD_CORES bash scripts/bibliotheques.sh \
            ${cosmopolitan} ${cosmocc} ${sources} build
        '';
        installPhase = ''
          mkdir -p $out
          cp build/libscriptorium.a $out
        '';
      };

      # L'exécutable : redbean relié à libscriptorium, à partir de l'arbre compilé.
      scriptorium = stdenv.mkDerivation {
        pname = "scriptorium";
        version = "0.1";
        src = lib.fileset.toSource {
          root = ./cosmo;
          fileset = lib.fileset.unions [
            ./cosmo/BUILD.mk
            ./cosmo/scriptorium.c
          ];
        };
        nativeBuildInputs = [ pkgs.gnumake ];
        dontConfigure = true;
        # Un exécutable APE ne supporte ni strip ni patchelf.
        dontFixup = true;
        buildPhase = ''
          # cp -a garde les dates : make ne recompile pas l'arbre.
          cp -a ${arbre} ../arbre
          chmod -R u+w ../arbre
          mkdir -p ../arbre/tool/scriptorium/lib
          cp BUILD.mk scriptorium.c ../arbre/tool/scriptorium/
          cp ${bibliotheques}/libscriptorium.a ../arbre/tool/scriptorium/lib/
          make -C ../arbre -j$NIX_BUILD_CORES m= o//tool/scriptorium/scriptorium
        '';
        installPhase = ''
          install -Dm755 ../arbre/o/tool/scriptorium/scriptorium $out/bin/scriptorium.com
        '';
      };

      # Polices du test : une OpenType à contours CFF et une TrueType.
      polices = {
        SCRIPTORIUM_POLICE_OTF = "${pkgs.libertinus}/share/fonts/opentype/LibertinusSerif-Regular.otf";
        SCRIPTORIUM_POLICE_TTF = "${pkgs.dejavu_fonts}/share/fonts/truetype/DejaVuSerif.ttf";
      };
    in
    {
      checks.${system}.natif =
        pkgs.runCommand "scriptorium-test-natif"
          (
            polices
            // {
              nativeBuildInputs = [ pkgs.poppler-utils ];
            }
          )
          ''
            # Un APE se lance par le shell et dépose son chargeur dans HOME.
            export HOME=$TMPDIR
            sh ${scriptorium}/bin/scriptorium.com -i ${./tests/natif.lua} \
              "$SCRIPTORIUM_POLICE_OTF" "$SCRIPTORIUM_POLICE_TTF" natif.pdf
            test "$(pdftotext natif.pdf - | grep -c 'Glória')" = 2
            test "$(pdffonts natif.pdf | grep -c 'Identity-H *yes yes yes')" = 2
            mkdir $out
            cp natif.pdf $out
          '';

      packages.${system} = {
        default = scriptorium;
        inherit
          scriptorium
          cosmocc
          sources
          arbre
          bibliotheques
          ;
      };

      devShells.${system}.default = pkgs.mkShell (
        polices
        // {
          packages = [
            pkgs.gnumake
            pkgs.unzip
            pkgs.poppler-utils
          ];
          SCRIPTORIUM_ARBRE = arbre;
          SCRIPTORIUM_COSMOCC = cosmocc;
          SCRIPTORIUM_SOURCES = sources;
        }
      );
    };
}
