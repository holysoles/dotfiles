# Nix-on-Droid proot `fchmodat2` workaround

## Summary

The build failure in `log.txt`:

```text
cp: setting permissions for 'source': No such file or directory
do not know how to unpack source archive ...-source
```

matches [nix-on-droid issue #550](https://github.com/nix-community/nix-on-droid/issues/550). Newer GNU `cp` can use `fchmodat2`; the older proot bundled with nix-on-droid does not translate that syscall on newer Android kernels. The intended root fix is to install a proot build that supports `fchmodat2`, rather than changing each package whose unpack fails.

[PR #551](https://github.com/nix-community/nix-on-droid/pull/551) contains that proot update. It is still an open, unmerged PR, so this configuration pins its exact commit for local use:

```text
00b13c71da452ddb650bb12194c03a18ccb26ea7
```

`flake.nix` and `flake.lock` are already pinned to that commit. The PR's proot module expects this store path:

```text
/nix/store/lgxaqq8xv3kzv70c5ix2gasyx9x2964b-proot-termux-static-aarch64-unknown-linux-android-unstable-2026-10-24
```

The earlier `newAM/nix-on-droid` pin expected a different path. Do not mix its config with the binary below.

## Import the prebuilt proot closure

The author published a matching binary and importable Nix store closure in the [proot snapshot release](https://github.com/taranarmo/nix-on-droid/releases/tag/proot-snapshot-2026-10-12). You do not need to compile it on-device; evaluating the cross-build on-device also hit the same `cp` failure.

On the nix-on-droid shell, download and verify the compressed NAR:

```sh
curl -fL -o proot.closure.nar.gz \
  https://github.com/taranarmo/nix-on-droid/releases/download/proot-snapshot-2026-10-12/proot.closure.nar.gz

printf '%s  %s\n' \
  ed992e4e318f15c453a7d275ecd0d1f98aedb2b0c7f608f17e8ceca3603d9ed9 \
  proot.closure.nar.gz | sha256sum -c -
```

Import the closure into the Nix store:

```sh
gzip -dc proot.closure.nar.gz | nix-store --import
```

Check that the path expected by the pinned nix-on-droid commit is now available:

```sh
nix path-info \
  /nix/store/lgxaqq8xv3kzv70c5ix2gasyx9x2964b-proot-termux-static-aarch64-unknown-linux-android-unstable-2026-10-24
```

## Activate the new proot before rebuilding

Following [issue #495's update procedure](https://github.com/nix-community/nix-on-droid/issues/495#issuecomment-4907964650), stage the binary for the next app start:

```sh
cp \
  /nix/store/lgxaqq8xv3kzv70c5ix2gasyx9x2964b-proot-termux-static-aarch64-unknown-linux-android-unstable-2026-10-24/bin/proot-static \
  /bin/.proot-static.new
chmod +x /bin/.proot-static.new
```

Then close **all** nix-on-droid terminal sessions, reopen the app, and run:

```sh
nix-on-droid switch --flake ~/.config/nix-on-droid
```

The restart is important: it lets nix-on-droid activate the new proot before the build that was failing under the old one.

## Other known blocker in this config

`flake.nix` currently includes `./termux-api.nix`, which sets `rev = "v0.59"`. The termux-api repository has tags `v0.59.0` and `v0.59.1`, but not `v0.59`; a direct build previously failed at the source fetch/hash check. After fixing proot, this may be the next build failure. `termux-api.nix` also reads `ANDROID_NDK_ROOT` via `builtins.getEnv`, so that variable must be available to the flake evaluation/build as required.
