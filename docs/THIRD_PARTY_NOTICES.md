No third-party IP.BIN template is embedded in the VF3 NAOMI chainload diagnostic.

The chainloader deliberately leaves the Naomi-provided low-memory VBR/vector area
untouched. Dreamcast Bootstrap 1 and Bootstrap 2 are bypassed; copying a generic
Dreamcast IP template into that range would overwrite the Naomi exception and
interrupt vectors required by the reference-style retail handoff.
