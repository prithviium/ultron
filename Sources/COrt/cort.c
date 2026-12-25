#include "cort.h"
#include "onnxruntime_c_api.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const OrtApi *api;
static OrtEnv *env;
#define TRY(x) do { OrtStatus *st = (x); if (st) { snprintf(err, errlen, "%s", api->GetErrorMessage(st)); api->ReleaseStatus(st); goto fail; } } while (0)

void *cort_open(const char *path, char *err, size_t errlen) {
  OrtSessionOptions *o = NULL; OrtSession *s = NULL;
  if (!api) api = OrtGetApiBase()->GetApi(ORT_API_VERSION);
  if (!env) { TRY(api->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "jarvis", &env)); TRY(api->DisableTelemetryEvents(env)); }
  TRY(api->CreateSessionOptions(&o));
  TRY(api->SetIntraOpNumThreads(o, 4));
  TRY(api->CreateSession(env, path, o, &s));
fail:
  if (o) api->ReleaseSessionOptions(o);
  return s;
}

void cort_close(void *s) { if (s) api->ReleaseSession(s); }

int cort_run(void *s, const cort_in *in, int count, const char *out_name, float **out, size_t *out_count, char *err, size_t errlen) {
  OrtMemoryInfo *mem = NULL; OrtValue *v[8] = {0}, *r = NULL; OrtTensorTypeAndShapeInfo *info = NULL; const char *names[8]; float *data; int bad = 1;
  if (count > 8) { snprintf(err, errlen, "too many inputs"); return 1; }
  TRY(api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &mem));
  for (int i = 0; i < count; i++) {
    size_t n = in[i].is_int64 ? sizeof(int64_t) : sizeof(float);
    for (int d = 0; d < in[i].rank; d++) n *= (size_t)in[i].shape[d];
    names[i] = in[i].name;
    TRY(api->CreateTensorWithDataAsOrtValue(mem, (void *)in[i].data, n, in[i].shape, in[i].rank, in[i].is_int64 ? ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64 : ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &v[i]));
  }
  TRY(api->Run(s, NULL, names, (const OrtValue *const *)v, count, &out_name, 1, &r));
  TRY(api->GetTensorTypeAndShape(r, &info));
  TRY(api->GetTensorShapeElementCount(info, out_count));
  TRY(api->GetTensorMutableData(r, (void **)&data));
  if (!(*out = malloc(*out_count * sizeof(float)))) { snprintf(err, errlen, "out of memory"); goto fail; }
  memcpy(*out, data, *out_count * sizeof(float));
  bad = 0;
fail:
  if (info) api->ReleaseTensorTypeAndShapeInfo(info);
  if (r) api->ReleaseValue(r);
  for (int i = 0; i < count; i++) if (v[i]) api->ReleaseValue(v[i]);
  if (mem) api->ReleaseMemoryInfo(mem);
  return bad;
}
