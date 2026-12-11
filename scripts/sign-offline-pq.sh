#!/usr/bin/env bash
# Offline Post-Quantum (SLH-DSA / FIPS 205) release signing helper.
#
# Sigstore Fulcio/Rekor certificates and GitHub Artifact Attestations use
# classical ECDSA (P-256/P-384). For air-gapped PKI consumers verifying
# artifacts 10+ years out, attach a detached SLH-DSA-SHA2-256s (FIPS 205)
# signature over SHA256SUMS generated with an offline HSM-held release key
# (NEVER reuse the production MTC CA signing key).
#
# Usage (on offline signing host with OpenSSL 3.5+ / HSM PKCS#11 provider):
#   ./scripts/sign-offline-pq.sh sign SHA256SUMS /path/to/offline-slhdsa.key SHA256SUMS.slhdsa.sig
#   ./scripts/sign-offline-pq.sh verify SHA256SUMS /path/to/arkavo-release-slhdsa.pub SHA256SUMS.slhdsa.sig

set -euo pipefail

MODE="${1:-}"
TARGET_FILE="${2:-}"
KEY_FILE="${3:-}"
SIG_FILE="${4:-}"

if [[ -z "${MODE}" || -z "${TARGET_FILE}" || -z "${KEY_FILE}" || -z "${SIG_FILE}" ]]; then
  echo "Usage: $0 <sign|verify> <SHA256SUMS> <key.pem|pub.pem> <SHA256SUMS.slhdsa.sig>" >&2
  exit 1
fi

case "${MODE}" in
  sign)
    openssl pkeyutl -sign -rawin \
      -inkey "${KEY_FILE}" \
      -in "${TARGET_FILE}" \
      -out "${SIG_FILE}"
    echo "Signed ${TARGET_FILE} -> ${SIG_FILE}"
    ;;
  verify)
    openssl pkeyutl -verify -rawin -pubin \
      -inkey "${KEY_FILE}" \
      -in "${TARGET_FILE}" \
      -sigfile "${SIG_FILE}"
    echo "Verified SLH-DSA signature ${SIG_FILE} over ${TARGET_FILE}"
    ;;
  *)
    echo "ERROR: mode must be 'sign' or 'verify'" >&2
    exit 1
    ;;
esac
