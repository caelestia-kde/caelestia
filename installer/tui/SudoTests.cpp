#include "Sudo.cpp"

#include <filesystem>
#include <fstream>
#include <iostream>
#include <poll.h>
#include <string>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

namespace {
int failures = 0;

void check(bool condition, const std::string& message) {
    if (!condition) {
        std::cerr << "FAIL: " << message << "\n";
        ++failures;
    }
}

std::string temp_dir() {
    char tmpl[] = "/tmp/caelestia-sudo-tests-XXXXXX";
    char* dir = mkdtemp(tmpl);
    return dir ? std::string(dir) : std::string();
}

void write_file(const std::string& path, const std::string& content, mode_t mode) {
    int fd = open(path.c_str(), O_WRONLY | O_CREAT | O_TRUNC, mode);
    if (fd < 0)
        return;
    write_all(fd, content.data(), content.size());
    close(fd);
    chmod(path.c_str(), mode);
}

pid_t wait_for_pid_file(const std::string& path) {
    for (int attempt = 0; attempt < 500; ++attempt) {
        std::ifstream in(path);
        pid_t pid = 0;
        if (in >> pid && pid > 0)
            return pid;
        usleep(10000);
    }
    return -1;
}

pid_t spawn_step_tree(const std::string& base, const std::string& mode) {
    pid_t child = fork();
    if (child != 0)
        return child;
    setpgid(0, 0);
    int token_pipe[2] = {-1, -1};
    if (pipe(token_pipe) != 0)
        _exit(127);
    std::string payload = g_token + "\n";
    if (!write_all(token_pipe[1], payload.data(), payload.size()))
        _exit(127);
    close(token_pipe[1]);
    if (dup2(token_pipe[0], 9) < 0)
        _exit(127);
    close(token_pipe[0]);
    int flags = fcntl(9, F_GETFD, 0);
    if (flags < 0 || fcntl(9, F_SETFD, flags & ~FD_CLOEXEC) < 0)
        _exit(127);
    setenv("TEST_SUDO_TOKEN", g_token.c_str(), 1);
    execl("/bin/bash", "bash", (base + "/step").c_str(), (base + "/scripts/outer.sh").c_str(),
          mode.c_str(), static_cast<char*>(nullptr));
    _exit(127);
}

void stop_step_tree(pid_t child, pid_t peer) {
    if (peer > 0)
        kill(peer, SIGKILL);
    if (child > 0) {
        kill(-child, SIGKILL);
        kill(child, SIGKILL);
        int status = 0;
        waitpid(child, &status, 0);
    }
}

// Reproduces a nested caelestia_run_trusted_script invocation:
// step shell -> trusted "step" wrapper -> distro script -> sudo shim.
bool nested_script_is_authorized(const std::string& base, const std::string& mode) {
    unlink((base + "/peer.pid").c_str());
    pid_t child = spawn_step_tree(base, mode);
    pid_t peer = wait_for_pid_file(base + "/peer.pid");
    bool authorized = peer > 0 && request_is_authorized(peer, true);
    stop_step_tree(child, peer);
    return authorized;
}

void test_nested_trusted_script_is_authorized() {
    std::string base = temp_dir();
    if (base.empty()) {
        check(false, "sudo tests need a temporary directory");
        return;
    }
    std::filesystem::create_directories(base + "/scripts");
    std::filesystem::create_directories(base + "/installer/distro");
    g_token = "0123456789abcdef0123456789abcdef";
    g_socket_path = base + "/sudo.sock";
    g_trusted_dir = base;
    g_bundle_dir = base;

    std::string self = self_exe_path();
    check(!self.empty(), "test binary path resolves");

    write_file(base + "/step",
               "#!/bin/bash\n"
               "IFS= read -r -u 9 CAELESTIA_SUDO_ENTRY_TOKEN || exit 1\n"
               "exec 9<&-\n"
               "__caelestia_step_script=\"$1\"\n"
               "shift\n"
               "source \"$__caelestia_step_script\" \"$@\"\n",
               0755);
    std::string peer_lines = "\"" + self + "\" --caelestia-sudo-shim \"" + g_socket_path +
                             "\" \"" + base + "/peer.pid\" &\nwait\n";
    write_file(base + "/installer/distro/packages.sh", "#!/bin/bash\n" + peer_lines, 0755);
    write_file(base + "/outside.sh", "#!/bin/bash\n" + peer_lines, 0755);
    write_file(base + "/scripts/outer.sh",
               "#!/bin/bash\n"
               "if [[ \"$1\" == \"nested\" ]]; then\n"
               "  \"" + base + "/step\" \"" + base + "/installer/distro/packages.sh\" "
               "9< <(printf '%s\\n' \"$TEST_SUDO_TOKEN\")\n"
               "else\n"
               "  \"" + base + "/step\" \"" + base + "/outside.sh\" "
               "9< <(printf '%s\\n' \"$TEST_SUDO_TOKEN\")\n"
               "fi\n",
               0755);

    check(nested_script_is_authorized(base, "nested"),
          "caelestia_sudo inside caelestia_run_trusted_script is authorized");
    check(!nested_script_is_authorized(base, "outside"),
          "the step wrapper does not authorize scripts outside the trusted trees");

    std::error_code ignored;
    std::filesystem::remove_all(base, ignored);
}

void test_shim_connects_without_a_token_pipe() {
    std::string base = temp_dir();
    if (base.empty()) {
        check(false, "sudo tests need a temporary directory");
        return;
    }
    std::string socket_path = base + "/sudo.sock";
    int listen_fd = socket(AF_UNIX, SOCK_STREAM, 0);
    struct sockaddr_un addr {};
    addr.sun_family = AF_UNIX;
    strncpy(addr.sun_path, socket_path.c_str(), sizeof(addr.sun_path) - 1);
    if (listen_fd < 0 || bind(listen_fd, reinterpret_cast<struct sockaddr*>(&addr),
                              sizeof(addr)) != 0 ||
        listen(listen_fd, 4) != 0) {
        check(false, "could not open a test socket");
        if (listen_fd >= 0)
            close(listen_fd);
        return;
    }

    pid_t child = fork();
    if (child == 0) {
        close(9);
        char* shim_argv[] = {const_cast<char*>("sudo"), const_cast<char*>("pacman"),
                             const_cast<char*>("-S"), const_cast<char*>("test-pkg"), nullptr};
        Sudo::shim_main(socket_path.c_str(), 3, shim_argv);
        _exit(0);
    }

    struct pollfd pfd {};
    pfd.fd = listen_fd;
    pfd.events = POLLIN;
    bool connected = poll(&pfd, 1, 5000) > 0;
    uint32_t argc = 0;
    if (connected) {
        int client = accept(listen_fd, nullptr, nullptr);
        connected = client >= 0 && recv_u32(client, argc);
        if (client >= 0)
            close(client);
    }
    check(connected, "the shim connects when no token pipe is inherited");
    check(argc == 3, "the shim forwards its sudo arguments without a token");

    kill(child, SIGKILL);
    int status = 0;
    waitpid(child, &status, 0);
    close(listen_fd);

    std::error_code ignored;
    std::filesystem::remove_all(base, ignored);
}

void test_su_argument_helpers() {
    check(shell_single_quote("plain") == "'plain'", "shell_single_quote wraps plain text");
    check(shell_single_quote("") == "''", "shell_single_quote handles empty string");
    check(shell_single_quote("it's $HOME") == "'it'\\''s $HOME'",
          "shell_single_quote escapes single quotes and preserves dollar signs");

    std::string user;
    bool preserve_env = false;
    std::vector<std::string> cmd;

    check(parse_su_invocation({"dnf", "install", "-y", "pkg"}, user, preserve_env, cmd) &&
              user == "root" && !preserve_env &&
              cmd == std::vector<std::string>({"dnf", "install", "-y", "pkg"}),
          "parse_su_invocation keeps plain command args");

    check(parse_su_invocation({"-n", "-S", "-k", "-p", "pw:", "--", "bash", "-c", "echo hi"}, user,
                              preserve_env, cmd) &&
              user == "root" && !preserve_env &&
              cmd == std::vector<std::string>({"bash", "-c", "echo hi"}),
          "parse_su_invocation strips sudo flags before --");

    check(parse_su_invocation({"-E", "-u", "builder", "make", "all"}, user, preserve_env, cmd) &&
              user == "builder" && preserve_env &&
              cmd == std::vector<std::string>({"make", "all"}),
          "parse_su_invocation preserves -E and -u target user");

    check(parse_su_invocation({"-nv"}, user, preserve_env, cmd) && user == "root" &&
              cmd == std::vector<std::string>({"true"}),
          "parse_su_invocation maps validate-only flags to true");
}

void test_su_pty_mediation() {
    std::string base = temp_dir();
    if (base.empty()) {
        check(false, "su mediation test needs a temporary directory");
        return;
    }

    std::string fake_su = base + "/fake-su";
    write_file(
        fake_su,
        "#!/usr/bin/env python3\n"
        "import os, sys, termios\n"
        "args = sys.argv[1:]\n"
        "shell = '/bin/sh'\n"
        "cmd = None\n"
        "i = 0\n"
        "while i < len(args):\n"
        "    if args[i] == '-s':\n"
        "        shell = args[i + 1]; i += 2\n"
        "    elif args[i] == '-c':\n"
        "        cmd = args[i + 1]; i += 2\n"
        "    elif args[i] == '-m':\n"
        "        i += 1\n"
        "    elif args[i] == '--':\n"
        "        i += 1; break\n"
        "    else:\n"
        "        i += 1\n"
        "if not os.isatty(0) or not os.isatty(2):\n"
        "    sys.exit(2)\n"
        "attrs = termios.tcgetattr(0)\n"
        "noecho = list(attrs)\n"
        "noecho[3] &= ~termios.ECHO\n"
        "termios.tcsetattr(0, termios.TCSAFLUSH, noecho)\n"
        "os.write(2, b'Password: ')\n"
        "pw = b''\n"
        "while not pw.endswith(b'\\n'):\n"
        "    chunk = os.read(0, 1)\n"
        "    if not chunk:\n"
        "        break\n"
        "    pw += chunk\n"
        "termios.tcsetattr(0, termios.TCSANOW, attrs)\n"
        "os.write(2, b'\\n')\n"
        "if pw.rstrip(b'\\r\\n') != b's3cr3t!pass':\n"
        "    os.write(2, b'su: Authentication failure\\n')\n"
        "    sys.exit(1)\n"
        "os.execv(shell, [shell, '-c', cmd])\n",
        0755);

    auto run_case = [&](const std::string& pw, const std::vector<std::string>& args,
                        const std::string& stdin_payload, std::string& stdout_out,
                        std::string& stderr_out) -> int {
        int in_fd = open_scratch_fd();
        int out_fd = open_scratch_fd();
        int err_fd = open_scratch_fd();
        if (in_fd < 0 || out_fd < 0 || err_fd < 0)
            return -1;
        if (!stdin_payload.empty()) {
            write_all(in_fd, stdin_payload.data(), stdin_payload.size());
            lseek(in_fd, 0, SEEK_SET);
        }
        g_password = pw;
        int fds[3] = {in_fd, out_fd, err_fd};
        int rc = run_mediated_via_su_binary(fake_su, args, fds);
        g_password.clear();
        stdout_out.clear();
        stderr_out.clear();
        if (lseek(out_fd, 0, SEEK_SET) >= 0)
            read_fd_to_string(out_fd, stdout_out);
        if (lseek(err_fd, 0, SEEK_SET) >= 0)
            read_fd_to_string(err_fd, stderr_out);
        close(in_fd);
        close(out_fd);
        close(err_fd);
        return rc;
    };

    std::string out, err;
    int rc = run_case(
        "s3cr3t!pass",
        {"/bin/sh", "-c", "IFS= read -r line; printf 'IN=%s ARG=%s\\n' \"$line\" \"$1\"; printf 'ERR=%s\\n' \"$2\" >&2; exit 42",
         "sh", "it's $HOME\n2", "clean-err"},
        "from-stdin\n", out, err);
    check(rc == 42, "su mediation propagates child exit code");
    check(out == "IN=from-stdin ARG=it's $HOME\n2\n",
          "su mediation forwards stdin and quotes arguments cleanly without prompt bleed");
    check(err == "ERR=clean-err\n",
          "su mediation forwards stderr cleanly without PAM Password prompt");

    int bad_rc = run_case("wrong-pass", {"/bin/true"}, "", out, err);
    check(bad_rc == 1, "su mediation fails when password is rejected");

    std::error_code ignored;
    std::filesystem::remove_all(base, ignored);
}
} // namespace

int main(int argc, char** argv) {
    if (argc >= 4 && std::string(argv[1]) == "--caelestia-sudo-shim") {
        std::ofstream out(argv[3]);
        out << getpid() << "\n";
        out.close();
        for (;;)
            pause();
    }

    test_nested_trusted_script_is_authorized();
    test_shim_connects_without_a_token_pipe();
    test_su_argument_helpers();
    test_su_pty_mediation();
    if (failures > 0) {
        std::cerr << failures << " sudo test check(s) failed\n";
        return 1;
    }
    std::cout << "sudo tests passed\n";
    return 0;
}
