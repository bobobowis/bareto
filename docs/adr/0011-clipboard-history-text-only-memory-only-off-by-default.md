# ADR 11: Clipboard history: text only, memory only, off by default (narrows SPEC §3.4)

The spec stores text, images and files and makes encryption at rest optional. Bareto keeps text only,
in memory only, and starts with the feature off. Nothing sensitive is ever written to disk, which
removes the need for encryption, and the history is gone on quit. Content flagged with the
nspasteboard.org concealed/transient markers is skipped. Images and files can be added later.
