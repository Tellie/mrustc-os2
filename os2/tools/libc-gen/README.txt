Generator voor de OS/2-module van de libc-crate (src/unix/os2/mod.rs).

extract.py leest constanten, struct-groottes en veld-offsets uit de echte
kLIBC-headers (bitwiseworks/libc) en pthread-os2, door ze met gcc -m32 te
compileren (alleen -S, er wordt niets gelinkt). gen.py schrijft daarmee
mod.rs; "gen.py verify" toont de C-layouts om de Rust-structs mee te
vergelijken.

Gebruikt op Linux; de paden naar de kLIBC- en pthread-os2-broncode staan
bovenin extract.py (/home/claude/klibc, /home/claude/pthread-os2).
