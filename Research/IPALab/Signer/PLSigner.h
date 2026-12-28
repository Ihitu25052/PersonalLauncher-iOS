#pragma once
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    char name[256];      // certificate common name
    char team[32];       // team ID (subject OU)
    double notAfter;     // Unix time, 0 when unknown
} PLCertInfo;

typedef struct {
    char team[32];
    char appID[256];
    int debuggable;      // get-task-allow
    int containsCert;    // the .p12 certificate is one of the profile's DeveloperCertificates
} PLProfileInfo;

// All functions return 1 on success; on failure `log` says why. Not thread-safe.
int PLReadCertificate(const char *p12Path, const char *password, PLCertInfo *out, char *log, size_t logSize);
// p12Path may be NULL: containsCert is then 0.
int PLReadProfile(const char *profilePath, const char *p12Path, const char *password, PLProfileInfo *out, char *log, size_t logSize);
// Signs a thin arm64 Mach-O in place.
int PLSignMachO(const char *path, const char *identifier, const char *p12Path, const char *password,
                const char *profilePath, char *log, size_t logSize);

#ifdef __cplusplus
}
#endif
