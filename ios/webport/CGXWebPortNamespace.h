#include <stddef.h>
// Adapts only the copied WK26 loader's namespace predicate. Never spoofs image
// paths or changes global libc behavior. Configure before dlopen of that loader.
int CGXWebPortInstallNamespaceAdapter(const char *loaderPath,const char *engineRoot);
unsigned CGXWebPortNamespacePatchCount(void);
int CGXWebPortNamespaceCompare(const char *left,const char *right,size_t count);
unsigned CGXWebPortBridgeModernWebCore(void *msHookFn);
