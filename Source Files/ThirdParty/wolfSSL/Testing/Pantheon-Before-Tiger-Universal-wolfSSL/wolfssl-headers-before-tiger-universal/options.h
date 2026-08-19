/*
 * Pantheon Code Universal wolfSSL options selector.
 * Selects the exact generated options used to build each static-library slice.
 */
#if defined(__ppc__) || defined(__POWERPC__) || defined(__powerpc__)
#include "options-ppc.h"
#elif defined(__i386__)
#include "options-i386.h"
#else
#error Unsupported architecture for Pantheon Code wolfSSL
#endif
