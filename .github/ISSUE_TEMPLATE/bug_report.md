---
name: Bug report
about: Something in DracoKN or AAROS does not work as documented
title: ''
labels: bug
assignees: ''
---

## What did not work

<!-- One or two sentences. -->

## Version and artifact

- Release tag: <!-- e.g. v1.3.2 -->
- Artifact: <!-- DracoKN.iso / dracokn.bin / BOOTX64.EFI -->
- SHA256: <!-- run: sha256sum DracoKN.iso -->

## How you booted it

```sh
# paste the exact command line, e.g.
qemu-system-x86_64 -m 256 -kernel dracokn.bin -serial stdio
```

- QEMU version:
- Host architecture and OS:
- Firmware, if you used UEFI:

## Serial output

<!-- Paste the COMPLETE serial log, not a screenshot of an excerpt. -->

```
```

## What you expected instead

## Additional context

<!-- Anything that narrows it down: does it happen every boot, does it depend
     on -m values, does the same thing happen with -kernel vs ISO? -->

---

**Already known, please do not re-file unless you have new diagnostics:**

- The Ada stage crashes with `unsafe precondition(s) violated:
  ptr::write_volatile requires that the pointer argument is aligned and
  non-null` followed by `[PANIC] Rust ran into panic path`. This is tracked.
- The BIOS boot sector is informational only; it prints a banner and halts.
