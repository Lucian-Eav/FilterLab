//
// Academic License - for use in teaching, academic research, and meeting
// course requirements at degree granting institutions only.  Not for
// government, commercial, or other organizational use.
//
// fl_tone_pixel.cpp
//
// Code generation for function 'fl_tone_pixel'
//

// Include files
#include "fl_tone_pixel.h"
#include "minOrMax.h"
#include <cmath>
#include <emmintrin.h>

// Function Definitions
void fl_tone_pixel(const double u[8], double rgb[3])
{
  __m128d r;
  double delta[3];
  double dv[3];
  double b;
  double lum;
  double peak;
  double target;
  //  u = [red;green;blue;contrast;shadows;highlights;saturation;vibrance].
  //  Rec.709 tone curve and hue-preserving gamut compression from
  //  fl_photo_process.
  lum = (0.2126 * u[0] + 0.7152 * u[1]) + 0.0722 * u[2];
  target = (lum + 0.6 * u[4] * lum * ((1.0 - lum) * (1.0 - lum))) +
           0.6 * u[5] * (lum * lum) * (1.0 - lum);
  target = std::fmin(1.0, std::fmax(0.0, target + 3.2 * u[3] * (target - 0.5) *
                                                      target * (1.0 - target)));
  peak = coder::internal::maximum(&u[0]);
  b = target / std::fmax(lum, 1.0E-5);
  peak = u[7] * (1.0 - (peak - coder::internal::minimum(&u[0])) /
                           std::fmax(peak, 1.0E-5)) +
         1.0;
  _mm_storeu_pd(&delta[0],
                _mm_mul_pd(_mm_mul_pd(_mm_mul_pd(_mm_sub_pd(_mm_loadu_pd(&u[0]),
                                                            _mm_set1_pd(lum)),
                                                 _mm_set1_pd(b)),
                                      _mm_set1_pd(u[6] + 1.0)),
                           _mm_set1_pd(peak)));
  delta[2] = (u[2] - lum) * b * (u[6] + 1.0) * peak;
  dv[0] = 1.0;
  dv[1] = (1.0 - target) / std::fmax(coder::internal::maximum(delta), 1.0E-7);
  dv[2] = target / std::fmax(-coder::internal::minimum(delta), 1.0E-7);
  peak = std::fmax(0.0, coder::internal::minimum(dv));
  r = _mm_loadu_pd(&delta[0]);
  _mm_storeu_pd(&rgb[0], _mm_add_pd(_mm_set1_pd(target),
                                    _mm_mul_pd(r, _mm_set1_pd(peak))));
  rgb[2] = target + delta[2] * peak;
}

// End of code generation (fl_tone_pixel.cpp)
