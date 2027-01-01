#ifndef FELSOBLOOD_PIT_H
#define FELSOBLOOD_PIT_H

#include <stdint.h>

#define PIT_INPUT_HZ 1193182u

void PitInit(uint32_t frequency_hz);
uint64_t PitGetTicks(void);
uint32_t PitGetFrequency(void);
uint64_t PitGetUptimeMilliseconds(void);

#endif
