# Security policy

## Report a vulnerability

Please use [GitHub's private vulnerability reporting](https://github.com/adamgrav/awake/security/advisories/new) rather than a public issue. Say which version or commit you tested, what an attacker needs, what they gain, and how to reproduce it.

Awake is maintained by one person in their spare time, with no bug bounty. Expect a first reply within two weeks, though that isn't guaranteed.

## Supported versions

Only the latest release gets security fixes, through a new release.

## In scope

- Awake making any network request: it should make none.
- Anything that keeps the Mac from sleeping after Awake is switched off, quits or crashes.
- The release workflow publishing something that wasn't built from the tagged commit.

Releases are signed ad hoc and not notarized; that's a known limitation rather than a vulnerability.
