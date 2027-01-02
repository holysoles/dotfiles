{
  lib,
  buildNpmPackage,
  fetchurl,
  jemalloc,
}:

      buildNpmPackage (finalAttrs: {
        pname = "pin-github-action";
        version = "3.5.2";
        src = fetchurl {
          url = "https://github.com/mheap/pin-github-action/archive/refs/tags/v${finalAttrs.version}.tar.gz";
          hash = "sha256-XHz6P/snhNkDyk7+Ar1eC2UW0yJvHqbJ9fCEqR63jhs=";
        };

      #npmDepsFetcherVersion = 3;
      # v3 hash
      #npmDepsHash = "sha256-RlmtwE6AUV6RnAIwGly1pnuLbcLJ7nbUxH6NHX0IGg0=";
      npmDepshash = lib.fakeHash;
      npmDepsHash = "sha256-RlmtwE6AUV6RnAIwGly1pnuLbcLJ7nbUxH6NHX0IGg0=";

      # native JS, no build command
      dontNpmBuild = true;

      # Work around the node glibc ptmalloc runtime crash on aarch64 proot (nix-on-droid)
      makeWrapperArgs = [
        "--set"
        "LD_PRELOAD"
        "${jemalloc}/lib/libjemalloc.so"
      ];

})
