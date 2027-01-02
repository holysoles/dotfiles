{ config, pkgs, ... }:

let
  # WRAN: obtaining the Android NDK through ANDROID_NDK_ROOT
  #       introduces a deployment-order dependency. The Android NDK must first
  #       be successfully built and deployed before ANDROID_NDK_ROOT is available,
  #       and only then can this flake be deployed.
  ndk = builtins.getEnv "ANDROID_NDK_ROOT";
in {
  environment.packages = [
    (pkgs.stdenv.mkDerivation rec {
      pname = "termux-api";
      version = "v0.57";

      src = pkgs.fetchgit {
        url = "https://github.com/termux/termux-api-package";
        rev = version;
        sha256 = "1x9h67f6zbpq3yvz7mzsi0x898ak24kdk0fcrqa0xzjsbaqalc7y";
      };

      nativeBuildInputs = [ pkgs.cmake ];

      cmakeFlags = [
        "-DCMAKE_TOOLCHAIN_FILE=${ndk}/build/cmake/android.toolchain.cmake"
        "-DANDROID_ABI=arm64-v8a"
        "-DANDROID_PLATFORM=android-21"
        "-DCMAKE_POLICY_VERSION_MINIMUM=3.5"
      ];

      postPatch = ''
        substituteInPlace termux-api.c \
          --replace 'execv(PREFIX "/bin/am", child_argv);' \
                    'execv("/data/data/com.termux.nix/files/home/.nix-profile/bin/am", child_argv);'
      '';

      preConfigure = ''
        [ -f "${ndk}/build/cmake/android.toolchain.cmake" ] || {
          echo "Invalid ANDROID_NDK_ROOT: ${ndk}"
          exit 1
        }

        for f in scripts/* termux-callback.in; do
          sed -i '1c#!${pkgs.runtimeShell}' "$f"
          sed -i 's|@TERMUX_PREFIX@/libexec/|@TERMUX_PREFIX@/bin/|g' "$f"
        done
      '';

      installPhase = ''
        runHook preInstall

        mkdir -p $out/{bin,lib,libexec}

        cp scripts/* $out/bin/
        cp termux-api-broadcast $out/bin/

        cat > $out/bin/termux-api <<EOF
        #!${pkgs.runtimeShell}
        export LD_LIBRARY_PATH="/data/data/com.termux.nix/files/home/.nix-profile/lib:\$LD_LIBRARY_PATH"
        exec "/data/data/com.termux.nix/files/home/.nix-profile/bin/termux-api-broadcast" "\$@"
        EOF

        chmod +x $out/bin/*

        cp termux-callback $out/libexec/
        cp libtermux-api.so $out/lib/

        runHook postInstall
      '';
    })
  ];

  android-integration.am.enable = true;
}