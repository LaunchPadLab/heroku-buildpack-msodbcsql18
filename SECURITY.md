# Security Policy

## Reporting a vulnerability

Use GitHub's private vulnerability reporting for security issues. Do not open
a public issue for a suspected vulnerability.

## Supply-chain controls

- The buildpack downloads only an exact Microsoft package URL over HTTPS.
- The package version and SHA-256 digest are pinned in `lib/package.sh`.
- CI verifies that the pin matches Microsoft's signed Ubuntu repository
  metadata.
- A checksum mismatch fails the build before package extraction.
- Microsoft binaries are not committed to or released from this repository.
- Applications should pin this buildpack to a reviewed commit SHA.

## Supported platform

The buildpack supports only the amd64 architecture on the Heroku-26 stack.
