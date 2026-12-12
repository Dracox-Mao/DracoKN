# Security Policy

## Supported versions

| Version | Supported |
|---|---|
| `v1.4.0` (pre-announcement) | development |
| `v1.3.2` | yes |
| `v1.3.x` older | no |
| `v1.2.x` and below | no |

## Scope

DracoKN and AAROS are experimental operating-system projects. They are not
intended to run on production hardware, and they do not provide any security
boundary today:

- There is no user/kernel separation.
- There is no address-space isolation or memory protection in the current
  32-bit build.
- The `Draco Star` package tooling runs as plain shell scripts, not inside the
  kernel.
- The current `Royal` passphrase (`ru --R`) is stored in plain text in
  `dracostar/bin/ru`. It is an easter egg, not a security mechanism.

Do not rely on any of the above for confidentiality or integrity.

## Reporting a vulnerability

If you find something that looks like a real vulnerability (for example
memory corruption reachable from boot media, or a supply-chain issue in the
build scripts), please report it privately:

1. Use GitHub's **Security** tab → **Report a vulnerability** on this
   repository.
2. Include the version, the artifact SHA256, and a minimal reproducer.

Please do not open a public issue for a suspected vulnerability until it has
been triaged.

## Out of scope

- The known Ada-stage panic (`ptr::write_volatile` precondition) — it is a
  correctness bug, tracked publicly.
- The informational-only BIOS boot sector.
- Anything requiring physical access to the machine running the kernel.

## Response

This is a single-maintainer hobby project. Expect acknowledgement within a
week or two; there is no guaranteed SLA.
