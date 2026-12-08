/* Data-only PE fixture. Tests map resources with LOAD_LIBRARY_AS_DATAFILE;
 * they never execute this library or a ServerDeck product binary. */
__declspec(dllexport) int serverdeck_resource_fixture(void) { return 0; }
