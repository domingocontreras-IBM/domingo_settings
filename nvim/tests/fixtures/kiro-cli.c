// Stand-in for Kiro CLI in test_kiro.lua. tmux names a pane's command after
// the binary, so this has to be compiled as "kiro-cli": a script would show
// up as its interpreter. It turns on bracketed paste like Kiro does (unless
// $KIRO_FAKE_NO_BRACKET is set), then appends every byte it receives,
// unchanged, to $KIRO_FAKE_LOG.
#include <fcntl.h>
#include <stdlib.h>
#include <termios.h>
#include <unistd.h>

int main(void) {
  const char *path = getenv("KIRO_FAKE_LOG");
  if (!path) return 2;
  struct termios t;
  if (tcgetattr(0, &t) == 0) {
    cfmakeraw(&t);
    tcsetattr(0, TCSANOW, &t);
  }
  if (!getenv("KIRO_FAKE_NO_BRACKET") && write(1, "\033[?2004h", 8) != 8) return 2;
  int out = open(path, O_WRONLY | O_CREAT | O_APPEND, 0644);
  if (out < 0) return 2;
  char buf[4096];
  ssize_t n;
  while ((n = read(0, buf, sizeof buf)) > 0) {
    if (write(out, buf, (size_t)n) != n) return 2;
  }
  return 0;
}
