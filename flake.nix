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
    in
    {
      packages.${system} = {
        inherit
          cosmocc
          sources
          arbre
          bibliotheques
          ;
      };

      devShells.${system}.default = pkgs.mkShell {
        packages = [
          pkgs.gnumake
          pkgs.unzip
          pkgs.poppler-utils
        ];
        SCRIPTORIUM_COSMOPOLITAN = cosmopolitan;
        SCRIPTORIUM_COSMOCC = cosmocc;
        SCRIPTORIUM_SOURCES = sources;
      };
    };
}
