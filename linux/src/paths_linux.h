#ifndef BF_LINUX_PATHS_H
#define BF_LINUX_PATHS_H

int bf_linux_exe_dir(char *out, int cap);
int bf_linux_join(char *out, int cap, const char *a, const char *b);
int bf_linux_file_exists(const char *path);
int bf_linux_save_dir(char *out, int cap);

#endif
