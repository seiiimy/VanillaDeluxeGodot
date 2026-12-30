// Declaration-only cross-compilation check. Apple SDK builds use system headers.
#pragma once
#ifdef __cplusplus
extern "C" {
#endif
double floor(double);
double fabs(double);
double cos(double);
double sin(double);
double fmin(double, double);
double fmax(double, double);
float floorf(float);
float fabsf(float);
float fminf(float, float);
float fmaxf(float, float);
float sqrtf(float);
double sqrt(double);
float logf(float);
#ifdef __cplusplus
}
#endif
