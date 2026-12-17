# arkavo-org/release-workflows

Hardened, SHA-pinned **SLSA Build L3** reusable release workflows for the Arkavo Post-Quantum Merkle Tree Certificate (MTC) PKI stack (`certificate-authority`, `registration-authority`, `activity`, and `unbound-build`).

## Workflows

- **`.github/workflows/rust-release.yml`** — Deterministic dual-arch Rust (`1.100.1-bookworm`, `cargo-auditable`, `glibc <= 2.36`) release pipeline for `certificate-authority`, `registration-authority`, and `activity`.
- **`.github/workflows/unbound-release.yml`** — Deterministic dual-arch C/autotools release pipeline for `unbound-build` (`arkavo-unbound`), verifying upstream NLnet Labs Unbound tarballs via SHA-256 + pinned OpenPGP G2 release key (`231018690C4D903EF419146AA144323DEAACDF45`), building inside the same digest-pinned Bookworm toolchain container with zero `apt-get` calls, PIE + Full RELRO + `BIND_NOW`, minimal dynamic libs (`libc.so.6`, `libssl.so.3`, `libcrypto.so.3` with `GLIBC <= 2.36` and `OPENSSL <= 3.0`), independent bit-for-bit `rebuild-verify`, CycloneDX + SPDX SBOMs, Cosign v3.1.6 Sigstore Bundle v0.3, and SLSA Build L3 provenance.

## Why a Separate Public Repository?

When upstream repositories invoke `.github/workflows/rust-release.yml@<40-char-sha>`, GitHub's OIDC token and `actions/attest-build-provenance` bind both the Fulcio certificate SAN and the SLSA `--signer-workflow` to **this** protected repository rather than a mutable workflow file inside the caller repository. Consumers (`mtc-deploy`, AWS CodeBuild, air-gapped enterprises) verify that exact immutable signer workflow identity.

## Guarantees

1. **Pre-release `gate` (read-only):** Enforces bare-semver tags (`X.Y.Z`, no `v` prefix), rejects `workflow_dispatch` on tags, verifies commit ancestry on `origin/main`, verifies the annotated SSH tag signature against pinned `ALLOWED_TAG_SIGNERS`, refuses to run if a release already exists, and runs tests + SHA-256-verified `cargo-audit` & `cargo-deny`.
2. **Deterministic Bookworm build (`glibc <= 2.36`):** Native `x86_64` and `aarch64` compilation inside digest-pinned `public.ecr.aws/docker/library/rust:1.100.1-bookworm@sha256:e8e9a26557403bec5a37ba8b0c3f57ec0992f984ade7dee820071ab418a86b85` using SHA-256-verified `cargo-auditable v0.7.8`, full path remapping, `ZERO_AR_DATE=1`, `CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1`, and `SOURCE_DATE_EPOCH`. Fails closed if any binary links against `GLIBC > 2.36` or lacks `.dep-v0`.
   **Optional macOS build:** a caller that sets `darwin_binaries_spec` (for example `certark:certark:`) also gets `aarch64-apple-darwin` binaries and tarballs for the binaries it names; `binaries_spec` stays Linux-only, and with the input empty nothing changes. The macOS binaries are for macOS 27 and later. The build runs on the versioned GitHub runner `xcode-27` (macOS 27), not in a pinned container, with SHA-256-verified `cargo-auditable`, the same path remapping, `MACOSX_DEPLOYMENT_TARGET=27.0` and `-Wl,-S` (without it `LC_UUID` depends on the checkout path). Both macOS jobs use one named Xcode (`DARWIN_XCODE_VERSION`) and stop if the runner no longer has it. The build fails closed if a binary is not thin `arm64`, has another minimum macOS version, links outside `/usr/lib` and `/System/Library/Frameworks`, lacks `.dep-v0`, or has a broken ad-hoc signature. The macOS files are listed in `SHA256SUMS`, signed and attested like the Linux files, and the SBOMs are read from the macOS binaries as well.
3. **Independent `rebuild-verify`:** Rebuilds both architectures from a distinct checkout path (`rebuild-alt-src`) in a separate job and diffs SHA-256 bit-for-bit before signing proceeds. The macOS build has the same check in its own job (`rebuild-verify-darwin`), and signing waits for it too. Each check records the hashes of what it rebuilt; the signing job downloads the release artifacts by name and refuses any file whose hash was not recorded, and any file that was not expected.
4. **Isolated binary-derived `sbom` (read-only):** Extracts CycloneDX + SPDX SBOMs directly from the compiled `cargo-auditable` binaries (excluding dev/test crates).
5. **Isolated `sign-and-publish` (`environment: release`, zero `actions/checkout`):** Signs every shipped file with Cosign v3.1.6 (Sigstore Bundle v0.3 with Rekor inclusion proof + RFC 3161 TSA), emits GitHub SLSA Build Provenance + CycloneDX SBOM attestations, and publishes atomically (`draft` -> `upload` -> `publish`) for GitHub Immutable Releases.

## Independent Verification

```sh
# 1. Verify GitHub SLSA Build L3 provenance (example: certificate-authority 0.1.1)
gh attestation verify arkavo-ca-x86_64-unknown-linux-gnu \
  --repo arkavo-org/certificate-authority \
  --signer-workflow arkavo-org/release-workflows/.github/workflows/rust-release.yml \
  --source-ref refs/tags/0.1.1 \
  --source-digest <COMMIT_SHA> \
  --cert-oidc-issuer https://token.actions.githubusercontent.com \
  --predicate-type https://slsa.dev/provenance/v1 \
  --deny-self-hosted-runners

# 2. Verify Sigstore Bundle v0.3
cosign verify-blob arkavo-ca-x86_64-unknown-linux-gnu \
  --bundle arkavo-ca-x86_64-unknown-linux-gnu.sigstore.json \
  --certificate-identity https://github.com/arkavo-org/release-workflows/.github/workflows/rust-release.yml@<WORKFLOW_SHA> \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-github-workflow-sha <COMMIT_SHA> \
  --certificate-github-workflow-trigger push \
  --certificate-github-workflow-repository arkavo-org/certificate-authority
```
