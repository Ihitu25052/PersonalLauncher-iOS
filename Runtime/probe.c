#include <stdint.h>
#ifndef PROBE_TAG
#error PROBE_TAG must be defined
#endif
// Deliberately tiny deterministic native code; no network, file I/O or private APIs.
__attribute__((visibility("default"))) uint64_t pl_probe_abi(void) { return 1; }
__attribute__((visibility("default"))) uint64_t pl_probe_run(uint64_t challenge) {
    return (challenge ^ UINT64_C(0x504C52554E54494D)) + PROBE_TAG;
}
