// Host test: sign_test <macho> <p12> <password> <profile> <expected team>
#include "PLSigner.h"
#include <stdio.h>
#include <string.h>
static char logText[8192];
static int check(int ok, const char *name) { printf("%s %s\n", ok ? "PASS" : "FAIL", name); if (!ok) printf("%s\n", logText); return ok ? 0 : 1; }
int main(int, char **a) {
    int bad = 0; PLCertInfo c; PLProfileInfo p;
    bad += check(PLReadCertificate(a[2], a[3], &c, logText, sizeof logText) && !strcmp(c.team, a[5]) && c.notAfter > 0, "certificate team and expiry");
    bad += check(!PLReadCertificate(a[2], "wrong", &c, logText, sizeof logText) && logText[0], "wrong password rejected with a reason");
    bad += check(!PLReadCertificate(a[1], a[3], &c, logText, sizeof logText), "non-p12 rejected");
    bad += check(PLReadProfile(a[4], a[2], a[3], &p, logText, sizeof logText) && !strcmp(p.team, a[5]) && p.debuggable && p.containsCert, "profile team, get-task-allow, certificate listed");
    bad += check(!PLReadProfile(a[1], NULL, "", &p, logText, sizeof logText), "bad profile rejected");
    bad += check(PLSignMachO(a[1], "com.personal.launcher.ipalab.probe", a[2], a[3], a[4], logText, sizeof logText), "sign Mach-O");
    return bad ? 1 : 0;
}
