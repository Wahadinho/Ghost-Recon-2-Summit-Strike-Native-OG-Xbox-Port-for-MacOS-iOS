#pragma once
#include <stdint.h>
#include <SDL.h>

#ifdef __cplusplus
extern "C" {
#endif

void ios_vpad_attach_to_window(SDL_Window *win);
int ios_vpad_active(void);
void ios_vpad_fill_state(uint8_t state);

#ifdef __cplusplus
}
#endif
