//
// Academic License - for use in teaching, academic research, and meeting
// course requirements at degree granting institutions only.  Not for
// government, commercial, or other organizational use.
//
// minOrMax.cpp
//
// Code generation for function 'minOrMax'
//

// Include files
#include "minOrMax.h"

// Function Definitions
namespace coder {
namespace internal {
double maximum(const double x[3])
{
  double ex;
  ex = x[0];
  if (x[0] < x[1]) {
    ex = x[1];
  }
  if (ex < x[2]) {
    ex = x[2];
  }
  return ex;
}

double minimum(const double x[3])
{
  double ex;
  ex = x[0];
  if (x[0] > x[1]) {
    ex = x[1];
  }
  if (ex > x[2]) {
    ex = x[2];
  }
  return ex;
}

} // namespace internal
} // namespace coder

// End of code generation (minOrMax.cpp)
