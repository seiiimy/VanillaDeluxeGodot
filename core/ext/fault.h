// The program itself has crashed: which error, and in which file of the PC. A graphics driver that ends the game left nothing in the log (Radeon Pro
// 5500M, report of 30 Dec).
#pragma once
// path: where it is written, as UTF-16. Only names of files, no folders.
void fault_watch(const wchar_t *path);
