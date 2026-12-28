#include <unistd.h>
#include <stdlib.h>
#include <stdio.h>
/* Mock process with a niri-like ELF basename, exercising the real /proc PID
 * executable path. The Python fixture handles only synthetic IPC. */
int main(int argc, char **argv) {
    if (argc == 1) { for (;;) pause(); }
    char **args = calloc((size_t)argc + 2, sizeof(char *));
    if (!args) return 1;
    args[0] = "/usr/bin/python3";
    args[1] = "/tmp/qa/mock-niri.py";
    for (int i=1;i<argc;i++) args[i+1]=argv[i];
    execv(args[0],args);
    perror("execv");
    return 127;
}
