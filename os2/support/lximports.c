/*
 * lximports - toon de DLL's die een OS/2-programma of -DLL (LX-formaat) importeert
 *
 *     lximports bestand.exe [bestand.dll ...]
 *
 * Schrijft per regel: <bestand> <TAB> <DLL-naam> (zonder .DLL, hoofdletters).
 * Hoort bij build-os2.sh (stap clamav-package). Geen OS/2-API nodig: het
 * leest alleen de LX-kop en de import-module-tabel.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

static unsigned long rd32(const unsigned char *p)
{
    return (unsigned long)p[0] | ((unsigned long)p[1] << 8) |
           ((unsigned long)p[2] << 16) | ((unsigned long)p[3] << 24);
}

static int lijst(const char *naam)
{
    FILE *f = fopen(naam, "rb");
    unsigned char mz[64], lx[0xC4];
    unsigned long off = 0, tbl, n, i;

    if (!f) {
        fprintf(stderr, "lximports: kan %s niet openen\n", naam);
        return 1;
    }
    if (fread(mz, 1, 64, f) != 64) goto fout;
    if (mz[0] == 'M' && mz[1] == 'Z')
        off = rd32(mz + 0x3C);
    if (fseek(f, (long)off, SEEK_SET) || fread(lx, 1, sizeof(lx), f) != sizeof(lx))
        goto fout;
    if (lx[0] != 'L' || lx[1] != 'X') {
        fprintf(stderr, "lximports: %s is geen LX-bestand\n", naam);
        fclose(f);
        return 1;
    }
    tbl = rd32(lx + 0x70); /* import module table (t.o.v. LX-kop) */
    n   = rd32(lx + 0x74); /* aantal entries */
    if (n > 4096 || fseek(f, (long)(off + tbl), SEEK_SET))
        goto fout;
    for (i = 0; i < n; i++) {
        int len = fgetc(f), j;
        char buf[256];
        if (len == EOF) goto fout;
        if (fread(buf, 1, (size_t)len, f) != (size_t)len) goto fout;
        buf[len] = '\0';
        for (j = 0; j < len; j++)
            buf[j] = (char)toupper((unsigned char)buf[j]);
        printf("%s\t%s\n", naam, buf);
    }
    fclose(f);
    return 0;
fout:
    fprintf(stderr, "lximports: %s is beschadigd of onvolledig\n", naam);
    fclose(f);
    return 1;
}

int main(int argc, char **argv)
{
    int i, rc = 0;

    if (argc < 2) {
        fprintf(stderr, "gebruik: lximports bestand.exe [bestand.dll ...]\n");
        return 2;
    }
    for (i = 1; i < argc; i++)
        rc |= lijst(argv[i]);
    return rc;
}
