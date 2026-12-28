// Smallest possible guest: proves that code signed on the phone was loaded and executed.
__attribute__((visibility("default"))) unsigned int pl_probe(unsigned int challenge) {
    return (challenge ^ 0x504C4142u) * 2654435761u;
}
