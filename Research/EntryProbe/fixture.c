/* Self-authored test only; no UIKit, app resources or third-party code. */
__attribute__((visibility("default"))) int pl_fixture_marker(void) { return 0x504c; }
static int pl_constant = 7;
static int * volatile pl_pointer = &pl_constant;
int main(int argc, char **argv) { (void)argv; return (argc ^ 0x35) + *pl_pointer; }
