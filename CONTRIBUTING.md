# Contributing to DracoKN / AAROS

Thanks for looking at this project. Here is everything you need to know before
opening an issue or a pull request.

## What this project is

DracoKN is a 32-bit i386 Multiboot bare-metal kernel that deliberately runs
three languages on the same boot chain: Assembly, Rust (`no_std`) and Ada 2012.
AAROS is the distribution built on top of it.

The interesting part is also the fragile part: the Ada code is currently
translated from AArch64 assembly to x86-32 by a custom transpiler
(`scripts/x86ify.py`). That translation layer is the single largest source of
bugs. Expect it to be replaced by native cross-compilation.

## Read this first

- `PROGRESS.md` — the authoritative, reverse-chronological log of everything
  that has been tried, broken, and fixed. **Read the top section and the
  recent entries before changing anything.** Most historical traps are
  recorded there.
- `README.md` — build instructions and current boot limitations.

## Reporting a bug

Open an issue and include:

1. The exact version tag you tested (e.g. `v1.3.2`).
2. The SHA256 of the artifact you used.
3. Your QEMU version and the full command line.
4. The complete serial output, not a screenshot of a trimmed excerpt.
5. Whether you booted from ISO or with `-kernel`.

Known-issue filter: the Ada stage currently crashes with

```
unsafe precondition(s) violated: ptr::write_volatile requires that the
pointer argument is aligned and non-null
[PANIC] Rust ran into panic path
```

That is tracked and being addressed; please do not file it again unless you
have new diagnostics.

## Pull requests

- Keep a PR focused on one change. Mixed PRs are hard to review here because
  the build chain is unusual.
- If you touch the toolchain (`scripts/build.sh`, `scripts/x86ify.py`,
  `scripts/mkiso.sh`), state which host you built on (arch, distro, GCC
  version, GNAT version). Some paths only work on Alpine AArch64.
- Do not commit `build/` or `dist/iso/` — they are intermediates.
- Update `PROGRESS.md` with a short entry describing what you changed and how
  you verified it.

## Commit messages

Short imperative subject line. Add a body if the change is not obvious:

```
fix: reserve boot-info-table area in the El Torito sector
```

## Testing

```sh
sh scripts/build.sh          # kernel + ISO
sh scripts/mkiso.sh          # ISO only
qemu-system-x86_64 -m 256 -kernel dist/dracokn.bin -serial stdio
```

There are shell test suites under `tests/`. Note that `tests/ptools.sh`
currently references command names that no longer exist; treat it as broken
until fixed.

## Licensing

By contributing you agree your work is released under the MIT + NO CLAUDE
License (MITNC-1.0, see `LICENSE`).
