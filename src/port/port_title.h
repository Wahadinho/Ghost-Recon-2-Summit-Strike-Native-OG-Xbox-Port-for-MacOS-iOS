/**
 * Summit Strike port - the title's identity, in one place.
 *
 * Every file that needs to know which game this is reads it from here, so
 * porting a third title is this one file plus the address table in
 * src/ss_d3d.c.
 *
 * PORT_TITLE      the name, as it appears in the window title, the menu and
 *                 the error boxes.
 * PORT_TITLE_FULL the full name, for the error boxes.
 * PORT_DATA_DIR   the folder under %LOCALAPPDATA% that holds this title's
 *                 saves, settings, shader cache and logs. One per title, so
 *                 Ghost Recon 2 and Summit Strike never mix.
 * PORT_INI_NAME   the settings file inside that folder.
 * PORT_LOG_NAME   the log file inside that folder.
 * PORT_SPV_SALT   the salt for the SPIR-V cache: it must change when the
 *                 shaders change, and it must differ per title, since the
 *                 cache directory is shared by the toolkit's own use.
 * PORT_WINDOW_THREAD the name of the window thread.
 * PORT_EXE_NAME   the executable's name.
 * PORT_MAP_NAME   the linker map file's name.
 */
#ifndef PORT_TITLE_H
#define PORT_TITLE_H

#define PORT_TITLE        "Ghost Recon 2: Summit Strike"
#define PORT_TITLE_SHORT  "Summit Strike"
#define PORT_TITLE_FULL   "Tom Clancy's Ghost Recon 2 - Summit Strike"

#define PORT_DATA_DIR     "GhostRecon2SummitStrike"
#define PORT_INI_NAME     "ss.ini"
#define PORT_LOG_NAME     "summitstrike.log"
#define PORT_SPV_SALT     "ss-spv-1|vk1.3|spv1.3|glslang14.3.0"
#define PORT_WINDOW_THREAD "ss-window"
#define PORT_EXE_NAME     "summitstrike"
#define PORT_MAP_NAME     "summitstrike.map"

/* The title's own frame limiter target, in milliseconds, and where the
 * title keeps it (see src/ss_d3d.c). */
#define PORT_FRAME_MS_GLOBAL 0x0059A33Cu
#define PORT_FRAME_LIMITER   0x0007F9FDu

#endif
