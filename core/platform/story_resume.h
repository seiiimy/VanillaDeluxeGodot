#pragma once
// Only for File 1 of a separately selected shared adventure. The ordinary
// personal-file and online launch paths do not set this bit.
enum { CORE_START_STORY = 4 };
extern "C" int core_story_resume(void);
