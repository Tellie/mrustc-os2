Build-script overrides voor ClamAV 1.4.7 op OS/2 (minicargo --script-overrides)

std kan op OS/2 (nog) geen processen starten. Deze build-scripts willen
`rustc --version` of een testcompilatie draaien en crashen dan. In plaats
daarvan gebruikt minicargo de "cargo:"-regels uit build_<crate>.txt.
De inhoud is de uitvoer van dezelfde scripts bij de geteste Linux-build
(mrustc, target i686-pc-os2). Crates zonder bestand hier (typenum,
rustfft, clamav_rust) draaien hun eigen build-script gewoon.
