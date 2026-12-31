#ifndef TINYASR_FLUTTER_H
#define TINYASR_FLUTTER_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Keeps TinyASR C symbols alive when the static xcframework is linked.
uint32_t tinyasr_flutter_force_link(void);

#ifdef __cplusplus
}
#endif

#endif
