#include "PLSigner.h"
#include "PLZLog.h"
#include "common.h"
#include "json.h"
#include "mach-o.h"
#include "openssl.h"
#include "macho.h"
#include <openssl/pkcs12.h>
#include <openssl/provider.h>
#include <openssl/x509.h>
#include <openssl/err.h>

static int finish(bool ok, char *log, size_t size) {
    if (log && size) snprintf(log, size, "%s", PLLogText().c_str());
    return ok ? 1 : 0;
}

static X509 *loadCertificate(const char *path, const char *password) {
    // Apple tools often write .p12 files with RC2/3DES, which OpenSSL 3 keeps in "legacy".
    OSSL_PROVIDER_load(NULL, "legacy");
    OSSL_PROVIDER_load(NULL, "default");
    ERR_clear_error();
    BIO *bio = BIO_new_file(path, "rb");
    PKCS12 *p12 = bio ? d2i_PKCS12_bio(bio, NULL) : NULL;
    BIO_free(bio);
    if (!p12) { ZLog::Error("File is not a .p12 certificate\n"); return NULL; }
    X509 *cert = NULL; EVP_PKEY *key = NULL;
    int ok = PKCS12_parse(p12, password, &key, &cert, NULL);
    PKCS12_free(p12);
    if (!ok) {
        char text[256]; ERR_error_string_n(ERR_peek_last_error(), text, sizeof(text));
        ZLog::ErrorV("Wrong password or unsupported .p12: %s\n", text);
        return NULL;
    }
    if (!key || !cert) {
        ZLog::Error("The .p12 must hold both the certificate and its private key\n");
        X509_free(cert); EVP_PKEY_free(key);
        return NULL;
    }
    EVP_PKEY_free(key);
    return cert;
}

int PLReadCertificate(const char *p12Path, const char *password, PLCertInfo *out, char *log, size_t logSize) {
    PLLogReset(); memset(out, 0, sizeof(*out));
    X509 *cert = loadCertificate(p12Path, password);
    if (!cert) return finish(false, log, logSize);
    X509_NAME *subject = X509_get_subject_name(cert);
    X509_NAME_get_text_by_NID(subject, NID_commonName, out->name, sizeof(out->name));
    X509_NAME_get_text_by_NID(subject, NID_organizationalUnitName, out->team, sizeof(out->team));
    struct tm t;
    if (ASN1_TIME_to_tm(X509_get0_notAfter(cert), &t)) out->notAfter = (double)timegm(&t);
    X509_free(cert);
    return finish(true, log, logSize);
}

int PLReadProfile(const char *profilePath, const char *p12Path, const char *password, PLProfileInfo *out, char *log, size_t logSize) {
    PLLogReset(); memset(out, 0, sizeof(*out));
    string raw, plist; jvalue profile;
    if (!ZFile::ReadFile(profilePath, raw) || !ZSignAsset::GetCMSContent(raw, plist) || !profile.read_plist(plist)) {
        ZLog::Error("Cannot read embedded.mobileprovision\n");
        return finish(false, log, logSize);
    }
    snprintf(out->team, sizeof(out->team), "%s", profile["TeamIdentifier"][0].as_cstr());
    snprintf(out->appID, sizeof(out->appID), "%s", profile["Entitlements"]["application-identifier"].as_cstr());
    out->debuggable = profile["Entitlements"]["get-task-allow"].as_bool() ? 1 : 0;
    if (p12Path) {
        X509 *cert = loadCertificate(p12Path, password);
        if (!cert) return finish(false, log, logSize);
        for (size_t i = 0; i < profile["DeveloperCertificates"].size(); i++) {
            string der = profile["DeveloperCertificates"][(int)i].as_data();
            const unsigned char *p = (const unsigned char *)der.data();
            X509 *listed = d2i_X509(NULL, &p, (long)der.size());
            if (listed && X509_cmp(listed, cert) == 0) out->containsCert = 1;
            X509_free(listed);
        }
        X509_free(cert);
    }
    return finish(true, log, logSize);
}

int PLSignMachO(const char *path, const char *identifier, const char *p12Path, const char *password,
                const char *profilePath, char *log, size_t logSize) {
    PLLogReset();
    ZSignAsset asset;
    if (!asset.Init("", p12Path, profilePath, "", password, false, true, false)) return finish(false, log, logSize);
    ZMachO macho;
    if (!macho.Init(path)) { ZLog::Error("Cannot open the Mach-O file\n"); return finish(false, log, logSize); }
    return finish(macho.Sign(&asset, true, identifier, "", "", ""), log, logSize);
}
