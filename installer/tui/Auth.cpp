#include "Auth.hpp"
#include "Model.hpp"
#include "Sudo.hpp"

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <csignal>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <fstream>
#include <poll.h>
#include <sstream>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>
#include <vector>

namespace Auth {
namespace {
bool trusted_executable(const std::string& path) {
    if (path.empty() || path[0] != '/')
        return false;
    struct stat st {};
    if (stat(path.c_str(), &st) != 0)
        return false;
    if (!S_ISREG(st.st_mode) || st.st_uid != 0)
        return false;
    if ((st.st_mode & 0022) != 0)
        return false;
    return access(path.c_str(), X_OK) == 0;
}

bool wait_for_child(pid_t child, int timeout_ms) {
    if (child < 0)
        return false;
    auto start = std::chrono::steady_clock::now();
    while (true) {
        int status = 0;
        pid_t result = waitpid(child, &status, WNOHANG);
        if (result == child)
            return WIFEXITED(status) && WEXITSTATUS(status) == 0;
        if (result < 0)
            return false;
        if (timeout_ms >= 0) {
            auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(
                               std::chrono::steady_clock::now() - start)
                               .count();
            if (elapsed >= timeout_ms) {
                kill(-child, SIGTERM);
                kill(child, SIGTERM);
                usleep(100000);
                kill(-child, SIGKILL);
                kill(child, SIGKILL);
                waitpid(child, &status, 0);
                return false;
            }
        }
        usleep(20000);
    }
}
} // namespace

void secure_wipe(std::string& value) {
    if (!value.empty()) {
        volatile char* data = &value[0];
        for (size_t i = 0; i < value.size(); ++i)
            data[i] = 0;
    }
    value.clear();
}

std::string find_sudo() {
    for (const char* candidate : {"/usr/bin/sudo", "/bin/sudo"})
        if (trusted_executable(candidate))
            return candidate;
    return "";
}

std::string find_su() {
    for (const char* candidate : {"/usr/bin/su", "/bin/su"})
        if (trusted_executable(candidate))
            return candidate;
    return "";
}

bool sudo_cached() {
    std::string sudo = find_sudo();
    if (sudo.empty())
        return false;
    pid_t child = fork();
    if (child < 0)
        return false;
    if (child == 0) {
        int devnull = open("/dev/null", O_RDWR);
        if (devnull >= 0) {
            dup2(devnull, STDIN_FILENO);
            dup2(devnull, STDOUT_FILENO);
            dup2(devnull, STDERR_FILENO);
            if (devnull > 2)
                close(devnull);
        }
        execl(sudo.c_str(), "sudo", "-n", "true", static_cast<char*>(nullptr));
        _exit(127);
    }
    return wait_for_child(child, 10000);
}

VerifyStatus verify_password_detailed(const std::string& password) {
    std::string sudo = find_sudo();
    if (sudo.empty())
        return VerifyStatus::Unavailable;
    int pipe_fds[2];
    if (pipe(pipe_fds) != 0)
        return VerifyStatus::WrongPassword;
    int err_fds[2];
    if (pipe(err_fds) != 0) {
        close(pipe_fds[0]);
        close(pipe_fds[1]);
        return VerifyStatus::WrongPassword;
    }
    pid_t child = fork();
    if (child < 0) {
        close(pipe_fds[0]);
        close(pipe_fds[1]);
        close(err_fds[0]);
        close(err_fds[1]);
        return VerifyStatus::WrongPassword;
    }
    if (child == 0) {
        setpgid(0, 0);
        close(pipe_fds[1]);
        close(err_fds[0]);
        if (dup2(pipe_fds[0], STDIN_FILENO) < 0)
            _exit(127);
        close(pipe_fds[0]);
        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) {
            dup2(devnull, STDOUT_FILENO);
            close(devnull);
        }
        dup2(err_fds[1], STDERR_FILENO);
        close(err_fds[1]);
        setenv("LC_ALL", "C", 1);
        execl(sudo.c_str(), "sudo", "-S", "-v", "-p", "", static_cast<char*>(nullptr));
        _exit(127);
    }
    close(pipe_fds[0]);
    close(err_fds[1]);
    int err_flags = fcntl(err_fds[0], F_GETFL, 0);
    if (err_flags >= 0)
        fcntl(err_fds[0], F_SETFL, err_flags | O_NONBLOCK);
    struct sigaction ignore {}, previous {};
    ignore.sa_handler = SIG_IGN;
    sigaction(SIGPIPE, &ignore, &previous);
    std::string line = password + "\n";
    size_t written = 0;
    while (written < line.size()) {
        ssize_t n = write(pipe_fds[1], line.data() + written, line.size() - written);
        if (n < 0 && errno == EINTR)
            continue;
        if (n <= 0)
            break;
        written += static_cast<size_t>(n);
    }
    close(pipe_fds[1]);
    sigaction(SIGPIPE, &previous, nullptr);
    secure_wipe(line);
    if (written != password.size() + 1) {
        close(err_fds[0]);
        kill(-child, SIGKILL);
        kill(child, SIGKILL);
        waitpid(child, nullptr, 0);
        return VerifyStatus::WrongPassword;
    }

    std::string err_text;
    auto drain_err = [&]() {
        char buf[512];
        while (true) {
            ssize_t n = read(err_fds[0], buf, sizeof(buf));
            if (n > 0) {
                if (err_text.size() < 4096)
                    err_text.append(buf, static_cast<size_t>(n));
                continue;
            }
            if (n < 0 && errno == EINTR)
                continue;
            break;
        }
    };

    bool ok = false;
    auto start = std::chrono::steady_clock::now();
    while (true) {
        drain_err();
        int status = 0;
        pid_t result = waitpid(child, &status, WNOHANG);
        if (result == child) {
            drain_err();
            ok = WIFEXITED(status) && WEXITSTATUS(status) == 0;
            break;
        }
        if (result < 0)
            break;
        auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(
                           std::chrono::steady_clock::now() - start)
                           .count();
        if (elapsed >= 15000) {
            kill(-child, SIGTERM);
            kill(child, SIGTERM);
            usleep(100000);
            kill(-child, SIGKILL);
            kill(child, SIGKILL);
            waitpid(child, &status, 0);
            break;
        }
        struct pollfd pfd {};
        pfd.fd = err_fds[0];
        pfd.events = POLLIN;
        poll(&pfd, 1, 20);
    }
    close(err_fds[0]);
    if (ok)
        return VerifyStatus::Ok;
    if (err_text.find("not in the sudoers") != std::string::npos ||
        err_text.find("may not run sudo") != std::string::npos ||
        err_text.find("is not allowed") != std::string::npos)
        return VerifyStatus::NotAllowed;
    return VerifyStatus::WrongPassword;
}

bool verify_password(const std::string& password) {
    return verify_password_detailed(password) == VerifyStatus::Ok;
}

bool verify_su_password(const std::string& password) {
    std::string su = find_su();
    if (su.empty())
        return false;
    int master_fd = posix_openpt(O_RDWR | O_NOCTTY | O_CLOEXEC);
    if (master_fd < 0)
        return false;
    if (grantpt(master_fd) != 0 || unlockpt(master_fd) != 0) {
        close(master_fd);
        return false;
    }
    char slave_name[128] = {};
    if (ptsname_r(master_fd, slave_name, sizeof(slave_name)) != 0) {
        close(master_fd);
        return false;
    }
    int master_flags = fcntl(master_fd, F_GETFL, 0);
    if (master_flags >= 0)
        fcntl(master_fd, F_SETFL, master_flags | O_NONBLOCK);

    pid_t child = fork();
    if (child < 0) {
        close(master_fd);
        return false;
    }
    if (child == 0) {
        close(master_fd);
        setsid();
        int slave_fd = open(slave_name, O_RDWR);
        if (slave_fd < 0)
            _exit(127);
        ioctl(slave_fd, TIOCSCTTY, 0);
        if (dup2(slave_fd, STDIN_FILENO) < 0 || dup2(slave_fd, STDERR_FILENO) < 0)
            _exit(127);
        if (slave_fd > 2)
            close(slave_fd);
        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) {
            dup2(devnull, STDOUT_FILENO);
            if (devnull > 2)
                close(devnull);
        }
        execl(su.c_str(), "su", "-s", "/bin/sh", "-c", "true", "--", "root",
              static_cast<char*>(nullptr));
        _exit(127);
    }

    auto start = std::chrono::steady_clock::now();
    bool sent_password = false;
    bool echo_off_seen = false;
    bool prompt_data_seen = false;
    auto echo_off_time = std::chrono::steady_clock::time_point{};
    bool ok = false;

    while (true) {
        int status = 0;
        pid_t result = waitpid(child, &status, WNOHANG);
        if (result == child) {
            ok = WIFEXITED(status) && WEXITSTATUS(status) == 0;
            break;
        }
        if (result < 0 && errno != EINTR)
            break;

        struct pollfd pfd {};
        pfd.fd = master_fd;
        pfd.events = POLLIN;
        int ready = poll(&pfd, 1, 20);
        if (ready > 0 && (pfd.revents & POLLIN)) {
            char buf[256];
            while (true) {
                ssize_t n = read(master_fd, buf, sizeof(buf));
                if (n > 0) {
                    prompt_data_seen = true;
                    continue;
                }
                if (n < 0 && errno == EINTR)
                    continue;
                break;
            }
        }

        auto now = std::chrono::steady_clock::now();
        if (!sent_password) {
            struct termios tio {};
            if (tcgetattr(master_fd, &tio) == 0 && !(tio.c_lflag & ECHO)) {
                if (!echo_off_seen) {
                    echo_off_seen = true;
                    echo_off_time = now;
                }
                if (prompt_data_seen ||
                    now - echo_off_time >= std::chrono::milliseconds(50)) {
                    std::string line = password + "\n";
                    size_t written = 0;
                    while (written < line.size()) {
                        ssize_t n = write(master_fd, line.data() + written,
                                          line.size() - written);
                        if (n < 0 && errno == EINTR)
                            continue;
                        if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
                            struct pollfd wpfd {};
                            wpfd.fd = master_fd;
                            wpfd.events = POLLOUT;
                            if (poll(&wpfd, 1, 200) < 0 && errno != EINTR)
                                break;
                            continue;
                        }
                        if (n <= 0)
                            break;
                        written += static_cast<size_t>(n);
                    }
                    secure_wipe(line);
                    sent_password = true;
                }
            }
        }

        auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(now - start).count();
        if (elapsed >= 15000) {
            kill(-child, SIGTERM);
            kill(child, SIGTERM);
            usleep(100000);
            kill(-child, SIGKILL);
            kill(child, SIGKILL);
            waitpid(child, &status, 0);
            break;
        }
    }

    close(master_fd);
    return ok;
}

std::string find_askpass() {
    if (const char* env = std::getenv("SUDO_ASKPASS")) {
        if (*env && trusted_executable(env))
            return env;
    }
    for (const char* candidate : {"/usr/bin/ksshaskpass", "/usr/lib/ssh/ksshaskpass",
                                  "/usr/libexec/ksshaskpass", "/usr/bin/lxqt-openssh-askpass",
                                  "/usr/bin/x11-ssh-askpass", "/usr/bin/ssh-askpass"}) {
        if (trusted_executable(candidate))
            return candidate;
    }
    return "";
}

bool run_sudo_askpass(const std::string& helper, bool create_refusing_helper) {
    std::string sudo = find_sudo();
    if (sudo.empty())
        return false;
    std::string helper_path = helper;
    std::string temp_path;
    if (create_refusing_helper) {
        char tmpl[] = "/tmp/caelestia-fprint-askpass.XXXXXX";
        int fd = mkstemp(tmpl);
        if (fd < 0)
            return false;
        temp_path = tmpl;
        const char* script = "#!/bin/sh\nexit 1\n";
        if (write(fd, script, std::strlen(script)) < 0) {
            close(fd);
            unlink(temp_path.c_str());
            return false;
        }
        close(fd);
        chmod(temp_path.c_str(), 0700);
        helper_path = temp_path;
    }
    if (helper_path.empty())
        return false;
    pid_t child = fork();
    if (child < 0) {
        if (!temp_path.empty())
            unlink(temp_path.c_str());
        return false;
    }
    if (child == 0) {
        setpgid(0, 0);
        setenv("SUDO_ASKPASS", helper_path.c_str(), 1);
        int devnull = open("/dev/null", O_RDWR);
        if (devnull >= 0) {
            dup2(devnull, STDIN_FILENO);
            if (devnull > 2)
                close(devnull);
        }
        execl(sudo.c_str(), "sudo", "-A", "-v", static_cast<char*>(nullptr));
        _exit(127);
    }
    bool ok = wait_for_child(child, 120000);
    if (!temp_path.empty())
        unlink(temp_path.c_str());
    return ok;
}

bool pam_has_fprintd() {
    std::vector<std::string> queue = {"/etc/pam.d/sudo"};
    std::vector<std::string> visited;
    for (int depth = 0; depth < 4 && !queue.empty(); ++depth) {
        std::string path = queue.front();
        queue.erase(queue.begin());
        if (std::find(visited.begin(), visited.end(), path) != visited.end())
            continue;
        visited.push_back(path);
        std::ifstream file(path);
        if (!file)
            continue;
        std::string line;
        while (std::getline(file, line)) {
            std::string trimmed = Model::trim_copy(line);
            if (trimmed.empty() || trimmed[0] == '#')
                continue;
            if (trimmed.find("pam_fprintd.so") != std::string::npos)
                return true;
            std::istringstream words(trimmed);
            std::string first, second;
            words >> first >> second;
            if ((first == "include" || first == "@include" || first == "substack" ||
                 first == "include-if") &&
                !second.empty()) {
                std::string included = second[0] == '/' ? second : "/etc/pam.d/" + second;
                queue.push_back(included);
            }
        }
    }
    return false;
}

std::string faillock_warning() {
    int deny = 3;
    std::ifstream conf("/etc/security/faillock.conf");
    if (conf) {
        std::string line;
        while (std::getline(conf, line)) {
            std::string trimmed = Model::trim_copy(line);
            if (trimmed.empty() || trimmed[0] == '#')
                continue;
            auto pos = trimmed.find("deny");
            if (pos != std::string::npos) {
                auto eq = trimmed.find('=');
                if (eq != std::string::npos) {
                    int parsed = std::atoi(Model::trim_copy(trimmed.substr(eq + 1)).c_str());
                    if (parsed > 0)
                        deny = parsed;
                }
            }
        }
    }
    std::string user = std::getenv("USER") ? std::getenv("USER") : "";
    if (user.empty() && std::getenv("LOGNAME"))
        user = std::getenv("LOGNAME");
    if (user.empty())
        return "";
    std::string file;
    for (const char* dir : {"/run/faillock/", "/var/run/faillock/"}) {
        if (access((std::string(dir) + user).c_str(), R_OK) == 0) {
            file = std::string(dir) + user;
            break;
        }
    }
    if (file.empty())
        return "";
    std::ifstream lock(file);
    int failures = 0;
    std::string line;
    while (std::getline(lock, line))
        if (!Model::trim_copy(line).empty())
            ++failures;
    int remaining = deny - failures;
    if (remaining <= 1) {
        int left = std::max(0, remaining);
        return "Warning: faillock locks the account after " + std::to_string(left) +
               (left == 1 ? " more failed attempt." : " more failed attempts.");
    }
    return "";
}

bool authorize_in_terminal() {
    std::string sudo = find_sudo();
    if (sudo.empty())
        return false;
    pid_t child = fork();
    if (child < 0)
        return false;
    if (child == 0) {
        execl(sudo.c_str(), "sudo", "-v", static_cast<char*>(nullptr));
        _exit(127);
    }
    int status = 0;
    while (waitpid(child, &status, 0) < 0 && errno == EINTR) {
    }
    return WIFEXITED(status) && WEXITSTATUS(status) == 0 && sudo_cached();
}

bool authorize_with_askpass() {
    return run_sudo_askpass(find_askpass(), false) && sudo_cached();
}

bool prepare_without_password() {
    if (geteuid() == 0 && find_sudo().empty())
        return true;
    if (geteuid() == 0 || sudo_cached())
        return Sudo::prepare("");
    return false;
}

bool authorize_in_terminal_and_prepare() {
    return authorize_in_terminal() && Sudo::prepare("");
}

bool authorize_with_askpass_and_prepare() {
    return authorize_with_askpass() && Sudo::prepare("");
}
} // namespace Auth
