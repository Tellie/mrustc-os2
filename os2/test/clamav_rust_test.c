/*
 * clamav_rust_test.c - test van libclamav_rust.a (ClamAV 1.4.7, mrustc) op OS/2
 *
 * Roept de Rust-functies van ClamAV aan vanuit C, zonder de rest van libclamav.
 * De C-functies die libclamav_rust zelf nodig heeft (cli_*) zijn hier
 * vervangen door eenvoudige stubs.
 *
 * Verwachte hashes komen van een native (rustc) build op Linux.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdbool.h>

#include "clamav_rust_test_images.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef void *evidence_t;
typedef void *fuzzyhashmap_t;
typedef struct FFIError FFIError;
/* "Weak" bestaat alleen met de Rust-feature not_ready, dus hier niet */
typedef enum { IndicatorType_Strong, IndicatorType_PotentiallyUnwanted } IndicatorType;

/* --- Rust-functies (uit clamav_rust.h) --- */
extern evidence_t evidence_new(void);
extern void evidence_free(evidence_t evidence);
extern const char *evidence_get_last_alert(evidence_t evidence);
extern uintptr_t evidence_num_alerts(evidence_t evidence);
extern uintptr_t evidence_num_indicators_type(evidence_t evidence, IndicatorType t);
extern bool evidence_add_indicator(evidence_t evidence, const char *name, IndicatorType t, FFIError **err);
extern const char *ffierror_fmt(FFIError *err);
extern void ffierror_free(FFIError *err);
extern fuzzyhashmap_t fuzzy_hashmap_new(void);
extern void fuzzy_hash_free_hashmap(fuzzyhashmap_t m);
extern bool fuzzy_hash_load_subsignature(fuzzyhashmap_t m, const char *hexsig, uint32_t lsig_id, uint32_t subsig_id, FFIError **err);
extern bool fuzzy_hash_calculate_image(const uint8_t *file_bytes, uintptr_t file_size, uint8_t *hash_out, uintptr_t hash_out_len, FFIError **err);
extern bool clrs_log_init(void);

/* --- stubs voor de libclamav-functies die de Rust-code aanroept --- */
int cli_append_potentially_unwanted_if_heur_exceedsmax(void) { return 0; }
int cli_checklimits(void) { return 0; }
int cli_checktimelimit(void) { return 0; }
void cli_dbgmsg_no_inline(const char *s, ...) { (void)s; }
void cli_errmsg(const char *s, ...) { fprintf(stderr, "cli_errmsg: %s", s); }
void cli_warnmsg(const char *s, ...) { fprintf(stderr, "cli_warnmsg: %s", s); }
void cli_infomsg_simple(const char *s, ...) { (void)s; }
uint8_t cli_get_debug_flag(void) { return 0; }
int cli_getdsig(void) { return 0; }
int cli_magic_scan_buff(void) { return 0; }
int cli_matchmeta(void) { return 0; }
int cli_versig2(void) { return 0; }
int lsig_increment_subsig_match(void) { return 0; }

#ifdef __cplusplus
}
#endif

static int fails = 0;
#define CHECK(cond, what) do { \
    if (cond) printf("  ok    %s\n", what); \
    else { printf("  FOUT  %s\n", what); fails++; } } while (0)

static void hash_test(const char *name, const unsigned char *data, size_t len, const char *expect)
{
    uint8_t h[8];
    char hex[17];
    FFIError *err = NULL;
    int i;
    bool ok = fuzzy_hash_calculate_image(data, len, h, sizeof h, &err);
    if (!ok) {
        printf("  FOUT  %s: %s\n", name, err ? ffierror_fmt(err) : "(geen fouttekst)");
        if (err) ffierror_free(err);
        fails++;
        return;
    }
    for (i = 0; i < 8; i++) sprintf(hex + 2 * i, "%02x", h[i]);
    printf("  %s  %s: %s (verwacht %s)\n", strcmp(hex, expect) ? "FOUT" : "ok  ", name, hex, expect);
    if (strcmp(hex, expect)) fails++;
}

int main(void)
{
    FFIError *err = NULL;
    evidence_t ev;
    fuzzyhashmap_t fm;
    uint8_t h[8];
    const char *last;

    printf("ClamAV 1.4.7 libclamav_rust (mrustc) - test op OS/2\n");

    printf("logging:\n");
    CHECK(clrs_log_init(), "clrs_log_init");

    printf("evidence:\n");
    ev = evidence_new();
    CHECK(ev != NULL, "evidence_new");
    CHECK(evidence_add_indicator(ev, "Os2.Test.Strong", IndicatorType_Strong, &err), "indicator Strong toevoegen");
    CHECK(evidence_add_indicator(ev, "Os2.Test.Pua", IndicatorType_PotentiallyUnwanted, &err), "indicator PUA toevoegen");
    CHECK(evidence_num_alerts(ev) == 2, "evidence_num_alerts == 2");
    CHECK(evidence_num_indicators_type(ev, IndicatorType_PotentiallyUnwanted) == 1, "1 PUA-indicator");
    last = evidence_get_last_alert(ev);
    CHECK(last && strcmp(last, "Os2.Test.Strong") == 0, "evidence_get_last_alert");
    evidence_free(ev);

    printf("fuzzy hash (image-crate: png/bmp decoder):\n");
    hash_test("png", test_png, sizeof test_png, "a2251515f24c7e5f");
    hash_test("bmp", test_bmp, sizeof test_bmp, "801f3e7873636e4c");
    err = NULL;
    CHECK(!fuzzy_hash_calculate_image((const uint8_t *)"not an image", 12, h, sizeof h, &err), "geen plaatje -> fout");
    if (err) {
        printf("        melding: %s\n", ffierror_fmt(err));
        ffierror_free(err);
    }

    printf("fuzzy hashmap:\n");
    fm = fuzzy_hashmap_new();
    CHECK(fm != NULL, "fuzzy_hashmap_new");
    err = NULL;
    CHECK(fuzzy_hash_load_subsignature(fm, "fuzzy_img#a2251515f24c7e5f", 1, 0, &err), "subsignature laden");
    err = NULL;
    CHECK(!fuzzy_hash_load_subsignature(fm, "fuzzy_img#zz", 2, 0, &err), "ongeldige subsignature -> fout");
    if (err) {
        printf("        melding: %s\n", ffierror_fmt(err));
        ffierror_free(err);
    }
    fuzzy_hash_free_hashmap(fm);

    if (fails == 0) {
        printf("GELUKT - alle tests van libclamav_rust geslaagd\n");
        return 0;
    }
    printf("%d test(s) mislukt\n", fails);
    return 1;
}
