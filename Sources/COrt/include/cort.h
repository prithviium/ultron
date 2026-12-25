// The little of ONNX Runtime that Jarvis's voice needs: open a model, run it on float or int64 tensors, get one float tensor back.
#include <stddef.h>
#include <stdint.h>
typedef struct { const char *name; const void *data; int is_int64; const int64_t *shape; int rank; } cort_in;
void *cort_open(const char *path, char *err, size_t errlen);
void cort_close(void *session);
// 0 when it worked. `out` is malloc'ed: free it.
int cort_run(void *session, const cort_in *in, int count, const char *out_name, float **out, size_t *out_count, char *err, size_t errlen);
