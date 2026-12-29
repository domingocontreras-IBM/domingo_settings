// Stand-in for Kiro CLI in test_dev_tmux.lua and test_workmux.lua. Compiled as
// "kiro-cli" so tmux and workmux see that name: a script would show up as its
// interpreter. It prints its folder and arguments, then reads lines. A line
// naming a file in $KIRO_FAKE_HOOKS runs that file's command the way Kiro runs
// a hook (sh -c, with JSON on stdin) and prints its exit code. Any other line
// ends it.
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

int main(int argc, char **argv) {
  char cwd[PATH_MAX];
  if (!getcwd(cwd, sizeof cwd)) return 2;
  printf("fake-kiro-cli cwd=%s args=", cwd);
  for (int i = 1; i < argc; i++) {
    if (i > 1) putchar(' ');
    fputs(argv[i], stdout);
  }
  printf("\n");
  fflush(stdout);

  const char *hooks = getenv("KIRO_FAKE_HOOKS");
  if (!hooks) return 2;
  char line[256];
  while (fgets(line, sizeof line, stdin)) {
    line[strcspn(line, "\r\n")] = 0;
    if (!line[0] || strchr(line, '/')) return 0;
    char path[PATH_MAX], command[4096];
    snprintf(path, sizeof path, "%s/%s", hooks, line);
    FILE *f = fopen(path, "r");
    if (!f) return 0;
    size_t n = fread(command, 1, sizeof command - 1, f);
    fclose(f);
    command[n] = 0;

    int in[2];
    if (pipe(in) != 0) return 2;
    pid_t pid = fork();
    if (pid < 0) return 2;
    if (pid == 0) {
      dup2(in[0], 0);
      close(in[0]);
      close(in[1]);
      execl("/bin/sh", "sh", "-c", command, (char *)NULL);
      _exit(127);
    }
    close(in[0]);
    dprintf(in[1], "{\"hook_event_name\":\"%s\",\"cwd\":\"%s\",\"session_id\":\"s1\"}", line, cwd);
    close(in[1]);
    int status = 0;
    waitpid(pid, &status, 0);
    printf("fired %s rc=%d\n", line, WIFEXITED(status) ? WEXITSTATUS(status) : -1);
    fflush(stdout);
  }
  return 0;
}
